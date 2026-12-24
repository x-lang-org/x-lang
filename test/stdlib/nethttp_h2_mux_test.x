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

record MuxFrame {
    frame_type: integer,
    flags: integer,
    stream_id: integer,
    payload: Bytes,
}

record MuxObserved {
    accepts: [integer],
    streams: [integer],
    paths: [string],
    errors: [string],
}

function mux_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.io_failure, message: message)
}

function mux_read_exact(stream: TcpStream, count: integer) -> Result<Bytes, Error> {
    let buffer = bytes.new()
    while bytes.length(buffer) < count {
        let remaining = count - bytes.length(buffer)
        when network.stream_read(stream, remaining) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    return Result.error(problem: mux_error("unexpected eof"))
                }
                bytes.append_bytes(buffer, chunk)
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: buffer)
}

function mux_read_frame(stream: TcpStream) -> Result<MuxFrame, Error> {
    let header_result = mux_read_exact(stream, 9)
    let mutable header = bytes.new()
    when header_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: h) => { header = h }
    }
    let length = (_runtime_bytes_get(header, 0) << 16) | (_runtime_bytes_get(header, 1) << 8) | _runtime_bytes_get(header, 2)
    let frame_type = _runtime_bytes_get(header, 3)
    let flags = _runtime_bytes_get(header, 4)
    let stream_id = ((_runtime_bytes_get(header, 5) << 24) | (_runtime_bytes_get(header, 6) << 16) | (_runtime_bytes_get(header, 7) << 8) | _runtime_bytes_get(header, 8)) & 2147483647
    let payload_result = mux_read_exact(stream, length)
    let mutable payload = bytes.new()
    when payload_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { payload = p }
    }
    return Result.ok(value: MuxFrame(frame_type: frame_type, flags: flags, stream_id: stream_id, payload: payload))
}

function mux_write_frame(stream: TcpStream, frame_type: integer, flags: integer, stream_id: integer, payload: Bytes) -> boolean {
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

function mux_write_preface(stream: TcpStream) -> boolean {
    when network.stream_write_all(stream, bytes.from_string("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n")) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: e) => { return false }
    }
    return false
}

function mux_read_preface(stream: TcpStream) -> boolean {
    when mux_read_exact(stream, 24) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => {
                    if text == "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" then { return true }
                }
                Result.error(problem: e) => { }
            }
        }
        Result.error(problem: e) => { }
    }
    return false
}

function mux_window_update_payload(increment: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (increment >> 24) & 255)
    bytes.append(out, (increment >> 16) & 255)
    bytes.append(out, (increment >> 8) & 255)
    bytes.append(out, increment & 255)
    return out
}

function mux_status_block(status: integer) -> Bytes {
    let block = bytes.new()
    if status == 200 then {
        bytes.append(block, 0x88)
    } else if status == 404 then {
        bytes.append(block, 0x8d)
    } else {
        bytes.append(block, 0x88)
    }
    return block
}

function mux_rst_payload(code: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (code >> 24) & 255)
    bytes.append(out, (code >> 16) & 255)
    bytes.append(out, (code >> 8) & 255)
    bytes.append(out, code & 255)
    return out
}

function mux_header_value(headers: [HttpHeader], name: string) -> string {
    let mutable i = 0
    while i < headers.length() {
        if strings.to_ascii_lower(headers[i].name) == strings.to_ascii_lower(name) then {
            return headers[i].value
        }
        i += 1
    }
    return ""
}

function mux_body_text(body: Bytes) -> string {
    let mutable text = ""
    when bytes.to_string(body) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail("body decode: " + e.message) }
    }
    return text
}

function mux_make_client() -> NethttpClient {
    let mutable transport = nethttp.new_transport()
    transport.protocols = Option.some(value: NethttpProtocols(http1: true, http2: true, unencrypted_http2: true))
    return NethttpClient(
        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
}

function mux_accept(listener: TcpListener, mutable observed: MuxObserved) -> Result<TcpStream, Error> {
    let accepted = network.tcp_accept(listener)
    when accepted is {
        Result.ok(value: conn) => {
            observed.accepts[0] += 1
            let _ = network.stream_set_timeout(conn.stream, 5000)
            return Result.ok(value: conn.stream)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: mux_error("accept failed"))
}

function mux_decode_path(mutable ctx: NethttpHpackContext, block: Bytes) -> string {
    let mutable path = ""
    when nethttp.hpack_decode_headers(ctx, block) is {
        Result.ok(value: headers) => {
            path = mux_header_value(headers, ":path")
        }
        Result.error(problem: e) => {
            testing.fail("hpack decode: " + e.message)
        }
    }
    return path
}

function mux_count_index(ids: [integer], stream_id: integer) -> integer {
    let mutable i = 0
    while i < ids.length() {
        if ids[i] == stream_id then { return i }
        i += 1
    }
    return -1
}

function mux_count_add(mutable ids: [integer], mutable counts: [integer], stream_id: integer, amount: integer) {
    let idx = mux_count_index(ids, stream_id)
    if idx < 0 then {
        ids.push(stream_id)
        counts.push(amount)
    } else {
        counts[idx] += amount
    }
}

function test_h2_concurrent_slow_fast_interleave() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("interleave listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = MuxObserved(accepts: [0], streams: [], paths: [], errors: [""])
            let mutable order: [string] = []
            let server_task = function () -> integer {
                when mux_accept(listener, observed) is {
                    Result.ok(value: stream) => {
                        if mux_read_preface(stream) then {
                            let _ = mux_write_frame(stream, 4, 0, 0, bytes.new())
                            let mutable hpack_ctx = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
                            while observed.streams.length() < 2 {
                                when mux_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                            let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                        } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                            let path = mux_decode_path(hpack_ctx, frame.payload)
                                            observed.streams.push(frame.stream_id)
                                            observed.paths.push(path)
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        observed.errors[0] = "read requests: " + e.message
                                        return 0
                                    }
                                }
                            }
                            let mutable fast_id = observed.streams[0]
                            let mutable slow_id = observed.streams[0]
                            let mutable pi = 0
                            while pi < observed.paths.length() {
                                if observed.paths[pi] == "/fast" then { fast_id = observed.streams[pi] } else { slow_id = observed.streams[pi] }
                                pi += 1
                            }
                            let _ = mux_write_frame(stream, 1, 4, fast_id, mux_status_block(200))
                            let _ = mux_write_frame(stream, 0, 1, fast_id, bytes.from_string("fast"))
                            threadx.sleep(time.milliseconds(120))
                            let _ = mux_write_frame(stream, 1, 4, slow_id, mux_status_block(200))
                            let _ = mux_write_frame(stream, 0, 1, slow_id, bytes.from_string("slow"))
                            threadx.sleep(time.milliseconds(30))
                            let _ = network.stream_close(stream)
                        } else {
                            observed.errors[0] = "missing preface"
                            let _ = network.stream_close(stream)
                        }
                    }
                    Result.error(problem: e) => { observed.errors[0] = "accept: " + e.message }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: server_handle) => {
                    let client = mux_make_client()
                    let url = "http://127.0.0.1:" + string(port)
                    let slow_task = function () -> integer {
                        when nethttp.client_get(client, url + "/slow") is {
                            Result.ok(value: resp) => {
                                testing.equal(resp.status_code, 200, "slow status")
                                testing.equal(resp.proto, "HTTP/2.0", "slow proto")
                                testing.equal(mux_body_text(resp.body), "slow", "slow body")
                                order.push("slow")
                            }
                            Result.error(problem: e) => { testing.fail("slow request: " + e.message) }
                        }
                        return 0
                    }
                    let fast_task = function () -> integer {
                        when nethttp.client_get(client, url + "/fast") is {
                            Result.ok(value: resp) => {
                                testing.equal(resp.status_code, 200, "fast status")
                                testing.equal(resp.proto, "HTTP/2.0", "fast proto")
                                testing.equal(mux_body_text(resp.body), "fast", "fast body")
                                order.push("fast")
                            }
                            Result.error(problem: e) => { testing.fail("fast request: " + e.message) }
                        }
                        return 0
                    }
                    let mutable slow_handle: Option<ThreadHandle> = Option.none
                    let mutable fast_handle: Option<ThreadHandle> = Option.none
                    when threadx.spawn(slow_task) is {
                        Result.ok(value: h) => { slow_handle = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("slow spawn: " + e.message) }
                    }
                    when threadx.spawn(fast_task) is {
                        Result.ok(value: h) => { fast_handle = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("fast spawn: " + e.message) }
                    }
                    when slow_handle is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("slow join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    when fast_handle is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("fast join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    testing.equal(order.length(), 2, "both concurrent requests completed")
                    if order.length() >= 2 then {
                        testing.equal(order[0], "fast", "fast request completed before slow request on one connection")
                    }
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("interleave server join: " + e.message) }
                    }
                    testing.equal(observed.errors[0], "", "interleave server error")
                    testing.equal(observed.accepts[0], 1, "both concurrent requests used one connection")
                    testing.equal(observed.streams.length(), 2, "server saw two streams before responding")
                    testing.equal(nethttp.h2_pool_count(), 0, "pool cleaned after close idle")
                    testing.equal(nethttp.h2_active_readers(), 0, "reader thread joined after close idle")
                }
                Result.error(problem: e) => { testing.fail("interleave server spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_multiplexed_send_flow_control() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("flow listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = MuxObserved(accepts: [0], streams: [], paths: [], errors: [""])
            let mutable body_size = 70000
            let server_task = function () -> integer {
                when mux_accept(listener, observed) is {
                    Result.ok(value: stream) => {
                        if mux_read_preface(stream) then {
                            let _ = mux_write_frame(stream, 4, 0, 0, bytes.new())
                            let mutable hpack_ctx = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
                            let mutable data_ids: [integer] = []
                            let mutable data_counts: [integer] = []
                            let mutable ended_ids: [integer] = []
                            let mutable total_data = 0
                            let mutable stream_a = 0
                            let mutable stream_b = 0
                            let mutable running = true
                            while running and (total_data < 65535 or observed.streams.length() < 2) {
                                when mux_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                            let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                        } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                            let path = mux_decode_path(hpack_ctx, frame.payload)
                                            observed.streams.push(frame.stream_id)
                                            observed.paths.push(path)
                                            if stream_a == 0 then { stream_a = frame.stream_id } else { stream_b = frame.stream_id }
                                        } else if frame.frame_type == 0 then {
                                            let amount = bytes.length(frame.payload)
                                            total_data += amount
                                            mux_count_add(data_ids, data_counts, frame.stream_id, amount)
                                            if (frame.flags & 1) != 0 then { ended_ids.push(frame.stream_id) }
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        observed.errors[0] = "initial flow read: " + e.message
                                        running = false
                                    }
                                }
                            }
                            testing.equal(total_data, 65535, "shared connection window capped initial total data")
                            if observed.streams.length() == 2 and total_data == 65535 then {
                                let idx_a = mux_count_index(data_ids, stream_a)
                                let idx_b = mux_count_index(data_ids, stream_b)
                                let mutable count_a = 0
                                let mutable count_b = 0
                                if idx_a >= 0 then { count_a = data_counts[idx_a] }
                                if idx_b >= 0 then { count_b = data_counts[idx_b] }
                                let mutable chosen = stream_a
                                let mutable other = stream_b
                                if count_b < count_a then {
                                    chosen = stream_b
                                    other = stream_a
                                }
                                let _ = mux_write_frame(stream, 8, 0, 0, mux_window_update_payload(100000))
                                let _ = mux_write_frame(stream, 8, 0, chosen, mux_window_update_payload(100000))
                                let mutable chosen_done = false
                                let mutable steps = 0
                                while not chosen_done and steps < 64 {
                                    steps += 1
                                    when mux_read_frame(stream) is {
                                        Result.ok(value: frame) => {
                                            if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                                let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                            } else if frame.frame_type == 0 then {
                                                let amount = bytes.length(frame.payload)
                                                mux_count_add(data_ids, data_counts, frame.stream_id, amount)
                                                if (frame.flags & 1) != 0 and frame.stream_id == chosen then {
                                                    chosen_done = true
                                                    ended_ids.push(frame.stream_id)
                                                } else if (frame.flags & 1) != 0 then {
                                                    ended_ids.push(frame.stream_id)
                                                }
                                            }
                                        }
                                        Result.error(problem: e) => {
                                            observed.errors[0] = "chosen flow read: " + e.message
                                            chosen_done = true
                                        }
                                    }
                                }
                                testing.is_true(chosen_done, "updated stream completed with its own stream window")
                                let other_idx = mux_count_index(data_ids, other)
                                let mutable other_count = 0
                                if other_idx >= 0 then { other_count = data_counts[other_idx] }
                                testing.is_true(other_count <= 65535, "unupdated stream stayed within its stream window")
                                testing.is_false(ended_ids.length() > 0 and ended_ids[0] == other, "unupdated stream did not finish early")
                                let _ = mux_write_frame(stream, 8, 0, other, mux_window_update_payload(100000))
                                let mutable other_done = false
                                steps = 0
                                while not other_done and steps < 64 {
                                    steps += 1
                                    when mux_read_frame(stream) is {
                                        Result.ok(value: frame) => {
                                            if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                                let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                            } else if frame.frame_type == 0 then {
                                                let amount = bytes.length(frame.payload)
                                                mux_count_add(data_ids, data_counts, frame.stream_id, amount)
                                                if (frame.flags & 1) != 0 and frame.stream_id == other then {
                                                    other_done = true
                                                    ended_ids.push(frame.stream_id)
                                                }
                                            }
                                        }
                                        Result.error(problem: e) => {
                                            observed.errors[0] = "other flow read: " + e.message
                                            other_done = true
                                        }
                                    }
                                }
                                testing.is_true(other_done, "second stream completed after its own window update")
                                let final_a = mux_count_index(data_ids, stream_a)
                                let final_b = mux_count_index(data_ids, stream_b)
                                if final_a >= 0 then { testing.equal(data_counts[final_a], body_size, "stream a full body") }
                                if final_b >= 0 then { testing.equal(data_counts[final_b], body_size, "stream b full body") }
                                // Interleaved responses prove per-stream accumulation still matches.
                                let _ = mux_write_frame(stream, 1, 4, stream_a, mux_status_block(200))
                                let _ = mux_write_frame(stream, 0, 0, stream_a, bytes.from_string("a1"))
                                let _ = mux_write_frame(stream, 1, 4, stream_b, mux_status_block(200))
                                let _ = mux_write_frame(stream, 0, 0, stream_b, bytes.from_string("b1"))
                                let _ = mux_write_frame(stream, 0, 1, stream_a, bytes.from_string("a2"))
                                let _ = mux_write_frame(stream, 0, 1, stream_b, bytes.from_string("b2"))
                                threadx.sleep(time.milliseconds(40))
                            }
                            let _ = network.stream_close(stream)
                        } else {
                            observed.errors[0] = "missing preface"
                            let _ = network.stream_close(stream)
                        }
                    }
                    Result.error(problem: e) => { observed.errors[0] = "accept: " + e.message }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: server_handle) => {
                    let client = mux_make_client()
                    let url = "http://127.0.0.1:" + string(port)
                    let payload = bytes.new()
                    let mutable i = 0
                    while i < body_size {
                        bytes.append(payload, 97 + (i % 26))
                        i += 1
                    }
                    let post_task = function (path: string) -> integer {
                        when nethttp.client_post(client, url + path, "application/octet-stream", payload) is {
                            Result.ok(value: resp) => {
                                testing.equal(resp.status_code, 200, "flow post status " + path)
                                testing.equal(bytes.length(resp.body), 4, "flow response length " + path)
                            }
                            Result.error(problem: e) => { testing.fail("flow post " + path + ": " + e.message) }
                        }
                        return 0
                    }
                    let mutable h1: Option<ThreadHandle> = Option.none
                    let mutable h2: Option<ThreadHandle> = Option.none
                    when threadx.spawn(function () -> integer { return post_task("/a") }) is {
                        Result.ok(value: h) => { h1 = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("flow spawn a: " + e.message) }
                    }
                    when threadx.spawn(function () -> integer { return post_task("/b") }) is {
                        Result.ok(value: h) => { h2 = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("flow spawn b: " + e.message) }
                    }
                    when h1 is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("flow join a: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    when h2 is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("flow join b: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("flow server join: " + e.message) }
                    }
                    testing.equal(observed.errors[0], "", "flow server error")
                    testing.equal(observed.accepts[0], 1, "flow test used one connection")
                    testing.equal(observed.streams.length(), 2, "flow test saw two streams")
                    testing.equal(nethttp.h2_pool_count(), 0, "flow pool cleaned")
                    testing.equal(nethttp.h2_active_readers(), 0, "flow readers joined")
                }
                Result.error(problem: e) => { testing.fail("flow server spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_stream_reset_and_pool_reuse() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("reset listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = MuxObserved(accepts: [0], streams: [], paths: [], errors: [""])
            let mutable reset_message = [""]
            let server_task = function () -> integer {
                when mux_accept(listener, observed) is {
                    Result.ok(value: stream) => {
                        if mux_read_preface(stream) then {
                            let _ = mux_write_frame(stream, 4, 0, 0, bytes.new())
                            let mutable hpack_ctx = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
                            while observed.streams.length() < 2 {
                                when mux_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                            let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                        } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                            let path = mux_decode_path(hpack_ctx, frame.payload)
                                            observed.streams.push(frame.stream_id)
                                            observed.paths.push(path)
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        observed.errors[0] = "reset read requests: " + e.message
                                        return 0
                                    }
                                }
                            }
                            let mutable reset_id = observed.streams[0]
                            let mutable keep_id = observed.streams[0]
                            let mutable i = 0
                            while i < observed.paths.length() {
                                if observed.paths[i] == "/reset" then { reset_id = observed.streams[i] } else { keep_id = observed.streams[i] }
                                i += 1
                            }
                            let _ = mux_write_frame(stream, 3, 0, reset_id, mux_rst_payload(2))
                            let _ = mux_write_frame(stream, 1, 4, keep_id, mux_status_block(200))
                            let _ = mux_write_frame(stream, 0, 1, keep_id, bytes.from_string("kept"))
                            // After the reset/response, the same connection must serve another request.
                            let mutable saw_third = false
                            let mutable steps = 0
                            while not saw_third and steps < 64 {
                                steps += 1
                                when mux_read_frame(stream) is {
                                    Result.ok(value: frame) => {
                                        if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                            let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                        } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                            let path = mux_decode_path(hpack_ctx, frame.payload)
                                            if path == "/after" then {
                                                saw_third = true
                                                let _ = mux_write_frame(stream, 1, 4, frame.stream_id, mux_status_block(200))
                                                let _ = mux_write_frame(stream, 0, 1, frame.stream_id, bytes.from_string("after"))
                                            }
                                        }
                                    }
                                    Result.error(problem: e) => {
                                        observed.errors[0] = "reset third read: " + e.message
                                        saw_third = true
                                    }
                                }
                            }
                            threadx.sleep(time.milliseconds(30))
                            let _ = network.stream_close(stream)
                        } else {
                            observed.errors[0] = "missing preface"
                            let _ = network.stream_close(stream)
                        }
                    }
                    Result.error(problem: e) => { observed.errors[0] = "accept: " + e.message }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: server_handle) => {
                    let client = mux_make_client()
                    let url = "http://127.0.0.1:" + string(port)
                    let reset_task = function () -> integer {
                        when nethttp.client_get(client, url + "/reset") is {
                            Result.ok(value: resp) => { testing.fail("reset stream unexpectedly succeeded") }
                            Result.error(problem: e) => {
                                reset_message[0] = e.message
                                testing.is_true(strings.contains(e.message, "reset"), "reset error mentions reset")
                            }
                        }
                        return 0
                    }
                    let keep_task = function () -> integer {
                        when nethttp.client_get(client, url + "/keep") is {
                            Result.ok(value: resp) => {
                                testing.equal(resp.status_code, 200, "kept stream status")
                                testing.equal(mux_body_text(resp.body), "kept", "kept stream body")
                            }
                            Result.error(problem: e) => { testing.fail("kept stream: " + e.message) }
                        }
                        return 0
                    }
                    let mutable hr: Option<ThreadHandle> = Option.none
                    let mutable hk: Option<ThreadHandle> = Option.none
                    when threadx.spawn(reset_task) is {
                        Result.ok(value: h) => { hr = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("reset spawn: " + e.message) }
                    }
                    when threadx.spawn(keep_task) is {
                        Result.ok(value: h) => { hk = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("keep spawn: " + e.message) }
                    }
                    when hr is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("reset join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    when hk is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("keep join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    when nethttp.client_get(client, url + "/after") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "after reset status")
                            testing.equal(mux_body_text(resp.body), "after", "after reset body")
                        }
                        Result.error(problem: e) => { testing.fail("after reset request: " + e.message) }
                    }
                    testing.equal(observed.accepts[0], 1, "reset stream kept connection reusable")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("reset server join: " + e.message) }
                    }
                    testing.equal(observed.errors[0], "", "reset server error")
                    testing.equal(nethttp.h2_pool_count(), 0, "reset pool cleaned")
                    testing.equal(nethttp.h2_active_readers(), 0, "reset readers joined")
                }
                Result.error(problem: e) => { testing.fail("reset server spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_concurrent_goaway_last_stream() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("goaway mux listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = MuxObserved(accepts: [0], streams: [], paths: [], errors: [""])
            let server_task = function () -> integer {
                let mutable turn = 0
                while turn < 2 {
                    when mux_accept(listener, observed) is {
                        Result.ok(value: stream) => {
                            if mux_read_preface(stream) then {
                                let _ = mux_write_frame(stream, 4, 0, 0, bytes.new())
                                let mutable hpack_ctx = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
                                if turn == 0 then {
                                    while observed.streams.length() < 2 {
                                        when mux_read_frame(stream) is {
                                            Result.ok(value: frame) => {
                                                if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                                    let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                                } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                                    let path = mux_decode_path(hpack_ctx, frame.payload)
                                                    observed.streams.push(frame.stream_id)
                                                    observed.paths.push(path)
                                                }
                                            }
                                            Result.error(problem: e) => {
                                                observed.errors[0] = "goaway read requests: " + e.message
                                                return 0
                                            }
                                        }
                                    }
                                    let mutable accepted_id = observed.streams[0]
                                    let mutable rejected_id = observed.streams[0]
                                    let mutable i = 0
                                    while i < observed.paths.length() {
                                        if observed.paths[i] == "/accepted" then { accepted_id = observed.streams[i] } else { rejected_id = observed.streams[i] }
                                        i += 1
                                    }
                                    let last_id = accepted_id
                                    let _ = mux_write_frame(stream, 7, 0, 0, nethttp.h2_goaway_payload(last_id, 0))
                                    let _ = mux_write_frame(stream, 1, 4, accepted_id, mux_status_block(200))
                                    let _ = mux_write_frame(stream, 0, 1, accepted_id, bytes.from_string("accepted"))
                                    let _ = network.stream_set_timeout(stream, 500)
                                    let mutable stop = false
                                    while not stop {
                                        when mux_read_frame(stream) is {
                                            Result.ok(value: frame) => {
                                                if frame.frame_type == 7 then { stop = true }
                                            }
                                            Result.error(problem: e) => { stop = true }
                                        }
                                    }
                                } else {
                                    // Second connection serves the follow-up after GOAWAY.
                                    let mutable saw_headers = false
                                    while not saw_headers {
                                        when mux_read_frame(stream) is {
                                            Result.ok(value: frame) => {
                                                if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                                    let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                                } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                                    let path = mux_decode_path(hpack_ctx, frame.payload)
                                                    if path == "/next" then {
                                                        saw_headers = true
                                                        let _ = mux_write_frame(stream, 1, 4, frame.stream_id, mux_status_block(200))
                                                        let _ = mux_write_frame(stream, 0, 1, frame.stream_id, bytes.from_string("next"))
                                                    }
                                                }
                                            }
                                            Result.error(problem: e) => {
                                                observed.errors[0] = "goaway second read: " + e.message
                                                saw_headers = true
                                            }
                                        }
                                    }
                                    threadx.sleep(time.milliseconds(30))
                                }
                                let _ = network.stream_close(stream)
                            } else {
                                observed.errors[0] = "missing preface turn " + string(turn)
                                let _ = network.stream_close(stream)
                            }
                        }
                        Result.error(problem: e) => {
                            observed.errors[0] = "goaway accept turn " + string(turn) + ": " + e.message
                            turn = 2
                        }
                    }
                    turn += 1
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: server_handle) => {
                    let client = mux_make_client()
                    let url = "http://127.0.0.1:" + string(port)
                    let mutable accepted_ok = [false]
                    let mutable rejected_err = [""]
                    let accepted_task = function () -> integer {
                        when nethttp.client_get(client, url + "/accepted") is {
                            Result.ok(value: resp) => {
                                testing.equal(resp.status_code, 200, "accepted stream status")
                                let body = mux_body_text(resp.body)
                                if body == "accepted" then { accepted_ok[0] = true }
                            }
                            Result.error(problem: e) => { testing.fail("accepted request: " + e.message) }
                        }
                        return 0
                    }
                    let rejected_task = function () -> integer {
                        when nethttp.client_get(client, url + "/rejected") is {
                            Result.ok(value: resp) => { testing.fail("rejected stream unexpectedly succeeded") }
                            Result.error(problem: e) => {
                                rejected_err[0] = e.message
                                testing.is_true(strings.contains(e.message, "GOAWAY"), "rejected stream GOAWAY error")
                            }
                        }
                        return 0
                    }
                    let mutable ha: Option<ThreadHandle> = Option.none
                    let mutable hr: Option<ThreadHandle> = Option.none
                    when threadx.spawn(accepted_task) is {
                        Result.ok(value: h) => { ha = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("accepted spawn: " + e.message) }
                    }
                    let mutable waited_first = 0
                    while observed.streams.length() < 1 and waited_first < 200 {
                        threadx.sleep(time.milliseconds(2))
                        waited_first += 1
                    }
                    when threadx.spawn(rejected_task) is {
                        Result.ok(value: h) => { hr = Option.some(value: h) }
                        Result.error(problem: e) => { testing.fail("rejected spawn: " + e.message) }
                    }
                    when ha is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("accepted join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    when hr is {
                        Option.some(value: h) => {
                            when threadx.join(h) is {
                                Result.ok(value: _) => { }
                                Result.error(problem: e) => { testing.fail("rejected join: " + e.message) }
                            }
                        }
                        Option.none => { }
                    }
                    testing.is_true(accepted_ok[0], "GOAWAY accepted stream completed")
                    testing.is_true(rejected_err[0].length() > 0, "GOAWAY rejected stream got error")
                    testing.equal(nethttp.h2_pool_count(), 0, "GOAWAY connection was not pooled")
                    when nethttp.client_get(client, url + "/next") is {
                        Result.ok(value: resp) => {
                            testing.equal(resp.status_code, 200, "post GOAWAY next status")
                            testing.equal(mux_body_text(resp.body), "next", "post GOAWAY next body")
                        }
                        Result.error(problem: e) => { testing.fail("post GOAWAY next: " + e.message) }
                    }
                    testing.equal(observed.accepts[0], 2, "GOAWAY caused a fresh connection for the next request")
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("goaway server join: " + e.message) }
                    }
                    testing.equal(observed.errors[0], "", "goaway server error")
                    testing.equal(nethttp.h2_pool_count(), 0, "goaway pool cleaned")
                    testing.equal(nethttp.h2_active_readers(), 0, "goaway readers joined")
                }
                Result.error(problem: e) => { testing.fail("goaway server spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_shutdown_cleanup_many_connections() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 16) is {
        Result.error(problem: e) => { testing.fail("cleanup listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable observed = MuxObserved(accepts: [0], streams: [], paths: [], errors: [""])
            let total = 175
            let server_task = function () -> integer {
                let mutable turn = 0
                while turn < total {
                    when mux_accept(listener, observed) is {
                        Result.ok(value: stream) => {
                            if mux_read_preface(stream) then {
                                let _ = mux_write_frame(stream, 4, 0, 0, bytes.new())
                                let mutable hpack_ctx = NethttpHpackContext(dynamic: [], dynamic_size: 0, max_size: 4096, allowed_max_size: 4096)
                                let mutable got_request = false
                                while not got_request {
                                    when mux_read_frame(stream) is {
                                        Result.ok(value: frame) => {
                                            if frame.frame_type == 4 and (frame.flags & 1) == 0 then {
                                                let _ = mux_write_frame(stream, 4, 1, 0, bytes.new())
                                            } else if frame.frame_type == 1 and (frame.flags & 4) != 0 then {
                                                got_request = true
                                                let _ = mux_write_frame(stream, 1, 4, frame.stream_id, mux_status_block(200))
                                                let _ = mux_write_frame(stream, 0, 1, frame.stream_id, bytes.from_string("ok"))
                                            }
                                        }
                                        Result.error(problem: e) => {
                                            observed.errors[0] = "cleanup read turn " + string(turn) + ": " + e.message
                                            got_request = true
                                        }
                                    }
                                }
                                let _ = network.stream_set_timeout(stream, 1000)
                                let mutable stop = false
                                while not stop {
                                    when mux_read_frame(stream) is {
                                        Result.ok(value: frame) => {
                                            if frame.frame_type == 7 then { stop = true }
                                        }
                                        Result.error(problem: e) => { stop = true }
                                    }
                                }
                            } else {
                                observed.errors[0] = "cleanup missing preface turn " + string(turn)
                            }
                            let _ = network.stream_close(stream)
                        }
                        Result.error(problem: e) => {
                            observed.errors[0] = "cleanup accept turn " + string(turn) + ": " + e.message
                            turn = total
                        }
                    }
                    turn += 1
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.ok(value: server_handle) => {
                    let client = mux_make_client()
                    let url = "http://127.0.0.1:" + string(port)
                    let mutable i = 0
                    while i < total {
                        when nethttp.new_request("GET", url + "/c" + string(i), bytes.new()) is {
                            Result.ok(value: base_req) => {
                                let mutable req = base_req
                                req.close = true
                                when nethttp.client_do(client, req) is {
                                    Result.ok(value: resp) => {
                                        testing.equal(resp.status_code, 200, "cleanup status " + string(i))
                                        testing.equal(mux_body_text(resp.body), "ok", "cleanup body " + string(i))
                                    }
                                    Result.error(problem: e) => { testing.fail("cleanup request " + string(i) + ": " + e.message) }
                                }
                            }
                            Result.error(problem: e) => { testing.fail("cleanup new request: " + e.message) }
                        }
                        i += 1
                    }
                    nethttp.client_close_idle_connections(client)
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("cleanup server join: " + e.message) }
                    }
                    testing.equal(observed.errors[0], "", "cleanup server error")
                    testing.equal(observed.accepts[0], total, "cleanup opened one connection per close request")
                    testing.equal(nethttp.h2_pool_count(), 0, "cleanup pool empty")
                    testing.equal(nethttp.h2_active_readers(), 0, "cleanup all reader threads joined")
                }
                Result.error(problem: e) => { testing.fail("cleanup server spawn: " + e.message) }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_h2_server_concurrent_streams() {
    let mutable calls = [0]
    let mutable handler_done: [string] = []
    let handler = NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        calls[0] += 1
        if req.url.path == "/slow" then {
            threadx.sleep(time.milliseconds(300))
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "slow")
            handler_done.push("slow")
            return
        }
        if req.url.path == "/fast" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "fast")
            handler_done.push("fast")
            return
        }
        if req.url.path == "/echo" then {
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write(writer, req.body)
            handler_done.push("echo")
            return
        }
        nethttp.not_found(writer, req)
    })
    let mutable server = nethttptest.new_unstarted_server(handler)
    server.enable_http2 = true
    nethttptest.server_start(server)
    let client = nethttptest.server_client(server)
    let mutable client_order: [string] = []
    let slow_task = function () -> integer {
        when nethttp.client_get(client, server.url + "/slow") is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "server slow status")
                testing.equal(mux_body_text(resp.body), "slow", "server slow body")
                client_order.push("slow")
            }
            Result.error(problem: e) => { testing.fail("server slow request: " + e.message) }
        }
        return 0
    }
    let fast_task = function () -> integer {
        when nethttp.client_get(client, server.url + "/fast") is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "server fast status")
                testing.equal(mux_body_text(resp.body), "fast", "server fast body")
                client_order.push("fast")
            }
            Result.error(problem: e) => { testing.fail("server fast request: " + e.message) }
        }
        return 0
    }
    let mutable hs: Option<ThreadHandle> = Option.none
    let mutable hf: Option<ThreadHandle> = Option.none
    when threadx.spawn(slow_task) is {
        Result.ok(value: h) => { hs = Option.some(value: h) }
        Result.error(problem: e) => { testing.fail("server slow spawn: " + e.message) }
    }
    when threadx.spawn(fast_task) is {
        Result.ok(value: h) => { hf = Option.some(value: h) }
        Result.error(problem: e) => { testing.fail("server fast spawn: " + e.message) }
    }
    when hs is {
        Option.some(value: h) => {
            when threadx.join(h) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("server slow join: " + e.message) }
            }
        }
        Option.none => { }
    }
    when hf is {
        Option.some(value: h) => {
            when threadx.join(h) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("server fast join: " + e.message) }
            }
        }
        Option.none => { }
    }
    testing.equal(client_order.length(), 2, "server concurrent both requests completed")
    if client_order.length() >= 2 then {
        testing.equal(client_order[0], "fast", "server fast handler finished before slow handler on one connection")
    }
    testing.equal(handler_done.length(), 2, "server dispatched both handlers")
    if handler_done.length() >= 2 then {
        testing.equal(handler_done[0], "fast", "server handler execution interleaved")
    }
    // Concurrent large responses exercise server-side shared connection and per-stream windows.
    let payload = bytes.new()
    let mutable i = 0
    while i < 120000 {
        bytes.append(payload, 97 + (i % 26))
        i += 1
    }
    let echo_task = function (path: string) -> integer {
        when nethttp.client_post(client, server.url + path, "application/octet-stream", payload) is {
            Result.ok(value: resp) => {
                testing.equal(resp.status_code, 200, "server echo status " + path)
                testing.equal(bytes.length(resp.body), 120000, "server echo length " + path)
            }
            Result.error(problem: e) => { testing.fail("server echo " + path + ": " + e.message) }
        }
        return 0
    }
    let mutable he1: Option<ThreadHandle> = Option.none
    let mutable he2: Option<ThreadHandle> = Option.none
    when threadx.spawn(function () -> integer { return echo_task("/echo?a=1") }) is {
        Result.ok(value: h) => { he1 = Option.some(value: h) }
        Result.error(problem: e) => { testing.fail("server echo spawn 1: " + e.message) }
    }
    when threadx.spawn(function () -> integer { return echo_task("/echo?a=2") }) is {
        Result.ok(value: h) => { he2 = Option.some(value: h) }
        Result.error(problem: e) => { testing.fail("server echo spawn 2: " + e.message) }
    }
    when he1 is {
        Option.some(value: h) => {
            when threadx.join(h) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("server echo join 1: " + e.message) }
            }
        }
        Option.none => { }
    }
    when he2 is {
        Option.some(value: h) => {
            when threadx.join(h) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("server echo join 2: " + e.message) }
            }
        }
        Option.none => { }
    }
    testing.equal(server.connections, 1, "server reused one HTTP/2 connection for all concurrent requests")
    testing.equal(calls[0], 4, "server handled four concurrent streams")
    nethttp.client_close_idle_connections(client)
    testing.equal(nethttp.h2_active_readers(), 0, "server test client readers joined")
    nethttptest.server_close(server)
}

function main() {
    test_h2_concurrent_slow_fast_interleave()
    test_h2_multiplexed_send_flow_control()
    test_h2_stream_reset_and_pool_reuse()
    test_h2_concurrent_goaway_last_stream()
    test_h2_shutdown_cleanup_many_connections()
    test_h2_server_concurrent_streams()
    print("nethttp_h2_mux_test ok")
}
