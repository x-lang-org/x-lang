import bytes
import errors
import network
import testing

function sleep_ms(ms: integer) {
    _runtime_time_sleep_ns(ms * 1000000)
}

function main() {
    let loopback = IpAddress(text: "127.0.0.1", family: IpFamily.ipv4)
    let addr_result = network.socket_address(loopback, 0)
    let mutable addr = SocketAddress(ip: loopback, port: 0)
    when addr_result is {
        Result.ok(value: v) => { addr = v }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let listener_result = network.tcp_listen(addr, 4)
    when listener_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: listener) => {
            let local = network.listener_address(listener)
            let conn_result = network.tcp_connect(local)
            when conn_result is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: client) => {
                    let accepted = network.tcp_accept(listener)
                    when accepted is {
                        Result.error(problem: e) => { testing.fail(e.message) }
                        Result.ok(value: server_conn) => {
                            let srv = server_conn.stream
                            // A reader blocked in another thread must be woken
                            // by stream_close on the same handle.
                            let read_handle = _runtime_thread_spawn(function() -> integer {
                                let r = network.stream_read(srv, 16)
                                when r is {
                                    Result.ok(value: _) => { return 0 }
                                    Result.error(problem: e) => { return 1 }
                                }
                                return 2
                            })
                            sleep_ms(100)
                            let closed = network.stream_close(srv)
                            testing.is_true(errors.is_ok(closed), "close returns ok")
                            let (jstatus, jpayload) = _runtime_thread_join(read_handle)
                            testing.equal(jstatus, 0, "join ok")
                            testing.equal(jpayload, 1, "blocked read interrupted by close")
                            // A failed read after close reports invalid_state.
                            let after = network.stream_read(srv, 4)
                            testing.is_true(errors.is_kind(after, ErrorKind.invalid_state) or errors.is_kind(after, ErrorKind.io_failure), "read after close is an error")
                            // shutdown(write) lets the peer observe EOF after
                            // draining the bytes written first.
                            let c2_res = network.tcp_connect(local)
                            let mutable c2 = client
                            when c2_res is {
                                Result.ok(value: s3) => { c2 = s3 }
                                Result.error(problem: e) => { testing.fail("connect2: " + e.message) }
                            }
                            let accepted2 = network.tcp_accept(listener)
                            when accepted2 is {
                                Result.ok(value: conn2) => {
                                    let s2 = conn2.stream
                                    let w = network.stream_write_text(s2, "bye")
                                    let sh = network.stream_shutdown(s2, 1)
                                    testing.is_true(errors.is_ok(sh), "shutdown write ok")
                                    let got = network.stream_read(c2, 8)
                                    when got is {
                                        Result.ok(value: data) => {
                                            let decoded = bytes.to_string(data)
                                            when decoded is {
                                                Result.ok(value: text) => { testing.equal(text, "bye", "peer saw shutdown write") }
                                                Result.error(problem: e) => { testing.fail("decode") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail("read2: " + e.message) }
                                    }
                                    network.stream_close(s2)
                                    network.stream_close(c2)
                                }
                                Result.error(problem: e) => { testing.fail("accept2: " + e.message) }
                            }
                            // listener close unblocks accept in another thread
                            let lhandle = _runtime_thread_spawn(function() -> integer {
                                let a = network.tcp_accept(listener)
                                when a is {
                                    Result.ok(value: _) => { return 0 }
                                    Result.error(problem: _) => { return 1 }
                                }
                            })
                            sleep_ms(100)
                            let lc = network.listener_close(listener)
                            let (ls, lp) = _runtime_thread_join(lhandle)
                            testing.equal(lp, 1, "blocked accept interrupted by listener close")
                            testing.is_true(errors.is_kind(network.tcp_accept(listener), ErrorKind.invalid_state), "accept after close invalid_state")
                            testing.is_true(errors.is_ok(lc), "listener close ok")
                        }
                    }
                }
            }
        }
    }
    print("own_sysnet_net_test ok")
}
