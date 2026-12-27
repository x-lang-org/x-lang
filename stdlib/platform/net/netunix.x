// X standard library: Unix domain sockets (module netunix)
//
// Implements Go net.UnixConn / net.UnixListener on POSIX systems using the
// runtime _runtime_net_unix_* primitives.  On Windows the runtime reports
// those socket primitives as unsupported and the errors are propagated.

module netunix

import bytes
import context
import errors
import filesystem
import net
import netconn
import netfinal
import netsock
import network
import os
import strings
import io

record NetfinalUnixConn {
    fd: integer,
    local: NetUnixAddr,
    remote: NetUnixAddr,
    network_name: string,
    connected: boolean,
    closed: [boolean],
    unlink_on_close: [boolean],
    bound_path: string,
}

record NetfinalUnixListener {
    fd: integer,
    local: NetUnixAddr,
    network_name: string,
    unlink_on_close: [boolean],
    closed: [boolean],
}

function netunix_closed_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "use of closed network connection")
}

function netunix_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netunix_kind_for_network(network_name: string) -> string {
    let lower = strings.to_lower(network_name)
    if lower == "unixgram" then { return "dgram" }
    if lower == "unixpacket" then { return "seqpacket" }
    return "stream"
}

function netunix_addr_from_fd(fd: integer, network_name: string, peer: boolean, fallback: string) -> NetUnixAddr {
    when netsock.get_addr(fd, peer) is {
        Result.ok(value: info) => {
            if info.family_code == 1 then {
                return NetUnixAddr(name: info.path, net: network_name)
            }
        }
        Result.error(problem: _) => {}
    }
    return NetUnixAddr(name: fallback, net: network_name)
}

function netunix_unlink_path(path: string) {
    if path.length() > 0 and not strings.starts_with(path, "@") then {
        let removed = filesystem.remove_file(path)
        when removed is {
            Result.ok(value: _) => {}
            Result.error(problem: _) => {}
        }
    }
}

function netunix_unix_socket(kind: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_socket(kind)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netunix_unix_bind(fd: integer, path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_bind(fd, path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netunix_unix_connect(fd: integer, path: string) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_connect(fd, path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netunix_unix_listen(fd: integer, backlog: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_unix_listen(fd, backlog)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netunix_unix_accept(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_accept(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netunix_unix_sendto(fd: integer, data: Bytes, path: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_unix_sendto(fd, data, path)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netunix_unix_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, string), Error> {
    let (status, payload) = _runtime_net_unix_recvfrom(fd, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

// ------------------------------------------------------------------ Dial / Listen

function netunix_dial_unix(network_name: string, raddr: Option<NetUnixAddr>) -> Result<NetfinalUnixConn, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "unix" and lower != "unixgram" and lower != "unixpacket" then {
        return Result.error(problem: netunix_invalid("net: unknown network " + network_name))
    }
    let mutable remote_addr = NetUnixAddr(name: "", net: lower)
    when raddr is {
        Option.some(value: addr) => { remote_addr = addr }
        Option.none => {
            return Result.error(problem: netunix_invalid("net: missing address"))
        }
    }
    if remote_addr.name.length() == 0 then {
        return Result.error(problem: netunix_invalid("net: missing address"))
    }
    let opened = netunix_unix_socket(netunix_kind_for_network(lower))
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    when netunix_unix_connect(fd, remote_addr.name) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let local = netunix_addr_from_fd(fd, lower, false, "")
    let remote = netunix_addr_from_fd(fd, lower, true, remote_addr.name)
    return Result.ok(value: NetfinalUnixConn(
        fd: fd,
        local: local,
        remote: remote,
        network_name: lower,
        connected: true,
        closed: [false],
        unlink_on_close: [false],
        bound_path: ""))
}

function netunix_listen_unix(network_name: string, laddr: Option<NetUnixAddr>) -> Result<NetfinalUnixListener, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "unix" and lower != "unixpacket" then {
        return Result.error(problem: netunix_invalid("net: unknown network " + network_name))
    }
    let mutable path = ""
    when laddr is {
        Option.some(value: addr) => { path = addr.name }
        Option.none => {
            return Result.error(problem: netunix_invalid("net: missing address"))
        }
    }
    if path.length() == 0 then {
        return Result.error(problem: netunix_invalid("net: missing address"))
    }
    let opened = netunix_unix_socket(netunix_kind_for_network(lower))
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    when netunix_unix_bind(fd, path) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    when netunix_unix_listen(fd, 128) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            netunix_unlink_path(path)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let local = netunix_addr_from_fd(fd, lower, false, path)
    let mutable unlink = true
    if path.length() == 0 or strings.starts_with(path, "@") then { unlink = false }
    return Result.ok(value: NetfinalUnixListener(
        fd: fd,
        local: local,
        network_name: lower,
        unlink_on_close: [unlink],
        closed: [false]))
}

function netunix_listen_unixgram(network_name: string, laddr: Option<NetUnixAddr>) -> Result<NetfinalUnixConn, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "unixgram" then {
        return Result.error(problem: netunix_invalid("net: unknown network " + network_name))
    }
    let opened = netunix_unix_socket("dgram")
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let mutable path = ""
    when laddr is {
        Option.some(value: addr) => { path = addr.name }
        Option.none => {}
    }
    if path.length() > 0 then {
        when netunix_unix_bind(fd, path) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    }
    let local = netunix_addr_from_fd(fd, lower, false, path)
    let remote = NetUnixAddr(name: "", net: lower)
    let mutable unlink = false
    if path.length() > 0 and not strings.starts_with(path, "@") then { unlink = true }
    return Result.ok(value: NetfinalUnixConn(
        fd: fd,
        local: local,
        remote: remote,
        network_name: lower,
        connected: false,
        closed: [false],
        unlink_on_close: [unlink],
        bound_path: path))
}

function netunix_dialer_dial_unix(dialer: NetfinalDialer, network_name: string, raddr: Option<NetUnixAddr>) -> Result<NetfinalUnixConn, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "unix" and lower != "unixgram" and lower != "unixpacket" then {
        return Result.error(problem: netunix_invalid("net: unknown network " + network_name))
    }
    let ctx = context.background()
    let deadline_ns = netfinal.dialer_min_deadline(dialer, ctx)
    if netfinal.dialer_canceled(dialer, deadline_ns) then {
        return Result.error(problem: errors.new(kind: ErrorKind.interrupted, message: "operation was canceled"))
    }
    let mutable remote_addr = NetUnixAddr(name: "", net: lower)
    when raddr is {
        Option.some(value: addr) => { remote_addr = addr }
        Option.none => {
            return Result.error(problem: netunix_invalid("net: missing address"))
        }
    }
    if remote_addr.name.length() == 0 then {
        return Result.error(problem: netunix_invalid("net: missing address"))
    }
    let opened = netunix_unix_socket(netunix_kind_for_network(lower))
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let raw = netconn.raw_conn_new(fd, lower)
    when netfinal.dialer_apply_control(dialer, ctx, lower, remote_addr.name, raw) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    when dialer.local_addr is {
        Option.some(value: addr_choice) => {
            when addr_choice is {
                NetfinalAddr.unix_addr(value: local_unix) => {
                    if local_unix.name.length() > 0 then {
                        when netunix_unix_bind(fd, local_unix.name) is {
                            Result.error(problem: e) => {
                                let ignored = netconn.socket_close(fd)
                                return Result.error(problem: e)
                            }
                            Result.ok(value: _) => {}
                        }
                    }
                }
                NetfinalAddr.tcp_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netunix_invalid("net: non-Unix local address with Unix dial"))
                }
                NetfinalAddr.udp_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netunix_invalid("net: non-Unix local address with Unix dial"))
                }
                NetfinalAddr.ip_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netunix_invalid("net: non-Unix local address with Unix dial"))
                }
            }
        }
        Option.none => {}
    }
    when netunix_unix_connect(fd, remote_addr.name) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let local = netunix_addr_from_fd(fd, lower, false, "")
    let remote = netunix_addr_from_fd(fd, lower, true, remote_addr.name)
    return Result.ok(value: NetfinalUnixConn(
        fd: fd,
        local: local,
        remote: remote,
        network_name: lower,
        connected: true,
        closed: [false],
        unlink_on_close: [false],
        bound_path: ""))
}

// ------------------------------------------------------------------ UnixConn

function netunix_unix_conn_local_addr(conn: NetfinalUnixConn) -> NetUnixAddr {
    return conn.local
}

function netunix_unix_conn_remote_addr(conn: NetfinalUnixConn) -> NetUnixAddr {
    return conn.remote
}

function netunix_unix_conn_syscall_conn(conn: NetfinalUnixConn) -> NetfinalRawConn {
    return NetfinalRawConn(fd: conn.fd, network_name: conn.network_name, closed: conn.closed)
}

function netunix_unix_conn_read(conn: NetfinalUnixConn, max_bytes: integer = 65536) -> Result<Bytes, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netunix_invalid("net: negative read size")) }
    return netconn.socket_recv(conn.fd, max_bytes)
}

function netunix_unix_conn_write(conn: NetfinalUnixConn, data: Bytes) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    if not conn.connected then {
        return Result.error(problem: netunix_invalid("net: use of Write on unconnected Unix connection"))
    }
    return netconn.socket_send_all(conn.fd, data)
}

function netunix_unix_conn_read_from(conn: NetfinalUnixConn, max_bytes: integer = 65535) -> Result<(Bytes, NetUnixAddr), Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netunix_invalid("net: negative read size")) }
    when netunix_unix_recvfrom(conn.fd, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, path) = pair
            let sender = NetUnixAddr(name: path, net: conn.network_name)
            return Result.ok(value: (data, sender))
        }
    }
}

function netunix_unix_conn_read_from_unix(conn: NetfinalUnixConn, max_bytes: integer = 65535) -> Result<(Bytes, NetUnixAddr), Error> {
    return netunix_unix_conn_read_from(conn, max_bytes)
}

function netunix_unix_conn_read_msg_unix(conn: NetfinalUnixConn, max_bytes: integer = 65535) -> Result<(Bytes, Bytes, integer, NetUnixAddr), Error> {
    when netunix_unix_conn_read_from(conn, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, sender) = pair
            return Result.ok(value: (data, bytes.new(), 0, sender))
        }
    }
}

function netunix_unix_conn_write_to(conn: NetfinalUnixConn, data: Bytes, address: NetUnixAddr) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    if conn.connected then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "use of WriteTo with pre-connected connection"))
    }
    if address.name.length() == 0 then {
        return Result.error(problem: netunix_invalid("net: missing address"))
    }
    return netunix_unix_sendto(conn.fd, data, address.name)
}

function netunix_unix_conn_write_to_unix(conn: NetfinalUnixConn, data: Bytes, address: NetUnixAddr) -> Result<integer, Error> {
    return netunix_unix_conn_write_to(conn, data, address)
}

function netunix_unix_conn_write_msg_unix(conn: NetfinalUnixConn, data: Bytes, oob: Bytes, address: NetUnixAddr) -> Result<(integer, integer), Error> {
    if bytes.length(oob) > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "net: Unix ancillary data is not supported"))
    }
    when netunix_unix_conn_write_to(conn, data, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: (n, 0)) }
    }
}

function netunix_unix_conn_close(conn: NetfinalUnixConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    closed[0] = true
    let result = netconn.socket_close(conn.fd)
    let mutable unlink = conn.unlink_on_close
    if unlink[0] then {
        netunix_unlink_path(conn.bound_path)
    }
    return result
}

function netunix_unix_conn_close_read(conn: NetfinalUnixConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.shutdown(conn.fd, 0)
}

function netunix_unix_conn_close_write(conn: NetfinalUnixConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.shutdown(conn.fd, 1)
}

function netunix_unix_conn_set_deadline(conn: NetfinalUnixConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    when netsock.set_timeout(conn.fd, true, timeout_ms) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netunix_unix_conn_set_read_deadline(conn: NetfinalUnixConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.set_timeout(conn.fd, true, timeout_ms)
}

function netunix_unix_conn_set_write_deadline(conn: NetfinalUnixConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netunix_unix_conn_set_read_buffer(conn: NetfinalUnixConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.set_read_buffer(conn.fd, size)
}

function netunix_unix_conn_set_write_buffer(conn: NetfinalUnixConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.set_write_buffer(conn.fd, size)
}

// ------------------------------------------------------------------ UnixListener

function netunix_unix_listener_addr(listener: NetfinalUnixListener) -> NetUnixAddr {
    return listener.local
}

function netunix_unix_listener_accept_unix(listener: NetfinalUnixListener) -> Result<NetfinalUnixConn, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    let accepted = netunix_unix_accept(listener.fd)
    let mutable cfd = 0
    when accepted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: fd) => { cfd = fd }
    }
    let local = netunix_addr_from_fd(cfd, listener.network_name, false, listener.local.name)
    let mutable remote = netunix_addr_from_fd(cfd, listener.network_name, true, "")
    if remote.name.length() == 0 then {
        remote = NetUnixAddr(name: "", net: listener.network_name)
    }
    return Result.ok(value: NetfinalUnixConn(
        fd: cfd,
        local: local,
        remote: remote,
        network_name: listener.network_name,
        connected: true,
        closed: [false],
        unlink_on_close: [false],
        bound_path: ""))
}

function netunix_unix_listener_accept(listener: NetfinalUnixListener) -> Result<NetfinalUnixConn, Error> {
    return netunix_unix_listener_accept_unix(listener)
}

function netunix_unix_listener_close(listener: NetfinalUnixListener) -> Result<unit, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    closed[0] = true
    let result = netconn.socket_close(listener.fd)
    let mutable unlink = listener.unlink_on_close
    if unlink[0] then {
        netunix_unlink_path(listener.local.name)
    }
    return result
}

function netunix_unix_listener_set_deadline(listener: NetfinalUnixListener, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    return netsock.set_timeout(listener.fd, true, timeout_ms)
}

function netunix_unix_listener_set_unlink_on_close(listener: NetfinalUnixListener, unlink: boolean) {
    let mutable cell = listener.unlink_on_close
    cell[0] = unlink
}

function netunix_unix_listener_syscall_conn(listener: NetfinalUnixListener) -> NetfinalRawConn {
    return NetfinalRawConn(fd: listener.fd, network_name: listener.network_name, closed: listener.closed)
}

function netunix_unix_conn_file(conn: NetfinalUnixConn) -> Result<File, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    when io.from_fd(conn.fd) is {
        Result.ok(value: handle) => { return Result.ok(value: File(handle: handle)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: File(handle: 0))
}

function netunix_unix_listener_file(listener: NetfinalUnixListener) -> Result<File, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netunix_closed_error()) }
    when io.from_fd(listener.fd) is {
        Result.ok(value: handle) => { return Result.ok(value: File(handle: handle)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: File(handle: 0))
}
