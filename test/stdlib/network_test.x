import bytes
import errors
import http
import network
import strings
import testing
import time

function main() {
    // IP addresses and resolution.
    let ipv4 = network.parse_ip("127.0.0.1")
    when ipv4 is {
        Result.ok(value: ip) => {
            testing.equal(ip.text, "127.0.0.1")
            when ip.family is {
                IpFamily.ipv4 => { }
                IpFamily.ipv6 => { testing.fail("expected IPv4 family") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ipv6 = network.parse_ip("0:0:0:0:0:0:0:1")
    when ipv6 is {
        Result.ok(value: ip) => {
            testing.equal(ip.text, "::1")
            when ip.family is {
                IpFamily.ipv6 => { }
                IpFamily.ipv4 => { testing.fail("expected IPv6 family") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_ip = network.parse_ip("999.1.1.1")
    testing.is_true(errors.is_kind(bad_ip, ErrorKind.invalid_input))
    let loopback = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let bad_port = network.socket_address(loopback, 70000)
    testing.is_true(errors.is_kind(bad_port, ErrorKind.invalid_input))
    let address_result = network.socket_address(loopback, 0)
    let mutable bind_address = SocketAddress(ip: loopback, port: 0)
    when address_result is {
        Result.ok(value: address) => {
            bind_address = address
            testing.equal(network.address_text(address), "127.0.0.1:0")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let resolved = network.resolve("localhost", 80)
    when resolved is {
        Result.ok(value: addresses) => {
            testing.is_true(addresses.length() >= 1)
            testing.equal(addresses[0].port, 80)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_resolve_port = network.resolve("localhost", -1)
    testing.is_true(errors.is_kind(bad_resolve_port, ErrorKind.invalid_input))

    // TCP loopback stream with EOF and timeout behavior.
    let listen_result = network.tcp_listen(bind_address, 4)
    when listen_result is {
        Result.ok(value: listener) => {
            let local_address = network.listener_address(listener)
            testing.is_true(local_address.port > 0)
            let connect_result = network.tcp_connect(local_address)
            when connect_result is {
                Result.ok(value: client_stream) => {
                    let accept_result = network.tcp_accept(listener)
                    when accept_result is {
                        Result.ok(value: accepted) => {
                            let server_stream = accepted.stream
                            testing.equal(accepted.peer.ip.text, "127.0.0.1")
                            testing.is_true(accepted.peer.port > 0)
                            let data = bytes.from_string("ping")
                            when network.stream_write_all(client_stream, data) is {
                                Result.ok(value: written) => { testing.equal(written, 4) }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let read_result = network.stream_read(server_stream, 16)
                            when read_result is {
                                Result.ok(value: got) => {
                                    let text_result = bytes.to_string(got)
                                    when text_result is {
                                        Result.ok(value: text) => { testing.equal(text, "ping") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when network.stream_write_text(server_stream, "pong") is {
                                Result.ok(value: written) => { testing.equal(written, 4) }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when network.stream_read(client_stream, 16) is {
                                Result.ok(value: got) => {
                                    let text_result = bytes.to_string(got)
                                    when text_result is {
                                        Result.ok(value: text) => { testing.equal(text, "pong") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when network.stream_close(client_stream) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when network.stream_read(server_stream, 16) is {
                                Result.ok(value: got) => { testing.equal(bytes.length(got), 0) }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let closed_again = network.stream_close(client_stream)
                            testing.is_true(errors.is_kind(closed_again, ErrorKind.invalid_state))
                            when network.stream_close(server_stream) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when network.listener_close(listener) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let accept_closed = network.tcp_accept(listener)
            testing.is_true(errors.is_kind(accept_closed, ErrorKind.invalid_state))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Read timeout reports would_block.
    let timeout_listen = network.tcp_listen(bind_address, 4)
    when timeout_listen is {
        Result.ok(value: listener) => {
            let local_address = network.listener_address(listener)
            let connect_result = network.tcp_connect(local_address)
            when connect_result is {
                Result.ok(value: client_stream) => {
                    let accept_result = network.tcp_accept(listener)
                    when accept_result is {
                        Result.ok(value: accepted) => {
                            when network.stream_set_timeout(accepted.stream, 50) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let read_result = network.stream_read(accepted.stream, 8)
                            testing.is_true(errors.is_kind(read_result, ErrorKind.would_block))
                            network.stream_close(client_stream)
                            network.stream_close(accepted.stream)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            network.listener_close(listener)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // UDP loopback datagram.
    let udp_result = network.udp_bind(bind_address)
    when udp_result is {
        Result.ok(value: socket) => {
            let local_address = network.udp_local_address(socket)
            testing.is_true(local_address.port > 0)
            let payload = bytes.from_string("datagram")
            when network.udp_send_to(socket, local_address, payload) is {
                Result.ok(value: sent) => { testing.equal(sent, 8) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when network.udp_receive_from(socket, 64) is {
                Result.ok(value: datagram) => {
                    let text_result = bytes.to_string(datagram.data)
                    when text_result is {
                        Result.ok(value: text) => { testing.equal(text, "datagram") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.equal(datagram.sender.ip.text, "127.0.0.1")
                    testing.equal(datagram.sender.port, local_address.port)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when network.udp_set_timeout(socket, 50) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let timeout_result = network.udp_receive_from(socket, 64)
            testing.is_true(errors.is_kind(timeout_result, ErrorKind.would_block))
            when network.udp_close(socket) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // URL parsing and HTTP message parsing/serialization.
    let url_result = http.parse_url("http://example.com:8080/a/b?x=1&y=2#frag")
    let mutable parsed_url = Url(scheme: "http", host: "", port: 0, path: "/", query: "", fragment: "")
    when url_result is {
        Result.ok(value: url) => {
            parsed_url = url
            testing.equal(url.scheme, "http")
            testing.equal(url.host, "example.com")
            testing.equal(url.port, 8080)
            testing.equal(url.path, "/a/b")
            testing.equal(url.query, "x=1&y=2")
            testing.equal(url.fragment, "frag")
            testing.equal(http.url_to_string(url), "http://example.com:8080/a/b?x=1&y=2#frag")
            testing.equal(http.url_request_target(url), "/a/b?x=1&y=2")
            testing.equal(http.url_port(url), 8080)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let ipv6_url = http.parse_url("http://[::1]:9000/path")
    when ipv6_url is {
        Result.ok(value: url) => {
            testing.equal(url.host, "::1")
            testing.equal(http.url_host_header(url), "[::1]:9000")
            testing.equal(http.url_to_string(url), "http://[::1]:9000/path")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_url = http.parse_url("http://example.com/bad path")
    testing.is_true(errors.is_kind(bad_url, ErrorKind.invalid_input))
    let missing_scheme = http.parse_url("example.com/path")
    testing.is_true(errors.is_kind(missing_scheme, ErrorKind.invalid_input))
    testing.equal(http.reason_phrase(404), "Not Found")

    let req_text = "POST /echo?q=1 HTTP/1.1\r\nHost: example.com\r\nX-Test: one\r\nContent-Length: 5\r\nConnection: close\r\n\r\nhello"
    let req_bytes = bytes.from_string(req_text)
    let parsed_req_result = http.parse_request(req_bytes)
    when parsed_req_result is {
        Result.ok(value: req) => {
            testing.equal(req.method, "POST")
            testing.equal(req.url.path, "/echo")
            testing.equal(req.url.query, "q=1")
            testing.equal(req.url.host, "example.com")
            testing.equal(bytes.length(req.body), 5)
            let header_value = http.headers_get(req.headers, "x-test")
            when header_value is {
                Option.some(value: v) => { testing.equal(v, "one") }
                Option.none => { testing.fail("missing x-test header") }
            }
            let serialized = http.serialize_request(req)
            when serialized is {
                Result.ok(value: data) => {
                    let text_result = bytes.to_string(data)
                    when text_result is {
                        Result.ok(value: text) => {
                            testing.is_true(strings.contains(text, "POST /echo?q=1 HTTP/1.1"))
                            testing.is_true(strings.ends_with(text, "hello"))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let missing_host = "GET / HTTP/1.1\r\nConnection: close\r\n\r\n"
    testing.is_true(errors.is_kind(http.parse_request(bytes.from_string(missing_host)), ErrorKind.invalid_data))
    let smuggling = "POST / HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\nContent-Length: 5\r\n\r\n0\r\n\r\n"
    testing.is_true(errors.is_kind(http.parse_request(bytes.from_string(smuggling)), ErrorKind.invalid_data))

    let chunked_text = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nContent-Type: text/plain\r\n\r\n5\r\nhello\r\n6;ext=1\r\n world\r\n0\r\nX-Trailer: yes\r\n\r\n"
    let parsed_resp_result = http.parse_response(bytes.from_string(chunked_text))
    when parsed_resp_result is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            testing.equal(resp.reason, "OK")
            let body_text = bytes.to_string(resp.body)
            when body_text is {
                Result.ok(value: text) => { testing.equal(text, "hello world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad_chunked = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhelloXX"
    testing.is_true(errors.is_kind(http.parse_response(bytes.from_string(bad_chunked)), ErrorKind.invalid_data))
    let unsupported_encoding = "HTTP/1.1 200 OK\r\nTransfer-Encoding: gzip\r\n\r\n"
    testing.is_true(errors.is_kind(http.parse_response(bytes.from_string(unsupported_encoding)), ErrorKind.unsupported))

    // HTTP over loopback TCP streams: client writes, server reads and replies.
    let http_listen = network.tcp_listen(bind_address, 4)
    when http_listen is {
        Result.ok(value: listener) => {
            let local_address = network.listener_address(listener)
            let connect_result = network.tcp_connect(local_address)
            when connect_result is {
                Result.ok(value: client_stream) => {
                    let accept_result = network.tcp_accept(listener)
                    when accept_result is {
                        Result.ok(value: accepted) => {
                            let server_stream = accepted.stream
                            let headers_result = http.headers_add(http.headers(), "X-From", "client")
                            let mutable headers = http.headers()
                            when headers_result is {
                                Result.ok(value: value) => { headers = value }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let request_url = Url(scheme: "http", host: "127.0.0.1", port: local_address.port, path: "/hello", query: "a=b", fragment: "")
                            let request = HttpRequest(method: "GET", url: request_url, headers: headers, body: bytes.new())
                            when http.write_request(client_stream, request) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when http.read_request(server_stream) is {
                                Result.ok(value: got) => {
                                    testing.equal(got.method, "GET")
                                    testing.equal(got.url.path, "/hello")
                                    testing.equal(got.url.query, "a=b")
                                    let from_header = http.headers_get(got.headers, "x-from")
                                    when from_header is {
                                        Option.some(value: v) => { testing.equal(v, "client") }
                                        Option.none => { testing.fail("missing x-from header") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let resp_headers_result = http.headers_add(http.headers(), "Content-Type", "text/plain")
                            let mutable resp_headers = http.headers()
                            when resp_headers_result is {
                                Result.ok(value: value) => { resp_headers = value }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let response = HttpResponse(status_code: 201, reason: "Created", headers: resp_headers, body: bytes.from_string("made it"))
                            when http.write_response(server_stream, response) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when http.read_response(client_stream) is {
                                Result.ok(value: resp) => {
                                    testing.equal(resp.status_code, 201)
                                    testing.equal(resp.reason, "Created")
                                    let body_text = bytes.to_string(resp.body)
                                    when body_text is {
                                        Result.ok(value: text) => { testing.equal(text, "made it") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            network.stream_close(client_stream)
                            network.stream_close(server_stream)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            network.listener_close(listener)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let https_request = HttpRequest(method: "GET", url: Url(scheme: "https", host: "example.com", port: 0, path: "/", query: "", fragment: ""), headers: http.headers(), body: bytes.new())
    testing.is_true(errors.is_kind(http.request(https_request), ErrorKind.unsupported))
    print("network_http ok")
}
