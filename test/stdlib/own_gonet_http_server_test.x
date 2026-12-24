import bytes
import context
import nethttp
import nethttptest
import network
import strings
import testing
import threadx
import time

function concurrent_handler() -> NethttpHandler {
    return NethttpHandler(serve: function (writer: NethttpResponseWriter, req: NethttpRequest) -> unit {
        if req.url.path == "/slow" then {
            threadx.sleep(time.milliseconds(250))
            let _ = nethttp.response_writer_set_header(writer, "Content-Type", "text/plain")
            nethttp.response_writer_write_header(writer, 200)
            let _ = nethttp.response_writer_write_string(writer, "slow-done")
            return
        }
        nethttp.response_writer_write_header(writer, 200)
        let ctx = nethttp.request_context(req)
        let mutable local_text = "none"
        when context.value(ctx, nethttp.local_addr_context_key()) is {
            Option.some(value: entry) => { local_text = entry.text }
            Option.none => {}
        }
        let _ = nethttp.response_writer_write_string(writer, "fast:" + local_text)
    })
}

function test_concurrent_requests() {
    let listener_result = nethttp.listen_tcp("127.0.0.1:0")
    let mutable listener = TcpListener(handle: 0, address: SocketAddress(ip: IpAddress(text: "127.0.0.1", family: IpFamily.ipv4), port: 0))
    when listener_result is {
        Result.error(problem: e) => { testing.fail("listen_tcp: " + e.message); return }
        Result.ok(value: l) => { listener = l }
    }
    let port = network.listener_address(listener).port
    testing.is_true(port > 0, "ephemeral port assigned")
    let mutable server = nethttp.new_server()
    server.handler = Option.some(value: concurrent_handler())
    let serve_task = function () -> integer {
        let result = nethttp.server_serve(server, listener)
        return 0
    }
    when threadx.spawn(serve_task) is {
        Result.error(problem: e) => { testing.fail("spawn serve: " + e.message); return }
        Result.ok(value: serve_handle) => {
            let mutable ready = false
            let mutable tries = 0
            while not ready and tries < 50 {
                when network.tcp_connect(SocketAddress(ip: IpAddress(text: "127.0.0.1", family: IpFamily.ipv4), port: port)) is {
                    Result.ok(value: probe) => {
                        ready = true
                        let _ = network.stream_close(probe)
                    }
                    Result.error(problem: _) => { threadx.sleep(time.milliseconds(10)); tries += 1 }
                }
            }
            testing.is_true(ready, "server accepting connections")
            let base_url = "http://127.0.0.1:" + string(port)
            let client = nethttp.default_client()
            let start_ns = _runtime_time_monotonic_ns()
            let slow_task = function () -> integer {
                let result = nethttp.client_get(client, base_url + "/slow")
                when result is {
                    Result.ok(value: resp) => {
                        when bytes.to_string(resp.body) is {
                            Result.ok(value: text) => {
                                if text != "slow-done" then { testing.fail("slow body mismatch: " + text) }
                            }
                            Result.error(problem: e) => { testing.fail(e.message) }
                        }
                    }
                    Result.error(problem: e) => { testing.fail("slow request: " + e.message) }
                }
                return 0
            }
            when threadx.spawn(slow_task) is {
                Result.error(problem: e) => { testing.fail("spawn slow: " + e.message) }
                Result.ok(value: slow_handle) => {
                    threadx.sleep(time.milliseconds(40))
                    when nethttp.client_get(client, base_url + "/fast") is {
                        Result.error(problem: e) => { testing.fail("fast request: " + e.message) }
                        Result.ok(value: resp) => {
                            let elapsed_ms = (_runtime_time_monotonic_ns() - start_ns) / 1000000
                            testing.equal(resp.status_code, 200, "fast status")
                            testing.is_true(elapsed_ms < 200, "fast request should not wait for slow request")
                            when bytes.to_string(resp.body) is {
                                Result.ok(value: text) => {
                                    testing.is_true(strings.starts_with(text, "fast:127.0.0.1:"), "local address context value")
                                    testing.is_false(strings.contains(text, "127.0.0.1:0"), "local address has bound port")
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                    }
                    when threadx.join(slow_handle) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("join slow: " + e.message) }
                    }
                }
            }
            let _ = nethttp.server_close(server)
            when threadx.join(serve_handle) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("join serve: " + e.message) }
            }
        }
    }
}

function test_nethttptest_concurrent() {
    let handler = concurrent_handler()
    let mutable server = nethttptest.new_server(handler)
    let client = nethttptest.server_client(server)
    let start_ns = _runtime_time_monotonic_ns()
    let slow_task = function () -> integer {
        when nethttp.client_get(client, server.url + "/slow") is {
            Result.ok(value: resp) => {
                when bytes.to_string(resp.body) is {
                    Result.ok(value: text) => {
                        if text != "slow-done" then { testing.fail("httptest slow body mismatch: " + text) }
                    }
                    Result.error(problem: e) => { testing.fail(e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail("httptest slow: " + e.message) }
        }
        return 0
    }
    when threadx.spawn(slow_task) is {
        Result.error(problem: e) => { testing.fail("httptest spawn: " + e.message) }
        Result.ok(value: slow_handle) => {
            threadx.sleep(time.milliseconds(40))
            when nethttp.client_get(client, server.url + "/fast") is {
                Result.error(problem: e) => { testing.fail("httptest fast: " + e.message) }
                Result.ok(value: resp) => {
                    let elapsed_ms = (_runtime_time_monotonic_ns() - start_ns) / 1000000
                    testing.equal(resp.status_code, 200, "httptest fast status")
                    testing.is_true(elapsed_ms < 200, "httptest fast request concurrent with slow")
                }
            }
            when threadx.join(slow_handle) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("httptest join slow: " + e.message) }
            }
        }
    }
    nethttptest.server_close(server)
}

function main() {
    test_concurrent_requests()
    test_nethttptest_concurrent()
    print("own_gonet_http_server_test ok")
}
