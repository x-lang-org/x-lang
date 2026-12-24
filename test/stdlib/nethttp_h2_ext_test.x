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

function h2_ext_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function h2_ext_hex(data: Bytes) -> string {
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < bytes.length(data) {
        let b = _runtime_bytes_get(data, i)
        out.append(digits[(b >> 4) & 15])
        out.append(digits[b & 15])
        i += 1
    }
    return out.to_string()
}

function h2_ext_body_text(body: Bytes) -> string {
    let mutable text = ""
    when bytes.to_string(body) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail("body decode: " + e.message) }
    }
    return text
}

function h2_ext_header_value(headers: [HttpHeader], name: string) -> string {
    let mutable i = 0
    while i < headers.length() {
        if strings.to_ascii_lower(headers[i].name) == strings.to_ascii_lower(name) then {
            return headers[i].value
        }
        i += 1
    }
    return ""
}

function test_huffman_vectors_and_roundtrip() {
    let www = bytes.from_string("www.example.com")
    testing.equal(h2_ext_hex(nethttp.h2_huffman_encode(www)), "f1e3c2e5f23a6ba0ab90f4ff", "huffman www.example.com vector")
    testing.equal(h2_ext_hex(nethttp.h2_huffman_encode(bytes.from_string("no-cache"))), "a8eb10649cbf", "huffman no-cache vector")
    testing.equal(h2_ext_hex(nethttp.h2_huffman_encode(bytes.from_string("custom-key"))), "25a849e95ba97d7f", "huffman custom-key vector")
    testing.equal(h2_ext_hex(nethttp.h2_huffman_encode(bytes.from_string("custom-value"))), "25a849e95bb8e8b4bf", "huffman custom-value vector")
    let samples = ["", "a", "hello world", "www.example.com", "x-test-header-value-1234567890", "0123456789abcdef"]
    let mutable si = 0
    while si < samples.length() {
        let text = samples[si]
        let encoded = nethttp.h2_huffman_encode(bytes.from_string(text))
        when nethttp.h2_huffman_decode(encoded, 0, bytes.length(encoded)) is {
            Result.ok(value: decoded) => { testing.equal(decoded, text, "huffman roundtrip " + text) }
            Result.error(problem: e) => { testing.fail("huffman decode: " + e.message) }
        }
        si += 1
    }
    // String encoding helper roundtrips through the string decoder.
    let out = bytes.new()
    nethttp.hpack_append_string_huffman(out, "www.example.com")
    testing.equal(h2_ext_hex(out), "8cf1e3c2e5f23a6ba0ab90f4ff", "hpack huffman string encoding")
    when nethttp.hpack_decode_string(out, 0) is {
        Result.ok(value: pair) => {
            let (text, next) = pair
            testing.equal(text, "www.example.com", "hpack huffman string decode")
            testing.equal(next, bytes.length(out), "hpack huffman string consumed all bytes")
        }
        Result.error(problem: e) => { testing.fail("hpack string decode: " + e.message) }
    }
}

function test_hpack_integer_roundtrip() {
    let cases = [0, 1, 126, 127, 128, 255, 256, 1337, 65535, 16777216]
    let mutable i = 0
    while i < cases.length() {
        let value = cases[i]
        let out = bytes.new()
        nethttp.hpack_append_int(out, 0x80, 7, value)
        when nethttp.hpack_decode_int(out, 0, 7) is {
            Result.ok(value: pair) => {
                let (decoded, pos) = pair
                testing.equal(decoded, value, "hpack integer roundtrip")
                testing.equal(pos, bytes.length(out), "hpack integer consumes encoded length")
            }
            Result.error(problem: e) => { testing.fail("hpack integer decode: " + e.message) }
        }
        i += 1
    }
}

function test_hpack_full_encoder_decoder_interop() {
    let mutable enc = nethttp.hpack_encoder_new()
    let headers = [
        HttpHeader(name: ":method", value: "GET"),
        HttpHeader(name: ":path", value: "/index.html"),
        HttpHeader(name: "user-agent", value: "xlang-hpack-test"),
        HttpHeader(name: "x-custom", value: "first-value"),
        HttpHeader(name: "authorization", value: "Bearer secret-token"),
    ]
    let block1 = nethttp.hpack_encoder_encode_headers(enc, headers)
    let mutable dec = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
    when nethttp.hpack_decode_headers(dec, block1) is {
        Result.ok(value: decoded) => {
            testing.equal(decoded.length(), 5, "block1 header count")
            testing.equal(h2_ext_header_value(decoded, ":method"), "GET", "block1 method")
            testing.equal(h2_ext_header_value(decoded, ":path"), "/index.html", "block1 path")
            testing.equal(h2_ext_header_value(decoded, "user-agent"), "xlang-hpack-test", "block1 user-agent")
            testing.equal(h2_ext_header_value(decoded, "x-custom"), "first-value", "block1 custom")
            testing.equal(h2_ext_header_value(decoded, "authorization"), "Bearer secret-token", "block1 authorization")
        }
        Result.error(problem: e) => { testing.fail("block1 decode: " + e.message) }
    }
    testing.equal(enc.dynamic.length(), 2, "encoder dynamic table has two indexable entries")
    testing.equal(dec.dynamic.length(), 2, "decoder dynamic table matches encoder insertion")
    testing.equal(dec.dynamic_size, enc.dynamic_size, "dynamic table size matches")
    // Sensitive authorization must not have been indexed.
    let mutable saw_auth = false
    let mutable di = 0
    while di < dec.dynamic.length() {
        if dec.dynamic[di].name == "authorization" then { saw_auth = true }
        di += 1
    }
    testing.is_false(saw_auth, "authorization header is never indexed")

    let block2 = nethttp.hpack_encoder_encode_headers(enc, headers)
    testing.is_true(bytes.length(block2) < bytes.length(block1), "second block uses dynamic indexed fields")
    when nethttp.hpack_decode_headers(dec, block2) is {
        Result.ok(value: decoded) => {
            testing.equal(decoded.length(), 5, "block2 header count")
            testing.equal(h2_ext_header_value(decoded, "x-custom"), "first-value", "block2 custom")
            testing.equal(h2_ext_header_value(decoded, "authorization"), "Bearer secret-token", "block2 authorization")
        }
        Result.error(problem: e) => { testing.fail("block2 decode: " + e.message) }
    }
    testing.equal(dec.dynamic.length(), 2, "repeated dynamic headers are not duplicated")

    // Stateless helper also produces decodable output.
    let stateless = nethttp.hpack_encode_headers([HttpHeader(name: "x-stateless", value: "ok")])
    let mutable dec2 = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
    when nethttp.hpack_decode_headers(dec2, stateless) is {
        Result.ok(value: decoded) => {
            testing.equal(h2_ext_header_value(decoded, "x-stateless"), "ok", "stateless encoder output")
        }
        Result.error(problem: e) => { testing.fail("stateless decode: " + e.message) }
    }
}

function test_hpack_dynamic_table_eviction_and_size_update() {
    let mutable enc = nethttp.hpack_encoder_new()
    when nethttp.hpack_encoder_set_max_size(enc, 64) is {
        Result.error(problem: e) => { testing.fail("set max size: " + e.message) }
        Result.ok(value: _) => { }
    }
    when nethttp.hpack_encoder_set_max_size(enc, 5000) is {
        Result.ok(value: _) => { testing.fail("encoder accepted max size above peer limit") }
        Result.error(problem: e) => { }
    }
    let block1 = nethttp.hpack_encoder_encode_headers(enc, [HttpHeader(name: "x-a", value: "aaaaaaaaaa")])
    testing.equal(_runtime_bytes_get(block1, 0) & 0xe0, 0x20, "first block starts with dynamic table size update")
    let mutable dec = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
    when nethttp.hpack_decode_headers(dec, block1) is {
        Result.ok(value: decoded) => {
            testing.equal(h2_ext_header_value(decoded, "x-a"), "aaaaaaaaaa", "eviction block1 value")
        }
        Result.error(problem: e) => { testing.fail("eviction block1: " + e.message) }
    }
    testing.equal(dec.max_size, 64, "decoder applied size update")
    let block2 = nethttp.hpack_encoder_encode_headers(enc, [HttpHeader(name: "x-b", value: "bbbbbbbbbb")])
    when nethttp.hpack_decode_headers(dec, block2) is {
        Result.ok(value: decoded) => {
            testing.equal(h2_ext_header_value(decoded, "x-b"), "bbbbbbbbbb", "eviction block2 value")
        }
        Result.error(problem: e) => { testing.fail("eviction block2: " + e.message) }
    }
    testing.equal(enc.dynamic.length(), 1, "encoder evicted oldest entry")
    testing.equal(dec.dynamic.length(), 1, "decoder evicted oldest entry")
    testing.equal(dec.dynamic[0].name, "x-b", "newest entry remains in decoder table")
    testing.is_true(dec.dynamic_size <= 64, "decoder dynamic size stays within limit")

    // Decoder rejects a dynamic table size update above its allowed maximum.
    let bad = bytes.new()
    nethttp.hpack_append_int(bad, 32, 5, 4097)
    let mutable dec3 = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
    when nethttp.hpack_decode_headers(dec3, bad) is {
        Result.ok(value: decoded) => { testing.fail("decoder accepted oversized table size update") }
        Result.error(problem: e) => { testing.is_true(strings.contains(e.message, "exceeds limit"), "table size update limit error") }
    }
    // Decoder rejects a size update that appears after a header field.
    let late = bytes.new()
    bytes.append(late, 0x82)
    nethttp.hpack_append_int(late, 32, 5, 0)
    let mutable dec4 = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
    when nethttp.hpack_decode_headers(dec4, late) is {
        Result.ok(value: decoded) => { testing.fail("decoder accepted late table size update") }
        Result.error(problem: e) => { testing.is_true(strings.contains(e.message, "size update"), "late table size update error") }
    }
}

function test_h2c_large_request_body_flow_control() {
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.url.path == "/echo" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            return
        }
        nethttp.not_found(writer, req)
    })
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    nethttptest.server_start(server)
    let client = nethttptest.server_client(server)
    let size = 200000
    let payload = bytes.new()
    let mutable i = 0
    while i < size {
        bytes.append(payload, 65 + (i % 26))
        i += 1
    }
    when nethttp.client_post(client, server.url + "/echo", "application/octet-stream", payload) is {
        Result.ok(value: resp) => {
            testing.equal(resp.status_code, 200, "large h2 echo status")
            testing.equal(resp.proto, "HTTP/2.0", "large h2 echo proto")
            testing.equal(bytes.length(resp.body), size, "large h2 echo length")
            when bytes.to_string(resp.body) is {
                Result.ok(value: text) => {
                    when bytes.to_string(payload) is {
                        Result.ok(value: expected) => { testing.equal(text, expected, "large h2 echo content") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("large h2 echo: " + e.message) }
    }
    nethttptest.server_close(server)
}

record FlowRawFrame {
    frame_type: integer,
    flags: integer,
    stream_id: integer,
    payload: Bytes,
}

function flow_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let buffer = bytes.new()
    while bytes.length(buffer) < count {
        let remaining = count - bytes.length(buffer)
        when network.stream_read(stream, remaining) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: h2_ext_error("unexpected eof"))
                }
                bytes.append_bytes(buffer, chunk)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: buffer)
}

function flow_read_frame(stream: TcpStream) -> Result<FlowRawFrame, Error> {
    let header_result = flow_read_exact(stream, 9)
    let mutable header = bytes.new()
    when header_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => { header = h }
    }
    let length = (_runtime_bytes_get(header, 0) << 16) | (_runtime_bytes_get(header, 1) << 8) | _runtime_bytes_get(header, 2)
    let frame_type = _runtime_bytes_get(header, 3)
    let flags = _runtime_bytes_get(header, 4)
    let stream_id = ((_runtime_bytes_get(header, 5) << 24) | (_runtime_bytes_get(header, 6) << 16) | (_runtime_bytes_get(header, 7) << 8) | _runtime_bytes_get(header, 8)) & 2147483647
    let payload_result = flow_read_exact(stream, length)
    let mutable payload = bytes.new()
    when payload_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { payload = p }
    }
    return Result.ok(value: FlowRawFrame(frame_type: frame_type, flags: flags, stream_id: stream_id, payload: payload))
}

function flow_write_frame(stream: TcpStream, frame_type: integer, flags: integer, stream_id: integer, payload: Bytes) -> boolean {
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

function flow_window_update_payload(increment: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (increment >> 24) & 255)
    bytes.append(out, (increment >> 16) & 255)
    bytes.append(out, (increment >> 8) & 255)
    bytes.append(out, increment & 255)
    return out
}

function flow_read_preface_and_headers(stream: TcpStream) -> boolean {
    let preface_result = flow_read_exact(stream, 24)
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
        let frame_result = flow_read_frame(stream)
        let mutable frame = FlowRawFrame(frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
        let mutable got = true
        when frame_result is {
            Result.error(problem: e) => { got = false }
            Result.ok(value: f) => { frame = f }
        }
        if not got then { return false }
        if frame.frame_type == 1 and frame.stream_id == 1 and (frame.flags & 4) != 0 then {
            return true
        }
    }
    return false
}

function test_h2_client_waits_for_window_update() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("flow listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable received = [0]
            let mutable server_error = [""]
            let mutable saw_end = [false]
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.error(problem: e) => { server_error[0] = "accept: " + e.message }
                    Result.ok(value: conn) => {
                        let stream = conn.stream
                        if flow_read_preface_and_headers(stream) then {
                            // Send empty SETTINGS (keeps default 65535 window) and wait for initial data.
                            let _ = flow_write_frame(stream, 4, 0, 0, bytes.new())
                            let mutable sent_update = false
                            let mutable finished = false
                            while not finished {
                                let frame_result = flow_read_frame(stream)
                                let mutable frame = FlowRawFrame(frame_type: 0, flags: 0, stream_id: 0, payload: bytes.new())
                                let mutable got = true
                                when frame_result is {
                                    Result.error(problem: e) => { got = false; server_error[0] = "read: " + e.message }
                                    Result.ok(value: f) => { frame = f }
                                }
                                if not got then {
                                    finished = true
                                } else if frame.frame_type == 0 and frame.stream_id == 1 then {
                                    received[0] += bytes.length(frame.payload)
                                    if not sent_update and received[0] >= 65535 then {
                                        let update = flow_window_update_payload(65535)
                                        let _ = flow_write_frame(stream, 8, 0, 0, update)
                                        let _ = flow_write_frame(stream, 8, 0, 1, update)
                                        sent_update = true
                                    }
                                    if (frame.flags & 1) != 0 then {
                                        saw_end[0] = true
                                        finished = true
                                    }
                                }
                            }
                            // Respond with :status 200 (static index 8 -> 0x88) and a short DATA frame.
                            let status_block = bytes.new()
                            bytes.append(status_block, 0x88)
                            let _ = flow_write_frame(stream, 1, 4, 1, status_block)
                            let _ = flow_write_frame(stream, 0, 1, 1, bytes.from_string("flow-ok"))
                            threadx.sleep(time.milliseconds(20))
                        } else {
                            server_error[0] = "preface/headers not received"
                        }
                        let _ = network.stream_close(stream)
                    }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.error(problem: e) => { testing.fail("flow spawn: " + e.message) }
                Result.ok(value: handle) => {
                    let mutable transport = nethttp.new_transport()
                    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
                    let client = NethttpClient(
                        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
                        check_redirect: Option.none,
                        jar: Option.none,
                        timeout: Duration(nanoseconds: 0))
                    let payload = bytes.new()
                    let mutable i = 0
                    while i < 70000 {
                        bytes.append(payload, 97 + (i % 26))
                        i += 1
                    }
                    when nethttp.client_post(client, "http://127.0.0.1:" + string(port) + "/flow", "application/octet-stream", payload) is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "flow control response status")
                            testing.equal(h2_ext_body_text(resp.body), "flow-ok", "flow control response body")
                        }
                        Result.error(problem: e) => { testing.fail("flow request: " + e.message) }
                    }
                    when threadx.join(handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("flow join: " + e.message) }
                    }
                    testing.equal(server_error[0], "", "flow raw server error")
                    testing.equal(received[0], 70000, "flow raw server received all body bytes")
                    testing.is_true(saw_end[0], "flow raw server saw END_STREAM")
                }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function main() {
    test_huffman_vectors_and_roundtrip()
    test_hpack_integer_roundtrip()
    test_hpack_full_encoder_decoder_interop()
    test_hpack_dynamic_table_eviction_and_size_update()
    test_h2c_large_request_body_flow_control()
    test_h2_client_waits_for_window_update()
    print("nethttp_h2_ext_test ok")
}
