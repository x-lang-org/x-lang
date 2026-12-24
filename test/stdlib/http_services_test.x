import bytes
import cgi
import context
import errors
import fcgi
import filesystem
import http
import httppprof
import nethttp
import nethttptest
import neturl
import network
import os
import path
import process
import strings
import testing
import time

function main() {
    // CGI RequestFromMap.
    let mutable params: {string: string} = {}
    params["REQUEST_METHOD"] = "POST"
    params["SERVER_PROTOCOL"] = "HTTP/1.1"
    params["HTTP_HOST"] = "example.com:8080"
    params["REQUEST_URI"] = "/cgi-bin/echo?x=1"
    params["CONTENT_TYPE"] = "text/plain"
    params["CONTENT_LENGTH"] = "5"
    params["HTTP_X_CUSTOM"] = "yes"
    params["REMOTE_ADDR"] = "127.0.0.1"
    params["REMOTE_PORT"] = "5555"
    params["HTTPS"] = "on"
    when cgi.request_from_map(params) is {
        Result.ok(value: req) => {
            testing.equal(req.method, "POST")
            testing.equal(req.proto, "HTTP/1.1")
            testing.equal(req.host, "example.com:8080")
            testing.equal(req.url.scheme, "https")
            testing.equal(req.url.path, "/cgi-bin/echo")
            testing.equal(req.url.query, "x=1")
            testing.equal(req.content_length, 5)
            testing.equal(nethttp.header_get(req.header, "X-Custom"), "yes")
            testing.equal(nethttp.header_get(req.header, "Content-Type"), "text/plain")
            testing.equal(req.remote_addr, "127.0.0.1:5555")
            testing.is_true(req.close)
            let mutable has_tls = false
            when req.tls is {
                Option.some(value: state) => { has_tls = state.handshake_complete }
                Option.none => { }
            }
            testing.is_true(has_tls)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable missing: {string: string} = {}
    testing.is_true(errors.is_kind(cgi.request_from_map(missing), ErrorKind.invalid_input))
    let mutable bad_len: {string: string} = {}
    bad_len["REQUEST_METHOD"] = "POST"
    bad_len["SERVER_PROTOCOL"] = "HTTP/1.1"
    bad_len["CONTENT_LENGTH"] = "abc"
    testing.is_true(errors.is_kind(cgi.request_from_map(bad_len), ErrorKind.invalid_input))

    // CGI response header parsing.
    let cgi_out = bytes.from_string("Status: 201 Created\r\nContent-Type: text/plain\r\nX-One: 1\r\nX-One: 2\r\n\r\nbody-here")
    when cgi.parse_response_headers(cgi_out) is {
        Result.ok(value: state) => {
            testing.equal(state.status_code, 201)
            testing.equal(state.header_count, 4)
            testing.is_true(state.saw_blank)
            let headers = state.headers[0]
            testing.equal(nethttp.header_get(headers, "Content-Type"), "text/plain")
            testing.equal(http.headers_get_all(headers, "X-One").length(), 2)
            when bytes.to_string(bytes.slice(cgi_out, state.body_offset, bytes.length(cgi_out))) is {
                Result.ok(value: text) => { testing.equal(text, "body-here") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // CGI Handler running a real child process.
    when process.which("python") is {
        Option.some(value: python_path) => {
            when filesystem.temporary_directory() is {
                Result.ok(value: dir) => {
                    let script = "import os,sys\ndata=sys.stdin.read()\nnl=chr(10)\nsys.stdout.write('Status: 201 Created'+nl+'Content-Type: text/plain'+nl+'X-Script: yes'+nl+nl)\nsys.stdout.write(os.environ.get('REQUEST_METHOD','')+'|'+os.environ.get('QUERY_STRING','')+'|'+os.environ.get('HTTP_X_TEST','')+'|'+data+'|'+os.environ.get('SCRIPT_NAME','')+'|'+os.environ.get('PATH_INFO',''))"
                    let script_path = path.join([dir, "cgi_test_script.py"])
                    let wrote_script = filesystem.write_text(script_path, script)
                    testing.is_true(errors.is_ok(wrote_script))
                    let mutable cgi_handler = CgiHandler(
                        args: ["cgi_test_script.py"],
                        dir: dir,
                        env: ["CUSTOM_VAR=hello"],
                        inherit_env: [],
                        logger: Option.none,
                        path: "python",
                        path_location_handler: Option.none,
                        root: "/cgi-bin",
                        stderr: Option.none)
                    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
                        cgi.handler_serve_http(cgi_handler, writer, req)
                    })
                    when nethttp.new_request("POST", "http://example.com/cgi-bin/run?x=1&y=2", bytes.from_string("abc")) is {
                        Result.ok(value: made) => {
                            let mutable req = made
                            req.remote_addr = "127.0.0.1:5555"
                            req.content_length = 3
                            let _ = nethttp.header_set(req.header, "Content-Type", "text/plain")
                            let _ = nethttp.header_set(req.header, "X-Test", "val")
                            let mutable writer = nethttp.new_response_writer()
                            let cgi_cb = handler.serve
                            cgi_cb(writer, req)
                            let resp = nethttp.response_writer_result(writer)
                            testing.equal(resp.status_code, 201)
                            testing.equal(nethttp.header_get(resp.header, "X-Script"), "yes")
                            when bytes.to_string(resp.body) is {
                                Result.ok(value: text) => {
                                    testing.equal(text, "POST|x=1&y=2|val|abc|/cgi-bin|/run")
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let _ = filesystem.remove_file(script_path)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Option.none => { testing.fail("python not found for CGI test") }
    }

    // FastCGI record and pair coding.
    let pair_bytes = fcgi.encode_pairs(params)
    when fcgi.decode_pairs(pair_bytes) is {
        Result.ok(value: pairs) => { testing.equal(pairs["REQUEST_METHOD"], "POST") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable large_pairs: {string: string} = {}
    let long_value = strings.repeat("x", 300)
    large_pairs["big"] = long_value
    when fcgi.decode_pairs(fcgi.encode_pairs(large_pairs)) is {
        Result.ok(value: decoded) => { testing.equal(decoded["big"].length(), 300) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let record_bytes = fcgi.encode_record(fcgi.TYPE_PARAMS, 1, pair_bytes)
    testing.equal(bytes.length(record_bytes) % 8, 0)
    when fcgi.parse_records(record_bytes) is {
        Result.ok(value: records) => {
            testing.equal(records.length(), 1)
            testing.equal(records[0].header.record_type, fcgi.TYPE_PARAMS)
            testing.equal(records[0].header.request_id, 1)
            testing.equal(bytes.length(records[0].content), bytes.length(pair_bytes))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(fcgi.parse_records(bytes.from_string("bad"))))

    // ProcessEnv context registry and filtering.
    let mutable extra: {string: string} = {}
    extra["REMOTE_USER"] = "alice"
    extra["HTTP_X"] = "hidden"
    let ctx = fcgi.with_process_env(context.background(), extra)
    when nethttp.new_request_with_context(ctx, "GET", "http://example.com/", bytes.new()) is {
        Result.ok(value: preq) => {
            let env_out = fcgi.process_env(preq)
            testing.equal(env_out["REMOTE_USER"], "alice")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable filtered_in: {string: string} = {}
    filtered_in["REMOTE_USER"] = "bob"
    filtered_in["HTTP_X"] = "hidden"
    filtered_in["CONTENT_LENGTH"] = "3"
    let filtered = fcgi.filter_env(filtered_in)
    testing.is_true("REMOTE_USER" in filtered)
    testing.is_false("HTTP_X" in filtered)
    testing.is_false("CONTENT_LENGTH" in filtered)

    // FastCGI responder over loopback.
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let bind_addr = SocketAddress(ip: ip, port: 0)
    when network.tcp_listen(bind_addr, 16) is {
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let connect_addr = SocketAddress(ip: ip, port: port)
            when network.tcp_connect(connect_addr) is {
                Result.ok(value: client_stream) => {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: accepted) => {
                            let server_stream = accepted.stream
                            let mutable fcgi_params: {string: string} = {}
                            fcgi_params["REQUEST_METHOD"] = "GET"
                            fcgi_params["SERVER_PROTOCOL"] = "HTTP/1.1"
                            fcgi_params["HTTP_HOST"] = "localhost"
                            fcgi_params["REQUEST_URI"] = "/fcgi"
                            fcgi_params["SCRIPT_NAME"] = "/fcgi"
                            let begin_body = bytes.new(8)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 1)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 0)
                            bytes.append(begin_body, 0)
                            let stream_data = bytes.new(0)
                            bytes.append_bytes(stream_data, fcgi.encode_record(fcgi.TYPE_BEGIN_REQUEST, 1, begin_body))
                            bytes.append_bytes(stream_data, fcgi.encode_record(fcgi.TYPE_PARAMS, 1, fcgi.encode_pairs(fcgi_params)))
                            bytes.append_bytes(stream_data, fcgi.encode_record(fcgi.TYPE_PARAMS, 1, bytes.new(0)))
                            bytes.append_bytes(stream_data, fcgi.encode_record(fcgi.TYPE_STDIN, 1, bytes.new(0)))
                            let _ = network.stream_write_all(client_stream, stream_data)
                            let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, rq: NethttpRequest) -> unit {
                                nethttp.response_writer_write_header(writer, 200)
                                let _ = nethttp.response_writer_write_string(writer, "fcgi-ok:" + rq.url.path)
                            })
                            let served = fcgi.serve_conn(server_stream, Option.some(value: handler))
                            let _ = network.stream_close(server_stream)
                            let _ = network.listener_close(listener)
                            when served is {
                                Result.error(problem: e) => { testing.fail(e.message) }
                                Result.ok(value: _) => { }
                            }
                            let response = network.stream_read(client_stream, 65536)
                            let _ = network.stream_close(client_stream)
                            when response is {
                                Result.ok(value: rdata) => {
                                    when fcgi.parse_records(rdata) is {
                                        Result.ok(value: out_records) => {
                                            let mutable saw_end = false
                                            let mutable stdout_all = bytes.new(0)
                                            let mutable idx = 0
                                            while idx < out_records.length() {
                                                if out_records[idx].header.record_type == fcgi.TYPE_STDOUT then {
                                                    bytes.append_bytes(stdout_all, out_records[idx].content)
                                                }
                                                if out_records[idx].header.record_type == fcgi.TYPE_END_REQUEST then {
                                                    saw_end = true
                                                }
                                                idx += 1
                                            }
                                            testing.is_true(saw_end)
                                            when bytes.to_string(stdout_all) is {
                                                Result.ok(value: text) => {
                                                    testing.is_true(strings.contains(text, "fcgi-ok:/fcgi"))
                                                    testing.is_true(strings.contains(text, "Status: 200"))
                                                }
                                                Result.error(problem: e) => { testing.fail(e.message) }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // pprof handlers.
    when nethttp.new_request("GET", "http://example.com/debug/pprof/cmdline", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.cmdline(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            testing.equal(nethttp.header_get(resp.header, "X-Content-Type-Options"), "nosniff")
            testing.is_true(bytes.length(resp.body) > 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/symbol?0x10+0x20", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.symbol(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "num_symbols: 1"))
                    testing.is_true(strings.contains(text, "0x10 x.runtime"))
                    testing.is_true(strings.contains(text, "0x20 x.runtime"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.index(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            testing.is_true(strings.contains(nethttp.header_get(resp.header, "Content-Type"), "text/html"))
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, "heap"))
                    testing.is_true(strings.contains(text, "profile"))
                    testing.is_true(strings.contains(text, "trace"))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/heap?debug=1", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.index(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            testing.is_true(strings.contains(nethttp.header_get(resp.header, "Content-Type"), "text/plain"))
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "SampleType:")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/heap", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            let profile_handler = httppprof.handler("heap")
            let profile_cb = profile_handler.serve
            profile_cb(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            testing.equal(nethttp.header_get(resp.header, "Content-Type"), "application/octet-stream")
            testing.is_true(bytes.length(resp.body) > 10)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/profile?seconds=1", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.profile(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            testing.is_true(bytes.length(resp.body) > 10)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/trace?seconds=0.001", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.trace(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.is_true(strings.starts_with(text, "x-trace v1")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.new_request("GET", "http://example.com/debug/pprof/unknown", bytes.new()) is {
        Result.ok(value: preq) => {
            let mutable writer = nethttp.new_response_writer()
            httppprof.index(writer, preq)
            let resp = nethttp.response_writer_result(writer)
            testing.equal(resp.status_code, 404)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // httptest.NewRequestWithContext helper.
    let ctx2 = context.with_value(context.background(), "key", context.text_value("value"))
    when nethttptest.new_request_with_context(ctx2, "GET", "http://example.com/ctx", bytes.new()) is {
        Result.ok(value: rq) => {
            testing.equal(rq.method, "GET")
            testing.equal(rq.url.path, "/ctx")
            when context.value(nethttp.request_context(rq), "key") is {
                Option.some(value: cv) => { testing.equal(cv.text, "value") }
                Option.none => { testing.fail("context value missing") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}
