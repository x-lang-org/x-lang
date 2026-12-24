import bytes
import errors
import http
import httputil
import nethttp
import nethttptest
import neturl
import network
import strings
import testing
import time

function main() {
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.url.path == "/hello" then {
            let _ = nethttp.response_writer_set_header(writer, "X-Reply", "yes")
            let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "hello")
            return
        }
        if req.url.path == "/echo" then {
            let _ = nethttp.response_writer_set_header(writer, "Content-Type", "application/octet-stream")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            return
        }
        if req.url.path == "/form" then {
            let mutable rq = nethttp.request_copy(req)
            let value = nethttp.request_post_form_value(rq, "name")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "form:" + value)
            return
        }
        if req.url.path == "/redirect" then {
            nethttp.redirect(writer, req, "/hello", 302)
            return
        }
        if req.url.path == "/setcookie" then {
            let mutable ck = nethttp.cookie_new("sid", "abc123")
            ck.path = "/"
            nethttp.set_cookie(writer, ck)
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "cookie set")
            return
        }
        if req.url.path == "/seecookie" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "cookie=" + nethttp.header_get(req.header, "Cookie"))
            return
        }
        nethttp.not_found(writer, req)
    })
    let mutable server = nethttptest.new_server(handler)
    testing.is_true(strings.starts_with(server.url, "http://127.0.0.1:"))
    let client = nethttptest.server_client(server)

    // GET with response headers and body.
    when nethttp.client_get(client, server.url + "/hello") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            testing.equal(nethttp.header_get(resp.header, "X-Reply"), "yes")
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // POST body echo.
    when nethttp.client_post(client, server.url + "/echo", "application/octet-stream", bytes.from_string("payload-data")) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "payload-data") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // POST form.
    let form_values = QueryValues(pairs: [HttpHeader(name: "name", value: "xlang")])
    when nethttp.client_post_form(client, server.url + "/form", form_values) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "form:xlang") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Redirect follow.
    when nethttp.client_get(client, server.url + "/redirect") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let mutable has_prev_req = false
            when resp.request is {
                Option.some(value: _) => { has_prev_req = true }
                Option.none => { }
            }
            testing.is_true(has_prev_req)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Cookie jar stores cookie and sends it on next request.
    let jar = nethttp.new_cookie_jar()
    let jar_client = NethttpClient(
        transport: client.transport,
        check_redirect: Option.none,
        jar: Option.some(value: jar),
        timeout: Duration(nanoseconds: 0))
    when nethttp.client_get(jar_client, server.url + "/setcookie") is {
        Result.ok(value: resp) => { testing.equal(resp.status_code, 200) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when nethttp.client_get(jar_client, server.url + "/seecookie") is {
        Result.ok(value: resp) => {
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.is_true(strings.contains(text, "sid=abc123")) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // CheckRedirect returning ErrUseLastResponse stops without following.
    let stop_client = NethttpClient(
        transport: client.transport,
        check_redirect: Option.some(value: function (next_req: NethttpRequest, via: [NethttpRequest]) -> Result<unit, Error> {
            return Result.error(problem: nethttp.err_use_last_response())
        }),
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
    when nethttp.client_get(stop_client, server.url + "/redirect") is {
        Result.ok(value: resp) => { testing.equal(resp.status_code, 302) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // httputil ClientConn over an in-process loopback connection pair.
    when network.tcp_listen(SocketAddress(ip: IpAddress(text: "127.0.0.1", family: IpFamily.ipv4), port: 0), 8) is {
        Result.ok(value: cc_listener) => {
            let cc_port = network.listener_address(cc_listener).port
            when network.tcp_connect(SocketAddress(ip: IpAddress(text: "127.0.0.1", family: IpFamily.ipv4), port: cc_port)) is {
                Result.ok(value: cc_client_stream) => {
                    when network.tcp_accept(cc_listener) is {
                        Result.ok(value: cc_accepted) => {
                            let cc_server_stream = cc_accepted.stream
                            // Server side: parse one request and write a response.
                            let written_req = network.stream_write_all(cc_client_stream, bytes.from_string("GET /hello HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n"))
                            testing.is_true(errors.is_ok(written_req))
                            let server_req = nethttp.read_request_from_stream(cc_server_stream, 65536, 1048576)
                            let mutable parsed_server_req = nethttp.blank_request()
                            when server_req is {
                                Result.ok(value: sr) => { parsed_server_req = sr }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            testing.equal(parsed_server_req.method, "GET")
                            testing.equal(parsed_server_req.url.path, "/hello")
                            let mutable server_resp = nethttp.blank_response()
                            server_resp.status = "200 OK"
                            server_resp.status_code = 200
                            server_resp.body = bytes.from_string("hello")
                            let server_write = nethttp.response_write(server_resp, cc_server_stream.handle)
                            testing.is_true(errors.is_ok(server_write))
                            let _ = network.stream_close(cc_server_stream)
                            let cc_conn = httputil.new_client_conn(cc_client_stream)
                            let cc_read = httputil.client_conn_read(cc_conn)
                            when cc_read is {
                                Result.ok(value: cresp) => {
                                    testing.equal(cresp.status_code, 200)
                                    when bytes.to_string(cresp.body) is {
                                        Result.ok(value: text) => { testing.equal(text, "hello") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let mutable conn_mut = cc_conn
                            let closed = httputil.client_conn_close(conn_mut)
                            testing.is_true(errors.is_ok(closed))
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let _ = network.listener_close(cc_listener)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // httputil ServerConn write/read over loopback.
    let ip2 = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let bind_addr = SocketAddress(ip: ip2, port: 0)
    when network.tcp_listen(bind_addr, 8) is {
        Result.ok(value: listener) => {
            let port2 = network.listener_address(listener).port
            let connect_addr = SocketAddress(ip: ip2, port: port2)
            when network.tcp_connect(connect_addr) is {
                Result.ok(value: client_stream) => {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: accepted) => {
                            let server_conn = httputil.new_server_conn(accepted.stream)
                            let request_bytes = bytes.from_string("GET /sc HTTP/1.1\r\nHost: example.com\r\nConnection: close\r\n\r\n")
                            let sent = network.stream_write_all(client_stream, request_bytes)
                            testing.is_true(errors.is_ok(sent))
                            when httputil.server_conn_read(server_conn) is {
                                Result.ok(value: sreq) => {
                                    testing.equal(sreq.method, "GET")
                                    testing.equal(sreq.url.path, "/sc")
                                    let mutable mut_resp = nethttp.blank_response()
                                    mut_resp.status = "200 OK"
                                    mut_resp.status_code = 200
                                    mut_resp.body = bytes.from_string("server-conn-ok")
                                    when httputil.server_conn_write(server_conn, mut_resp) is {
                                        Result.ok(value: _) => { }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let _ = network.stream_close(accepted.stream)
                            let _ = network.listener_close(listener)
                            let received_raw = network.stream_read(client_stream, 65536)
                            let _ = network.stream_close(client_stream)
                            when received_raw is {
                                Result.ok(value: raw) => {
                                    when bytes.to_string(raw) is {
                                        Result.ok(value: text) => {
                                            testing.is_true(strings.contains(text, "HTTP/1.1 200 OK"))
                                            testing.is_true(strings.contains(text, "server-conn-ok"))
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

    nethttptest.server_close(server)
    testing.is_true(server.closed)

    // TLS test server with self-signed certificate.
    let mutable tls_server = nethttptest.new_tls_server(handler)
    testing.is_true(strings.starts_with(tls_server.url, "https://127.0.0.1:"))
    let cert = nethttptest.server_certificate(tls_server)
    let mutable has_cert = false
    when cert is {
        Option.some(value: c) => { has_cert = true }
        Option.none => { }
    }
    testing.is_true(has_cert)
    let tls_client = nethttptest.server_client(tls_server)
    when nethttp.client_get(tls_client, tls_server.url + "/hello") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200)
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    nethttptest.server_close(tls_server)
}
