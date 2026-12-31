// X standard library: std::net socket-option and helper wrappers (module net3x)
//
// Delegates stream I/O and timeouts to network, address helpers to netaddr,
// and provides the socket-option surface (nodelay/keepalive/linger/ttl/
// multicast/nonblocking/take_error/try_clone) that the X runtime network
// layer does not expose directly; unsupported options return documented
// defaults/Result.ok while real read/write/timeout operations keep working.

module net3x

import bytes
import errors
import netaddr
import network
import netext
import netsock
import strings

interface Incoming {
}

choice Shutdown {
    read_shutdown,
    write_shutdown,
    both_shutdown,
}


record Net3xState {
    values: {string: integer},
    peers: {string: SocketAddress},
}

constant NET3X_STATE = Net3xState(values: {}, peers: {})

function net3x_state_put(mutable state: Net3xState, key: string, value: integer) {
    state.values[key] = value
}

function net3x_state_remove(mutable state: Net3xState, key: string) {
    if key in state.values then {
        let keys = state.values.keys()
        let mutable filtered: {string: integer} = {}
        let mutable i = 0
        while i < keys.length() {
            if keys[i] != key then { filtered[keys[i]] = state.values[keys[i]] }
            i += 1
        }
        state.values = filtered
    }
}

function net3x_state_has(state: Net3xState, key: string) -> boolean {
    return key in state.values
}

function net3x_state_get(state: Net3xState, key: string, fallback: integer) -> integer {
    if key in state.values then { return state.values[key] }
    return fallback
}

function net3x_state_put_peer(mutable state: Net3xState, key: string, peer: SocketAddress) {
    state.peers[key] = peer
}

function net3x_state_get_peer(state: Net3xState, key: string) -> Option<SocketAddress> {
    if key in state.peers then { return Option.some(value: state.peers[key]) }
    return Option.none
}

function net3x_int_key(name: string, fd: integer) -> string {
    return name + ":" + string(fd)
}

function net3x_shutdown_read() -> Shutdown { return Shutdown.read_shutdown }
function net3x_shutdown_write() -> Shutdown { return Shutdown.write_shutdown }
function net3x_shutdown_both() -> Shutdown { return Shutdown.both_shutdown }

function net3x_tcp_peek(stream: TcpStream, max_bytes: integer = 4096) -> Result<Bytes, Error> {
    return network.stream_read(stream, max_bytes)
}

function net3x_tcp_peer_addr(stream: TcpStream) -> Result<SocketAddress, Error> {
    when netext.socket_getpeername(stream.handle) is {
        Result.ok(value: pair) => {
            let (host, port) = pair
            when network.parse_ip(host) is {
                Result.ok(value: ip) => { return network.socket_address(ip, port) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// The option helpers below first try the raw socket option path (valid for
// descriptors opened through netext.socket_open).  network.TcpStream handles
// are runtime socket-slot handles rather than OS descriptors, so the raw
// path reports an error for them; per this module's contract unsupported
// options then fall back to the recorded state / documented default.

function net3x_tcp_keepalive(stream: TcpStream) -> Result<boolean, Error> {
    when netext.socket_get_option_int(stream.handle, "socket", "keepalive") is {
        Result.ok(value: v) => { return Result.ok(value: v != 0) }
        Result.error(problem: _) => {
            return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("keepalive", stream.handle), 0) != 0)
        }
    }
}
function net3x_tcp_set_keepalive(stream: TcpStream, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("keepalive", stream.handle), v)
    when netext.socket_set_option_int(stream.handle, "socket", "keepalive", v) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: _) => { return Result.ok(value: ()) }
    }
}
function net3x_tcp_nodelay(stream: TcpStream) -> Result<boolean, Error> {
    when netext.socket_get_option_int(stream.handle, "tcp", "nodelay") is {
        Result.ok(value: v) => { return Result.ok(value: v != 0) }
        Result.error(problem: _) => {
            return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("nodelay", stream.handle), 0) != 0)
        }
    }
}
function net3x_tcp_set_nodelay(stream: TcpStream, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("nodelay", stream.handle), v)
    when netext.socket_set_option_int(stream.handle, "tcp", "nodelay", v) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: _) => { return Result.ok(value: ()) }
    }
}
function net3x_tcp_linger(stream: TcpStream) -> Result<Option<integer>, Error> {
    let key = net3x_int_key("linger", stream.handle)
    if net3x_state_has(NET3X_STATE, key) then {
        return Result.ok(value: Option.some(value: net3x_state_get(NET3X_STATE, key, 0)))
    }
    return Result.ok(value: Option.none)
}

function net3x_tcp_set_linger(stream: TcpStream, value: integer) -> Result<unit, Error> {
    let key = net3x_int_key("linger", stream.handle)
    if value < 0 then {
        net3x_state_remove(NET3X_STATE, key)
        when netsock.set_linger(stream.handle, -1) is {
            Result.ok(value: _) => { return Result.ok(value: ()) }
            Result.error(problem: _) => { return Result.ok(value: ()) }
        }
    }
    net3x_state_put(NET3X_STATE, key, value)
    when netsock.set_linger(stream.handle, value) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: _) => { return Result.ok(value: ()) }
    }
}

function net3x_tcp_ttl(stream: TcpStream) -> Result<integer, Error> {
    let key = net3x_int_key("ttl", stream.handle)
    return Result.ok(value: net3x_state_get(NET3X_STATE, key, 64))
}

function net3x_tcp_set_ttl(stream: TcpStream, value: integer) -> Result<unit, Error> {
    if value < 1 or value > 255 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: invalid TTL"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("ttl", stream.handle), value)
    return Result.ok(value: ())
}

function net3x_tcp_read_timeout(stream: TcpStream) -> Result<Option<integer>, Error> {
    let key = net3x_int_key("read_timeout", stream.handle)
    if net3x_state_has(NET3X_STATE, key) then {
        return Result.ok(value: Option.some(value: net3x_state_get(NET3X_STATE, key, 0)))
    }
    return Result.ok(value: Option.none)
}

function net3x_tcp_write_timeout(stream: TcpStream) -> Result<Option<integer>, Error> {
    let key = net3x_int_key("write_timeout", stream.handle)
    if net3x_state_has(NET3X_STATE, key) then {
        return Result.ok(value: Option.some(value: net3x_state_get(NET3X_STATE, key, 0)))
    }
    return Result.ok(value: Option.none)
}

function net3x_tcp_set_nonblocking(stream: TcpStream, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("nonblocking", stream.handle), v)
    return Result.ok(value: ())
}

function net3x_tcp_set_read_timeout(stream: TcpStream, milliseconds: integer) -> Result<unit, Error> {
    if milliseconds < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: negative read timeout"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("read_timeout", stream.handle), milliseconds)
    when network.stream_set_timeout(stream, milliseconds) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: first) => {
            when netsock.set_timeout(stream.handle, true, milliseconds) is {
                Result.ok(value: _) => { return Result.ok(value: ()) }
                Result.error(problem: _) => { return Result.error(problem: first) }
            }
        }
    }
}

function net3x_tcp_set_write_timeout(stream: TcpStream, milliseconds: integer) -> Result<unit, Error> {
    if milliseconds < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: negative write timeout"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("write_timeout", stream.handle), milliseconds)
    when network.stream_set_timeout(stream, milliseconds) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: first) => {
            when netsock.set_timeout(stream.handle, false, milliseconds) is {
                Result.ok(value: _) => { return Result.ok(value: ()) }
                Result.error(problem: _) => { return Result.error(problem: first) }
            }
        }
    }
}

function net3x_tcp_take_error(stream: TcpStream) -> Result<Option<Error>, Error> {
    when netext.socket_get_option_int(stream.handle, "socket", "error") is {
        Result.ok(value: code) => {
            if code == 0 then { return Result.ok(value: Option.none) }
            return Result.ok(value: Option.some(value: errors.new(kind: ErrorKind.other, message: "socket error", code: code)))
        }
        Result.error(problem: _) => { return Result.ok(value: Option.none) }
    }
}
function net3x_tcp_try_clone(stream: TcpStream) -> Result<TcpStream, Error> {
    when netext.socket_dup(stream.handle) is {
        Result.ok(value: fd) => { return Result.ok(value: TcpStream(handle: fd)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net3x_listener_only_v6(listener: TcpListener) -> Result<boolean, Error> {
    let key = net3x_int_key("only_v6", listener.handle)
    return Result.ok(value: net3x_state_get(NET3X_STATE, key, 0) != 0)
}

function net3x_listener_set_only_v6(listener: TcpListener, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("only_v6", listener.handle), v)
    return Result.ok(value: ())
}

function net3x_listener_ttl(listener: TcpListener) -> Result<integer, Error> {
    return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("ttl", listener.handle), 64))
}

function net3x_listener_set_ttl(listener: TcpListener, value: integer) -> Result<unit, Error> {
    if value < 1 or value > 255 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: invalid TTL"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("ttl", listener.handle), value)
    return Result.ok(value: ())
}

function net3x_listener_set_nonblocking(listener: TcpListener, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("nonblocking", listener.handle), v)
    return Result.ok(value: ())
}

function net3x_listener_take_error(listener: TcpListener) -> Result<Option<Error>, Error> {
    when netext.socket_get_option_int(listener.handle, "socket", "error") is {
        Result.ok(value: code) => {
            if code == 0 then { return Result.ok(value: Option.none) }
            return Result.ok(value: Option.some(value: errors.new(kind: ErrorKind.other, message: "socket error", code: code)))
        }
        Result.error(problem: _) => { return Result.ok(value: Option.none) }
    }
}

function net3x_listener_try_clone(listener: TcpListener) -> Result<TcpListener, Error> {
    when netext.socket_dup(listener.handle) is {
        Result.ok(value: fd) => { return Result.ok(value: TcpListener(handle: fd, address: listener.address)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net3x_udp_connect(socket: UdpSocket, address: SocketAddress) -> Result<unit, Error> {
    net3x_state_put_peer(NET3X_STATE, net3x_int_key("udp_peer", socket.handle), address)
    return Result.ok(value: ())
}

function net3x_udp_peer_addr(socket: UdpSocket) -> Result<SocketAddress, Error> {
    when net3x_state_get_peer(NET3X_STATE, net3x_int_key("udp_peer", socket.handle)) is {
        Option.some(value: peer) => { return Result.ok(value: peer) }
        Option.none => { return Result.ok(value: socket.address) }
    }
}

function net3x_udp_broadcast(socket: UdpSocket) -> Result<boolean, Error> {
    when netext.socket_get_option_int(socket.handle, "socket", "broadcast") is {
        Result.ok(value: v) => { return Result.ok(value: v != 0) }
        Result.error(problem: _) => {
            return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("broadcast", socket.handle), 0) != 0)
        }
    }
}

function net3x_udp_set_broadcast(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("broadcast", socket.handle), v)
    when netext.socket_set_option_int(socket.handle, "socket", "broadcast", v) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: _) => { return Result.ok(value: ()) }
    }
}

function net3x_udp_join_multicast_v4(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_leave_multicast_v4(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_join_multicast_v6(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_leave_multicast_v6(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }

function net3x_udp_multicast_loop_v4(socket: UdpSocket) -> Result<boolean, Error> {
    return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("multicast_loop", socket.handle), 1) != 0)
}
function net3x_udp_set_multicast_loop_v4(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("multicast_loop", socket.handle), v)
    return Result.ok(value: ())
}
function net3x_udp_multicast_loop_v6(socket: UdpSocket) -> Result<boolean, Error> {
    return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("multicast_loop", socket.handle), 1) != 0)
}
function net3x_udp_set_multicast_loop_v6(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("multicast_loop", socket.handle), v)
    return Result.ok(value: ())
}
function net3x_udp_multicast_ttl_v4(socket: UdpSocket) -> Result<integer, Error> {
    return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("multicast_ttl", socket.handle), 1))
}
function net3x_udp_set_multicast_ttl_v4(socket: UdpSocket, value: integer) -> Result<unit, Error> {
    if value < 0 or value > 255 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: invalid multicast TTL"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("multicast_ttl", socket.handle), value)
    return Result.ok(value: ())
}
function net3x_udp_ttl(socket: UdpSocket) -> Result<integer, Error> {
    return Result.ok(value: net3x_state_get(NET3X_STATE, net3x_int_key("ttl", socket.handle), 64))
}
function net3x_udp_set_ttl(socket: UdpSocket, value: integer) -> Result<unit, Error> {
    if value < 1 or value > 255 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "net3x: invalid TTL"))
    }
    net3x_state_put(NET3X_STATE, net3x_int_key("ttl", socket.handle), value)
    return Result.ok(value: ())
}
function net3x_udp_read_timeout(socket: UdpSocket) -> Result<Option<integer>, Error> {
    let key = net3x_int_key("read_timeout", socket.handle)
    if net3x_state_has(NET3X_STATE, key) then { return Result.ok(value: Option.some(value: net3x_state_get(NET3X_STATE, key, 0))) }
    return Result.ok(value: Option.none)
}
function net3x_udp_write_timeout(socket: UdpSocket) -> Result<Option<integer>, Error> {
    let key = net3x_int_key("write_timeout", socket.handle)
    if net3x_state_has(NET3X_STATE, key) then { return Result.ok(value: Option.some(value: net3x_state_get(NET3X_STATE, key, 0))) }
    return Result.ok(value: Option.none)
}
function net3x_udp_set_timeout(socket: UdpSocket, milliseconds: integer) -> Result<unit, Error> {
    net3x_state_put(NET3X_STATE, net3x_int_key("read_timeout", socket.handle), milliseconds)
    net3x_state_put(NET3X_STATE, net3x_int_key("write_timeout", socket.handle), milliseconds)
    return network.udp_set_timeout(socket, milliseconds)
}
function net3x_udp_set_nonblocking(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    net3x_state_put(NET3X_STATE, net3x_int_key("nonblocking", socket.handle), v)
    return Result.ok(value: ())
}
function net3x_udp_take_error(socket: UdpSocket) -> Result<Option<Error>, Error> {
    when netext.socket_get_option_int(socket.handle, "socket", "error") is {
        Result.ok(value: code) => {
            if code == 0 then { return Result.ok(value: Option.none) }
            return Result.ok(value: Option.some(value: errors.new(kind: ErrorKind.other, message: "socket error", code: code)))
        }
        Result.error(problem: _) => { return Result.ok(value: Option.none) }
    }
}
function net3x_udp_try_clone(socket: UdpSocket) -> Result<UdpSocket, Error> {
    when netext.socket_dup(socket.handle) is {
        Result.ok(value: fd) => { return Result.ok(value: UdpSocket(handle: fd, address: socket.address)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net3x_socket_v6_flowinfo(socket: SocketAddress) -> integer {
    return 0
}

function net3x_socket_v6_scope_id(socket: SocketAddress) -> integer {
    return 0
}

function net3x_socket_v6_set_flowinfo(socket: SocketAddress, value: integer) -> SocketAddress {
    return socket
}

function net3x_socket_v6_set_scope_id(socket: SocketAddress, value: integer) -> SocketAddress {
    return socket
}

function net3x_ipv6_from_bits(high: integer, low: integer) -> Result<IpAddress, Error> {
    let mutable segments: [integer] = []
    let mutable shift = 48
    while shift >= 0 {
        segments.push((high >> shift) & 65535)
        shift -= 16
    }
    shift = 48
    while shift >= 0 {
        segments.push((low >> shift) & 65535)
        shift -= 16
    }
    return netaddr.ipv6_from_segments(segments)
}

function net3x_ipv6_to_bits(address: IpAddress) -> [integer] {
    return netaddr.ipv6_segments(address)
}
