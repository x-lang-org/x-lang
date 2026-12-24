import bytes
import errors
import http
import nethttp
import nethttptest
import network
import strings
import testing
import threadx
import time

record RawH2Frame {
    length: integer,
    frame_type: integer,
    flags: integer,
    stream_id: integer,
    payload: Bytes,
}

record RawH2Observed {
    settings_ack: [boolean],
    ping_ack: [boolean],
    goaway: [boolean],
    window_updates: [integer],
}

function raw_h2_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function raw_h2_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let buffer = bytes.new()
    while bytes.length(buffer) < count {
        let remaining = count - bytes.length(buffer)
        when network.stream_read(stream, remaining) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: raw_h2_error("unexpected eof"))
                }
                bytes.append_bytes(buffer, chunk)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: buffer)
}

function raw_h2_read_frame(stream: TcpStream) -> Result<RawH2Frame, Error> {
    let header_result = raw_h2_read_exact(stream, 9)
    let mutable header = bytes.new()
    when header_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => { header = h }
    }
    let length = (_runtime_bytes_get(header, 0) << 16) | (_runtime_bytes_get(header, 1) << 8) | _runtime_bytes_get(header, 2)
    let frame_type = _runtime_bytes_get(header, 3)
    let flags = _runtime_bytes_get(header, 4)
    let stream_id = ((_runtime_bytes_get(header, 5) << 24) | (_runtime_bytes_get(header, 6) << 16) | (_runtime_bytes_get(header, 7) << 8) | _runtime_bytes_get(header, 8)) & 2147483647
    let payload_result = raw_h2_read_exact(stream, length)
    let mutable payload = bytes.new()
    when payload_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { payload = p }
    }
    return Result.ok(value: RawH2Frame(length: length, frame_type: frame_type, flags: flags, stream_id: stream_id, payload: payload))
}

function raw_h2_write_frame(stream: TcpStream, frame_type: integer, flags: integer, stream_id: integer, payload: Bytes) -> boolean {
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
    when network.stream_write_all(stream, out) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: e) => { return false }
    }
    return false
}

function raw_h2_read_until_request_headers(stream: TcpStream) -> boolean {
    let preface_result = raw_h2_read_exact(stream, 24)
    let mutable preface_ok = false
    when preface_result is {
        Result.ok(value: preface_bytes) => {
            when bytes.to_string(preface_bytes) is {
                Result.ok(value: text) => {
                    if text == "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" then { preface_ok = true }
                }
                Result.error(problem: e) => { }
            }
        }
        Result.error(problem: e) => { }
    }
    if not preface_ok then { return false }
    while true {
        let frame_result = raw_h2_read_frame(stream)
        let mutable frame = RawH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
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

function raw_h2_observe_frames(stream: TcpStream, mutable observed: RawH2Observed) {
    while true {
        let frame_result = raw_h2_read_frame(stream)
        let mutable frame = RawH2Frame(length: 0, frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        let mutable got = true
        when frame_result is {
            Result.error(problem: e) => { got = false }
            Result.ok(value: f) => { frame = f }
        }
        if not got then { return }
        if frame.frame_type == 4 and (frame.flags & 1) != 0 then {
            observed.settings_ack[0] = true
        }
        if frame.frame_type == 6 and (frame.flags & 1) != 0 then {
            observed.ping_ack[0] = true
        }
        if frame.frame_type == 8 then {
            observed.window_updates[0] += 1
        }
        if frame.frame_type == 7 then {
            observed.goaway[0] = true
            return
        }
    }
}

function test_h2c_roundtrip() {
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.url.path == "/hello" then {
            let _ = nethttp.response_writer_set_header(writer, "X-Proto", req.proto)
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "hello h2")
            return
        }
        if req.url.path == "/echo" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            return
        }
        if req.url.path == "/big" then {
            nethttp.response_writer_write_header(writer, 200)
            let chunk = bytes.from_string("0123456789")
            let mutable i = 0
            while i < 10000 {
                let _ = nethttp.response_writer_write(writer, chunk)
                i += 1
            }
            return
        }
        if req.url.path == "/nocontent" then {
            nethttp.response_writer_write_header(writer, 204)
            return
        }
        if req.url.path == "/head" then {
            let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "hello")
            return
        }
        nethttp.not_found(writer, req)
    })
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    nethttptest.server_start(server)
    let client = nethttptest.server_client(server)
    when nethttp.client_get(client, server.url + "/hello") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "h2c status")
            testing.equal(resp.proto, "HTTP/2.0", "h2c proto")
            testing.equal(resp.proto_major, 2, "h2c major")
            testing.equal(resp.proto_minor, 0, "h2c minor")
            testing.equal(nethttp.header_get(resp.header, "X-Proto"), "HTTP/2.0", "h2c request proto")
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "hello h2", "h2c body") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("h2c hello: " + e.message) }
    }
    let payload = bytes.new()
    let mutable pi = 0
    while pi < 50000 {
        bytes.append(payload, 97 + (pi % 26))
        pi += 1
    }
    when nethttp.client_post(client, server.url + "/echo", "application/octet-stream", payload) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "h2c echo status")
            testing.equal(resp.proto, "HTTP/2.0", "h2c echo proto")
            testing.equal(bytes.length(resp.body), 50000, "h2c echo length")
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => {
                    when bytes.to_string(payload) is {
                        Result.ok(value: expected) => { testing.equal(text, expected, "h2c echo content") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("h2c echo: " + e.message) }
    }
    when nethttp.client_get(client, server.url + "/big") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "h2c big status")
            testing.equal(bytes.length(resp.body), 100000, "h2c big length")
            testing.equal(resp.proto, "HTTP/2.0", "h2c big proto")
        }
        Result.error(problem: e) => { testing.fail("h2c big: " + e.message) }
    }
    when nethttp.client_get(client, server.url + "/nocontent") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 204, "h2c 204 status")
            testing.equal(bytes.length(resp.body), 0, "h2c 204 body")
        }
        Result.error(problem: e) => { testing.fail("h2c nocontent: " + e.message) }
    }
    when nethttp.client_head(client, server.url + "/head") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "h2c head status")
            testing.equal(resp.proto, "HTTP/2.0", "h2c head proto")
            testing.equal(bytes.length(resp.body), 0, "h2c head empty body")
        }
        Result.error(problem: e) => { testing.fail("h2c head: " + e.message) }
    }
    testing.equal(server.connections, 1, "h2c requests reused one connection")
    nethttptest.server_close(server)
}

function test_h2_tls_alpn() {
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.url.path == "/hello" then {
            let _ = nethttp.response_writer_set_header(writer, "X-Proto", req.proto)
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "tls hello")
            return
        }
        if req.url.path == "/echo" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            return
        }
        nethttp.not_found(writer, req)
    })
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    nethttptest.server_start_tls(server)
    let client = nethttptest.server_client(server)
    when nethttp.client_get(client, server.url + "/hello") is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "tls h2 status")
            testing.equal(resp.proto, "HTTP/2.0", "tls h2 proto")
            testing.equal(nethttp.header_get(resp.header, "X-Proto"), "HTTP/2.0", "tls h2 request proto")
            when resp.tls is {
                Option.some(value: tls_state) => {
                    testing.equal(tls_state.negotiated_protocol, "h2", "ALPN negotiated h2")
                }
                Option.none => { testing.fail("missing TLS state on h2 response") }
            }
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "tls hello", "tls h2 body") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tls h2 hello: " + e.message) }
    }
    when nethttp.client_post(client, server.url + "/echo", "text/plain", bytes.from_string("secure-payload")) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "tls h2 post status")
            testing.equal(resp.proto, "HTTP/2.0", "tls h2 post proto")
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => { testing.equal(text, "secure-payload", "tls h2 echo") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tls h2 post: " + e.message) }
    }
    nethttptest.server_close(server)
}

function test_h2c_raw_server_hpack_and_frames() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("raw listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = RawH2Observed(settings_ack: [false], ping_ack: [false], goaway: [false], window_updates: [0])
            let mutable server_error = [""]
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.error(problem: e) => { server_error[0] = "accept: " + e.message }
                    Result.ok(value: conn) => {
                        let stream = conn.stream
                        if raw_h2_read_until_request_headers(stream) then {
                            let settings_payload = bytes.new()
                            let _ = raw_h2_write_frame(stream, 4, 0, 0, settings_payload)
                            let ping_payload = bytes.from_string("12345678")
                            let _ = raw_h2_write_frame(stream, 6, 0, 0, ping_payload)
                            let block = bytes.new()
                            bytes.append(block, 0x88)
                            bytes.append(block, 0x00)
                            bytes.append(block, 6)
                            bytes.append_string(block, "x-test")
                            bytes.append(block, 0x8c)
                            bytes.append(block, 0xf1)
                            bytes.append(block, 0xe3)
                            bytes.append(block, 0xc2)
                            bytes.append(block, 0xe5)
                            bytes.append(block, 0xf2)
                            bytes.append(block, 0x3a)
                            bytes.append(block, 0x6b)
                            bytes.append(block, 0xa0)
                            bytes.append(block, 0xab)
                            bytes.append(block, 0x90)
                            bytes.append(block, 0xf4)
                            bytes.append(block, 0xff)
                            bytes.append(block, 0x40)
                            bytes.append(block, 5)
                            bytes.append_string(block, "x-dyn")
                            bytes.append(block, 3)
                            bytes.append_string(block, "one")
                            bytes.append(block, 0xbe)
                            let first_part = bytes.slice(block, 0, 10)
                            let second_part = bytes.slice(block, 10, bytes.length(block))
                            let _ = raw_h2_write_frame(stream, 1, 0, 1, first_part)
                            let _ = raw_h2_write_frame(stream, 9, 4, 1, second_part)
                            let padded = bytes.new()
                            bytes.append(padded, 2)
                            bytes.append_string(padded, "raw-h2-body")
                            bytes.append(padded, 0)
                            bytes.append(padded, 0)
                            let _ = raw_h2_write_frame(stream, 0, 9, 1, padded)
                            raw_h2_observe_frames(stream, observed)
                        } else {
                            server_error[0] = "preface/headers not received"
                        }
                        let _ = network.stream_close(stream)
                    }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.error(problem: e) => { testing.fail("raw spawn: " + e.message) }
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    let protocols = NethttpProtocols(http1: true, http2: true, unencrypted_http2: true)
                    transport.protocols = Option.some(value: protocols)
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let url = "http://127.0.0.1:" + string(port) + "/raw"
                    when nethttp.client_get(client, url) is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "raw h2 status")
                            testing.equal(resp.proto, "HTTP/2.0", "raw h2 proto")
                            when bytes.to_string(resp.body) is {
                                Result.ok(value: text) => { testing.equal(text, "raw-h2-body", "raw h2 padded data body") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            let x_test = http.headers_get_all(resp.header, "x-test")
                            testing.equal(x_test.length(), 1, "huffman header count")
                            if x_test.length() > 0 then {
                                testing.equal(x_test[0], "www.example.com", "huffman header value")
                            }
                            let x_dyn = http.headers_get_all(resp.header, "x-dyn")
                            testing.equal(x_dyn.length(), 2, "dynamic table duplicate header count")
                            if x_dyn.length() > 0 then {
                                testing.equal(x_dyn[0], "one", "dynamic header value")
                            }
                        }
                        Result.error(problem: e) => { testing.fail("raw h2 get: " + e.message) }
                    }
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("raw join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "raw server error")
                    testing.is_true(observed.settings_ack[0], "client acknowledged SETTINGS")
                    testing.is_true(observed.ping_ack[0], "client acknowledged PING")
                    testing.is_true(observed.goaway[0], "client sent GOAWAY")
                    testing.is_true(observed.window_updates[0] >= 2, "client sent WINDOW_UPDATE frames")
                }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_error_goaway() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("goaway listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.ok(value: conn) => {
                        let stream = conn.stream
                        if raw_h2_read_until_request_headers(stream) then {
                            let payload = bytes.new()
                            let _ = raw_h2_write_frame(stream, 4, 0, 0, payload)
                            let goaway = bytes.new()
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            bytes.append(goaway, 0)
                            let _ = raw_h2_write_frame(stream, 7, 0, 0, goaway)
                            threadx.sleep(time.milliseconds(20))
                        }
                        let _ = network.stream_close(stream)
                    }
                    Result.error(problem: e) => { }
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
                    when nethttp.client_get(client, "http://127.0.0.1:" + string(port) + "/") is {
                        Result.ok(value: resp) => { testing.fail("expected GOAWAY error") }
                        Result.error(problem: e) => {
                            testing.is_true(strings.contains(e.message, "GOAWAY"), "GOAWAY error message")
                        }
                    }
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("goaway join: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("goaway spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_error_rst_stream() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("rst listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.ok(value: conn) => {
                        let stream = conn.stream
                        if raw_h2_read_until_request_headers(stream) then {
                            let payload = bytes.new()
                            let _ = raw_h2_write_frame(stream, 4, 0, 0, payload)
                            let rst = bytes.new()
                            bytes.append(rst, 0)
                            bytes.append(rst, 0)
                            bytes.append(rst, 0)
                            bytes.append(rst, 2)
                            let _ = raw_h2_write_frame(stream, 3, 0, 1, rst)
                            threadx.sleep(time.milliseconds(20))
                        }
                        let _ = network.stream_close(stream)
                    }
                    Result.error(problem: e) => { }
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
                    when nethttp.client_get(client, "http://127.0.0.1:" + string(port) + "/") is {
                        Result.ok(value: resp) => { testing.fail("expected RST_STREAM error") }
                        Result.error(problem: e) => {
                            testing.is_true(strings.contains(e.message, "reset"), "RST_STREAM error message")
                        }
                    }
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("rst join: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("rst spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_http_percent_utf8() {
    testing.equal(http.percent_encode("é", false), "%C3%A9", "percent encode e-acute")
    testing.equal(http.percent_encode("中", false), "%E4%B8%AD", "percent encode CJK")
    testing.equal(http.percent_encode("a/bé", true), "a/b%C3%A9", "percent encode keeps slash")
    testing.equal(http.percent_encode("a b/c", false), "a%20b%2Fc", "percent encode ASCII unchanged")
    when http.percent_decode("%C3%A9") is {
        Result.ok(value: text) => { testing.equal(text, "é", "percent decode e-acute") }
        Result.error(problem: e) => { testing.fail("decode e-acute: " + e.message) }
    }
    when http.percent_decode("%E4%B8%AD") is {
        Result.ok(value: text) => { testing.equal(text, "中", "percent decode CJK") }
        Result.error(problem: e) => { testing.fail("decode CJK: " + e.message) }
    }
    let mixed = http.percent_encode("café 中文", false)
    testing.equal(mixed, "caf%C3%A9%20%E4%B8%AD%E6%96%87", "percent encode mixed UTF-8")
    when http.percent_decode(mixed) is {
        Result.ok(value: text) => { testing.equal(text, "café 中文", "percent decode mixed UTF-8 roundtrip") }
        Result.error(problem: e) => { testing.fail("decode mixed: " + e.message) }
    }
    when http.percent_decode("%41%42") is {
        Result.ok(value: text) => { testing.equal(text, "AB", "percent decode consecutive ASCII escapes") }
        Result.error(problem: e) => { testing.fail("decode ascii: " + e.message) }
    }
    when http.percent_decode("%zz") is {
        Result.ok(value: text) => { testing.fail("expected invalid percent escape error") }
        Result.error(problem: e) => { testing.is_true(true, "invalid escape rejected") }
    }
}

function main() {
    test_http_percent_utf8()
    test_h2c_roundtrip()
    test_h2_tls_alpn()
    test_h2c_raw_server_hpack_and_frames()
    test_h2_error_goaway()
    test_h2_error_rst_stream()
    print("own_nethttp_h2_test ok")
}
