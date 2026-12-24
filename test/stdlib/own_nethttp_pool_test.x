import bytes
import context
import http
import nethttp
import network
import parse
import strings
import testing
import threadx
import time

record PoolTestState {
    accepts: [integer],
    requests: [integer],
    stop: [boolean],
}

function pool_read_head(stream: TcpStream, pending: Bytes) -> Option<Bytes> {
    let delimiter = bytes.from_string("\r\n\r\n")
    while true {
        when bytes.find(pending, delimiter) is {
            Option.some(value: index) => {
                let head = bytes.slice(pending, 0, index + 4)
                let rest = bytes.slice(pending, index + 4, bytes.length(pending))
                bytes.clear(pending)
                bytes.append_bytes(pending, rest)
                return Option.some(value: head)
            }
            Option.none => { }
        }
        when network.stream_read(stream, 4096) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then { return Option.none }
                bytes.append_bytes(pending, chunk)
            }
            Result.error(problem: e) => { return Option.none }
        }
    }
    return Option.none
}

function pool_read_body(stream: TcpStream, pending: Bytes, needed: integer) -> Option<Bytes> {
    while bytes.length(pending) < needed {
        when network.stream_read(stream, 4096) is {
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then { return Option.none }
                bytes.append_bytes(pending, chunk)
            }
            Result.error(problem: e) => { return Option.none }
        }
    }
    let body = bytes.slice(pending, 0, needed)
    let rest = bytes.slice(pending, needed, bytes.length(pending))
    bytes.clear(pending)
    bytes.append_bytes(pending, rest)
    return Option.some(value: body)
}

function pool_head_text(head: Bytes) -> string {
    let mutable text = ""
    when bytes.to_string(head) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { }
    }
    return text
}

function pool_request_parts(head_text: string) -> (string, string) {
    let mutable method = ""
    let mutable target = ""
    let end = strings.find(head_text, "\r\n")
    when end is {
        Option.some(value: pos) => {
            let first = head_text[from 0 until pos]
            let parts = strings.split(first, " ")
            if parts.length() >= 2 then {
                method = parts[0]
                target = parts[1]
            }
        }
        Option.none => { }
    }
    return (method, target)
}

function pool_content_length(head_text: string) -> integer {
    let mutable result = 0
    let lines = strings.split(head_text, "\r\n")
    let mutable i = 0
    while i < lines.length() {
        let line = lines[i]
        let lower = strings.to_ascii_lower(line)
        if strings.starts_with(lower, "content-length:") then {
            let value = strings.trim(line[from 15 until line.length()])
            when parse.integer(value) is {
                Result.ok(value: n) => { result = n }
                Result.error(problem: e) => { }
            }
        }
        i += 1
    }
    return result
}

function pool_response(cl: integer, extra_headers: string, body: string) -> Bytes {
    let out = bytes.new()
    bytes.append_string(out, "HTTP/1.1 200 OK\r\nContent-Length: " + string(cl) + "\r\n")
    if extra_headers.length() > 0 then {
        bytes.append_string(out, extra_headers)
    }
    bytes.append_string(out, "\r\n")
    bytes.append_string(out, body)
    return out
}

function pool_serve_conn(stream: TcpStream, mutable state: PoolTestState) {
    let pending = bytes.new()
    while true {
        let head_result = pool_read_head(stream, pending)
        let mutable head = bytes.new()
        let mutable have_head = false
        when head_result is {
            Option.some(value: h) => { head = h; have_head = true }
            Option.none => { }
        }
        if not have_head then { return }
        let head_text = pool_head_text(head)
        let (method, target) = pool_request_parts(head_text)
        let needed = pool_content_length(head_text)
        let mutable body = bytes.new()
        if needed > 0 then {
            let body_result = pool_read_body(stream, pending, needed)
            when body_result is {
                Option.some(value: b) => { body = b }
                Option.none => { return }
            }
        }
        state.requests[0] += 1
        let lower_head = strings.to_ascii_lower(head_text)
        let client_close = strings.contains(lower_head, "connection: close")
        let mutable close_after = false
        if target == "/chunked" then {
            let data = bytes.from_string("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nTrailer: X-End\r\n\r\n5\r\nhello\r\n0\r\nX-End: done\r\n\r\n")
            let _ = network.stream_write_all(stream, data)
        } else if target == "/echo" then {
            let mutable body_text = ""
            when bytes.to_string(body) is {
                Result.ok(value: t) => { body_text = t }
                Result.error(problem: e) => { }
            }
            let reply = "echo:" + body_text
            let _ = network.stream_write_all(stream, pool_response(reply.length(), "", reply))
        } else if target == "/nocontent" then {
            let _ = network.stream_write_all(stream, bytes.from_string("HTTP/1.1 204 No Content\r\n\r\n"))
        } else if target == "/head" then {
            if strings.to_ascii_upper(method) == "HEAD" then {
                let _ = network.stream_write_all(stream, bytes.from_string("HTTP/1.1 200 OK\r\nContent-Length: 123\r\n\r\n"))
            } else {
                let _ = network.stream_write_all(stream, pool_response(5, "", "hello"))
            }
        } else if target == "/close" then {
            let _ = network.stream_write_all(stream, pool_response(5, "Connection: close\r\n", "close"))
            close_after = true
        } else if target == "/thenclose" then {
            let _ = network.stream_write_all(stream, pool_response(9, "", "thenclose"))
            threadx.sleep(time.milliseconds(30))
            close_after = true
        } else if target == "/truncate" then {
            let _ = network.stream_write_all(stream, bytes.from_string("HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nshort"))
            close_after = true
        } else {
            let _ = network.stream_write_all(stream, pool_response(target.length(), "", target))
        }
        if close_after or client_close then { return }
    }
}

function pool_start_server(state: PoolTestState) -> Result<(TcpListener, integer), Error> {
    let ip = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let listened = network.tcp_listen(SocketAddress(ip: ip, port: 0), 16)
    when listened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: listener) => {
            let port = network.listener_address(listener).port
            let mutable shared_state = state
            let server_task = function () -> integer {
                while not shared_state.stop[0] {
                    when network.tcp_accept(listener) is {
                        Result.ok(value: conn) => {
                            shared_state.accepts[0] += 1
                            pool_serve_conn(conn.stream, shared_state)
                            let _ = network.stream_close(conn.stream)
                        }
                        Result.error(problem: e) => {
                            if shared_state.stop[0] then { return 0 }
                            threadx.yield()
                        }
                    }
                }
                return 0
            }
            when threadx.spawn(server_task) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: handle) => {
                    let _ = threadx.detach(handle)
                }
            }
            return Result.ok(value: (listener, port))
        }
    }
    return Result.error(problem: nethttp_invalid("pool server listen failed"))
}

function pool_stop_server(listener: TcpListener, mutable state: PoolTestState) {
    state.stop[0] = true
    let _ = network.listener_close(listener)
    threadx.sleep(time.milliseconds(10))
}

function pool_client_for(transport: NethttpTransport) -> NethttpClient {
    return NethttpClient(
        transport: Option.some(value: nethttp.transport_round_tripper(transport)),
        check_redirect: Option.none,
        jar: Option.none,
        timeout: Duration(nanoseconds: 0))
}

function pool_body_text(resp: NethttpResponse) -> string {
    let mutable text = ""
    when bytes.to_string(resp.body) is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail("body decode: " + e.message) }
    }
    return text
}

function test_pool_reuse_basic() {
    let mutable state = PoolTestState(accepts: [0], requests: [0], stop: [false])
    when pool_start_server(state) is {
        Result.error(problem: e) => { testing.fail("start: " + e.message) }
        Result.ok(value: pair) => {
            let (listener, port) = pair
            let base = "http://127.0.0.1:" + string(port)
            let transport = nethttp.new_transport()
            let client = pool_client_for(transport)
            when nethttp.client_get(client, base + "/one") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/one", "one body") }
                Result.error(problem: e) => { testing.fail("one: " + e.message) }
            }
            when nethttp.client_get(client, base + "/chunked") is {
                Result.ok(value: r) => {
                    testing.equal(r.status_code, 200, "chunked status")
                    testing.equal(pool_body_text(r), "hello", "chunked body")
                }
                Result.error(problem: e) => { testing.fail("chunked: " + e.message) }
            }
            when nethttp.client_post(client, base + "/echo", "text/plain", bytes.from_string("payload-123")) is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "echo:payload-123", "echo body") }
                Result.error(problem: e) => { testing.fail("echo: " + e.message) }
            }
            when nethttp.client_get(client, base + "/nocontent") is {
                Result.ok(value: r) => {
                    testing.equal(r.status_code, 204, "nocontent status")
                    testing.equal(bytes.length(r.body), 0, "nocontent body")
                }
                Result.error(problem: e) => { testing.fail("nocontent: " + e.message) }
            }
            when nethttp.client_head(client, base + "/head") is {
                Result.ok(value: r) => {
                    testing.equal(r.status_code, 200, "head status")
                    testing.equal(r.content_length, 123, "head content length")
                    testing.equal(bytes.length(r.body), 0, "head body")
                }
                Result.error(problem: e) => { testing.fail("head: " + e.message) }
            }
            when nethttp.client_get(client, base + "/again") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/again", "again body") }
                Result.error(problem: e) => { testing.fail("again: " + e.message) }
            }
            testing.equal(state.accepts[0], 1, "one connection reused across requests")
            testing.equal(state.requests[0], 6, "six requests served")
            nethttp.client_close_idle_connections(client)
            when nethttp.client_get(client, base + "/after") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/after", "after body") }
                Result.error(problem: e) => { testing.fail("after: " + e.message) }
            }
            testing.equal(state.accepts[0], 2, "close idle forces a new connection")
            nethttp.client_close_idle_connections(client)
            pool_stop_server(listener, state)
        }
    }
}

function test_pool_connection_close() {
    let mutable state = PoolTestState(accepts: [0], requests: [0], stop: [false])
    when pool_start_server(state) is {
        Result.error(problem: e) => { testing.fail("start: " + e.message) }
        Result.ok(value: pair) => {
            let (listener, port) = pair
            let base = "http://127.0.0.1:" + string(port)
            let transport = nethttp.new_transport()
            let client = pool_client_for(transport)
            when nethttp.client_get(client, base + "/one") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/one", "first") }
                Result.error(problem: e) => { testing.fail("first: " + e.message) }
            }
            when nethttp.client_get(client, base + "/close") is {
                Result.ok(value: r) => {
                    testing.is_true(r.close, "close flag set")
                    testing.equal(pool_body_text(r), "close", "close body")
                }
                Result.error(problem: e) => { testing.fail("close: " + e.message) }
            }
            testing.equal(state.accepts[0], 1, "close response reused existing connection")
            when nethttp.client_get(client, base + "/one") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/one", "after close") }
                Result.error(problem: e) => { testing.fail("after close: " + e.message) }
            }
            testing.equal(state.accepts[0], 2, "connection not reused after Connection: close")
            let made = nethttp.new_request("GET", base + "/one", bytes.new())
            when made is {
                Result.ok(value: base_req) => {
                    let mutable req = base_req
                    req.close = true
                    when nethttp.client_do(client, req) is {
                        Result.ok(value: r) => { testing.equal(r.status_code, 200, "request close status") }
                        Result.error(problem: e) => { testing.fail("request close: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("new request: " + e.message) }
            }
            when nethttp.client_get(client, base + "/final") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/final", "final") }
                Result.error(problem: e) => { testing.fail("final: " + e.message) }
            }
            testing.equal(state.accepts[0], 3, "request close header forces new connection")
            nethttp.client_close_idle_connections(client)
            pool_stop_server(listener, state)
        }
    }
}

function test_pool_stale_connection_retry() {
    let mutable state = PoolTestState(accepts: [0], requests: [0], stop: [false])
    when pool_start_server(state) is {
        Result.error(problem: e) => { testing.fail("start: " + e.message) }
        Result.ok(value: pair) => {
            let (listener, port) = pair
            let base = "http://127.0.0.1:" + string(port)
            let transport = nethttp.new_transport()
            let client = pool_client_for(transport)
            when nethttp.client_get(client, base + "/thenclose") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "thenclose", "thenclose body") }
                Result.error(problem: e) => { testing.fail("thenclose: " + e.message) }
            }
            threadx.sleep(time.milliseconds(80))
            when nethttp.client_get(client, base + "/retry") is {
                Result.ok(value: r) => {
                    testing.equal(r.status_code, 200, "retry status")
                    testing.equal(pool_body_text(r), "/retry", "retry body")
                }
                Result.error(problem: e) => { testing.fail("retry: " + e.message) }
            }
            testing.equal(state.accepts[0], 2, "stale reused connection retried on a fresh connection")
            nethttp.client_close_idle_connections(client)
            pool_stop_server(listener, state)
        }
    }
}

function test_pool_disable_keep_alives() {
    let mutable state = PoolTestState(accepts: [0], requests: [0], stop: [false])
    when pool_start_server(state) is {
        Result.error(problem: e) => { testing.fail("start: " + e.message) }
        Result.ok(value: pair) => {
            let (listener, port) = pair
            let base = "http://127.0.0.1:" + string(port)
            let mutable transport = nethttp.new_transport()
            transport.disable_keep_alives = true
            let client = pool_client_for(transport)
            when nethttp.client_get(client, base + "/one") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/one", "disabled one") }
                Result.error(problem: e) => { testing.fail("disabled one: " + e.message) }
            }
            when nethttp.client_get(client, base + "/two") is {
                Result.ok(value: r) => { testing.equal(pool_body_text(r), "/two", "disabled two") }
                Result.error(problem: e) => { testing.fail("disabled two: " + e.message) }
            }
            testing.equal(state.accepts[0], 2, "disable_keep_alives opens a connection per request")
            nethttp.client_close_idle_connections(client)
            pool_stop_server(listener, state)
        }
    }
}

function test_pool_truncated_response_error() {
    let mutable state = PoolTestState(accepts: [0], requests: [0], stop: [false])
    when pool_start_server(state) is {
        Result.error(problem: e) => { testing.fail("start: " + e.message) }
        Result.ok(value: pair) => {
            let (listener, port) = pair
            let base = "http://127.0.0.1:" + string(port)
            let transport = nethttp.new_transport()
            let client = pool_client_for(transport)
            when nethttp.client_get(client, base + "/truncate") is {
                Result.ok(value: r) => { testing.fail("expected truncated response error") }
                Result.error(problem: e) => {
                    testing.is_true(e.message.length() > 0, "truncated response error message")
                }
            }
            nethttp.client_close_idle_connections(client)
            pool_stop_server(listener, state)
        }
    }
}

function main() {
    test_pool_reuse_basic()
    test_pool_connection_close()
    test_pool_stale_connection_retry()
    test_pool_disable_keep_alives()
    test_pool_truncated_response_error()
    print("own_nethttp_pool_test ok")
}
