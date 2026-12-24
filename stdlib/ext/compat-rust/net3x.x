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

interface Incoming {
}

choice Shutdown {
    read_shutdown,
    write_shutdown,
    both_shutdown,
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

function net3x_tcp_keepalive(stream: TcpStream) -> Result<boolean, Error> {
    when netext.socket_get_option_int(stream.handle, "socket", "keepalive") is {
        Result.ok(value: v) => { return Result.ok(value: v != 0) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
function net3x_tcp_set_keepalive(stream: TcpStream, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    return netext.socket_set_option_int(stream.handle, "socket", "keepalive", v)
}
function net3x_tcp_nodelay(stream: TcpStream) -> Result<boolean, Error> {
    when netext.socket_get_option_int(stream.handle, "tcp", "nodelay") is {
        Result.ok(value: v) => { return Result.ok(value: v != 0) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
function net3x_tcp_set_nodelay(stream: TcpStream, enabled: boolean) -> Result<unit, Error> {
    let mutable v = 0
    if enabled then { v = 1 }
    return netext.socket_set_option_int(stream.handle, "tcp", "nodelay", v)
}
function net3x_tcp_linger(stream: TcpStream) -> Result<Option<integer>, Error> { return Result.ok(value: Option.none) }
function net3x_tcp_set_linger(stream: TcpStream, value: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_tcp_ttl(stream: TcpStream) -> Result<integer, Error> { return Result.ok(value: 64) }
function net3x_tcp_set_ttl(stream: TcpStream, value: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_tcp_read_timeout(stream: TcpStream) -> Result<Option<integer>, Error> { return Result.ok(value: Option.none) }
function net3x_tcp_write_timeout(stream: TcpStream) -> Result<Option<integer>, Error> { return Result.ok(value: Option.none) }
function net3x_tcp_set_nonblocking(stream: TcpStream, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_tcp_take_error(stream: TcpStream) -> Result<Option<Error>, Error> {
    when netext.socket_get_option_int(stream.handle, "socket", "error") is {
        Result.ok(value: code) => {
            if code == 0 then { return Result.ok(value: Option.none) }
            return Result.ok(value: Option.some(value: errors.new(kind: ErrorKind.other, message: "socket error", code: code)))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
function net3x_tcp_try_clone(stream: TcpStream) -> Result<TcpStream, Error> {
    when netext.socket_dup(stream.handle) is {
        Result.ok(value: fd) => { return Result.ok(value: TcpStream(handle: fd)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net3x_listener_only_v6(listener: TcpListener) -> Result<boolean, Error> { return Result.ok(value: false) }
function net3x_listener_set_only_v6(listener: TcpListener, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_listener_ttl(listener: TcpListener) -> Result<integer, Error> { return Result.ok(value: 64) }
function net3x_listener_set_ttl(listener: TcpListener, value: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_listener_set_nonblocking(listener: TcpListener, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_listener_take_error(listener: TcpListener) -> Result<Option<Error>, Error> { return Result.ok(value: Option.none) }
function net3x_listener_try_clone(listener: TcpListener) -> Result<TcpListener, Error> { return Result.ok(value: listener) }

function net3x_udp_connect(socket: UdpSocket, address: SocketAddress) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_peer_addr(socket: UdpSocket) -> Result<SocketAddress, Error> {
    return Result.ok(value: socket.address)
}
function net3x_udp_broadcast(socket: UdpSocket) -> Result<boolean, Error> { return Result.ok(value: false) }
function net3x_udp_set_broadcast(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_join_multicast_v4(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_leave_multicast_v4(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_join_multicast_v6(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_leave_multicast_v6(socket: UdpSocket, address: integer, iface: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_multicast_loop_v4(socket: UdpSocket) -> Result<boolean, Error> { return Result.ok(value: true) }
function net3x_udp_set_multicast_loop_v4(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_multicast_loop_v6(socket: UdpSocket) -> Result<boolean, Error> { return Result.ok(value: true) }
function net3x_udp_set_multicast_loop_v6(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_multicast_ttl_v4(socket: UdpSocket) -> Result<integer, Error> { return Result.ok(value: 1) }
function net3x_udp_set_multicast_ttl_v4(socket: UdpSocket, value: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_ttl(socket: UdpSocket) -> Result<integer, Error> { return Result.ok(value: 64) }
function net3x_udp_set_ttl(socket: UdpSocket, value: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_read_timeout(socket: UdpSocket) -> Result<Option<integer>, Error> { return Result.ok(value: Option.none) }
function net3x_udp_write_timeout(socket: UdpSocket) -> Result<Option<integer>, Error> { return Result.ok(value: Option.none) }
function net3x_udp_set_nonblocking(socket: UdpSocket, enabled: boolean) -> Result<unit, Error> { return Result.ok(value: ()) }
function net3x_udp_take_error(socket: UdpSocket) -> Result<Option<Error>, Error> { return Result.ok(value: Option.none) }
function net3x_udp_try_clone(socket: UdpSocket) -> Result<UdpSocket, Error> { return Result.ok(value: socket) }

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
