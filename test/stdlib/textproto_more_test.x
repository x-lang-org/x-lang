import bytes
import net
import testing
import textproto

function main() {
    when net.listen("tcp4", "127.0.0.1:0") is {
        Result.error(problem: e) => { testing.fail("listen: " + e.message) }
        Result.ok(value: listener_value) => {
            let mutable listener = listener_value
            let addr = net.tcp_listener_addr(listener)
            let endpoint = "127.0.0.1:" + string(addr.port)
            let dialed = textproto.dial("tcp4", endpoint)
            when dialed is {
                Result.error(problem: e) => { testing.fail("dial: " + e.message) }
                Result.ok(value: conn_value) => {
                    let mutable conn = conn_value
                    let accepted = net.tcp_listener_accept(listener)
                    when accepted is {
                        Result.error(problem: e) => { testing.fail("accept: " + e.message) }
                        Result.ok(value: server_value) => {
                            let mutable server = server_value
                            let greeting = bytes.from_string("220 ready\r\n")
                            when net.tcp_conn_write(server, greeting) is {
                                Result.error(problem: e) => { testing.fail("server write: " + e.message) }
                                Result.ok(value: _) => { }
                            }
                            let line = textproto.conn_read_line(conn)
                            when line is {
                                Result.error(problem: e) => { testing.fail("read line: " + e.message) }
                                Result.ok(value: got) => {
                                    when got is {
                                        Option.none => { testing.fail("unexpected eof") }
                                        Option.some(value: text) => { testing.equal(text, "220 ready", "dial read") }
                                    }
                                }
                            }
                            let sent = textproto.conn_printf_line(conn, "HELO test")
                            let mutable sent_ok = false
                            when sent is {
                                Result.ok(value: _) => { sent_ok = true }
                                Result.error(problem: _) => { }
                            }
                            testing.is_true(sent_ok, "printf line")
                            let received = net.tcp_conn_read(server, 64)
                            when received is {
                                Result.error(problem: e) => { testing.fail("server read: " + e.message) }
                                Result.ok(value: data) => {
                                    when bytes.to_string(data) is {
                                        Result.ok(value: text) => { testing.equal(text, "HELO test\r\n", "dial write") }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                            }
                            textproto.conn_close(conn)
                            net.tcp_conn_close(server)
                        }
                    }
                }
            }
            net.tcp_listener_close(listener)
        }
    }
    let bad = textproto.dial("tcp4", "127.0.0.1:1")
    let mutable bad_err = false
    when bad is {
        Result.error(problem: _) => { bad_err = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_err, "dial refusal")
    print("textproto more ok")
}
