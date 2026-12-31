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

// ---- IP address parsing and canonicalization (pure X) ----

function network_parse_ipv4_octets(text: string) -> [integer] {
    let count = text.length()
    let mutable octets: [integer] = []
    if count == 0 then { return octets }
    let mutable index = 0
    let mutable value = 0
    let mutable digits = 0
    while index < count {
        let code = text[index] as integer
        if code == 46 then {
            if digits == 0 then { return [] }
            octets.push(value)
            if octets.length() > 4 then { return [] }
            value = 0
            digits = 0
        } else if code >= 48 and code <= 57 then {
            if digits > 0 and value == 0 then { return [] }
            value = value * 10 + (code - 48)
            if value > 255 then { return [] }
            digits += 1
        } else {
            return []
        }
        index += 1
    }
    if digits == 0 then { return [] }
    octets.push(value)
    if octets.length() != 4 then { return [] }
    return octets
}

function network_ipv4_canonical(text: string) -> string {
    let octets = network_parse_ipv4_octets(text)
    if octets.length() != 4 then { return "" }
    return string(octets[0]) + "." + string(octets[1]) + "." + string(octets[2]) + "." + string(octets[3])
}

function network_hex16(value: integer) -> string {
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable started = false
    let mutable shift = 12
    while shift >= 0 {
        let nibble = (value >> shift) & 15
        if nibble != 0 or started or shift == 0 then {
            started = true
            out.append_char(digits[nibble])
        }
        shift -= 4
    }
    return out.to_string()
}

function network_ipv6_canonical(text: string) -> string {
    let count = text.length()
    if count < 2 then { return "" }
    let mutable groups: [integer] = []
    let mutable saw_double = false
    let mutable compress_at = -1
    let mutable index = 0
    if text[0] == ':' then {
        if text[1] != ':' then { return "" }
        saw_double = true
        compress_at = 0
        index = 2
    }
    while index < count {
        let start = index
        let mutable has_dot = false
        while index < count and text[index] != ':' {
            if text[index] == '.' then { has_dot = true }
            index += 1
        }
        if index == start then { return "" }
        if has_dot then {
            if index != count then { return "" }
            let token = text[from start until index]
            let octets = network_parse_ipv4_octets(token)
            if octets.length() != 4 then { return "" }
            groups.push((octets[0] << 8) | octets[1])
            groups.push((octets[2] << 8) | octets[3])
        } else {
            let digits = index - start
            if digits < 1 or digits > 4 then { return "" }
            let mutable value = 0
            let mutable cursor = start
            while cursor < index {
                let code = text[cursor] as integer
                let mutable digit = -1
                if code >= 48 and code <= 57 then {
                    digit = code - 48
                } else if code >= 65 and code <= 70 then {
                    digit = code - 55
                } else if code >= 97 and code <= 102 then {
                    digit = code - 87
                }
                if digit < 0 then { return "" }
                value = (value << 4) | digit
                cursor += 1
            }
            groups.push(value)
        }
        if index >= count then { break }
        index += 1
        if index < count and text[index] == ':' then {
            if saw_double then { return "" }
            saw_double = true
            compress_at = groups.length()
            index += 1
        } else if index >= count then {
            return ""
        }
    }
    if saw_double then {
        if groups.length() >= 8 then { return "" }
        let zeros = 8 - groups.length()
        let mutable expanded: [integer] = []
        let mutable i = 0
        while i < compress_at {
            expanded.push(groups[i])
            i += 1
        }
        let mutable z = 0
        while z < zeros {
            expanded.push(0)
            z += 1
        }
        while i < groups.length() {
            expanded.push(groups[i])
            i += 1
        }
        groups = expanded
    } else {
        if groups.length() != 8 then { return "" }
    }
    let mutable best_start = -1
    let mutable best_len = 0
    let mutable run_start = -1
    let mutable run_len = 0
    let mutable i = 0
    while i < 8 {
        if groups[i] == 0 then {
            if run_start < 0 then {
                run_start = i
                run_len = 0
            }
            run_len += 1
            if run_len > best_len then {
                best_start = run_start
                best_len = run_len
            }
        } else {
            run_start = -1
            run_len = 0
        }
        i += 1
    }
    if best_len < 2 then {
        best_start = -1
        best_len = 0
    }
    // IPv4-compatible / IPv4-mapped canonical form (glibc/Winsock behavior):
    // use dotted-quad tail only when the embedded IPv4 value has a non-zero
    // high 16-bit word, matching ::ffff:1.2.3.4 vs ::ffff:0:1.
    if best_start == 0 and groups[6] != 0 and (best_len == 6 or (best_len == 5 and groups[5] == 65535)) then {
        let hi = groups[6]
        let lo = groups[7]
        let dotted = string((hi >> 8) & 255) + "." + string(hi & 255) + "." + string((lo >> 8) & 255) + "." + string(lo & 255)
        if best_len == 5 then { return "::ffff:" + dotted }
        return "::" + dotted
    }
    let mutable out = new_string_builder()
    let mutable need_separator = false
    i = 0
    while i < 8 {
        if best_start >= 0 and i == best_start then {
            out.append("::")
            need_separator = false
            i += best_len
        } else {
            if need_separator then { out.append(":") }
            out.append(network_hex16(groups[i]))
            need_separator = true
            i += 1
        }
    }
    return out.to_string()
}

function network_parse_ip(text: string) -> Result<IpAddress, Error> {
    if text.contains(":") then {
        let canonical = network_ipv6_canonical(text)
        if canonical.length() == 0 then {
            return Result.error(problem: network_invalid_address("network.parse_ip: invalid IP address text"))
        }
        return Result.ok(value: IpAddress(text: canonical, family: IpFamily.ipv6))
    }
    let canonical = network_ipv4_canonical(text)
    if canonical.length() == 0 then {
        return Result.error(problem: network_invalid_address("network.parse_ip: invalid IP address text"))
    }
    return Result.ok(value: IpAddress(text: canonical, family: IpFamily.ipv4))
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
