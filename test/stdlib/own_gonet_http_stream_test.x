import bytes
import errors
import nethttp
import network
import strings
import testing
import threadx
import time

function test_chunked_stream_reader() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.error(problem: e) => { testing.fail("accept: " + e.message) }
                    Result.ok(value: conn) => {
                        let head = bytes.from_string("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nTransfer-Encoding: chunked\r\nX-Stream: yes\r\n\r\n")
                        let _ = network.stream_write_all(conn.stream, head)
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("5\r\nhello\r\n"))
                        threadx.sleep(time.milliseconds(10))
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("6\r\n world\r\n"))
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("0\r\n\r\n"))
                        let _ = network.stream_close(conn.stream)
                    }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.error(problem: e) => { testing.fail("spawn server: " + e.message) }
                Result.ok(value: server_handle) => {
                    when network.tcp_connect(SocketAddress(ip: ip, port: port)) is {
                        Result.error(problem: e) => { testing.fail("connect: " + e.message) }
                        Result.ok(value: client_stream) => {
                            when nethttp.new_stream_response_reader(client_stream, Option.none) is {
                                Result.error(problem: e) => { testing.fail("reader: " + e.message) }
                                Result.ok(value: reader_value) => {
                                    let mutable reader = reader_value
                                    let result = nethttp.stream_response_result(reader)
                                    testing.equal(result.status_code, 200, "stream status")
                                    testing.equal(nethttp.header_get(result.header, "X-Stream"), "yes", "stream header")
                                    testing.equal(result.content_length, -1, "chunked length unknown")
                                    let mutable collected = bytes.new()
                                    let mutable done = false
                                    let mutable guard = 0
                                    while not done and guard < 20 {
                                        when nethttp.stream_response_read(reader, 64) is {
                                            Result.error(problem: e) => { testing.fail("stream read: " + e.message); done = true }
                                            Result.ok(value: chunk) => {
                                                if bytes.length(chunk) == 0 then {
                                                    done = true
                                                } else {
                                                    bytes.append_bytes(collected, chunk)
                                                }
                                            }
                                        }
                                        guard += 1
                                    }
                                    testing.is_true(guard < 20, "stream read terminated")
                                    when bytes.to_string(collected) is {
                                        Result.ok(value: text) => { testing.equal(text, "hello world", "stream body") }
                                        Result.error(problem: e) => { testing.fail("stream decode: " + e.message) }
                                    }
                                    nethttp.stream_response_close(reader)
                                }
                            }
                        }
                    }
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("server join: " + e.message) }
                    }
                }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_sse_reader() {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    when network.tcp_listen(SocketAddress(ip: ip, port: 0), 8) is {
        Result.error(problem: e) => { testing.fail("sse listen: " + e.message) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let server_task = function () -> integer {
                when network.tcp_accept(listener) is {
                    Result.error(problem: e) => { testing.fail("sse accept: " + e.message) }
                    Result.ok(value: conn) => {
                        let head = bytes.from_string("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\n\r\n")
                        let _ = network.stream_write_all(conn.stream, head)
                        let _ = network.stream_write_all(conn.stream, bytes.from_string(": keepalive comment\n\n"))
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("event: message\nid: 1\ndata: first line\ndata: second line\n\n"))
                        threadx.sleep(time.milliseconds(5))
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("retry: 2500\nevent: ping\ndata: pong\n\n"))
                        let _ = network.stream_write_all(conn.stream, bytes.from_string("data: last\n\n"))
                        let _ = network.stream_close(conn.stream)
                    }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.error(problem: e) => { testing.fail("sse spawn: " + e.message) }
                Result.ok(value: server_handle) => {
                    when network.tcp_connect(SocketAddress(ip: ip, port: port)) is {
                        Result.error(problem: e) => { testing.fail("sse connect: " + e.message) }
                        Result.ok(value: client_stream) => {
                            when nethttp.new_stream_response_reader(client_stream, Option.none) is {
                                Result.error(problem: e) => { testing.fail("sse reader: " + e.message) }
                                Result.ok(value: reader_value) => {
                                    let reader = reader_value
                                    let mutable sse = nethttp.new_sse_reader_for(reader)
                                    let first = nethttp.sse_next(sse)
                                    when first is {
                                        Result.ok(value: maybe_event) => {
                                            when maybe_event is {
                                                Option.some(value: event) => {
                                                    testing.equal(event.event_type, "message", "sse event type")
                                                    testing.equal(event.data, "first line\nsecond line", "sse multiline data")
                                                    testing.equal(event.id, "1", "sse id")
                                                    testing.equal(sse.last_id, "1", "sse last id")
                                                }
                                                Option.none => { testing.fail("missing first sse event") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("sse read1: " + e.message) }
                                    }
                                    let second = nethttp.sse_next(sse)
                                    when second is {
                                        Result.ok(value: maybe_event) => {
                                            when maybe_event is {
                                                Option.some(value: event) => {
                                                    testing.equal(event.event_type, "ping", "sse ping type")
                                                    testing.equal(event.data, "pong", "sse ping data")
                                                    testing.is_true(event.has_retry, "sse has retry")
                                                    testing.equal(event.retry, 2500, "sse retry value")
                                                    testing.equal(sse.retry_ms, 2500, "sse stored retry")
                                                }
                                                Option.none => { testing.fail("missing second sse event") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("sse read2: " + e.message) }
                                    }
                                    let third = nethttp.sse_next(sse)
                                    when third is {
                                        Result.ok(value: maybe_event) => {
                                            when maybe_event is {
                                                Option.some(value: event) => { testing.equal(event.data, "last", "sse last data") }
                                                Option.none => { testing.fail("missing third sse event") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("sse read3: " + e.message) }
                                    }
                                    let fourth = nethttp.sse_next(sse)
                                    when fourth is {
                                        Result.ok(value: maybe_event) => {
                                            when maybe_event is {
                                                Option.some(value: _) => { testing.fail("unexpected extra sse event") }
                                                Option.none => { testing.is_true(sse.closed, "sse closed at EOF") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("sse read4: " + e.message) }
                                    }
                                    nethttp.sse_close(sse)
                                }
                            }
                        }
                    }
                    when threadx.join(server_handle) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("sse join: " + e.message) }
                    }
                }
            }
            let _ = network.listener_close(listener)
        }
    }
}

function test_sse_format() {
    let event = NethttpSseEvent(event_type: "update", data: "line1\nline2", id: "7", retry: 1000, has_retry: true)
    let text = nethttp.sse_format_event(event)
    testing.equal(text, "event: update\nid: 7\nretry: 1000\ndata: line1\ndata: line2\n\n", "sse format")
}

function main() {
    test_chunked_stream_reader()
    test_sse_reader()
    test_sse_format()
    print("own_gonet_http_stream_test ok")
}
