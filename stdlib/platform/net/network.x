// X standard library: TCP/UDP sockets, addresses and DNS resolution
// (module network)
//
// Sockets are blocking by default; set_timeout configures receive/send
// timeouts so callers can bound blocking operations.  Reads return an empty
// Bytes value at end of stream.  Closing a stream or listener is explicit and
// idempotence is not assumed: a second close reports invalid_state.  Hostname
// resolution returns every address family in the order reported by the system;
// callers choose which address to connect to.  Closing a socket from another
// thread wakes any thread blocked in read/write/accept/connect on it with an
// invalid_state/interrupted error instead of deadlocking.

module network

import bytes
import errors

choice IpFamily {
    ipv4,
    ipv6,
}

record IpAddress {
    text: string,
    family: IpFamily,
}

record SocketAddress {
    ip: IpAddress,
    port: integer,
}

record TcpStream {
    handle: integer,
}

record TcpListener {
    handle: integer,
    address: SocketAddress,
}

record UdpSocket {
    handle: integer,
    address: SocketAddress,
}

record AcceptedConnection {
    stream: TcpStream,
    peer: SocketAddress,
}

record ReceivedDatagram {
    data: Bytes,
    sender: SocketAddress,
}

function network_family_code(family: IpFamily) -> integer {
    when family is {
        IpFamily.ipv4 => { return 4 }
        IpFamily.ipv6 => { return 6 }
    }
}

function network_family_from_code(code: integer) -> IpFamily {
    if code == 6 then {
        return IpFamily.ipv6
    }
    return IpFamily.ipv4
}

function network_invalid_address(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function network_ip(text: string, family: IpFamily) -> IpAddress {
    return IpAddress(text: text, family: family)
}

function network_ip_text(address: IpAddress) -> string {
    return address.text
}

function network_ip_family(address: IpAddress) -> IpFamily {
    return address.family
}

function network_parse_ip(text: string) -> Result<IpAddress, Error> {
    let (status, payload) = _runtime_net_parse_ip(text)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (code, canonical) = payload
    return Result.ok(value: IpAddress(text: canonical, family: network_family_from_code(code)))
}

function network_socket_address(ip: IpAddress, port: integer) -> Result<SocketAddress, Error> {
    if port < 0 or port > 65535 then {
        return Result.error(problem: network_invalid_address("network.socket_address: port must be between 0 and 65535"))
    }
    return Result.ok(value: SocketAddress(ip: ip, port: port))
}

function network_address_text(address: SocketAddress) -> string {
    when address.ip.family is {
        IpFamily.ipv4 => {
            return address.ip.text + ":" + string(address.port)
        }
        IpFamily.ipv6 => {
            return "[" + address.ip.text + "]:" + string(address.port)
        }
    }
}

function network_resolve(host: string, port: integer) -> Result<[SocketAddress], Error> {
    let (status, payload) = _runtime_net_resolve(host, port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let mutable addresses: [SocketAddress] = []
    let mutable index = 0
    while index < payload.length() {
        let (code, text, found_port) = payload[index]
        let ip = IpAddress(text: text, family: network_family_from_code(code))
        addresses.push(SocketAddress(ip: ip, port: found_port))
        index += 1
    }
    return Result.ok(value: addresses)
}

function network_tcp_connect(address: SocketAddress) -> Result<TcpStream, Error> {
    let code = network_family_code(address.ip.family)
    let (status, payload) = _runtime_net_tcp_connect(code, address.ip.text, address.port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: TcpStream(handle: payload))
}

function network_tcp_listen(address: SocketAddress, backlog: integer = 128) -> Result<TcpListener, Error> {
    let code = network_family_code(address.ip.family)
    let (status, payload) = _runtime_net_tcp_listen(code, address.ip.text, address.port, backlog)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (handle, bound_port) = payload
    let bound = SocketAddress(ip: address.ip, port: bound_port)
    return Result.ok(value: TcpListener(handle: handle, address: bound))
}

function network_listener_address(listener: TcpListener) -> SocketAddress {
    return listener.address
}

function network_tcp_accept(listener: TcpListener) -> Result<AcceptedConnection, Error> {
    let (status, payload) = _runtime_net_tcp_accept(listener.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (handle, code, text, port) = payload
    let ip = IpAddress(text: text, family: network_family_from_code(code))
    let peer = SocketAddress(ip: ip, port: port)
    return Result.ok(value: AcceptedConnection(stream: TcpStream(handle: handle), peer: peer))
}

function network_stream_read(stream: TcpStream, max_bytes: integer = 65536) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_net_tcp_read(stream.handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function network_stream_write(stream: TcpStream, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_net_tcp_write(stream.handle, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function network_stream_write_all(stream: TcpStream, data: Bytes) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable written = 0
    while written < total {
        let chunk = bytes.slice(data, written, total)
        let step = network_stream_write(stream, chunk)
        when step is {
            Result.ok(value: count) => {
                if count <= 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.io_failure,
                        message: "network.stream_write_all: write made no progress"))
                }
                written += count
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: written)
}

function network_stream_write_text(stream: TcpStream, text: string) -> Result<integer, Error> {
    return network_stream_write_all(stream, bytes.from_string(text))
}

function network_stream_set_timeout(stream: TcpStream, milliseconds: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_set_timeout(stream.handle, milliseconds)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_stream_shutdown_write(stream: TcpStream) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_shutdown_write(stream.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// Shuts down one or both directions of a connected stream without releasing
// the handle: how = 0 (read), 1 (write) or 2 (both).  A blocked reader in
// another thread returns end-of-stream/data immediately after a read or
// both-direction shutdown.  Closing via network.stream_close remains the way
// to release the handle.
function network_stream_shutdown(stream: TcpStream, how: integer) -> Result<unit, Error> {
    if how < 0 or how > 2 then {
        return Result.error(problem: network_invalid_address("network.stream_shutdown: direction must be 0 (read), 1 (write) or 2 (both)"))
    }
    let (status, payload) = _runtime_net_shutdown(stream.handle, how)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_listener_shutdown(listener: TcpListener) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_close(listener.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_stream_close(stream: TcpStream) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_close(stream.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_listener_set_timeout(listener: TcpListener, milliseconds: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_set_timeout(listener.handle, milliseconds)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_listener_close(listener: TcpListener) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_close(listener.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_udp_bind(address: SocketAddress) -> Result<UdpSocket, Error> {
    let code = network_family_code(address.ip.family)
    let (status, payload) = _runtime_net_udp_bind(code, address.ip.text, address.port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (handle, bound_port) = payload
    let bound = SocketAddress(ip: address.ip, port: bound_port)
    return Result.ok(value: UdpSocket(handle: handle, address: bound))
}

function network_udp_local_address(socket: UdpSocket) -> SocketAddress {
    return socket.address
}

function network_udp_send_to(socket: UdpSocket, address: SocketAddress, data: Bytes) -> Result<integer, Error> {
    let code = network_family_code(address.ip.family)
    let (status, payload) = _runtime_net_udp_send_to(socket.handle, code, address.ip.text, address.port, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function network_udp_receive_from(socket: UdpSocket, max_bytes: integer = 65535) -> Result<ReceivedDatagram, Error> {
    let (status, payload) = _runtime_net_udp_receive_from(socket.handle, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (data, code, text, port) = payload
    let ip = IpAddress(text: text, family: network_family_from_code(code))
    return Result.ok(value: ReceivedDatagram(data: data, sender: SocketAddress(ip: ip, port: port)))
}

function network_udp_set_timeout(socket: UdpSocket, milliseconds: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_set_timeout(socket.handle, milliseconds)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function network_udp_close(socket: UdpSocket) -> Result<unit, Error> {
    let (status, payload) = _runtime_net_close(socket.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

// Address helpers built on the value-level address records.

function network_ip_equal(a: IpAddress, b: IpAddress) -> boolean {
    return a.text == b.text and network_family_code(a.family) == network_family_code(b.family)
}

function network_socket_equal(a: SocketAddress, b: SocketAddress) -> boolean {
    return a.port == b.port and network_ip_equal(a.ip, b.ip)
}

function network_ip_is_loopback(address: IpAddress) -> boolean {
    if network_family_code(address.family) == 4 then {
        return address.text == "127.0.0.1" or address.text.starts_with("127.")
    }
    return address.text == "::1"
}

function network_join_host_port(host: string, port: integer) -> string {
    let needs_brackets = host.contains(":")
    if needs_brackets then {
        return "[" + host + "]:" + string(port)
    }
    return host + ":" + string(port)
}

function network_socket_text(address: SocketAddress) -> string {
    return network_address_text(address)
}

function network_ip_is_unspecified(address: IpAddress) -> boolean {
    if network_family_code(address.family) == 4 then {
        return address.text == "0.0.0.0"
    }
    return address.text == "::"
}

// Reports whether the address belongs to the IPv4 family.
function network_ip_is_ipv4(address: IpAddress) -> boolean {
    return network_family_code(address.family) == 4
}

// Reports whether the address belongs to the IPv6 family.
function network_ip_is_ipv6(address: IpAddress) -> boolean {
    return network_family_code(address.family) == 6
}

// Returns the address width in bits: 32 for IPv4 and 128 for IPv6.
function network_ip_bit_length(address: IpAddress) -> integer {
    if network_family_code(address.family) == 4 then {
        return 32
    }
    return 128
}
