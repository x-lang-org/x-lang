import bytes
import context
import errors
import filesystem
import net
import netconn
import netdns
import netfile
import netfinal
import netif
import netraw
import netunix
import network
import os
import path
import testing
import threadx
import time

function test_allow_control(network_name: string, address: string, raw: NetfinalRawConn) -> Result<unit, Error> {
    if raw.fd > 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "control received invalid fd"))
}

function test_reject_control(network_name: string, address: string, raw: NetfinalRawConn) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.permission_denied,
        message: "blocked by control"))
}

function test_reject_control_context(ctx: Context, network_name: string, address: string, raw: NetfinalRawConn) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.permission_denied,
        message: "blocked by control context"))
}

function test_always_cancel() -> boolean {
    return true
}

function test_check_fd(fd: integer) -> Result<unit, Error> {
    if fd > 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "invalid fd"))
}

function test_dummy_dial(network_name: string, address: string) -> Result<NetTCPConn, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "dummy dial"))
}

function test_expect_text(data: Bytes, expected: string, message: string) {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { testing.equal(text, expected, message) }
        Result.error(problem: e) => { testing.fail(message + ": " + e.message) }
    }
}

function test_pipe() {
    let (client, server) = netfinal.pipe()
    let mutable writer_ok = [false]
    let task = function () -> integer {
        when netfinal.pipe_conn_write(client, bytes.from_string("hello-pipe")) is {
            Result.ok(value: n) => {
                if n == 10 then { writer_ok[0] = true }
            }
            Result.error(problem: e) => { print("pipe writer error: " + e.message) }
        }
        return 0
    }
    when threadx.spawn(task) is {
        Result.ok(value: handle) => {
            when netfinal.pipe_conn_read(server, 64) is {
                Result.ok(value: data) => { test_expect_text(data, "hello-pipe", "pipe read text") }
                Result.error(problem: e) => { testing.fail("pipe read: " + e.message) }
            }
            when threadx.join(handle) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("pipe join: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("pipe spawn: " + e.message) }
    }
    testing.is_true(writer_ok[0], "pipe writer completed")

    let (a, b) = netfinal.pipe()
    testing.equal(netfinal.pipe_addr_network(netfinal.pipe_conn_local_addr(a)), "pipe", "pipe network")
    testing.equal(netfinal.pipe_addr_string(netfinal.pipe_conn_remote_addr(b)), "pipe", "pipe addr string")
    when netfinal.pipe_conn_set_read_deadline(a, 100) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("pipe read deadline: " + e.message) }
    }
    when netfinal.pipe_conn_read(a, 16) is {
        Result.ok(value: _) => { testing.fail("pipe read deadline should time out") }
        Result.error(problem: _) => {}
    }
    when netfinal.pipe_conn_set_write_deadline(b, 100) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("pipe write deadline: " + e.message) }
    }
    when netfinal.pipe_conn_write(b, bytes.from_string("blocked")) is {
        Result.ok(value: _) => { testing.fail("pipe write deadline should time out") }
        Result.error(problem: _) => {}
    }
    when netfinal.pipe_conn_set_deadline(a, 0) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("pipe clear deadline: " + e.message) }
    }

    let (c1, c2) = netfinal.pipe()
    when netfinal.pipe_conn_close(c1) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("pipe close: " + e.message) }
    }
    when netfinal.pipe_conn_read(c2, 16) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0, "pipe peer EOF") }
        Result.error(problem: e) => { testing.fail("pipe peer read after close: " + e.message) }
    }
    when netfinal.pipe_conn_write(c2, bytes.from_string("x")) is {
        Result.ok(value: _) => { testing.fail("pipe write after peer close should fail") }
        Result.error(problem: _) => {}
    }
}

function test_keepalive_and_configs() {
    let config = netconn.keepalive_config_new()
    testing.is_false(config.enable, "keepalive default disabled")
    testing.equal(time.duration_nanoseconds(config.idle), 0, "keepalive default idle")
    let custom = NetfinalKeepAliveConfig(
        enable: true,
        idle: time.seconds(20),
        interval: time.seconds(5),
        count: 4)
    testing.is_true(netconn.keepalive_config_enable(custom), "keepalive enable getter")
    testing.equal(netconn.keepalive_config_count(custom), 4, "keepalive count getter")
    testing.equal(time.duration_nanoseconds(netconn.keepalive_config_idle(custom)), 20000000000, "keepalive idle getter")
    testing.equal(time.duration_nanoseconds(netconn.keepalive_config_interval(custom)), 5000000000, "keepalive interval getter")

    let mutable dialer = netfinal.dialer_new()
    testing.is_false(netfinal.dialer_multipath_tcp(dialer), "dialer multipath default")
    when netfinal.dialer_set_multipath_tcp(dialer, true) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("dialer set multipath: " + e.message) }
    }
    testing.is_true(netfinal.dialer_multipath_tcp(dialer), "dialer multipath set")

    let mutable listen_cfg = netfinal.listen_config_new()
    testing.is_false(netfinal.listen_config_multipath_tcp(listen_cfg), "listen config multipath default")
    when netfinal.listen_config_set_multipath_tcp(listen_cfg, true) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("listen config set multipath: " + e.message) }
    }
    testing.is_true(netfinal.listen_config_multipath_tcp(listen_cfg), "listen config multipath set")
    listen_cfg.control = Option.some(value: test_allow_control)
    testing.is_some(listen_cfg.control, "listen config control field")
    listen_cfg.keep_alive = time.seconds(45)
    testing.equal(time.duration_nanoseconds(listen_cfg.keep_alive), 45000000000, "listen config keep alive field")
    listen_cfg.keep_alive_config = custom
    testing.is_true(listen_cfg.keep_alive_config.enable, "listen config keep alive config field")

    dialer.timeout = time.seconds(2)
    dialer.keep_alive = time.seconds(30)
    dialer.keep_alive_config = custom
    dialer.dual_stack = true
    dialer.fallback_delay = time.milliseconds(50)
    dialer.cancel = Option.some(value: test_always_cancel)
    dialer.control = Option.some(value: test_allow_control)
    dialer.control_context = Option.some(value: test_reject_control_context)
    testing.equal(time.duration_nanoseconds(dialer.timeout), 2000000000, "dialer timeout field")
    testing.equal(time.duration_nanoseconds(dialer.keep_alive), 30000000000, "dialer keep alive field")
    testing.is_true(dialer.dual_stack, "dialer dual stack field")
    testing.equal(time.duration_nanoseconds(dialer.fallback_delay), 50000000, "dialer fallback delay field")
    testing.is_some(dialer.control, "dialer control field")
    testing.is_some(dialer.control_context, "dialer control context field")
    testing.is_none(dialer.local_addr, "dialer local addr default")
    testing.is_none(dialer.resolver, "dialer resolver default")
    testing.is_none(dialer.deadline, "dialer deadline default")
}

function test_tcp() {
    let mutable cfg = netfinal.listen_config_new()
    cfg.control = Option.some(value: test_allow_control)
    let listen = netfinal.listen_config_listen(cfg, "tcp4", "127.0.0.1:0")
    let mutable listener = NetfinalTCPListener(
        fd: -1,
        local: net.tcp_addr_zero("tcp4"),
        network_name: "tcp4",
        multipath: false,
        keep_alive: time.nanoseconds(0),
        keep_alive_config: netconn.keepalive_config_new(),
        closed: [true])
    when listen is {
        Result.ok(value: value) => { listener = value }
        Result.error(problem: e) => {
            testing.fail("tcp listen: " + e.message)
            return
        }
    }
    let port = listener.local.port
    testing.is_true(port > 0, "tcp listener port assigned")
    testing.equal(listener.local.ip.address.text, "127.0.0.1", "tcp listener ip")
    testing.equal(netconn.tcp_listener_addr(listener).port, port, "tcp listener addr")

    let mutable blocked_cfg = netfinal.listen_config_new()
    blocked_cfg.control = Option.some(value: test_reject_control)
    let blocked = netfinal.listen_config_listen(blocked_cfg, "tcp4", "127.0.0.1:0")
    testing.is_true(errors.is_kind(blocked, ErrorKind.permission_denied), "tcp listen control rejection")

    let mutable dialer = netfinal.dialer_new()
    dialer.control = Option.some(value: test_allow_control)
    dialer.keep_alive_config = NetfinalKeepAliveConfig(
        enable: true,
        idle: time.seconds(20),
        interval: time.seconds(5),
        count: 4)
    let ctx = context.background()
    let address = "127.0.0.1:" + string(port)
    let dialed = netfinal.dialer_dial_context(dialer, ctx, "tcp4", address)
    let mutable client = NetfinalTCPConn(
        fd: -1,
        local: net.tcp_addr_zero("tcp4"),
        remote: net.tcp_addr_zero("tcp4"),
        network_name: "tcp4",
        multipath: false,
        closed: [true])
    when dialed is {
        Result.ok(value: conn) => { client = conn }
        Result.error(problem: e) => {
            testing.fail("tcp dial: " + e.message)
            return
        }
    }
    testing.equal(client.remote.port, port, "tcp client remote port")
    testing.equal(client.remote.ip.address.text, "127.0.0.1", "tcp client remote ip")
    testing.is_true(client.local.port > 0, "tcp client local port")
    testing.is_false(netconn.tcp_conn_multipath_tcp(client), "tcp client multipath false")

    let accepted = netconn.tcp_listener_accept(listener)
    let mutable server = NetfinalTCPConn(
        fd: -1,
        local: net.tcp_addr_zero("tcp4"),
        remote: net.tcp_addr_zero("tcp4"),
        network_name: "tcp4",
        multipath: false,
        closed: [true])
    when accepted is {
        Result.ok(value: conn) => { server = conn }
        Result.error(problem: e) => {
            testing.fail("tcp accept: " + e.message)
            return
        }
    }
    testing.equal(server.local.port, port, "tcp accepted local port")
    testing.equal(server.remote.port, client.local.port, "tcp accepted remote port")
    testing.equal(netconn.tcp_conn_local_addr(client).port, client.local.port, "tcp LocalAddr")
    testing.equal(netconn.tcp_conn_remote_addr(server).port, client.local.port, "tcp RemoteAddr")

    when netconn.tcp_conn_set_no_delay(client, true) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetNoDelay: " + e.message) }
    }
    when netconn.tcp_conn_set_no_delay(client, false) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetNoDelay off: " + e.message) }
    }
    when netconn.tcp_conn_set_linger(client, -1) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetLinger off: " + e.message) }
    }
    when netconn.tcp_conn_set_linger(client, 1) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetLinger on: " + e.message) }
    }
    when netconn.tcp_conn_set_linger(client, -1) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetLinger restore: " + e.message) }
    }
    when netconn.tcp_conn_set_read_buffer(client, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetReadBuffer: " + e.message) }
    }
    when netconn.tcp_conn_set_write_buffer(client, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetWriteBuffer: " + e.message) }
    }
    when netconn.tcp_conn_set_keep_alive(client, true) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetKeepAlive: " + e.message) }
    }
    when netconn.tcp_conn_set_keep_alive_period(client, time.seconds(10)) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetKeepAlivePeriod: " + e.message) }
    }
    when netconn.tcp_conn_set_keep_alive_config(client, netconn.keepalive_config_new()) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp SetKeepAliveConfig: " + e.message) }
    }

    let raw = netconn.tcp_conn_syscall_conn(client)
    testing.is_true(raw.fd > 0, "tcp SyscallConn fd")
    when netconn.raw_conn_control(raw, test_check_fd) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp RawConn control: " + e.message) }
    }

    when netconn.tcp_conn_write(client, bytes.from_string("ping")) is {
        Result.ok(value: n) => { testing.equal(n, 4, "tcp client write count") }
        Result.error(problem: e) => { testing.fail("tcp client write: " + e.message) }
    }
    when netconn.tcp_conn_read(server, 64) is {
        Result.ok(value: data) => { test_expect_text(data, "ping", "tcp server read") }
        Result.error(problem: e) => { testing.fail("tcp server read: " + e.message) }
    }
    when netconn.tcp_conn_write(server, bytes.from_string("pong")) is {
        Result.ok(value: n) => { testing.equal(n, 4, "tcp server write count") }
        Result.error(problem: e) => { testing.fail("tcp server write: " + e.message) }
    }
    when netconn.tcp_conn_read(client, 64) is {
        Result.ok(value: data) => { test_expect_text(data, "pong", "tcp client read") }
        Result.error(problem: e) => { testing.fail("tcp client read: " + e.message) }
    }

    // File() duplicates the socket; closing the File and duplicate must not close the original.
    when netconn.tcp_conn_file(client) is {
        Result.ok(value: file) => {
            testing.is_true(file.handle > 0, "tcp File handle")
            when netfile.file_conn(file) is {
                Result.ok(value: conn_value) => {
                    when conn_value is {
                        NetfileConn.tcp(value: duplicate) => {
                            testing.equal(duplicate.remote.port, port, "tcp FileConn remote port")
                            when filesystem.file_close(file) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("tcp File close: " + e.message) }
                            }
                            when netconn.tcp_conn_write(duplicate, bytes.from_string("dup")) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("tcp duplicate write: " + e.message) }
                            }
                            when netconn.tcp_conn_read(server, 64) is {
                                Result.ok(value: data) => { test_expect_text(data, "dup", "tcp duplicate read") }
                                Result.error(problem: e) => { testing.fail("tcp duplicate read: " + e.message) }
                            }
                            when netconn.tcp_conn_close(duplicate) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("tcp duplicate close: " + e.message) }
                            }
                        }
                        NetfileConn.udp(value: _) => { testing.fail("tcp FileConn returned udp") }
                        NetfileConn.unix(value: _) => { testing.fail("tcp FileConn returned unix") }
                        NetfileConn.ip(value: _) => { testing.fail("tcp FileConn returned ip") }
                    }
                }
                Result.error(problem: e) => { testing.fail("tcp FileConn: " + e.message) }
            }
            when netconn.tcp_conn_write(client, bytes.from_string("orig")) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("tcp original write after File close: " + e.message) }
            }
            when netconn.tcp_conn_read(server, 64) is {
                Result.ok(value: data) => { test_expect_text(data, "orig", "tcp original after File close read") }
                Result.error(problem: e) => { testing.fail("tcp original after File close read: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tcp File: " + e.message) }
    }

    // Listener File()/FileListener
    when netconn.tcp_listener_file(listener) is {
        Result.ok(value: lfile) => {
            testing.is_true(lfile.handle > 0, "tcp listener File handle")
            when netfile.file_listener(lfile) is {
                Result.ok(value: listener_value) => {
                    when listener_value is {
                        NetfileListener.tcp(value: duplicate_listener) => {
                            testing.equal(duplicate_listener.local.port, port, "tcp FileListener local port")
                            when netconn.tcp_listener_close(duplicate_listener) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("tcp duplicate listener close: " + e.message) }
                            }
                        }
                        NetfileListener.unix(value: _) => { testing.fail("tcp FileListener returned unix") }
                    }
                }
                Result.error(problem: e) => { testing.fail("tcp FileListener: " + e.message) }
            }
            when filesystem.file_close(lfile) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("tcp listener file close: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tcp listener File: " + e.message) }
    }

    // CloseWrite / CloseRead / deadlines
    when netconn.tcp_conn_close_write(client) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp CloseWrite: " + e.message) }
    }
    when netconn.tcp_conn_read(server, 16) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0, "tcp CloseWrite sends EOF") }
        Result.error(problem: e) => { testing.fail("tcp read after CloseWrite: " + e.message) }
    }
    when netconn.tcp_conn_close_read(server) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp CloseRead: " + e.message) }
    }
    when netconn.tcp_conn_close(server) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp server close: " + e.message) }
    }
    when netconn.tcp_conn_close(client) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp client close: " + e.message) }
    }

    // Second connection: ReadFrom, WriteTo, deadline.
    let dialed2 = netfinal.dialer_dial_context(netfinal.dialer_new(), ctx, "tcp4", address)
    when dialed2 is {
        Result.ok(value: client2) => {
            when netconn.tcp_listener_accept(listener) is {
                Result.ok(value: server2) => {
                    let mutable sent_once = [false]
                    let source = function (max_bytes: integer) -> Result<Bytes, Error> {
                        if sent_once[0] then {
                            return Result.ok(value: bytes.new())
                        }
                        sent_once[0] = true
                        return Result.ok(value: bytes.from_string("from-source"))
                    }
                    when netconn.tcp_conn_read_from(client2, source) is {
                        Result.ok(value: n) => { testing.equal(n, 11, "tcp ReadFrom count") }
                        Result.error(problem: e) => { testing.fail("tcp ReadFrom: " + e.message) }
                    }
                    when netconn.tcp_conn_read(server2, 64) is {
                        Result.ok(value: data) => { test_expect_text(data, "from-source", "tcp ReadFrom peer data") }
                        Result.error(problem: e) => { testing.fail("tcp ReadFrom peer read: " + e.message) }
                    }
                    when netconn.tcp_conn_write(server2, bytes.from_string("to-sink")) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp WriteTo source write: " + e.message) }
                    }
                    when netconn.tcp_conn_close_write(server2) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp WriteTo source CloseWrite: " + e.message) }
                    }
                    let mutable collected = [bytes.new()]
                    let sink = function (chunk: Bytes) -> Result<integer, Error> {
                        bytes.append_bytes(collected[0], chunk)
                        return Result.ok(value: bytes.length(chunk))
                    }
                    when netconn.tcp_conn_write_to(client2, sink) is {
                        Result.ok(value: n) => { testing.equal(n, 7, "tcp WriteTo count") }
                        Result.error(problem: e) => { testing.fail("tcp WriteTo: " + e.message) }
                    }
                    test_expect_text(collected[0], "to-sink", "tcp WriteTo collected")
                    when netconn.tcp_conn_close(server2) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp server2 close: " + e.message) }
                    }
                    when netconn.tcp_conn_close(client2) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp client2 close: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("tcp accept2: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tcp dial2: " + e.message) }
    }

    let dialed3 = netfinal.dialer_dial_context(netfinal.dialer_new(), ctx, "tcp4", address)
    when dialed3 is {
        Result.ok(value: client3) => {
            when netconn.tcp_listener_accept(listener) is {
                Result.ok(value: server3) => {
                    when netconn.tcp_conn_set_deadline(client3, 100) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp SetDeadline: " + e.message) }
                    }
                    when netconn.tcp_conn_read(client3, 16) is {
                        Result.ok(value: _) => { testing.fail("tcp deadline read should fail") }
                        Result.error(problem: _) => {}
                    }
                    when netconn.tcp_conn_set_deadline(client3, 0) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("tcp clear SetDeadline: " + e.message) }
                    }
                    when netconn.tcp_conn_close(server3) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: _) => {}
                    }
                    when netconn.tcp_conn_close(client3) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: _) => {}
                    }
                }
                Result.error(problem: e) => { testing.fail("tcp accept3: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("tcp dial3: " + e.message) }
    }

    // Dialer control/context rejection, cancellation, and local address binding.
    let mutable rejector = netfinal.dialer_new()
    rejector.control = Option.some(value: test_reject_control)
    let rejected = netfinal.dialer_dial_context(rejector, ctx, "tcp4", address)
    testing.is_true(errors.is_kind(rejected, ErrorKind.permission_denied), "dialer control rejection")

    let mutable rejector_ctx = netfinal.dialer_new()
    rejector_ctx.control_context = Option.some(value: test_reject_control_context)
    let rejected_ctx = netfinal.dialer_dial_context(rejector_ctx, ctx, "tcp4", address)
    testing.is_true(errors.is_kind(rejected_ctx, ErrorKind.permission_denied), "dialer control context rejection")

    let mutable canceled = netfinal.dialer_new()
    canceled.cancel = Option.some(value: test_always_cancel)
    let canceled_result = netfinal.dialer_dial_context(canceled, ctx, "tcp4", address)
    testing.is_true(errors.is_kind(canceled_result, ErrorKind.interrupted), "dialer cancel")

    when net.parse_ip("127.0.0.1") is {
        Result.ok(value: loop_ip) => {
            let mutable local_dialer = netfinal.dialer_new()
            local_dialer.local_addr = Option.some(value: NetfinalAddr.tcp_addr(value: NetTCPAddr(ip: loop_ip, port: 0, zone: "")))
            let local_dial = netfinal.dialer_dial_context(local_dialer, ctx, "tcp4", address)
            when local_dial is {
                Result.ok(value: local_client) => {
                    testing.equal(local_client.local.ip.address.text, "127.0.0.1", "dialer local addr ip")
                    testing.is_true(local_client.local.port > 0, "dialer local addr port")
                    when netconn.tcp_listener_accept(listener) is {
                        Result.ok(value: local_server) => {
                            when netconn.tcp_conn_close(local_server) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: _) => {}
                            }
                        }
                        Result.error(problem: e) => { testing.fail("local addr accept: " + e.message) }
                    }
                    when netconn.tcp_conn_close(local_client) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: _) => {}
                    }
                }
                Result.error(problem: e) => { testing.fail("dialer local addr: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("loop ip parse: " + e.message) }
    }

    when netconn.tcp_listener_close(listener) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("tcp listener close: " + e.message) }
    }
}

function test_udp() {
    let server_result = netfinal.listen_packet_raw("udp4", "127.0.0.1:0", Option.none)
    let client_result = netfinal.listen_packet_raw("udp4", "127.0.0.1:0", Option.none)
    let mutable server = NetfinalUDPConn(
        fd: -1,
        local: netconn.zero_udp_addr(false),
        remote: netconn.zero_udp_addr(false),
        connected: false,
        network_name: "udp4",
        closed: [true])
    let mutable client = NetfinalUDPConn(
        fd: -1,
        local: netconn.zero_udp_addr(false),
        remote: netconn.zero_udp_addr(false),
        connected: false,
        network_name: "udp4",
        closed: [true])
    when server_result is {
        Result.ok(value: conn) => { server = conn }
        Result.error(problem: e) => {
            testing.fail("udp server: " + e.message)
            return
        }
    }
    when client_result is {
        Result.ok(value: conn) => { client = conn }
        Result.error(problem: e) => {
            testing.fail("udp client: " + e.message)
            return
        }
    }
    testing.is_true(server.local.port > 0, "udp server port")
    testing.equal(server.local.ip.address.text, "127.0.0.1", "udp server ip")
    let target = SocketAddress(ip: network.ip("127.0.0.1", IpFamily.ipv4), port: server.local.port)
    when netconn.udp_conn_write_to_udp_addr_port(client, bytes.from_string("hello-udp"), target) is {
        Result.ok(value: n) => { testing.equal(n, 9, "udp WriteToUDPAddrPort count") }
        Result.error(problem: e) => { testing.fail("udp WriteToUDPAddrPort: " + e.message) }
    }
    when netconn.udp_conn_read_from_udp_addr_port(server, 100) is {
        Result.ok(value: pair) => {
            let (data, sender) = pair
            test_expect_text(data, "hello-udp", "udp ReadFromUDPAddrPort data")
            testing.equal(sender.port, client.local.port, "udp sender port")
        }
        Result.error(problem: e) => { testing.fail("udp ReadFromUDPAddrPort: " + e.message) }
    }
    when netconn.udp_conn_write_msg_udp_addr_port(client, bytes.from_string("msg-data"), bytes.new(), target) is {
        Result.ok(value: counts) => {
            let (n, oobn) = counts
            testing.equal(n, 8, "udp WriteMsgUDPAddrPort count")
            testing.equal(oobn, 0, "udp WriteMsgUDPAddrPort oob count")
        }
        Result.error(problem: e) => { testing.fail("udp WriteMsgUDPAddrPort: " + e.message) }
    }
    when netconn.udp_conn_read_msg_udp_addr_port(server, 100) is {
        Result.ok(value: quad) => {
            let (data, oob, flags, sender) = quad
            test_expect_text(data, "msg-data", "udp ReadMsgUDPAddrPort data")
            testing.equal(bytes.length(oob), 0, "udp ReadMsgUDPAddrPort oob")
            testing.equal(flags, 0, "udp ReadMsgUDPAddrPort flags")
            testing.equal(sender.port, client.local.port, "udp ReadMsgUDPAddrPort sender")
        }
        Result.error(problem: e) => { testing.fail("udp ReadMsgUDPAddrPort: " + e.message) }
    }
    let net_target = NetUDPAddr(ip: NetIP(address: network.ip("127.0.0.1", IpFamily.ipv4)), port: server.local.port, zone: "")
    when netconn.udp_conn_write_msg_udp(client, bytes.from_string("msg2"), bytes.new(), net_target) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("udp WriteMsgUDP: " + e.message) }
    }
    when netconn.udp_conn_read_msg_udp(server, 100) is {
        Result.ok(value: quad) => {
            let (data, oob, flags, sender) = quad
            test_expect_text(data, "msg2", "udp ReadMsgUDP data")
            testing.equal(sender.port, client.local.port, "udp ReadMsgUDP sender")
        }
        Result.error(problem: e) => { testing.fail("udp ReadMsgUDP: " + e.message) }
    }
    when netconn.udp_conn_set_read_buffer(server, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("udp SetReadBuffer: " + e.message) }
    }
    when netconn.udp_conn_set_write_buffer(client, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("udp SetWriteBuffer: " + e.message) }
    }
    let udp_raw = netconn.udp_conn_syscall_conn(server)
    testing.is_true(udp_raw.fd > 0, "udp SyscallConn fd")

    when netconn.udp_conn_file(server) is {
        Result.ok(value: file) => {
            testing.is_true(file.handle > 0, "udp File handle")
            when netfile.file_packet_conn(file) is {
                Result.ok(value: packet_value) => {
                    when packet_value is {
                        NetfilePacketConn.udp(value: duplicate) => {
                            testing.equal(duplicate.local.port, server.local.port, "udp FilePacketConn local port")
                            when netconn.udp_conn_close(duplicate) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("udp duplicate close: " + e.message) }
                            }
                        }
                        NetfilePacketConn.unix(value: _) => { testing.fail("udp FilePacketConn returned unix") }
                    }
                }
                Result.error(problem: e) => { testing.fail("udp FilePacketConn: " + e.message) }
            }
            when filesystem.file_close(file) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("udp File close: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("udp File: " + e.message) }
    }

    when netconn.udp_conn_close(client) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("udp client close: " + e.message) }
    }
    when netconn.udp_conn_close(server) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("udp server close: " + e.message) }
    }
    // Deadline on a fresh socket pair.
    let server2_result = netfinal.listen_packet_raw("udp4", "127.0.0.1:0", Option.none)
    when server2_result is {
        Result.ok(value: server2) => {
            when netconn.udp_conn_set_deadline(server2, 100) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("udp SetDeadline: " + e.message) }
            }
            when netconn.udp_conn_read_from(server2, 64) is {
                Result.ok(value: _) => { testing.fail("udp deadline read should fail") }
                Result.error(problem: _) => {}
            }
            when netconn.udp_conn_set_deadline(server2, 0) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("udp clear SetDeadline: " + e.message) }
            }
            when netconn.udp_conn_close(server2) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("udp server2 close: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("udp server2: " + e.message) }
    }
}

function test_dns() {
    when netdns.reverse_name("127.0.0.1") is {
        Result.ok(value: reverse) => { testing.equal(reverse, "1.0.0.127.in-addr.arpa", "dns IPv4 reverse name") }
        Result.error(problem: e) => { testing.fail("dns IPv4 reverse: " + e.message) }
    }
    when netdns.reverse_name("::1") is {
        Result.ok(value: reverse) => {
            testing.is_true(reverse.length() > 8, "dns IPv6 reverse name length")
        }
        Result.error(problem: e) => { testing.fail("dns IPv6 reverse: " + e.message) }
    }
    when netdns.reverse_name("not-an-ip") is {
        Result.ok(value: _) => { testing.fail("dns reverse should reject invalid IP") }
        Result.error(problem: _) => {}
    }
    when netdns.lookup_cname("localhost") is {
        Result.ok(value: cname) => { testing.is_true(cname.length() > 0, "dns LookupCNAME localhost") }
        Result.error(problem: e) => { testing.fail("dns LookupCNAME: " + e.message) }
    }
    let resolver = netdns.resolver_new()
    testing.is_false(netdns.resolver_prefer_go(resolver), "resolver prefer_go default")
    testing.is_false(netdns.resolver_strict_errors(resolver), "resolver strict_errors default")
    let mutable mutable_resolver = netdns.resolver_new()
    netdns.resolver_set_prefer_go(mutable_resolver, true)
    netdns.resolver_set_strict_errors(mutable_resolver, true)
    testing.is_true(netdns.resolver_prefer_go(mutable_resolver), "resolver prefer_go set")
    testing.is_true(netdns.resolver_strict_errors(mutable_resolver), "resolver strict_errors set")
    testing.is_none(netdns.resolver_dial(mutable_resolver), "resolver dial default")
    netdns.resolver_set_dial(mutable_resolver, Option.some(value: test_dummy_dial))
    testing.is_some(netdns.resolver_dial(mutable_resolver), "resolver dial set")
    netdns.resolver_set_dial(mutable_resolver, Option.none)
    testing.is_none(netdns.resolver_dial(mutable_resolver), "resolver dial clear")

    when netdns.resolver_lookup_ip(resolver, "localhost") is {
        Result.ok(value: addresses) => { testing.is_true(addresses.length() > 0, "resolver lookup localhost") }
        Result.error(problem: e) => { testing.fail("resolver lookup localhost: " + e.message) }
    }
    when netdns.resolver_lookup_host(resolver, "localhost") is {
        Result.ok(value: hosts) => { testing.is_true(hosts.length() > 0, "resolver lookup host localhost") }
        Result.error(problem: e) => { testing.fail("resolver lookup host localhost: " + e.message) }
    }
    // Record queries may legitimately return no records or an error depending
    // on the local resolver; exercise them without requiring network answers.
    let txt = netdns.resolver_lookup_txt(resolver, "localhost")
    when txt is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => {}
    }
    let mx = netdns.lookup_mx("localhost")
    when mx is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => {}
    }
    let ns = netdns.resolver_lookup_ns(resolver, "localhost")
    when ns is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => {}
    }
    let srv = netdns.lookup_srv("http", "tcp", "localhost")
    when srv is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => {}
    }
    let ptr = netdns.lookup_addr("127.0.0.1")
    when ptr is {
        Result.ok(value: _) => {}
        Result.error(problem: _) => {}
    }
    let cname_method = netdns.resolver_lookup_cname(resolver, "localhost")
    when cname_method is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("resolver LookupCNAME: " + e.message) }
    }
}

function test_interfaces() {
    let interfaces = netif.interfaces()
    let mutable list: [NetfinalInterface] = []
    when interfaces is {
        Result.ok(value: value) => { list = value }
        Result.error(problem: e) => {
            testing.fail("interfaces: " + e.message)
            return
        }
    }
    testing.is_true(list.length() > 0, "interface count")
    let mutable found_loopback = false
    let mutable loopback = NetfinalInterface(
        name: "",
        flags: 0,
        index: 0,
        mtu: 0,
        hardware_addr: NetHardwareAddr(text: ""))
    let mutable i = 0
    while i < list.length() {
        let iface = list[i]
        testing.is_true(iface.name.length() > 0, "interface name")
        testing.is_true(iface.index > 0, "interface index")
        testing.is_true(iface.mtu > 0, "interface mtu")
        if (iface.flags & 4) != 0 and not found_loopback then {
            found_loopback = true
            loopback = iface
        }
        i += 1
    }
    testing.is_true(found_loopback, "loopback interface present")
    if found_loopback then {
        when netif.interface_by_name(loopback.name) is {
            Result.ok(value: by_name) => {
                testing.equal(by_name.index, loopback.index, "interface by name index")
            }
            Result.error(problem: e) => { testing.fail("interface by name: " + e.message) }
        }
        when netif.interface_by_index(loopback.index) is {
            Result.ok(value: by_index) => {
                testing.equal(by_index.name, loopback.name, "interface by index name")
            }
            Result.error(problem: e) => { testing.fail("interface by index: " + e.message) }
        }
        when netif.interface_addrs(loopback) is {
            Result.ok(value: addrs) => {
                testing.is_true(addrs.length() > 0, "loopback addresses")
                let mutable j = 0
                while j < addrs.length() {
                    let addr = addrs[j]
                    testing.equal(addr.network_name, "ip+net", "interface addr network")
                    testing.is_true(addr.text.length() > 0, "interface addr text")
                    testing.is_true(bytes.length(addr.mask.octets) == 4 or bytes.length(addr.mask.octets) == 16, "interface addr mask width")
                    j += 1
                }
            }
            Result.error(problem: e) => { testing.fail("loopback addrs: " + e.message) }
        }
        when netif.interface_multicast_addrs(loopback) is {
            Result.ok(value: multicast) => {
                let mutable j = 0
                while j < multicast.length() {
                    testing.is_true(multicast[j].ip.address.text.length() > 0, "multicast addr text")
                    j += 1
                }
            }
            Result.error(problem: e) => { testing.fail("loopback multicast addrs: " + e.message) }
        }
    }
    when netif.interface_addrs_all() is {
        Result.ok(value: addrs) => { testing.is_true(addrs.length() > 0, "all interface addresses") }
        Result.error(problem: e) => { testing.fail("all interface addresses: " + e.message) }
    }
    let missing_name = netif.interface_by_name("xlang-no-such-interface")
    testing.is_true(errors.is_kind(missing_name, ErrorKind.not_found), "interface by invalid name")
    let missing_index = netif.interface_by_index(-1)
    testing.is_true(errors.is_kind(missing_index, ErrorKind.not_found), "interface by invalid index")
}

function test_unix() {
    // Windows AF_UNIX paths are limited to 108 bytes including the NUL; use
    // the base temporary directory with short unique names instead of a long
    // nested temporary-directory path so isolated test runners work too.
    let temp_dir = os.temporary_directory()
    let mutable dir = ""
    when temp_dir is {
        Result.ok(value: path_text) => { dir = path_text }
        Result.error(problem: e) => {
            testing.fail("unix temp dir: " + e.message)
            return
        }
    }
    let pid_text = string(os.process_id())
    let socket_path = path.join([dir, "nf" + pid_text + ".sock"])
    let listener_result = netunix.listen_unix("unix", Option.some(value: NetUnixAddr(name: socket_path, net: "unix")))
    let mutable listener = NetfinalUnixListener(
        fd: -1,
        local: NetUnixAddr(name: "", net: "unix"),
        network_name: "unix",
        unlink_on_close: [false],
        closed: [true])
    when listener_result is {
        Result.ok(value: value) => { listener = value }
        Result.error(problem: e) => {
            testing.fail("unix listen: " + e.message)
            return
        }
    }
    testing.equal(netunix.unix_listener_addr(listener).name, socket_path, "unix listener addr")
    let dialed = netunix.dial_unix("unix", Option.some(value: NetUnixAddr(name: socket_path, net: "unix")))
    let mutable client = NetfinalUnixConn(
        fd: -1,
        local: NetUnixAddr(name: "", net: "unix"),
        remote: NetUnixAddr(name: "", net: "unix"),
        network_name: "unix",
        connected: false,
        closed: [true],
        unlink_on_close: [false],
        bound_path: "")
    when dialed is {
        Result.ok(value: conn) => { client = conn }
        Result.error(problem: e) => {
            testing.fail("unix dial: " + e.message)
            return
        }
    }
    let accepted = netunix.unix_listener_accept_unix(listener)
    let mutable server = NetfinalUnixConn(
        fd: -1,
        local: NetUnixAddr(name: "", net: "unix"),
        remote: NetUnixAddr(name: "", net: "unix"),
        network_name: "unix",
        connected: false,
        closed: [true],
        unlink_on_close: [false],
        bound_path: "")
    when accepted is {
        Result.ok(value: conn) => { server = conn }
        Result.error(problem: e) => {
            testing.fail("unix accept: " + e.message)
            return
        }
    }
    testing.equal(netunix.unix_conn_local_addr(server).name, socket_path, "unix server local addr")
    testing.is_true(netunix.unix_conn_remote_addr(client).name.length() > 0, "unix client remote addr")
    when netunix.unix_conn_write(client, bytes.from_string("unix-data")) is {
        Result.ok(value: n) => { testing.equal(n, 9, "unix write count") }
        Result.error(problem: e) => { testing.fail("unix write: " + e.message) }
    }
    when netunix.unix_conn_read(server, 64) is {
        Result.ok(value: data) => { test_expect_text(data, "unix-data", "unix read data") }
        Result.error(problem: e) => { testing.fail("unix read: " + e.message) }
    }
    when netunix.unix_conn_write(server, bytes.from_string("reply")) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix server write: " + e.message) }
    }
    when netunix.unix_conn_read(client, 64) is {
        Result.ok(value: data) => { test_expect_text(data, "reply", "unix client read") }
        Result.error(problem: e) => { testing.fail("unix client read: " + e.message) }
    }
    when netunix.unix_conn_set_read_buffer(client, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix SetReadBuffer: " + e.message) }
    }
    when netunix.unix_conn_set_write_buffer(client, 65536) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix SetWriteBuffer: " + e.message) }
    }
    when netunix.unix_conn_set_deadline(client, 1000) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix SetDeadline: " + e.message) }
    }
    when netunix.unix_conn_set_deadline(client, 0) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix clear SetDeadline: " + e.message) }
    }
    let raw = netunix.unix_conn_syscall_conn(client)
    testing.is_true(raw.fd > 0, "unix SyscallConn fd")
    when netunix.unix_conn_file(client) is {
        Result.ok(value: file) => {
            testing.is_true(file.handle > 0, "unix File handle")
            when filesystem.file_close(file) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("unix File close: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("unix File: " + e.message) }
    }
    when netunix.unix_listener_file(listener) is {
        Result.ok(value: lfile) => {
            testing.is_true(lfile.handle > 0, "unix listener File handle")
            when netfile.file_listener(lfile) is {
                Result.ok(value: listener_value) => {
                    when listener_value is {
                        NetfileListener.unix(value: duplicate_listener) => {
                            testing.equal(duplicate_listener.local.name, socket_path, "unix FileListener local name")
                            when netunix.unix_listener_close(duplicate_listener) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: e) => { testing.fail("unix duplicate listener close: " + e.message) }
                            }
                        }
                        NetfileListener.tcp(value: _) => { testing.fail("unix FileListener returned tcp") }
                    }
                }
                Result.error(problem: e) => { testing.fail("unix FileListener: " + e.message) }
            }
            when filesystem.file_close(lfile) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("unix listener file close: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("unix listener File: " + e.message) }
    }
    when netunix.unix_conn_close(server) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix server close: " + e.message) }
    }
    when netunix.unix_conn_close(client) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix client close: " + e.message) }
    }
    when netunix.unix_listener_close(listener) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { testing.fail("unix listener close: " + e.message) }
    }
    testing.is_false(filesystem.exists(socket_path), "unix listener close unlinks socket")
    // UnlinkOnClose(false) keeps the path until removed explicitly.
    let keep_path = path.join([dir, "nf" + pid_text + "k.sock"])
    let keep_listener = netunix.listen_unix("unix", Option.some(value: NetUnixAddr(name: keep_path, net: "unix")))
    when keep_listener is {
        Result.ok(value: keep_value) => {
            netunix.unix_listener_set_unlink_on_close(keep_value, false)
            when netunix.unix_listener_close(keep_value) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("unix keep listener close: " + e.message) }
            }
            testing.is_true(filesystem.exists(keep_path), "unix SetUnlinkOnClose(false) preserves path")
            when filesystem.remove_file(keep_path) is {
                Result.ok(value: _) => {}
                Result.error(problem: _) => {}
            }
        }
        Result.error(problem: e) => { testing.fail("unix keep listen: " + e.message) }
    }
    // unixgram: supported on POSIX, not on Windows AF_UNIX (dgram bind fails).
    let gram_path1 = path.join([dir, "nf" + pid_text + "g1.sock"])
    let gram_path2 = path.join([dir, "nf" + pid_text + "g2.sock"])
    let gram1 = netunix.listen_unixgram("unixgram", Option.some(value: NetUnixAddr(name: gram_path1, net: "unixgram")))
    when gram1 is {
        Result.ok(value: c1) => {
            let gram2 = netunix.listen_unixgram("unixgram", Option.some(value: NetUnixAddr(name: gram_path2, net: "unixgram")))
            when gram2 is {
                Result.ok(value: c2) => {
                    when netunix.unix_conn_write_to(c2, bytes.from_string("gram-data"), NetUnixAddr(name: gram_path1, net: "unixgram")) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("unixgram write_to: " + e.message) }
                    }
                    when netunix.unix_conn_read_from(c1, 100) is {
                        Result.ok(value: pair) => {
                            let (data, sender) = pair
                            test_expect_text(data, "gram-data", "unixgram read_from data")
                            testing.equal(sender.name, gram_path2, "unixgram sender")
                        }
                        Result.error(problem: e) => { testing.fail("unixgram read_from: " + e.message) }
                    }
                    when netunix.unix_conn_close(c1) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: _) => {}
                    }
                    when netunix.unix_conn_close(c2) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: _) => {}
                    }
                }
                Result.error(problem: e) => { testing.fail("unixgram listen2: " + e.message) }
            }
        }
        Result.error(problem: e) => {
            if not os.is_windows() then {
                testing.fail("unixgram listen: " + e.message)
            }
        }
    }
}

function test_raw_ip() {
    when netraw.parse_network("ip4:icmp") is {
        Result.ok(value: nw) => {
            testing.equal(nw.lower, "ip4", "raw network base")
            testing.equal(nw.proto, 1, "raw network icmp protocol")
        }
        Result.error(problem: e) => { testing.fail("raw parse icmp: " + e.message) }
    }
    when netraw.parse_network("ip:17") is {
        Result.ok(value: nw) => { testing.equal(nw.proto, 17, "raw network numeric protocol") }
        Result.error(problem: e) => { testing.fail("raw parse numeric: " + e.message) }
    }
    let bad = netraw.parse_network("tcp")
    testing.is_true(errors.is_kind(bad, ErrorKind.invalid_input), "raw parse rejects non-ip network")
    let listener = netraw.listen_ip("ip4:icmp", Option.none)
    when listener is {
        Result.ok(value: conn) => {
            testing.is_true(conn.local.ip.address.text.length() > 0, "raw listen local addr")
            testing.is_false(conn.connected, "raw listen unconnected")
            when netraw.ip_conn_set_read_buffer(conn, 65536) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("raw SetReadBuffer: " + e.message) }
            }
            when netraw.ip_conn_set_write_buffer(conn, 65536) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("raw SetWriteBuffer: " + e.message) }
            }
            let raw = netraw.ip_conn_syscall_conn(conn)
            testing.is_true(raw.fd > 0, "raw SyscallConn fd")
            when netraw.ip_conn_close(conn) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { testing.fail("raw close: " + e.message) }
            }
        }
        Result.error(problem: e) => {
            // Raw sockets normally require elevated privileges.
            testing.is_true(e.message.length() > 0, "raw listen error message")
        }
    }
    when net.parse_ip("127.0.0.1") is {
        Result.ok(value: loop_ip) => {
            let remote = NetIPAddr(ip: loop_ip, zone: "")
            let dialed = netraw.dial_ip("ip4:icmp", Option.none, Option.some(value: remote))
            when dialed is {
                Result.ok(value: conn) => {
                    testing.equal(conn.remote.ip.address.text, "127.0.0.1", "raw dial remote addr")
                    testing.is_true(conn.connected, "raw dial connected")
                    when netraw.ip_conn_file(conn) is {
                        Result.ok(value: file) => {
                            testing.is_true(file.handle > 0, "raw File handle")
                            when filesystem.file_close(file) is {
                                Result.ok(value: _) => {}
                                Result.error(problem: _) => {}
                            }
                        }
                        Result.error(problem: e) => { testing.fail("raw File: " + e.message) }
                    }
                    when netraw.ip_conn_close(conn) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("raw dial close: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.is_true(e.message.length() > 0, "raw dial error message") }
            }
        }
        Result.error(problem: e) => { testing.fail("raw loop ip: " + e.message) }
    }
}

function test_multicast() {
    when net.parse_ip("224.0.0.1") is {
        Result.ok(value: group_ip) => {
            let group = NetUDPAddr(ip: group_ip, port: 0, zone: "")
            let result = netfinal.listen_multicast_udp("udp4", Option.none, group)
            when result is {
                Result.ok(value: conn) => {
                    testing.is_true(conn.local.port > 0, "multicast listener port")
                    when netconn.udp_conn_close(conn) is {
                        Result.ok(value: _) => {}
                        Result.error(problem: e) => { testing.fail("multicast close: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("multicast listen: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("multicast group parse: " + e.message) }
    }
    let unicast_group = NetUDPAddr(ip: net.ipv4_zero(), port: 0, zone: "")
    let invalid = netfinal.listen_multicast_udp("udp4", Option.none, unicast_group)
    testing.is_true(errors.is_kind(invalid, ErrorKind.invalid_input), "multicast rejects unicast group")
}

function main() {
    test_pipe()
    test_keepalive_and_configs()
    test_tcp()
    test_udp()
    test_dns()
    test_interfaces()
    test_unix()
    test_raw_ip()
    test_multicast()
    print("gonet final test ok")
}
