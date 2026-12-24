import bytes
import errors
import http
import httputil
import nethttp
import neturl
import strings
import testing

function main() {
    // Chunked writer/reader round trip.
    let mutable cw = httputil.new_chunked_writer()
    when httputil.chunked_writer_write(cw, bytes.from_string("hello ")) is {
        Result.ok(value: n) => { testing.equal(n, 6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when httputil.chunked_writer_write_string(cw, "world") is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let closed = httputil.chunked_writer_close(cw)
    testing.is_true(errors.is_ok(closed))
    let encoded = httputil.chunked_writer_bytes(cw)
    when bytes.to_string(encoded) is {
        Result.ok(value: text) => {
            testing.is_true(strings.starts_with(text, "6\r\nhello \r\n5\r\nworld\r\n0\r\n\r\n"))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable cr = httputil.new_chunked_reader(encoded)
    let part1 = httputil.chunked_reader_read(cr, 4)
    when part1 is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "hell") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let rest = httputil.chunked_reader_read(cr, 100)
    when rest is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "o world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty = httputil.chunked_reader_read(cr, 100)
    when empty is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Extended chunk size and trailers are accepted.
    let extended = bytes.from_string("4;ext=1\r\nwiki\r\n0\r\nX-Trailer: 1\r\n\r\n")
    when httputil.chunked_decode(extended) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { testing.equal(text, "wiki") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(httputil.chunked_decode(bytes.from_string("zz\r\nbad\r\n0\r\n\r\n"))))
    testing.is_true(errors.is_error(httputil.chunked_decode(bytes.from_string("5\r\nshort"))))

    // Dump request/response with and without body.
    when nethttp.new_request("POST", "http://example.com/submit?x=1", bytes.from_string("body-data")) is {
        Result.ok(value: made) => {
            let mutable req = made
            let _ = nethttp.header_set(req.header, "Content-Type", "text/plain")
            let _ = nethttp.header_set(req.header, "X-Test", "value")
            when httputil.dump_request(req, true) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => {
                            testing.is_true(strings.starts_with(text, "POST /submit?x=1 HTTP/1.1\r\n"))
                            testing.is_true(strings.contains(text, "Host: example.com"))
                            testing.is_true(strings.contains(text, "X-Test: value"))
                            testing.is_true(strings.ends_with(text, "\r\n\r\nbody-data"))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when httputil.dump_request(req, false) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => {
                            testing.is_false(strings.contains(text, "body-data"))
                            testing.is_true(strings.ends_with(text, "\r\n\r\n"))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when httputil.dump_request_out(req, false) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => {
                            testing.is_true(strings.starts_with(text, "POST /submit?x=1 HTTP/1.1\r\n"))
                            testing.is_true(strings.contains(text, "Host: example.com"))
                            testing.is_true(strings.contains(text, "User-Agent: Go-http-client/1.1"))
                            testing.is_false(strings.contains(text, "body-data"))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable resp = nethttp.blank_response()
    resp.status = "200 OK"
    resp.status_code = 200
    when http.headers_set(resp.header, "X-Response", "yes") is {
        Result.ok(value: h) => { resp.header = h }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when http.headers_set(resp.header, "Content-Length", "5") is {
        Result.ok(value: h) => { resp.header = h }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    resp.body = bytes.from_string("hello")
    when httputil.dump_response(resp, true) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.starts_with(text, "HTTP/1.1 200 OK\r\n"))
                    testing.is_true(strings.contains(text, "X-Response: yes"))
                    testing.is_true(strings.ends_with(text, "\r\n\r\nhello"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when httputil.dump_response(resp, false) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "Content-Length: 5"))
                    testing.is_false(strings.contains(text, "hello"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ReverseProxy with a fake transport: rewrite, forwarded headers, hop stripping.
    let mutable seen_path = ""
    let mutable seen_query = ""
    let mutable seen_forwarded = ""
    let mutable modify_called = false
    let fake_transport = NethttpRoundTripper(round_trip: function (req: NethttpRequest) -> Result<NethttpResponse, Error> {
        seen_path = req.url.path
        seen_query = req.url.query
        seen_forwarded = nethttp.header_get(req.header, "X-Forwarded-For")
        let mutable r = nethttp.blank_response()
        r.status = "200 OK"
        r.status_code = 200
        r.body = bytes.from_string("proxied:" + req.url.path)
        let with_header = http.headers_set(r.header, "X-Backend", "1")
        when with_header is {
            Result.ok(value: h) => { r.header = h }
            Result.error(problem: e) => { }
        }
        let hop_header = http.headers_set(r.header, "Connection", "keep-alive")
        when hop_header is {
            Result.ok(value: h) => { r.header = h }
            Result.error(problem: e) => { }
        }
        return Result.ok(value: r)
    })
    when neturl.parse("http://backend.local:8080") is {
        Result.ok(value: target) => {
            let mutable proxy = httputil.new_single_host_reverse_proxy(target)
            proxy.transport = Option.some(value: fake_transport)
            proxy.modify_response = Option.some(value: function (r: NethttpResponse) -> Result<unit, Error> {
                modify_called = true
                return Result.ok(value: ())
            })
            when nethttp.new_request("GET", "http://front.local/items?q=1", bytes.new()) is {
                Result.ok(value: made_req) => {
                    let mutable req = made_req
                    req.remote_addr = "192.0.2.10:1234"
                    let mutable writer = nethttp.new_response_writer()
                    httputil.reverse_proxy_serve_http(proxy, writer, req)
                    let captured = nethttp.response_writer_result(writer)
                    testing.equal(captured.status_code, 200)
                    testing.equal(seen_path, "/items")
                    testing.equal(seen_query, "q=1")
                    testing.equal(seen_forwarded, "192.0.2.10")
                    testing.is_true(modify_called)
                    testing.equal(nethttp.header_get(captured.header, "X-Backend"), "1")
                    testing.equal(nethttp.header_get(captured.header, "Connection"), "")
                    when bytes.to_string(captured.body) is {
                        Result.ok(value: text) => { testing.equal(text, "proxied:/items") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Rewrite mode with ProxyRequest.SetURL/SetXForwarded.
    when neturl.parse("https://api.example/v1") is {
        Result.ok(value: base_target) => {
            let rewrite_proxy = HttputilReverseProxy(
                director: Option.none,
                rewrite: Option.some(value: function (pr: HttputilProxyRequest) -> unit {
                    httputil.proxy_request_set_url(pr, base_target)
                    httputil.proxy_request_set_x_forwarded(pr)
                }),
                transport: Option.some(value: fake_transport),
                flush_interval: Duration(nanoseconds: 0),
                error_log: Option.none,
                buffer_pool: Option.none,
                modify_response: Option.none,
                error_handler: Option.none)
            when nethttp.new_request("GET", "http://front.local/users?page=2", bytes.new()) is {
                Result.ok(value: made2) => {
                    let mutable req = made2
                    req.remote_addr = "203.0.113.5:9999"
                    let _ = nethttp.header_set(req.header, "X-Forwarded-Proto", "http")
                    let mutable writer = nethttp.new_response_writer()
                    httputil.reverse_proxy_serve_http(rewrite_proxy, writer, req)
                    let captured = nethttp.response_writer_result(writer)
                    testing.equal(captured.status_code, 200)
                    testing.equal(seen_path, "/v1/users")
                    testing.equal(seen_forwarded, "203.0.113.5")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // ReverseProxy error handler path.
    let failing_transport = NethttpRoundTripper(round_trip: function (req: NethttpRequest) -> Result<NethttpResponse, Error> {
        return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "backend down"))
    })
    let mutable error_message = ""
    let error_proxy = HttputilReverseProxy(
        director: Option.none,
        rewrite: Option.none,
        transport: Option.some(value: failing_transport),
        flush_interval: Duration(nanoseconds: 0),
        error_log: Option.some(value: function (message: string) -> unit { error_message = message }),
        buffer_pool: Option.none,
        modify_response: Option.none,
        error_handler: Option.some(value: function (w: NethttpResponseWriter, rq: NethttpRequest, err: Error) -> unit {
            let _ = nethttp.response_writer_set_header(w, "Content-Type", "text/plain")
            nethttp.response_writer_write_header(w, 503)
            let _ = nethttp.response_writer_write_string(w, "upstream error: " + err.message)
        }))
    when nethttp.new_request("GET", "http://front.local/fail", bytes.new()) is {
        Result.ok(value: made3) => {
            let mutable writer = nethttp.new_response_writer()
            httputil.reverse_proxy_serve_http(error_proxy, writer, made3)
            let captured = nethttp.response_writer_result(writer)
            testing.equal(captured.status_code, 503)
            testing.is_true(strings.contains(error_message, "backend down"))
            when bytes.to_string(captured.body) is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "upstream error: backend down")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // ProxyRequest field and BufferPool.
    let buffer_pool = HttputilBufferPool(
        get: function () -> Bytes { let b = bytes.new(64); bytes.append_byte_times(b, 0, 64); return b },
        put: function (data: Bytes) -> unit { })
    let pool_get = buffer_pool.get
    let pool_put = buffer_pool.put
    let pooled = pool_get()
    testing.equal(bytes.length(pooled), 64)
    pool_put(pooled)
    // Sentinels.
    testing.is_true(strings.contains(httputil.err_closed().message, "closed"))
    testing.is_true(strings.contains(httputil.err_line_too_long().message, "line too long"))
    testing.is_true(strings.contains(httputil.err_persist_eof().message, "closed"))
    testing.is_true(strings.contains(httputil.err_pipeline().message, "pipeline"))
}
