import bytes
import errors
import http
import network
import strings
import testing

function ipv4_loopback() -> IpAddress {
    return IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
}

function main() {
    // Pure framing helpers.
    let two_requests = bytes.from_string(
        "GET /one HTTP/1.1\r\nHost: a.example\r\n\r\n" +
        "POST /two HTTP/1.1\r\nHost: a.example\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello" +
        "GET /three HTTP/1.1\r\nHost: a.example\r\n\r\n")
    let p1 = http.parse_request(two_requests)
    testing.is_true(errors.is_error(p1), "exact parser rejects trailing pipelined data")
    // Chunked scan prefix accepts following bytes.
    let chunked = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n0\r\nX-T: 1\r\n\r\n"
    let chunked_with_tail = bytes.from_string(chunked + "NEXT")
    let start = bytes.length(bytes.from_string("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"))
    when http.chunked_scan_prefix(chunked_with_tail, start) is {
        Result.ok(value: pos) => {
            testing.equal(pos, bytes.length(bytes.from_string(chunked)), "prefix scan returns chunked body end")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Serialization options.
    let req = HttpRequest(method: "GET", url: Url(scheme: "http", host: "example.com", port: 80, path: "/x", query: "", fragment: ""), headers: http.headers(), body: bytes.new())
    when http.serialize_request(req, true) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "Connection: keep-alive"), "keep-alive request header")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let resp = HttpResponse(status_code: 200, reason: "OK", headers: http.headers(), body: bytes.from_string("body"))
    when http.serialize_response(resp, true, true) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "Connection: keep-alive"), "keep-alive response header")
                    testing.is_true(strings.contains(text, "Content-Length: 4"), "content length retained for HEAD")
                    testing.is_true(strings.ends_with(text, "\r\n\r\n"), "HEAD response body omitted")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ka_req = HttpRequest(method: "GET", url: Url(scheme: "http", host: "h", port: 80, path: "/", query: "", fragment: ""), headers: http.headers(), body: bytes.new())
    testing.is_true(http.request_keep_alive(ka_req), "HTTP/1.1 default keep-alive")
    testing.is_false(http.request_keep_alive(ka_req, "HTTP/1.0"), "HTTP/1.0 default close")
    let close_headers_res = http.headers_add(http.headers(), "Connection", "close")
    when close_headers_res is {
        Result.ok(value: ch) => {
            let close_req = HttpRequest(method: "GET", url: ka_req.url, headers: ch, body: bytes.new())
            testing.is_false(http.request_keep_alive(close_req), "Connection: close overrides")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let resp_no_len = HttpResponse(status_code: 200, reason: "OK", headers: http.headers(), body: bytes.new())
    testing.is_false(http.response_keep_alive(resp_no_len), "close-delimited response not persistent")
    let resp_204 = HttpResponse(status_code: 204, reason: "No Content", headers: http.headers(), body: bytes.new())
    testing.is_true(http.response_keep_alive(resp_204), "204 response persistent despite no framing")

    // Pipelined requests over loopback TCP through one HttpStreamReader.
    let bind_addr = SocketAddress(ip: ipv4_loopback(), port: 0)
    when network.tcp_listen(bind_addr, 4) is {
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let connect_addr = SocketAddress(ip: ipv4_loopback(), port: port)
            when network.tcp_connect(connect_addr) is {
                Result.ok(value: client_stream) => {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: accepted) => {
                            let server_stream = accepted.stream
                            // Send two pipelined requests in one write, second is chunked with Connection: close.
                            let payload = bytes.from_string(
                                "GET /first?x=1 HTTP/1.1\r\nHost: example.com\r\n\r\n" +
                                "POST /second HTTP/1.1\r\nHost: example.com\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n\r\n" +
                                "4\r\nping\r\n0\r\n\r\n")
                            let written = network.stream_write_all(client_stream, payload)
                            testing.is_true(errors.is_ok(written))
                            let mutable reader = http.stream_reader_new(server_stream)
                            when http.stream_reader_read_request(reader, 65536, 1048576) is {
                                Result.ok(value: got1) => {
                                    testing.equal(got1.method, "GET", "first pipelined method")
                                    testing.equal(got1.url.path, "/first", "first pipelined path")
                                    testing.equal(got1.url.query, "x=1", "first pipelined query")
                                    testing.is_true(http.request_keep_alive(got1), "first request persistent")
                                    // Reply first response without closing the connection.
                                    let resp1 = HttpResponse(status_code: 200, reason: "OK", headers: http.headers(), body: bytes.from_string("one"))
                                    let w1 = http.write_response(server_stream, resp1, true, false)
                                    testing.is_true(errors.is_ok(w1), "write first keep-alive response")
                                }
                                Result.error(problem: e) => { testing.fail("read first: " + e.message) }
                            }
                            when http.stream_reader_read_request(reader, 65536, 1048576) is {
                                Result.ok(value: got2) => {
                                    testing.equal(got2.method, "POST", "second pipelined method")
                                    testing.equal(got2.url.path, "/second", "second pipelined path")
                                    when bytes.to_string(got2.body) is {
                                        Result.ok(value: text) => { testing.equal(text, "ping", "second chunked body") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                    testing.is_false(http.request_keep_alive(got2), "second request Connection: close")
                                }
                                Result.error(problem: e) => { testing.fail("read second: " + e.message) }
                            }
                            let _ = network.stream_close(server_stream)
                            let _ = network.stream_close(client_stream)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let _ = network.listener_close(listener)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Pipelined responses and HEAD/204 bodyless responses through HttpStreamReader.
    when network.tcp_listen(SocketAddress(ip: ipv4_loopback(), port: 0), 4) is {
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            when network.tcp_connect(SocketAddress(ip: ipv4_loopback(), port: port)) is {
                Result.ok(value: client_stream) => {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: accepted) => {
                            let server_stream = accepted.stream
                            let head_responses = bytes.from_string(
                                "HTTP/1.1 100 Continue\r\n\r\n" +
                                "HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello" +
                                "HTTP/1.1 204 No Content\r\n\r\n" +
                                "HTTP/1.1 200 OK\r\nContent-Length: 9\r\n\r\n" +
                                "HTTP/1.1 201 Created\r\nContent-Length: 4\r\n\r\nmade")
                            let sent = network.stream_write_all(server_stream, head_responses)
                            testing.is_true(errors.is_ok(sent))
                            let mutable reader = http.stream_reader_new(client_stream)
                            when http.stream_reader_read_response(reader, false, 65536, 1048576) is {
                                Result.ok(value: r1) => {
                                    testing.equal(r1.status_code, 200, "interim 100 skipped")
                                    testing.equal(errors.value_or(bytes.to_string(r1.body), ""), "hello", "first response body")
                                    testing.is_true(http.response_keep_alive(r1, "GET", "HTTP/1.1"), "response persistent")
                                }
                                Result.error(problem: e) => { testing.fail("resp1: " + e.message) }
                            }
                            when http.stream_reader_read_response(reader, false, 65536, 1048576) is {
                                Result.ok(value: r2) => {
                                    testing.equal(r2.status_code, 204, "204 bodyless")
                                    testing.equal(bytes.length(r2.body), 0, "204 empty body")
                                    testing.is_true(http.response_keep_alive(r2, "GET", "HTTP/1.1"), "204 persistent")
                                }
                                Result.error(problem: e) => { testing.fail("resp2: " + e.message) }
                            }
                            when http.stream_reader_read_response(reader, true, 65536, 1048576) is {
                                Result.ok(value: r3) => {
                                    testing.equal(r3.status_code, 200, "HEAD response status")
                                    testing.equal(bytes.length(r3.body), 0, "HEAD response has no body")
                                    testing.is_true(http.response_keep_alive(r3, "HEAD", "HTTP/1.1"), "HEAD persistent")
                                }
                                Result.error(problem: e) => { testing.fail("resp3: " + e.message) }
                            }
                            when http.stream_reader_read_response(reader, false, 65536, 1048576) is {
                                Result.ok(value: r4) => {
                                    testing.equal(r4.status_code, 201, "response after HEAD")
                                    testing.equal(errors.value_or(bytes.to_string(r4.body), ""), "made", "last pipelined body")
                                }
                                Result.error(problem: e) => { testing.fail("resp4: " + e.message) }
                            }
                            let _ = network.stream_close(client_stream)
                            let _ = network.stream_close(server_stream)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let _ = network.listener_close(listener)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("http keepalive ok")
}
