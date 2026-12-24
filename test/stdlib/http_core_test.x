import bytes
import context
import errors
import filesystem
import http
import iofs
import nethttp
import neturl
import network
import path
import strings
import testing
import time

function main() {
    // Status text and protocol parsing.
    testing.equal(nethttp.status_text(200), "OK")
    testing.equal(nethttp.status_text(404), "Not Found")
    testing.equal(nethttp.status_text(451), "Unavailable For Legal Reasons")
    testing.equal(nethttp.status_text(999), "")
    let (maj, min, ok) = nethttp.parse_http_version("HTTP/1.1")
    testing.equal(maj, 1)
    testing.equal(min, 1)
    testing.is_true(ok)
    let (bmaj, bmin, bok) = nethttp.parse_http_version("HTTP/9.9")
    testing.is_true(bok)
    testing.equal(bmaj, 9)
    testing.equal(bmin, 9)
    let (cmaj, cmin, cok) = nethttp.parse_http_version("HTTP/10.1")
    testing.is_false(cok)

    // Time parsing and formatting.
    when nethttp.parse_time("Sun, 06 Nov 1994 08:49:37 GMT") is {
        Result.ok(value: dt) => {
            let formatted = nethttp.format_time(dt)
            testing.equal(formatted, "Sun, 06 Nov 1994 08:49:37 GMT")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(nethttp.parse_time("not a date"), ErrorKind.invalid_input))

    // Cookie parsing and serialization.
    let cookie_result = nethttp.parse_set_cookie("session=abc%20def; Path=/app; Domain=example.com; Max-Age=3600; Secure; HttpOnly; SameSite=Strict; Partitioned")
    when cookie_result is {
        Result.ok(value: cookie) => {
            testing.equal(cookie.name, "session")
            testing.equal(cookie.value, "abc%20def")
            testing.equal(cookie.path, "/app")
            testing.equal(cookie.domain, "example.com")
            testing.equal(cookie.max_age, 3600)
            testing.is_true(cookie.secure)
            testing.is_true(cookie.http_only)
            testing.is_true(cookie.partitioned)
            testing.equal(nethttp.same_site_text(cookie.same_site), "Strict")
            let serialized = nethttp.cookie_string(cookie)
            testing.is_true(strings.contains(serialized, "session=abc%20def"))
            testing.is_true(strings.contains(serialized, "Path=/app"))
            when nethttp.cookie_valid(cookie) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.parse_cookie("a=1; b=\"two\"; c=x") is {
        Result.ok(value: cookies) => {
            testing.equal(cookies.length(), 3)
            testing.equal(cookies[0].name, "a")
            testing.equal(cookies[1].value, "two")
            testing.is_true(cookies[1].quoted)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Cookie jar round trip.
    let jar = nethttp.new_cookie_jar()
    when neturl.parse("http://example.com/app/page") is {
        Result.ok(value: url) => {
            let mutable ck = nethttp.cookie_new("sid", "xyz")
            ck.path = "/"
            ck.domain = "example.com"
            let mutable jar_mut = jar
            nethttp.cookie_jar_set_cookies(jar_mut, url, [ck])
            let got = nethttp.cookie_jar_cookies(jar_mut, url)
            testing.is_true(got.length() >= 1)
            let mutable found = false
            let mut_i = 0
            let mutable i = 0
            while i < got.length() {
                if got[i].name == "sid" then { found = true }
                i += 1
            }
            testing.is_true(found)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Request construction, forms, auth and context.
    when nethttp.new_request("POST", "http://example.com/search?q=go&lang=en", bytes.from_string("q=x&page=2")) is {
        Result.ok(value: made) => {
            let mutable req = made
            let _ = nethttp.header_set(req.header, "Content-Type", "application/x-www-form-urlencoded")
            let _ = nethttp.header_set(req.header, "User-Agent", "x-test/1.0")
            testing.equal(nethttp.request_form_value(req, "q"), "go")
            testing.equal(nethttp.request_form_value(req, "page"), "2")
            testing.equal(nethttp.request_post_form_value(req, "page"), "2")
            testing.equal(nethttp.request_form_value(req, "lang"), "en")
            testing.equal(nethttp.request_user_agent(req), "x-test/1.0")
            testing.is_true(nethttp.request_proto_at_least(req, 1, 0))
            let set_auth = nethttp.request_set_basic_auth(req, "alice", "s3cret")
            testing.is_true(errors.is_ok(set_auth))
            let (user, pass, auth_ok) = nethttp.request_basic_auth(req)
            testing.is_true(auth_ok)
            testing.equal(user, "alice")
            testing.equal(pass, "s3cret")
            let ck = nethttp.cookie_new("a", "b")
            let added = nethttp.request_add_cookie(req, ck)
            testing.is_true(errors.is_ok(added))
            let found_cookie = nethttp.request_cookie(req, "a")
            when found_cookie is {
                Result.ok(value: c) => { testing.equal(c.value, "b") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            nethttp.request_set_path_value(req, "id", "42")
            testing.equal(nethttp.request_path_value(req, "id"), "42")
            let ctx = context.with_value(context.background(), "k", context.text_value("v"))
            let cloned = nethttp.request_clone(req, ctx)
            testing.equal(nethttp.request_path_value(cloned, "id"), "42")
            let serialized = nethttp.serialize_request(req, false)
            when serialized is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => {
                            testing.is_true(strings.starts_with(text, "POST /search?q=go&lang=en HTTP/1.1\r\n"))
                            testing.is_true(strings.contains(text, "Authorization: Basic"))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Request parse round trip and malformed request error.
    let raw_req = bytes.from_string("GET /hello?name=x HTTP/1.1\r\nHost: example.com\r\nX-Test: 1\r\n\r\n")
    when nethttp.parse_request_bytes(raw_req) is {
        Result.ok(value: parsed) => {
            testing.equal(parsed.method, "GET")
            testing.equal(parsed.url.path, "/hello")
            testing.equal(parsed.url.query, "name=x")
            testing.equal(parsed.host, "example.com")
            testing.equal(nethttp.header_get(parsed.header, "X-Test"), "1")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(nethttp.parse_request_bytes(bytes.from_string("BROKEN"))))

    // Response writer and headers.
    let mutable writer = nethttp.new_response_writer()
    let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain; charset=utf-8")
    let _ = nethttp.response_writer_add_header(writer, "Set-Cookie", "a=1")
    let _ = nethttp.response_writer_add_header(writer, "Set-Cookie", "b=2")
    nethttp.response_writer_write_header(writer, 201)
    let written = nethttp.response_writer_write_string(writer, "created")
    testing.is_true(errors.is_ok(written))
    let resp = nethttp.response_writer_result(writer)
    testing.equal(resp.status_code, 201)
    testing.equal(nethttp.header_get(resp.header, "Content-Type"), "text/plain; charset=utf-8")
    testing.equal(http.headers_get_all(resp.header, "Set-Cookie").length(), 2)
    when bytes.to_string(resp.body) is {
        Result.ok(value: text) => { testing.equal(text, "created") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ServeMux routing with methods, path values, wildcards and 405.
    let mutable mux = nethttp.new_serve_mux()
    let hello_handler = NethttpHandler(serve: function (w: NethttpResponseWriter, rq: NethttpRequest) -> unit {
        let _ = nethttp.response_writer_set_header(w, "Content-Type", "text/plain")
        nethttp.response_writer_write_header(w, 200)
        let _ = nethttp.response_writer_write_string(w, "hi " + nethttp.request_path_value(rq, "name") + " pattern=" + rq.pattern)
    })
    when nethttp.mux_handle_func(mux, "GET /hello/{{name}}", function (w: NethttpResponseWriter, rq: NethttpRequest) -> unit {
        let _ = nethttp.response_writer_set_header(w, "Content-Type", "text/plain")
        nethttp.response_writer_write_header(w, 200)
        let _ = nethttp.response_writer_write_string(w, "hi " + nethttp.request_path_value(rq, "name") + " pattern=" + rq.pattern)
    }) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.mux_handle(mux, "/files/{{path...}}", hello_handler) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/hello/world", bytes.new()) is {
        Result.ok(value: greq) => {
            let mut_w = nethttp.new_response_writer()
            let mut_mux = mux
            nethttp.mux_serve_http(mut_mux, mut_w, greq)
            let gresp = nethttp.response_writer_result(mut_w)
            testing.equal(gresp.status_code, 200)
            when bytes.to_string(gresp.body) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "hi world"))
                    testing.is_true(strings.contains(text, "pattern=GET /hello/{{name}}"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("POST", "http://example.com/hello/world", bytes.new()) is {
        Result.ok(value: preq2) => {
            let mut_w2 = nethttp.new_response_writer()
            let mut_mux2 = mux
            nethttp.mux_serve_http(mut_mux2, mut_w2, preq2)
            let resp2 = nethttp.response_writer_result(mut_w2)
            testing.equal(resp2.status_code, 405)
            let allow = nethttp.header_get(resp2.header, "Allow")
            testing.is_true(strings.contains(allow, "GET"))
            testing.is_true(strings.contains(allow, "HEAD"))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ServeContent ranges and HEAD.
    let content = bytes.from_string("hello world")
    let mut_w3 = nethttp.new_response_writer()
    when nethttp.new_request("GET", "http://example.com/file.txt", bytes.new()) is {
        Result.ok(value: content_req_made) => {
            let mutable content_req = content_req_made
            let _ = nethttp.header_set(content_req.header, "Range", "bytes=6-10")
            nethttp.serve_content(mut_w3, content_req, "file.txt", content, Option.none)
            let r3 = nethttp.response_writer_result(mut_w3)
            testing.equal(r3.status_code, 206)
            testing.equal(nethttp.header_get(r3.header, "Content-Range"), "bytes 6-10/11")
            when bytes.to_string(r3.body) is {
                Result.ok(value: text) => { testing.equal(text, "world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mut_w4 = nethttp.new_response_writer()
    when nethttp.new_request("GET", "http://example.com/file.txt", bytes.new()) is {
        Result.ok(value: content_req2) => {
            let mutable content_req_mut = content_req2
            let _ = nethttp.header_set(content_req_mut.header, "Range", "bytes=100-200")
            nethttp.serve_content(mut_w4, content_req_mut, "file.txt", content, Option.none)
            let r4 = nethttp.response_writer_result(mut_w4)
            testing.equal(r4.status_code, 416)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Static FileServer with DirFS over a temp directory.
    let temp_result = filesystem.temporary_directory()
    when temp_result is {
        Result.ok(value: dir) => {
            let file_path = path.join([dir, "hello.txt"])
            let wrote = filesystem.write_text(file_path, "static-content")
            testing.is_true(errors.is_ok(wrote))
            let fs = nethttp.file_server_fs(iofs.dir_fs(dir))
            let mutable fs_req = nethttp.new_request("GET", "http://example.com/hello.txt", bytes.new())
            when fs_req is {
                Result.ok(value: rq) => {
                    let mut_sw = nethttp.new_response_writer()
                    let callback = fs.serve
                    callback(mut_sw, rq)
                    let sr = nethttp.response_writer_result(mut_sw)
                    testing.equal(sr.status_code, 200)
                    when bytes.to_string(sr.body) is {
                        Result.ok(value: text) => { testing.equal(text, "static-content") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            // Directory listing.
            when nethttp.new_request("GET", "http://example.com/", bytes.new()) is {
                Result.ok(value: rq) => {
                    let mut_dw = nethttp.new_response_writer()
                    let dir_cb = fs.serve
                    dir_cb(mut_dw, rq)
                    let dr = nethttp.response_writer_result(mut_dw)
                    testing.equal(dr.status_code, 200)
                    when bytes.to_string(dr.body) is {
                        Result.ok(value: text) => { testing.is_true(strings.contains(text, "hello.txt")) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let _ = filesystem.remove_file(file_path)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Middleware: StripPrefix, MaxBytesHandler, AllowQuerySemicolons, TimeoutHandler.
    let base_handler = NethttpHandler(serve: function (w: NethttpResponseWriter, rq: NethttpRequest) -> unit {
        nethttp.response_writer_write_header(w, 200)
        let _ = nethttp.response_writer_write_string(w, "path=" + rq.url.path + " q=" + rq.url.query)
    })
    let stripped = nethttp.strip_prefix("/api/", base_handler)
    when nethttp.new_request("GET", "http://example.com/api/v1/items", bytes.new()) is {
        Result.ok(value: rq) => {
            let mut_w = nethttp.new_response_writer()
            let stripped_cb = stripped.serve
            stripped_cb(mut_w, rq)
            let resp = nethttp.response_writer_result(mut_w)
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "path=v1/items q=") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // MaxBytesReader and MaxBytesHandler.
    let mutable mbr_body = bytes.from_string("0123456789")
    let mutable reader = nethttp.new_max_bytes_reader(nethttp.new_response_writer(), mbr_body, 4)
    let over = nethttp.max_bytes_reader_read(reader, 10)
    testing.is_true(errors.is_error(over))
    testing.is_true(reader.exceeded)
    let mb_handler = nethttp.max_bytes_handler(base_handler, 2)
    when nethttp.new_request("POST", "http://example.com/upload", bytes.from_string("toolarge")) is {
        Result.ok(value: rq) => {
            let mut_w = nethttp.new_response_writer()
            let mb_cb = mb_handler.serve
            mb_cb(mut_w, rq)
            let resp = nethttp.response_writer_result(mut_w)
            testing.equal(resp.status_code, 413)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // AllowQuerySemicolons rewrites semicolons in raw query.
    let sem_handler = nethttp.allow_query_semicolons(base_handler)
    when nethttp.new_request("GET", "http://example.com/x?a=1;b=2", bytes.new()) is {
        Result.ok(value: rq) => {
            let mut_w = nethttp.new_response_writer()
            let sem_cb = sem_handler.serve
            sem_cb(mut_w, rq)
            let resp = nethttp.response_writer_result(mut_w)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "q=a=1&b=2")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Timeout handler produces a normal response when not timed out.
    let timeout_handler = nethttp.timeout_handler(base_handler, time.seconds(5), "timed out")
    when nethttp.new_request("GET", "http://example.com/ok", bytes.new()) is {
        Result.ok(value: rq) => {
            let mut_w = nethttp.new_response_writer()
            let timeout_cb = timeout_handler.serve
            timeout_cb(mut_w, rq)
            let resp = nethttp.response_writer_result(mut_w)
            testing.equal(resp.status_code, 200)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // CrossOriginProtection blocks a cross-site unsafe request and allows a trusted origin.
    let mutable protection = nethttp.new_cross_origin_protection()
    when nethttp.new_request("POST", "http://example.com/action", bytes.new()) is {
        Result.ok(value: rq_made) => {
            let mutable rq = rq_made
            let _ = nethttp.header_set(rq.header, "Origin", "https://evil.example")
            let blocked = nethttp.cors_check(protection, rq)
            testing.is_true(errors.is_error(blocked))
            let trusted = nethttp.cors_add_trusted_origin(protection, "https://good.example")
            testing.is_true(errors.is_ok(trusted))
            let _ = nethttp.header_set(rq.header, "Origin", "https://good.example")
            testing.is_true(errors.is_ok(nethttp.cors_check(protection, rq)))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Protocols, HTTP2Config, ProtocolError, ResponseController, error sentinels.
    let protocols = nethttp.new_protocols()
    let mutable protos = protocols
    nethttp.protocols_set_http1(protos, true)
    nethttp.protocols_set_http2(protos, true)
    testing.is_true(nethttp.protocols_http1(protos))
    testing.is_true(nethttp.protocols_http2(protos))
    testing.is_false(nethttp.protocols_unencrypted_http2(protos))
    testing.is_true(strings.contains(nethttp.protocols_string(protos), "HTTP/1.1"))
    let h2 = nethttp.new_http2_config()
    testing.is_true(h2.max_concurrent_streams >= 0)
    let perr = nethttp.new_protocol_error("header too long")
    testing.is_true(strings.contains(nethttp.protocol_error_error(perr), "header too long"))
    testing.is_true(nethttp.protocol_error_is(perr, nethttp.err_header_too_long()))
    testing.is_true(strings.contains(nethttp.err_abort_handler().message, "abort Handler"))
    testing.is_true(strings.contains(nethttp.err_server_closed().message, "Server closed"))
    let mut_rc_writer = nethttp.new_response_writer()
    let mutable controller = nethttp.new_response_controller(mut_rc_writer)
    testing.is_true(errors.is_ok(nethttp.response_controller_flush(controller)))
    let mut_dup = nethttp.blank_request()
    let mutable dup_writer = nethttp.new_response_writer()
    nethttp.response_controller_enable_full_duplex(controller)
    let _ = controller

    // MaxBytesError and body limits.
    let mb_err = NethttpMaxBytesError(limit: 128)
    testing.equal(nethttp.max_bytes_error_error(mb_err), "http: request body too large")
    let _ = mut_dup
    let _ = dup_writer
}
