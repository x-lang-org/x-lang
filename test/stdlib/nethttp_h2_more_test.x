import bytes
import errors
import http
import nethttp
import nethttptest
import network
import parse
import strings
import testing
import threadx
import time

record MoreH2Frame {
    length: integer,
    frame_type: integer,
    flags: integer,
    stream_id: integer,
    payload: Bytes,
}

function more_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function more_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let buffer = bytes.new()
    while bytes.length(buffer) < count {
        let remaining = count - bytes.length(buffer)
        when network.stream_read(stream, remaining) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: more_error("unexpected eof"))
                }
                bytes.append_bytes(buffer, chunk)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: buffer)
}

function more_read_frame(stream: TcpStream) -> Result<MoreH2Frame, Error> {
    let header_result = more_read_exact(stream, 9)
    let mutable header = bytes.new()
    when header_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => { header = h }
    }
    let length = (_runtime_bytes_get(header, 0) << 16) | (_runtime_bytes_get(header, 1) << 8) | _runtime_bytes_get(header, 2)
    let frame_type = _runtime_bytes_get(header, 3)
    let flags = _runtime_bytes_get(header, 4)
    let stream_id = ((_runtime_bytes_get(header, 5) << 24) | (_runtime_bytes_get(header, 6) << 16) | (_runtime_bytes_get(header, 7) << 8) | _runtime_bytes_get(header, 8)) & 2147483647
    let payload_result = more_read_exact(stream, length)
    let mutable payload = bytes.new()
    when payload_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { payload = p }
    }
    return Result.ok(value: MoreH2Frame(length: length, frame_type: frame_type, flags: flags, stream_id: stream_id, payload: payload))
}

function more_write_raw(stream: TcpStream, data: Bytes) -> boolean {
    when network.stream_write_all(stream, data) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: e) => { return false }
    }
    return false
}

function more_write_frame(stream: TcpStream, frame_type: integer, flags: integer, stream_id: integer, payload: Bytes) -> boolean {
    let length = bytes.length(payload)
    let out = bytes.new()
    bytes.append(out, (length >> 16) & 255)
    bytes.append(out, (length >> 8) & 255)
    bytes.append(out, length & 255)
    bytes.append(out, frame_type & 255)
    bytes.append(out, flags & 255)
    let sid = stream_id & 2147483647
    bytes.append(out, (sid >> 24) & 255)
    bytes.append(out, (sid >> 16) & 255)
    bytes.append(out, (sid >> 8) & 255)
    bytes.append(out, sid & 255)
    bytes.append_bytes(out, payload)
    return more_write_raw(stream, out)
}

function more_read_preface_and_request_headers(stream: TcpStream) -> boolean {
    let preface_result = more_read_exact(stream, 24)
    let mutable ok = false
    when preface_result is {
        Result.ok(value: preface) => {
            when bytes.to_string(preface) is {
                Result.ok(value: text) => {
                    if text == "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" then { ok = true }
                }
                Result.error(problem: e) => { }
            }
        }
        Result.error(problem: e) => { }
    }
    if not ok then { return false }
    while true {
        let frame_result = more_read_frame(stream)
        let mutable frame = MoreH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        when frame_result is {
            Result.error(problem: e) => { return false }
            Result.ok(value: f) => { frame = f }
        }
        if frame.frame_type == 1 and frame.stream_id == 1 and (frame.flags & 4) != 0 then {
            return true
        }
    }
    return false
}

function more_status_block() -> Bytes {
    let block = bytes.new()
    bytes.append(block, 0x88)
    return block
}

function more_text(body: Bytes) -> string {
    let mutable text = ""
    when bytes.to_string(body) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail("body decode: " + e.message) }
    }
    return text
}

function more_repeat(ch: string, count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append(ch)
        i += 1
    }
    return out.to_string()
}

function more_header_value(headers: [HttpHeader], name: string) -> string {
    let mutable i = 0
    while i < headers.length() {
        if strings.to_ascii_lower(headers[i].name) == strings.to_ascii_lower(name) then {
            return headers[i].value
        }
        i += 1
    }
    return ""
}

function more_url_port(url: string) -> integer {
    let parts = strings.split(url, ":")
    let mutable port = 0
    if parts.length() >= 3 then {
        when parse.integer(parts[2]) is {
            Result.ok(value: n) => { port = n }
            Result.error(problem: e) => { testing.fail("url port: " + e.message) }
        }
    }
    return port
}

function more_connect(port: integer) -> TcpStream {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_connect(SocketAddress(ip: ip, port: port)) is {
        Result.ok(value: stream) => { return stream }
        Result.error(problem: e) => { testing.fail("connect: " + e.message) }
    }
    return TcpStream(handle: 0)
}

function more_path_handler(mutable calls: [integer], mutable paths: [string]) -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        calls[0] += 1
        paths.push(req.url.path)
        nethttp.response_writer_write_header(writer, 200)
        let _ = nethttp.response_writer_write_string(writer, "ok:" + req.url.path)
    })
}

function test_h2_pool_reuse_and_isolation() {
    let mutable calls_a = [0]
    let mutable calls_b = [0]
    let mutable calls_tls = [0]
    let handler_a = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        calls_a[0] += 1
        nethttp.response_writer_write_header(writer, 200)
        let _ = nethttp.response_writer_write_string(writer, "a:" + req.url.path)
    })
    let handler_b = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        calls_b[0] += 1
        nethttp.response_writer_write_header(writer, 200)
        let _ = nethttp.response_writer_write_string(writer, "b:" + req.url.path)
    })
    let handler_tls = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        calls_tls[0] += 1
        nethttp.response_writer_write_header(writer, 200)
        let _ = nethttp.response_writer_write_string(writer, "tls:" + req.url.path)
    })
    let mutable server_a = nethttptest.new_unstarted_server(handler_a)
    server_a.enable_http2 = true
    nethttptest.server_start(server_a)
    let mutable server_b = nethttptest.new_unstarted_server(handler_b)
    server_b.enable_http2 = true
    nethttptest.server_start(server_b)
    let mutable server_tls = nethttptest.new_unstarted_server(handler_tls)
    server_tls.enable_http2 = true
    nethttptest.server_start_tls(server_tls)
    let client_a = nethttptest.server_client(server_a)
    let client_b = nethttptest.server_client(server_b)
    let client_tls = nethttptest.server_client(server_tls)
    let mutable i = 0
    while i < 2 {
        let path = "/a" + string(i)
        when nethttp.client_get(client_a, server_a.url + path) is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "h2c a status")
                testing.equal(resp.proto, "HTTP/2.0", "h2c a proto")
                testing.equal(more_text(resp.body), "a:" + path, "h2c a body")
            }
            Result.error(problem: e) => { testing.fail("h2c a get: " + e.message) }
        }
        when nethttp.client_get(client_b, server_b.url + path) is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "h2c b status")
                testing.equal(more_text(resp.body), "b:" + path, "h2c b body")
            }
            Result.error(problem: e) => { testing.fail("h2c b get: " + e.message) }
        }
        when nethttp.client_get(client_tls, server_tls.url + path) is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "tls h2 status")
                testing.equal(resp.proto, "HTTP/2.0", "tls h2 proto")
                testing.equal(more_text(resp.body), "tls:" + path, "tls h2 body")
                when resp.tls is {
                    Option.some(value: st) => { testing.equal(st.negotiated_protocol, "h2", "tls ALPN h2") }
                    Option.none => { testing.fail("missing tls state") }
                }
            }
            Result.error(problem: e) => { testing.fail("tls h2 get: " + e.message) }
        }
        i += 1
    }
    testing.equal(server_a.connections, 1, "h2c server A reused one connection")
    testing.equal(server_b.connections, 1, "h2c server B reused one connection")
    testing.equal(server_tls.connections, 1, "TLS h2 server reused one connection")
    testing.equal(calls_a[0], 2, "server A handled two requests")
    testing.equal(calls_b[0], 2, "server B handled two requests")
    testing.equal(calls_tls[0], 2, "server TLS handled two requests")
    testing.is_true(nethttp.h2_pool_count() >= 3, "distinct origin/protocol sessions pooled separately")
    nethttp.client_close_idle_connections(client_a)
    testing.equal(nethttp.h2_pool_count(), 0, "closing idle connections clears the HTTP/2 pool")
    nethttptest.server_close(server_a)
    nethttptest.server_close(server_b)
    nethttptest.server_close(server_tls)
}

function test_h2_goaway_graceful_last_stream() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("goaway listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable server_error = [""]
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.ok(value: conn) => {
                        let stream = conn.stream
                        if more_read_preface_and_request_headers(stream) then {
                            let _ = more_write_frame(stream, 4, 0, 0, bytes.new())
                            let _ = more_write_frame(stream, 7, 0, 0, nethttp.h2_goaway_payload(1, 0))
                            threadx.sleep(time.milliseconds(10))
                            let _ = more_write_frame(stream, 1, 4, 1, more_status_block())
                            let _ = more_write_frame(stream, 0, 1, 1, bytes.from_string("graceful"))
                            let _ = network.stream_set_timeout(stream, 2000)
                            let mutable stop = false
                            while not stop {
                                when more_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 7 then { stop = true }
                                    }
                                    Result.error(problem: e) => { stop = true }
                                }
                            }
                        } else {
                            server_error[0] = "missing request headers"
                        }
                        let _ = network.stream_close(stream)
                    }
                    Result.error(problem: e) => { server_error[0] = "accept: " + e.message }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    when nethttp.client_get(client, "http://127.0.0.1:" + string(port) + "/goaway") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "graceful GOAWAY response status")
                            testing.equal(more_text(resp.body), "graceful", "graceful GOAWAY response body")
                        }
                        Result.error(problem: e) => { testing.fail("graceful GOAWAY: " + e.message) }
                    }
                    testing.equal(nethttp.h2_pool_count(), 0, "GOAWAY connection is not returned to the pool")
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("graceful GOAWAY join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "graceful GOAWAY server error")
                }
                Result.error(problem: e) => { testing.fail("graceful GOAWAY spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_stale_idle_connection_retry() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("stale listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable accepts = [0]
            let mutable server_error = [""]
            let server_task = function () -> integer {
                let mutable turn = 0
                while turn < 2 {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: conn) => {
                            accepts[0] += 1
                            let stream = conn.stream
                            if more_read_preface_and_request_headers(stream) then {
                                let _ = more_write_frame(stream, 4, 0, 0, bytes.new())
                                let _ = more_write_frame(stream, 1, 4, 1, more_status_block())
                                let mutable body = "first"
                                if turn == 1 then { body = "second" }
                                let _ = more_write_frame(stream, 0, 1, 1, bytes.from_string(body))
                                threadx.sleep(time.milliseconds(40))
                            } else {
                                server_error[0] = "missing request headers turn " + string(turn)
                            }
                            let _ = network.stream_close(stream)
                        }
                        Result.error(problem: e) => {
                            server_error[0] = "accept: " + e.message
                            turn = 2
                        }
                    }
                    turn += 1
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let url = "http://127.0.0.1:" + string(port)
                    when nethttp.client_get(client, url + "/first") is {
                        Result.ok(value: resp) => { testing.equal(more_text(resp.body), "first", "stale first body") }
                        Result.error(problem: e) => { testing.fail("stale first: " + e.message) }
                    }
                    threadx.sleep(time.milliseconds(90))
                    when nethttp.client_get(client, url + "/second") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "stale retry status")
                            testing.equal(more_text(resp.body), "second", "stale retry body")
                        }
                        Result.error(problem: e) => { testing.fail("stale retry: " + e.message) }
                    }
                    testing.equal(accepts[0], 2, "closed idle h2 connection was evicted and retried fresh")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("stale join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "stale server error")
                }
                Result.error(problem: e) => { testing.fail("stale spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_stash_future_stream_frames() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("stash listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable accepts = [0]
            let mutable saw_stream3_request = [false]
            let mutable server_error = [""]
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.ok(value: conn) => {
                        accepts[0] += 1
                        let stream = conn.stream
                        if more_read_preface_and_request_headers(stream) then {
                            let settings = nethttp.h2_settings_payload([(3, 1)])
                            let _ = more_write_frame(stream, 4, 0, 0, settings)
                            let status = more_status_block()
                            let _ = more_write_frame(stream, 1, 4, 3, status)
                            let _ = more_write_frame(stream, 0, 1, 3, bytes.from_string("three"))
                            threadx.sleep(time.milliseconds(20))
                            let _ = more_write_frame(stream, 1, 4, 1, status)
                            let _ = more_write_frame(stream, 0, 1, 1, bytes.from_string("one"))
                            let _ = network.stream_set_timeout(stream, 3000)
                            let mutable stop = false
                            while not stop {
                                when more_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 1 and frame.stream_id == 3 then { saw_stream3_request[0] = true }
                                        if frame.frame_type == 7 then { stop = true }
                                    }
                                    Result.error(problem: e) => { stop = true }
                                }
                            }
                        } else {
                            server_error[0] = "missing request headers"
                        }
                        let _ = network.stream_close(stream)
                    }
                    Result.error(problem: e) => { server_error[0] = "accept: " + e.message }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let url = "http://127.0.0.1:" + string(port)
                    when nethttp.client_get(client, url + "/one") is {
                        Result.ok(value: resp) => { testing.equal(more_text(resp.body), "one", "stashed first body") }
                        Result.error(problem: e) => { testing.fail("stashed first: " + e.message) }
                    }
                    when nethttp.client_get(client, url + "/three") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "stashed second status")
                            testing.equal(more_text(resp.body), "three", "stashed future stream response body")
                        }
                        Result.error(problem: e) => { testing.fail("stashed second: " + e.message) }
                    }
                    testing.equal(accepts[0], 1, "stashed future stream reused one connection")
                    testing.is_true(saw_stream3_request[0], "client sent request on stream 3")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("stash join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "stash server error")
                }
                Result.error(problem: e) => { testing.fail("stash spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_max_concurrent_zero_opens_fresh_connection() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("maxzero listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable accepts = [0]
            let mutable second_headers_on_first = [false]
            let mutable server_error = [""]
            let server_task = function () -> integer {
                let mutable turn = 0
                while turn < 2 {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: conn) => {
                            accepts[0] += 1
                            let stream = conn.stream
                            if more_read_preface_and_request_headers(stream) then {
                                if turn == 0 then {
                                    let settings = nethttp.h2_settings_payload([(3, 0)])
                                    let _ = more_write_frame(stream, 4, 0, 0, settings)
                                } else {
                                    let _ = more_write_frame(stream, 4, 0, 0, bytes.new())
                                }
                                let _ = more_write_frame(stream, 1, 4, 1, more_status_block())
                                let mutable body = "one"
                                if turn == 1 then { body = "two" }
                                let _ = more_write_frame(stream, 0, 1, 1, bytes.from_string(body))
                                let _ = network.stream_set_timeout(stream, 2000)
                                let mutable stop = false
                                while not stop {
                                    when more_read_frame(stream) is {
                                        Result.ok(value: frame) => {
                                            if turn == 0 and frame.frame_type == 1 then { second_headers_on_first[0] = true }
                                            if frame.frame_type == 7 then { stop = true }
                                        }
                                        Result.error(problem: e) => { stop = true }
                                    }
                                }
                            } else {
                                server_error[0] = "missing request headers turn " + string(turn)
                            }
                            let _ = network.stream_close(stream)
                        }
                        Result.error(problem: e) => {
                            server_error[0] = "accept: " + e.message
                            turn = 2
                        }
                    }
                    turn += 1
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let url = "http://127.0.0.1:" + string(port)
                    when nethttp.client_get(client, url + "/one") is {
                        Result.ok(value: resp) => { testing.equal(more_text(resp.body), "one", "maxzero first body") }
                        Result.error(problem: e) => { testing.fail("maxzero first: " + e.message) }
                    }
                    when nethttp.client_get(client, url + "/two") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "maxzero second status")
                            testing.equal(more_text(resp.body), "two", "maxzero second body")
                        }
                        Result.error(problem: e) => { testing.fail("maxzero second: " + e.message) }
                    }
                    testing.equal(accepts[0], 2, "max concurrent zero forced a fresh connection")
                    testing.is_false(second_headers_on_first[0], "no second stream was sent on the saturated connection")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("maxzero join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "maxzero server error")
                }
                Result.error(problem: e) => { testing.fail("maxzero spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_hpack_dynamic_table_growth() {
    let big = more_repeat("a", 5000)
    let mutable enc = nethttp.hpack_encoder_new_with_limit(16384)
    testing.equal(enc.allowed_max_size, 16384, "encoder allowed size grows past 4096")
    testing.equal(enc.max_size, 16384, "encoder dynamic table starts at peer limit")
    testing.is_true(enc.pending_size_update, "encoder announces grown table size")
    let block1 = nethttp.hpack_encoder_encode_headers(enc, [HttpHeader(name: "x-big", value: big)])
    testing.equal(_runtime_bytes_get(block1, 0) & 0xe0, 0x20, "grown encoder begins with table size update")
    let mutable dec = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 16384)
    when nethttp.hpack_decode_headers(dec, block1) is {
        Result.ok(value: decoded) => {
            testing.equal(more_header_value(decoded, "x-big").length(), 5000, "big dynamic header roundtrip")
            testing.equal(dec.max_size, 16384, "decoder applied grown table size update")
            testing.equal(dec.dynamic.length(), 1, "decoder stored big dynamic entry")
            testing.is_true(dec.dynamic_size > 4096, "dynamic table size exceeds 4096")
            testing.equal(dec.dynamic_size, enc.dynamic_size, "encoder and decoder sizes agree after growth")
        }
        Result.error(problem: e) => { testing.fail("growth decode: " + e.message) }
    }
    let mutable enc2 = nethttp.hpack_encoder_new()
    nethttp.hpack_encoder_sync_limit(enc2, 16384)
    testing.equal(enc2.allowed_max_size, 16384, "sync limit raises allowed maximum")
    testing.equal(enc2.max_size, 16384, "sync limit grows active table")
    testing.is_true(enc2.pending_size_update, "sync limit requests size update")
    let block2 = nethttp.hpack_encoder_encode_headers(enc2, [HttpHeader(name: "x-big", value: big)])
    let mutable dec2 = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 16384)
    when nethttp.hpack_decode_headers(dec2, block2) is {
        Result.ok(value: decoded) => {
            testing.equal(more_header_value(decoded, "x-big").length(), 5000, "synced big header roundtrip")
            testing.equal(dec2.max_size, 16384, "decoder synced grown table")
            testing.equal(dec2.dynamic_size, enc2.dynamic_size, "synced sizes agree")
            testing.is_true(dec2.dynamic_size > 4096, "synced table retained entry > 4096")
        }
        Result.error(problem: e) => { testing.fail("sync growth decode: " + e.message) }
    }
    nethttp.hpack_encoder_sync_limit(enc2, 4096)
    testing.equal(enc2.max_size, 4096, "sync limit shrinks active table")
    testing.is_true(enc2.pending_size_update, "shrink requests size update")
    testing.equal(enc2.dynamic.length(), 0, "shrink evicted oversized entry")
    let block3 = nethttp.hpack_encoder_encode_headers(enc2, [HttpHeader(name: "x-small", value: "v")])
    testing.equal(_runtime_bytes_get(block3, 0) & 0xe0, 0x20, "shrink block begins with size update")
    when nethttp.hpack_decode_headers(dec2, block3) is {
        Result.ok(value: decoded) => {
            testing.equal(more_header_value(decoded, "x-small"), "v", "post-shrink header roundtrip")
            testing.equal(dec2.max_size, 4096, "decoder applied shrink size update")
            testing.is_true(dec2.dynamic_size <= 4096, "decoder table fits shrunk limit")
            testing.equal(dec2.dynamic_size, enc2.dynamic_size, "post-shrink sizes agree")
        }
        Result.error(problem: e) => { testing.fail("shrink decode: " + e.message) }
    }
    nethttp.hpack_encoder_sync_limit(enc2, 8192)
    testing.equal(enc2.max_size, 8192, "sync limit regrows active table")
    let mid = more_repeat("b", 5000)
    let block4 = nethttp.hpack_encoder_encode_headers(enc2, [HttpHeader(name: "x-mid", value: mid)])
    when nethttp.hpack_decode_headers(dec2, block4) is {
        Result.ok(value: decoded) => {
            testing.equal(more_header_value(decoded, "x-mid").length(), 5000, "regrown header roundtrip")
            testing.equal(dec2.max_size, 8192, "decoder applied regrown table size")
            testing.is_true(dec2.dynamic_size > 4096, "regrown table holds >4096 entry")
            testing.equal(dec2.dynamic_size, enc2.dynamic_size, "regrown sizes agree")
        }
        Result.error(problem: e) => { testing.fail("regrow decode: " + e.message) }
    }
}

function test_h2_large_header_table_end_to_end() {
    let big = more_repeat("c", 5000)
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        let value = nethttp.header_get(req.header, "X-Big")
        nethttp.response_writer_write_header(writer, 200)
        let _ = nethttp.response_writer_write_string(writer, string(value.length()))
    })
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    let mutable cfg = nethttp.new_http2_config()
    cfg.max_decoder_header_table_size = 16384
    cfg.max_concurrent_streams = 4
    server.config.http2 = Option.some(value: cfg)
    nethttptest.server_start(server)
    let client = nethttptest.server_client(server)
    let mutable i = 0
    while i < 2 {
        when nethttp.new_request("GET", server.url + "/big", bytes.new()) is {
            Result.ok(value: base_req) => {
                let mutable req = base_req
                when http.headers_set(req.header, "X-Big", big) is {
                    Result.ok(value: h) => { req.header = h }
                    Result.error(problem: e) => { testing.fail("set header: " + e.message) }
                }
                when nethttp.client_do(client, req) is {
                    Result.ok(value: resp) => {
                        testing.equal(resp.status_code, 200, "large header e2e status")
                        testing.equal(resp.proto, "HTTP/2.0", "large header e2e proto")
                        testing.equal(more_text(resp.body), "5000", "large header server decoded full value")
                    }
                    Result.error(problem: e) => { testing.fail("large header request: " + e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail("large header new request: " + e.message) }
        }
        i += 1
    }
    testing.equal(server.connections, 1, "large table requests reused one connection")
    nethttp.client_close_idle_connections(client)
    nethttptest.server_close(server)
}

function test_h2_server_multistream_queue() {
    let mutable calls = [0]
    let mutable paths: [string] = []
    let handler = more_path_handler(calls, paths)
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    nethttptest.server_start(server)
    let stream = more_connect(more_url_port(server.url))
    let _ = network.stream_set_timeout(stream, 5000)
    let _ = more_write_raw(stream, bytes.from_string("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"))
    let _ = more_write_frame(stream, 4, 0, 0, bytes.new())
    let ids = [1, 3, 5]
    let req_paths = ["/1", "/3", "/5"]
    let mutable i = 0
    while i < 3 {
        let block = nethttp.hpack_encode_headers([
            HttpHeader(name: ":method", value: "GET"),
            HttpHeader(name: ":scheme", value: "http"),
            HttpHeader(name: ":authority", value: "localhost"),
            HttpHeader(name: ":path", value: req_paths[i])])
        let _ = more_write_frame(stream, 1, 5, ids[i], block)
        i += 1
    }
    let mutable bodies = ["", "", ""]
    let mutable done = [false, false, false]
    let mutable got_headers = [false, false, false]
    let mutable done_count = 0
    let mutable saw_rst = false
    let mutable read_ok = true
    while done_count < 3 and read_ok {
        when more_read_frame(stream) is {
            Result.ok(value: frame) => {
                if frame.frame_type == 3 then { saw_rst = true }
                if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                    let _ = more_write_frame(stream, 4, 1, 0, bytes.new())
                }
                if frame.stream_id == 1 or frame.stream_id == 3 or frame.stream_id == 5 then {
                    let idx = (frame.stream_id - 1) / 2
                    if frame.frame_type == 1 then {
                        got_headers[idx] = true
                    } else if frame.frame_type == 0 then {
                        if bytes.length(frame.payload) > 0 then {
                            bodies[idx] = bodies[idx] + more_text(frame.payload)
                        }
                        if (frame.flags & 1) != 0 and not done[idx] then {
                            done[idx] = true
                            done_count += 1
                        }
                    }
                }
            }
            Result.error(problem: e) => { read_ok = false }
        }
    }
    testing.is_true(read_ok, "multistream raw client read responses")
    testing.is_false(saw_rst, "server did not reset future streams")
    testing.equal(done_count, 3, "server answered all three queued streams")
    testing.equal(bodies[0], "ok:/1", "stream 1 body")
    testing.equal(bodies[1], "ok:/3", "stream 3 body")
    testing.equal(bodies[2], "ok:/5", "stream 5 body")
    testing.is_true(got_headers[0] and got_headers[1] and got_headers[2], "all streams received response headers")
    testing.equal(server.connections, 1, "multistream used one connection")
    testing.equal(calls[0], 3, "handler dispatched all three streams")
    let _ = network.stream_close(stream)
    nethttptest.server_close(server)
}

function test_h2_server_max_concurrent_refuses_extra_stream() {
    let mutable calls = [0]
    let mutable paths: [string] = []
    let handler = more_path_handler(calls, paths)
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    let mutable cfg = nethttp.new_http2_config()
    cfg.max_concurrent_streams = 1
    server.config.http2 = Option.some(value: cfg)
    nethttptest.server_start(server)
    let stream = more_connect(more_url_port(server.url))
    let _ = network.stream_set_timeout(stream, 5000)
    let _ = more_write_raw(stream, bytes.from_string("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"))
    let _ = more_write_frame(stream, 4, 0, 0, bytes.new())
    let block1 = nethttp.hpack_encode_headers([
        HttpHeader(name: ":method", value: "GET"),
        HttpHeader(name: ":scheme", value: "http"),
        HttpHeader(name: ":authority", value: "localhost"),
        HttpHeader(name: ":path", value: "/hold")])
    let _ = more_write_frame(stream, 1, 4, 1, block1)
    let block3 = nethttp.hpack_encode_headers([
        HttpHeader(name: ":method", value: "GET"),
        HttpHeader(name: ":scheme", value: "http"),
        HttpHeader(name: ":authority", value: "localhost"),
        HttpHeader(name: ":path", value: "/refused")])
    let _ = more_write_frame(stream, 1, 5, 3, block3)
    let _ = more_write_frame(stream, 0, 1, 1, bytes.from_string("req"))
    let mutable saw_rst3 = false
    let mutable rst_code = -1
    let mutable stream1_body = ""
    let mutable stream1_done = false
    let mutable stream3_done = false
    let mutable read_ok = true
    let mutable steps = 0
    while (not stream1_done or not saw_rst3) and read_ok and steps < 64 {
        steps += 1
        when more_read_frame(stream) is {
            Result.ok(value: frame) => {
                if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                    let _ = more_write_frame(stream, 4, 1, 0, bytes.new())
                }
                if frame.frame_type == 3 and frame.stream_id == 3 then {
                    saw_rst3 = true
                    if bytes.length(frame.payload) >= 4 then {
                        rst_code = (_runtime_bytes_get(frame.payload, 0) << 24) | (_runtime_bytes_get(frame.payload, 1) << 16) | (_runtime_bytes_get(frame.payload, 2) << 8) | _runtime_bytes_get(frame.payload, 3)
                    }
                }
                if frame.stream_id == 1 and frame.frame_type == 0 then {
                    if bytes.length(frame.payload) > 0 then { stream1_body = stream1_body + more_text(frame.payload) }
                    if (frame.flags & 1) != 0 then { stream1_done = true }
                }
                if frame.stream_id == 3 and frame.frame_type == 0 and (frame.flags & 1) != 0 then {
                    stream3_done = true
                }
            }
            Result.error(problem: e) => { read_ok = false }
        }
    }
    testing.is_true(read_ok, "max concurrent raw read ok")
    testing.is_true(saw_rst3, "extra stream was refused with RST_STREAM")
    testing.equal(rst_code, 7, "extra stream refused with REFUSED_STREAM")
    testing.is_true(stream1_done, "first stream still completed")
    testing.equal(stream1_body, "ok:/hold", "first stream body")
    testing.is_false(stream3_done, "refused stream produced no response")
    testing.equal(calls[0], 1, "handler ran only for admitted stream")
    let _ = network.stream_close(stream)
    nethttptest.server_close(server)
}

function main() {
    test_h2_pool_reuse_and_isolation()
    test_h2_goaway_graceful_last_stream()
    test_h2_stale_idle_connection_retry()
    test_h2_stash_future_stream_frames()
    test_h2_max_concurrent_zero_opens_fresh_connection()
    test_hpack_dynamic_table_growth()
    test_h2_large_header_table_end_to_end()
    test_h2_server_multistream_queue()
    test_h2_server_max_concurrent_refuses_extra_stream()
    print("nethttp_h2_more_test ok")
}
