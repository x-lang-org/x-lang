// X standard library: IP and socket address helpers (module netaddr)
//
// The network module exposes IpAddress/SocketAddress with TCP/UDP I/O.  This
// module supplies the address-model helpers Rust provides on Ipv4Addr,
// Ipv6Addr, IpAddr and SocketAddr: octets/segments, numeric predicates,
// special-range tests, IPv4<->IPv6 conversions and textual socket parsing.
// Addresses are kept in canonical text form and parsed with pure X routines.

module netaddr

import bytes
import errors
import network
import parse
import strings

constant NETADDR_IPV4_BITS = 32
constant NETADDR_IPV6_BITS = 128
constant NETADDR_IPV4_BROADCAST = "255.255.255.255"
constant NETADDR_IPV4_LOCALHOST = "127.0.0.1"
constant NETADDR_IPV4_UNSPECIFIED = "0.0.0.0"
constant NETADDR_IPV6_LOCALHOST = "::1"
constant NETADDR_IPV6_UNSPECIFIED = "::"

choice Ipv6MulticastScope {
    interface_local,
    link_local,
    realm_local,
    admin_local,
    site_local,
    unassigned6,
    unassigned7,
    organization_local,
    unassigned9,
    unassigned_a,
    unassigned_b,
    unassigned_c,
    unassigned_d,
    global,
}

function netaddr_parse_octets(text: string) -> Option<[integer]> {
    let parts = strings.split(text, ".")
    if parts.length() != 4 then { return Option.none }
    let mutable out: [integer] = []
    let mutable index = 0
    while index < 4 {
        let parsed = parse.integer(parts[index], 10)
        when parsed is {
            Result.ok(value: value) => {
                if value < 0 or value > 255 then { return Option.none }
                out.push(value)
            }
            Result.error(problem: e) => { return Option.none }
        }
        index += 1
    }
    return Option.some(value: out)
}

function netaddr_ipv4_text(octets: [integer]) -> string {
    return string(octets[0]) + "." + string(octets[1]) + "." + string(octets[2]) + "." + string(octets[3])
}

function netaddr_ipv4_new(a: integer, b: integer, c: integer, d: integer) -> Result<IpAddress, Error> {
    if a < 0 or a > 255 or b < 0 or b > 255 or c < 0 or c > 255 or d < 0 or d > 255 then {
        return Result.error(problem: network.invalid_address("netaddr.ipv4_new: octet out of range"))
    }
    return network.parse_ip(string(a) + "." + string(b) + "." + string(c) + "." + string(d))
}

function netaddr_ipv4_octets_text(text: string) -> [integer] {
    let parsed = netaddr_parse_octets(text)
    when parsed is {
        Option.some(value: value) => { return value }
        Option.none => {
            let empty: [integer] = []
            return empty
        }
    }
}

function netaddr_ipv4_octets(address: IpAddress) -> [integer] {
    return netaddr_ipv4_octets_text(address.text)
}

function netaddr_ipv4_from_octets(octets: [integer]) -> Result<IpAddress, Error> {
    if octets.length() != 4 then {
        return Result.error(problem: network.invalid_address("netaddr.ipv4_from_octets: expected 4 octets"))
    }
    return netaddr_ipv4_new(octets[0], octets[1], octets[2], octets[3])
}

function netaddr_ipv4_to_bits(address: IpAddress) -> integer {
    let octets = netaddr_ipv4_octets(address)
    if octets.length() != 4 then { return 0 }
    return (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
}

function netaddr_ipv4_from_bits(bits: integer) -> Result<IpAddress, Error> {
    let a = (bits >> 24) & 255
    let b = (bits >> 16) & 255
    let c = (bits >> 8) & 255
    let d = bits & 255
    return netaddr_ipv4_new(a, b, c, d)
}

function netaddr_ipv4_is_broadcast(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 255 and octets[1] == 255 and octets[2] == 255 and octets[3] == 255
}

function netaddr_ipv4_is_documentation(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    if octets.length() != 4 then { return false }
    if octets[0] == 192 and octets[1] == 0 and octets[2] == 2 then { return true }
    if octets[0] == 198 and octets[1] == 51 and octets[2] == 100 then { return true }
    if octets[0] == 203 and octets[1] == 0 and octets[2] == 113 then { return true }
    return false
}

function netaddr_ipv4_is_private(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    if octets.length() != 4 then { return false }
    if octets[0] == 10 then { return true }
    if octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31 then { return true }
    if octets[0] == 192 and octets[1] == 168 then { return true }
    return false
}

function netaddr_ipv4_is_link_local(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 169 and octets[1] == 254
}

function netaddr_ipv4_is_multicast(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] >= 224 and octets[0] <= 239
}

function netaddr_ipv4_is_benchmarking(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 198 and (octets[1] == 18 or octets[1] == 19)
}

function netaddr_ipv4_is_shared(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 100 and octets[1] >= 64 and octets[1] <= 127
}

function netaddr_ipv4_is_reserved(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] >= 240
}

function netaddr_ipv4_is_global(address: IpAddress) -> boolean {
    if netaddr_ipv4_is_unspecified(address) then { return false }
    if netaddr_ipv4_is_loopback(address) then { return false }
    if netaddr_ipv4_is_broadcast(address) then { return false }
    if netaddr_ipv4_is_multicast(address) then { return false }
    if netaddr_ipv4_is_private(address) then { return false }
    if netaddr_ipv4_is_link_local(address) then { return false }
    if netaddr_ipv4_is_documentation(address) then { return false }
    if netaddr_ipv4_is_benchmarking(address) then { return false }
    if netaddr_ipv4_is_shared(address) then { return false }
    if netaddr_ipv4_is_reserved(address) then { return false }
    return true
}

function netaddr_ipv4_is_loopback(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 127
}

function netaddr_ipv4_is_unspecified(address: IpAddress) -> boolean {
    let octets = netaddr_ipv4_octets(address)
    return octets.length() == 4 and octets[0] == 0 and octets[1] == 0 and octets[2] == 0 and octets[3] == 0
}

function netaddr_ipv4_to_ipv6_mapped(address: IpAddress) -> Result<IpAddress, Error> {
    return network.parse_ip("::ffff:" + address.text)
}

function netaddr_ipv4_to_ipv6_compatible(address: IpAddress) -> Result<IpAddress, Error> {
    return network.parse_ip("::" + address.text)
}

function netaddr_ipv6_segments_from_text(text: string) -> Option<[integer]> {
    let double_colon = strings.find(text, "::")
    let mutable pieces: [string] = []
    when double_colon is {
        Option.some(value: position) => {
            let left_text = netaddr_substring_text(text, 0, position)
            let right_text = netaddr_substring_text(text, position + 2, text.length())
            let left = netaddr_split_nonempty(left_text, ":")
            let right = netaddr_split_nonempty(right_text, ":")
            let mutable used = 0
            let mutable scan = 0
            while scan < left.length() {
                if strings.contains(left[scan], ".") then { used += 2 } else { used += 1 }
                scan += 1
            }
            scan = 0
            while scan < right.length() {
                if strings.contains(right[scan], ".") then { used += 2 } else { used += 1 }
                scan += 1
            }
            let zeros = 8 - used
            if zeros < 0 then { return Option.none }
            let mutable index = 0
            while index < left.length() {
                pieces.push(left[index])
                index += 1
            }
            let mutable z = 0
            while z < zeros {
                pieces.push("0")
                z += 1
            }
            index = 0
            while index < right.length() {
                pieces.push(right[index])
                index += 1
            }
        }
        Option.none => {
            pieces = strings.split(text, ":")
        }
    }
    let mutable segments: [integer] = []
    let mutable index = 0
    while index < pieces.length() {
        let piece = pieces[index]
        if strings.contains(piece, ".") then {
            let octets = netaddr_parse_octets(piece)
            when octets is {
                Option.some(value: parts) => {
                    segments.push(parts[0] * 256 + parts[1])
                    segments.push(parts[2] * 256 + parts[3])
                }
                Option.none => { return Option.none }
            }
        } else {
            let parsed = parse.integer(piece, 16)
            when parsed is {
                Result.ok(value: value) => {
                    if value < 0 or value > 65535 then { return Option.none }
                    segments.push(value)
                }
                Result.error(problem: e) => { return Option.none }
            }
        }
        index += 1
    }
    if segments.length() != 8 then { return Option.none }
    return Option.some(value: segments)
}

function netaddr_substring_text(text: string, start: integer, end: integer) -> string {
    let mutable out = new_string_builder()
    let mutable index = start
    while index < end {
        out.append_char(text[index])
        index += 1
    }
    return out.to_string()
}

function netaddr_split_nonempty(text: string, separator: string) -> [string] {
    let mutable out: [string] = []
    if text.length() == 0 then { return out }
    let parts = strings.split(text, separator)
    let mutable index = 0
    while index < parts.length() {
        if parts[index].length() > 0 then { out.push(parts[index]) }
        index += 1
    }
    return out
}

function netaddr_ipv6_segments(address: IpAddress) -> [integer] {
    let parsed = netaddr_ipv6_segments_from_text(address.text)
    when parsed is {
        Option.some(value: value) => { return value }
        Option.none => {
            let empty: [integer] = []
            return empty
        }
    }
}

function netaddr_ipv6_text(segments: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < segments.length() {
        if index > 0 then { out.append(":") }
        out.append(netaddr_format_hex_segment(segments[index]))
        index += 1
    }
    return out.to_string()
}

function netaddr_format_hex_segment(value: integer) -> string {
    let alphabet = "0123456789abcdef"
    let mutable out = new_string_builder()
    let digits: [integer] = [value / 4096, (value / 256) % 16, (value / 16) % 16, value % 16]
    let mutable started = false
    let mutable index = 0
    while index < 4 {
        let digit = digits[index]
        if digit != 0 or started or index == 3 then {
            started = true
            out.append_char(alphabet[digit])
        }
        index += 1
    }
    return out.to_string()
}

function netaddr_ipv6_from_segments(segments: [integer]) -> Result<IpAddress, Error> {
    if segments.length() != 8 then {
        return Result.error(problem: network.invalid_address("netaddr.ipv6_from_segments: expected 8 segments"))
    }
    let mutable norm: [integer] = []
    let mutable i = 0
    while i < 8 {
        if segments[i] < 0 or segments[i] > 65535 then {
            return Result.error(problem: network.invalid_address("netaddr.ipv6_from_segments: segment out of range"))
        }
        norm.push(segments[i])
        i += 1
    }
    return network.parse_ip(netaddr_ipv6_text(norm))
}

function netaddr_ipv6_new(a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer) -> Result<IpAddress, Error> {
    return netaddr_ipv6_from_segments([a, b, c, d, e, f, g, h])
}

function netaddr_ipv6_octets(address: IpAddress) -> [integer] {
    let segments = netaddr_ipv6_segments(address)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < segments.length() {
        out.push(segments[index] / 256)
        out.push(segments[index] % 256)
        index += 1
    }
    return out
}

function netaddr_ipv6_from_octets(octets: [integer]) -> Result<IpAddress, Error> {
    if octets.length() != 16 then {
        return Result.error(problem: network.invalid_address("netaddr.ipv6_from_octets: expected 16 octets"))
    }
    let mutable segments: [integer] = []
    let mutable index = 0
    while index < 16 {
        let byte_a = octets[index]
        let byte_b = octets[index + 1]
        if byte_a < 0 or byte_a > 255 or byte_b < 0 or byte_b > 255 then {
            return Result.error(problem: network.invalid_address("netaddr.ipv6_from_octets: octet out of range"))
        }
        segments.push(byte_a * 256 + byte_b)
        index += 2
    }
    return netaddr_ipv6_from_segments(segments)
}

function netaddr_ipv6_is_loopback(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    let mutable index = 0
    while index < 7 {
        if segments[index] != 0 then { return false }
        index += 1
    }
    return segments[7] == 1
}

function netaddr_ipv6_is_unspecified(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    let mutable index = 0
    while index < 8 {
        if segments[index] != 0 then { return false }
        index += 1
    }
    return true
}

function netaddr_ipv6_is_multicast(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    return segments[0] >= 65280 and segments[0] <= 65535
}

function netaddr_ipv6_is_unique_local(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    return (segments[0] & 65024) == 64512
}

function netaddr_ipv6_is_unicast_link_local(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    return (segments[0] & 65472) == 65152
}

function netaddr_ipv6_is_documentation(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    return segments.length() == 8 and segments[0] == 8193 and segments[1] == 3512
}

function netaddr_ipv6_is_benchmarking(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    return segments.length() == 8 and segments[0] == 8193 and segments[1] == 2
}

function netaddr_ipv6_is_ipv4_mapped(address: IpAddress) -> boolean {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return false }
    let mutable index = 0
    while index < 5 {
        if segments[index] != 0 then { return false }
        index += 1
    }
    return segments[5] == 65535
}

function netaddr_ipv6_is_unicast(address: IpAddress) -> boolean {
    return not netaddr_ipv6_is_multicast(address)
}

function netaddr_ipv6_is_unicast_global(address: IpAddress) -> boolean {
    if netaddr_ipv6_is_unspecified(address) then { return false }
    if netaddr_ipv6_is_loopback(address) then { return false }
    if netaddr_ipv6_is_multicast(address) then { return false }
    if netaddr_ipv6_is_unicast_link_local(address) then { return false }
    if netaddr_ipv6_is_unique_local(address) then { return false }
    if netaddr_ipv6_is_documentation(address) then { return false }
    return true
}

function netaddr_ipv6_is_global(address: IpAddress) -> boolean {
    return netaddr_ipv6_is_unicast_global(address)
}

function netaddr_ipv6_to_ipv4_mapped(address: IpAddress) -> Result<IpAddress, Error> {
    if not netaddr_ipv6_is_ipv4_mapped(address) then {
        return Result.error(problem: network.invalid_address("netaddr: address is not IPv4-mapped"))
    }
    let octets = netaddr_ipv6_octets(address)
    return netaddr_ipv4_new(octets[12], octets[13], octets[14], octets[15])
}

function netaddr_ipv6_to_ipv4(address: IpAddress) -> Result<IpAddress, Error> {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then {
        return Result.error(problem: network.invalid_address("netaddr: invalid IPv6 address"))
    }
    if netaddr_ipv6_is_ipv4_mapped(address) then {
        return netaddr_ipv6_to_ipv4_mapped(address)
    }
    let mutable index = 0
    while index < 6 {
        if segments[index] != 0 then {
            return Result.error(problem: network.invalid_address("netaddr: address is not IPv4-compatible"))
        }
        index += 1
    }
    let octets = netaddr_ipv6_octets(address)
    return netaddr_ipv4_new(octets[12], octets[13], octets[14], octets[15])
}

function netaddr_ipv6_to_canonical(address: IpAddress) -> Result<IpAddress, Error> {
    return network.parse_ip(address.text)
}

function netaddr_ipv6_multicast_scope(address: IpAddress) -> Ipv6MulticastScope {
    let segments = netaddr_ipv6_segments(address)
    if segments.length() != 8 then { return Ipv6MulticastScope.unassigned9 }
    let scope = segments[0] & 15
    if scope == 1 then { return Ipv6MulticastScope.interface_local }
    if scope == 2 then { return Ipv6MulticastScope.link_local }
    if scope == 3 then { return Ipv6MulticastScope.realm_local }
    if scope == 4 then { return Ipv6MulticastScope.admin_local }
    if scope == 5 then { return Ipv6MulticastScope.site_local }
    if scope == 6 then { return Ipv6MulticastScope.unassigned6 }
    if scope == 7 then { return Ipv6MulticastScope.unassigned7 }
    if scope == 8 then { return Ipv6MulticastScope.organization_local }
    if scope == 9 then { return Ipv6MulticastScope.unassigned9 }
    if scope == 10 then { return Ipv6MulticastScope.unassigned_a }
    if scope == 11 then { return Ipv6MulticastScope.unassigned_b }
    if scope == 12 then { return Ipv6MulticastScope.unassigned_c }
    if scope == 13 then { return Ipv6MulticastScope.unassigned_d }
    return Ipv6MulticastScope.global
}

function netaddr_ip_octets(address: IpAddress) -> [integer] {
    when address.family is {
        IpFamily.ipv4 => { return netaddr_ipv4_octets(address) }
        IpFamily.ipv6 => { return netaddr_ipv6_octets(address) }
    }
}

function netaddr_ip_is_v4(address: IpAddress) -> boolean {
    return network.ip_is_ipv4(address)
}

function netaddr_ip_is_v6(address: IpAddress) -> boolean {
    return network.ip_is_ipv6(address)
}

function netaddr_ip_is_benchmarking(address: IpAddress) -> boolean {
    when address.family is {
        IpFamily.ipv4 => { return netaddr_ipv4_is_benchmarking(address) }
        IpFamily.ipv6 => { return netaddr_ipv6_is_benchmarking(address) }
    }
}

function netaddr_ip_is_documentation(address: IpAddress) -> boolean {
    when address.family is {
        IpFamily.ipv4 => { return netaddr_ipv4_is_documentation(address) }
        IpFamily.ipv6 => { return netaddr_ipv6_is_documentation(address) }
    }
}

function netaddr_ip_is_global(address: IpAddress) -> boolean {
    when address.family is {
        IpFamily.ipv4 => { return netaddr_ipv4_is_global(address) }
        IpFamily.ipv6 => { return netaddr_ipv6_is_global(address) }
    }
}

function netaddr_ip_is_multicast(address: IpAddress) -> boolean {
    when address.family is {
        IpFamily.ipv4 => { return netaddr_ipv4_is_multicast(address) }
        IpFamily.ipv6 => { return netaddr_ipv6_is_multicast(address) }
    }
}

function netaddr_ip_to_canonical(address: IpAddress) -> Result<IpAddress, Error> {
    return network.parse_ip(address.text)
}

function netaddr_socket_ip(address: SocketAddress) -> IpAddress {
    return address.ip
}

function netaddr_socket_port(address: SocketAddress) -> integer {
    return address.port
}

function netaddr_socket_new(ip: IpAddress, port: integer) -> Result<SocketAddress, Error> {
    return network.socket_address(ip, port)
}

function netaddr_socket_is_ipv4(address: SocketAddress) -> boolean {
    return network.ip_is_ipv4(address.ip)
}

function netaddr_socket_is_ipv6(address: SocketAddress) -> boolean {
    return network.ip_is_ipv6(address.ip)
}

function netaddr_socket_set_ip(address: SocketAddress, ip: IpAddress) -> SocketAddress {
    return SocketAddress(ip: ip, port: address.port)
}

function netaddr_socket_set_port(address: SocketAddress, port: integer) -> SocketAddress {
    return SocketAddress(ip: address.ip, port: port)
}

function netaddr_socket_parse_ascii(text: string) -> Result<SocketAddress, Error> {
    let size = text.length()
    if size == 0 then {
        return Result.error(problem: network.invalid_address("netaddr.socket_parse_ascii: empty input"))
    }
    let mutable host = ""
    let mutable port_text = ""
    if text[0] == '[' then {
        let closing = strings.index_char(text, ']')
        when closing is {
            Option.some(value: close_index) => {
                if close_index + 2 > size or text[close_index + 1] != ':' then {
                    return Result.error(problem: network.invalid_address("netaddr.socket_parse_ascii: expected ]:port"))
                }
                host = netaddr_substring_text(text, 1, close_index)
                port_text = netaddr_substring_text(text, close_index + 2, size)
            }
            Option.none => {
                return Result.error(problem: network.invalid_address("netaddr.socket_parse_ascii: missing ]"))
            }
        }
    } else {
        let colon = strings.last_index_char(text, ':')
        when colon is {
            Option.some(value: colon_index) => {
                host = netaddr_substring_text(text, 0, colon_index)
                port_text = netaddr_substring_text(text, colon_index + 1, size)
            }
            Option.none => {
                return Result.error(problem: network.invalid_address("netaddr.socket_parse_ascii: missing port"))
            }
        }
    }
    let parsed_port = parse.integer(port_text, 10)
    let mutable port = -1
    when parsed_port is {
        Result.ok(value: value) => { port = value }
        Result.error(problem: e) => {
            return Result.error(problem: network.invalid_address("netaddr.socket_parse_ascii: invalid port"))
        }
    }
    let parsed_ip = network.parse_ip(host)
    when parsed_ip is {
        Result.ok(value: ip) => { return network.socket_address(ip, port) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
