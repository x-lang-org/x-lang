// X standard library: Go-style net package (module net)
//
// Implements IP address values and methods, address types (IPAddr, TCPAddr,
// UDPAddr, UnixAddr), CIDR/mask math, host:port helpers, MAC parsing, TCP
// connections/listeners and UDP packet connections on top of the network
// module, resolver helpers built on network.resolve, dialer/listen configs,
// and error value types.  Unix domain socket I/O is unavailable because the
// runtime exposes only TCP/UDP primitives.

module net

import bytes
import errors
import hex
import netaddr
import network
import parse
import strings

constant NET_IPV4LEN = 4
constant NET_IPV6LEN = 16
constant NET_FLAG_UP = 1
constant NET_FLAG_BROADCAST = 2
constant NET_FLAG_LOOPBACK = 4
constant NET_FLAG_POINT_TO_POINT = 8
constant NET_FLAG_MULTICAST = 16
constant NET_FLAG_RUNNING = 32

alias NetFlags = integer

interface NetAddr {
    function network(self) -> string,
    function text(self) -> string,
}

interface NetConn {
    function read(self, max_bytes: integer) -> Result<Bytes, Error>,
    function write(self, data: Bytes) -> Result<integer, Error>,
    function close(self) -> Result<unit, Error>,
    function remote_addr(self) -> string,
}

interface NetListener {
    function accept(self) -> Result<unit, Error>,
    function close(self) -> Result<unit, Error>,
    function addr(self) -> string,
}

interface NetPacketConn {
    function read_from(self, max_bytes: integer) -> Result<Bytes, Error>,
    function write_to(self, data: Bytes) -> Result<integer, Error>,
    function close(self) -> Result<unit, Error>,
}

interface NetError {
    function text(self) -> string,
    function temporary(self) -> boolean,
    function timeout(self) -> boolean,
}

record NetIP {
    address: IpAddress,
}

record NetIPMask {
    octets: Bytes,
}

record NetIPNet {
    ip: NetIP,
    mask: NetIPMask,
}

record NetCIDR {
    ip: NetIP,
    ipnet: NetIPNet,
}

record NetIPAddr {
    ip: NetIP,
    zone: string,
}

record NetTCPAddr {
    ip: NetIP,
    port: integer,
    zone: string,
}

record NetUDPAddr {
    ip: NetIP,
    port: integer,
    zone: string,
}

record NetUnixAddr {
    name: string,
    net: string,
}

record NetHardwareAddr {
    text: string,
}

record NetTCPConn {
    stream: TcpStream,
    remote: NetTCPAddr,
    local: NetTCPAddr,
    closed: boolean,
}

record NetTCPListener {
    listener: TcpListener,
    local: NetTCPAddr,
    closed: boolean,
}

record NetUDPConn {
    socket: UdpSocket,
    local: NetUDPAddr,
    remote: NetUDPAddr,
    connected: boolean,
    closed: boolean,
}

record NetDialer {
    timeout_ms: integer,
    local_ip: string,
    local_port: integer,
}

record NetListenConfig {
    timeout_ms: integer,
}

record NetResolver {
    prefer_go: boolean,
    strict_errors: boolean,
    server: string,
}

record NetMX {
    host: string,
    pref: integer,
}

record NetNS {
    host: string,
}

record NetSRV {
    target: string,
    port: integer,
    priority: integer,
    weight: integer,
}

record NetAddrError {
    addr: string,
    err: string,
}

record NetDNSError {
    name: string,
    server: string,
    is_timeout: boolean,
    is_temporary: boolean,
    is_not_found: boolean,
    err: string,
    unwrap_err: string,
}

record NetDNSConfigError {
    err: string,
}

record NetOpError {
    op: string,
    net: string,
    source: string,
    addr: string,
    err: string,
}

record NetParseError {
    type_name: string,
    text: string,
}

record NetInvalidAddrError {
    addr: string,
}

record NetUnknownNetworkError {
    network: string,
}

// ------------------------------------------------------------------ errors

function net_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function net_addr_error_error(e: NetAddrError) -> string {
    return "address " + e.addr + ": " + e.err
}

function net_addr_error_temporary(e: NetAddrError) -> boolean {
    return false
}

function net_addr_error_timeout(e: NetAddrError) -> boolean {
    return false
}

function net_dns_error_error(e: NetDNSError) -> string {
    let mutable detail = e.err
    if e.is_timeout then { detail = "i/o timeout" }
    else if e.is_temporary then { detail = "temporary failure" }
    else if e.is_not_found then { detail = "no such host" }
    let mutable out = "lookup " + e.name
    if e.server.length() > 0 then {
        out = out + " on " + e.server
    }
    return out + ": " + detail
}

function net_dns_error_temporary(e: NetDNSError) -> boolean {
    return e.is_temporary
}

function net_dns_error_timeout(e: NetDNSError) -> boolean {
    return e.is_timeout
}

function net_dns_error_unwrap(e: NetDNSError) -> string {
    if e.unwrap_err.length() > 0 then { return e.unwrap_err }
    return e.err
}

function net_dns_config_error_error(e: NetDNSConfigError) -> string {
    return "error reading DNS config: " + e.err
}

function net_dns_config_error_temporary(e: NetDNSConfigError) -> boolean {
    return false
}

function net_dns_config_error_timeout(e: NetDNSConfigError) -> boolean {
    return false
}

function net_dns_config_error_unwrap(e: NetDNSConfigError) -> string {
    return e.err
}

function net_op_error_error(e: NetOpError) -> string {
    let mutable out = e.op + " " + e.net
    if e.source.length() > 0 then {
        out = out + " " + e.source
    }
    if e.addr.length() > 0 then {
        out = out + " " + e.addr
    }
    return out + ": " + e.err
}

function net_op_error_temporary(e: NetOpError) -> boolean {
    return false
}

function net_op_error_timeout(e: NetOpError) -> boolean {
    return false
}

function net_op_error_unwrap(e: NetOpError) -> string {
    return e.err
}

function net_parse_error_error(e: NetParseError) -> string {
    return "address " + e.text + ": " + e.type_name
}

function net_parse_error_temporary(e: NetParseError) -> boolean {
    return false
}

function net_parse_error_timeout(e: NetParseError) -> boolean {
    return false
}

function net_invalid_addr_error_error(e: NetInvalidAddrError) -> string {
    return "invalid address " + e.addr
}

function net_invalid_addr_error_temporary(e: NetInvalidAddrError) -> boolean {
    return false
}

function net_invalid_addr_error_timeout(e: NetInvalidAddrError) -> boolean {
    return false
}

function net_unknown_network_error_error(e: NetUnknownNetworkError) -> string {
    return "unknown network " + e.network
}

function net_unknown_network_error_temporary(e: NetUnknownNetworkError) -> boolean {
    return false
}

function net_unknown_network_error_timeout(e: NetUnknownNetworkError) -> boolean {
    return false
}

function net_flags_string(flags: integer) -> string {
    let mutable parts: [string] = []
    if (flags & NET_FLAG_UP) != 0 then { parts.push("up") }
    if (flags & NET_FLAG_BROADCAST) != 0 then { parts.push("broadcast") }
    if (flags & NET_FLAG_LOOPBACK) != 0 then { parts.push("loopback") }
    if (flags & NET_FLAG_POINT_TO_POINT) != 0 then { parts.push("pointtopoint") }
    if (flags & NET_FLAG_MULTICAST) != 0 then { parts.push("multicast") }
    if (flags & NET_FLAG_RUNNING) != 0 then { parts.push("running") }
    if parts.length() == 0 then { return "" }
    return strings.join(parts, "|")
}

// ------------------------------------------------------------------ IP values

function net_parse_ip(text: string) -> Result<NetIP, Error> {
    let parsed = network.parse_ip(text)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: address) => { return Result.ok(value: NetIP(address: address)) }
    }
}

function net_ip_from_address(address: IpAddress) -> NetIP {
    return NetIP(address: address)
}

function net_ip_string(ip: NetIP) -> string {
    return network.ip_text(ip.address)
}

function net_ip_append_text(ip: NetIP, prefix: string) -> string {
    return prefix + net_ip_string(ip)
}

function net_ip_marshal_text(ip: NetIP) -> string {
    return net_ip_string(ip)
}

function net_ip_unmarshal_text(text: string) -> Result<NetIP, Error> {
    return net_parse_ip(text)
}

function net_ip_to4(ip: NetIP) -> Option<NetIP> {
    if network.ip_is_ipv4(ip.address) then {
        return Option.some(value: ip)
    }
    if netaddr.ipv6_is_ipv4_mapped(ip.address) then {
        let converted = netaddr.ipv6_to_ipv4(ip.address)
        when converted is {
            Result.ok(value: address) => { return Option.some(value: NetIP(address: address)) }
            Result.error(problem: e) => { }
        }
    }
    return Option.none
}

function net_ip_to16(ip: NetIP) -> Option<NetIP> {
    if network.ip_is_ipv6(ip.address) then {
        return Option.some(value: ip)
    }
    if network.ip_is_ipv4(ip.address) then {
        let converted = netaddr.ipv4_to_ipv6_mapped(ip.address)
        when converted is {
            Result.ok(value: address) => { return Option.some(value: NetIP(address: address)) }
            Result.error(problem: e) => { }
        }
    }
    return Option.none
}

function net_ip_equal(first: NetIP, second: NetIP) -> boolean {
    return network.ip_equal(first.address, second.address)
}

function net_ip_octets(ip: NetIP) -> [integer] {
    return netaddr.ip_octets(ip.address)
}

function net_ip_is_loopback(ip: NetIP) -> boolean {
    let octets = net_ip_octets(ip)
    if octets.length() == 4 then {
        return octets[0] == 127
    }
    if octets.length() == 16 then {
        let mutable i = 0
        while i < 15 {
            if octets[i] != 0 then { return false }
            i += 1
        }
        return octets[15] == 1
    }
    return false
}

function net_ip_is_unspecified(ip: NetIP) -> boolean {
    return network.ip_is_unspecified(ip.address)
}

function net_ip_is_multicast(ip: NetIP) -> boolean {
    return netaddr.ip_is_multicast(ip.address)
}

function net_ip_is_private(ip: NetIP) -> boolean {
    if network.ip_is_ipv4(ip.address) then {
        return netaddr.ipv4_is_private(ip.address)
    }
    return netaddr.ipv6_is_unique_local(ip.address)
}

function net_ip_is_link_local_unicast(ip: NetIP) -> boolean {
    if network.ip_is_ipv4(ip.address) then {
        return netaddr.ipv4_is_link_local(ip.address)
    }
    return netaddr.ipv6_is_unicast_link_local(ip.address)
}

function net_ip_multicast_scope_byte(ip: NetIP) -> integer {
    let octets = net_ip_octets(ip)
    if octets.length() >= 2 then {
        return octets[1] & 15
    }
    return -1
}

function net_ip_is_interface_local_multicast(ip: NetIP) -> boolean {
    if network.ip_is_ipv4(ip.address) then {
        let octets = net_ip_octets(ip)
        return octets.length() == 4 and octets[0] == 224 and octets[1] == 0 and octets[2] == 0
    }
    return netaddr.ip_is_multicast(ip.address) and net_ip_multicast_scope_byte(ip) == 1
}

function net_ip_is_link_local_multicast(ip: NetIP) -> boolean {
    if network.ip_is_ipv4(ip.address) then {
        let octets = net_ip_octets(ip)
        return octets.length() == 4 and octets[0] == 224 and octets[1] == 0 and octets[2] == 0
    }
    return netaddr.ip_is_multicast(ip.address) and net_ip_multicast_scope_byte(ip) == 2
}

function net_ip_is_global_unicast(ip: NetIP) -> boolean {
    if netaddr.ip_is_multicast(ip.address) then { return false }
    if network.ip_is_unspecified(ip.address) then { return false }
    if net_ip_is_loopback(ip) then { return false }
    if net_ip_is_link_local_unicast(ip) then { return false }
    return true
}

function net_ip_default_mask(ip: NetIP) -> Option<NetIPMask> {
    if not network.ip_is_ipv4(ip.address) then { return Option.none }
    let octets = net_ip_octets(ip)
    let mutable ones = 0
    if octets.length() == 4 then {
        if octets[0] < 128 then { ones = 8 }
        else if octets[0] < 192 then { ones = 16 }
        else if octets[0] < 224 then { ones = 24 }
    }
    if ones == 0 then { return Option.none }
    let mask = net_cidr_mask(ones, 32)
    when mask is {
        Result.ok(value: m) => { return Option.some(value: m) }
        Result.error(problem: e) => { }
    }
    return Option.none
}

function net_ip_mask(ip: NetIP, mask: NetIPMask) -> Result<NetIP, Error> {
    let ip_octets = net_ip_octets(ip)
    let mask_length = bytes.length(mask.octets)
    if mask_length != ip_octets.length() then {
        return Result.error(problem: net_error("net: address and mask length differ"))
    }
    let mutable out: [integer] = []
    let mutable i = 0
    while i < ip_octets.length() {
        out.push(ip_octets[i] & (_runtime_bytes_get(mask.octets, i) & 255))
        i += 1
    }
    if mask_length == 4 then {
        let converted = netaddr.ipv4_from_octets(out)
        when converted is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: address) => { return Result.ok(value: NetIP(address: address)) }
        }
    }
    let converted6 = netaddr.ipv6_from_octets(out)
    when converted6 is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: address) => { return Result.ok(value: NetIP(address: address)) }
    }
}

// ------------------------------------------------------------------ masks and CIDR

function net_cidr_mask(ones: integer, total: integer) -> Result<NetIPMask, Error> {
    if total != 32 and total != 128 then {
        return Result.error(problem: net_error("net: invalid CIDR address: mask size must be 32 or 128"))
    }
    if ones < 0 or ones > total then {
        return Result.error(problem: net_error("net: invalid CIDR address: prefix length out of range"))
    }
    let length = total / 8
    let mutable octets = bytes.new()
    let mutable i = 0
    while i < length {
        let mutable byte_value = 0
        let mutable bit = 7
        while bit >= 0 {
            let index = i * 8 + (7 - bit)
            if index < ones then { byte_value = byte_value | (1 << bit) }
            bit -= 1
        }
        bytes.append(octets, byte_value)
        i += 1
    }
    return Result.ok(value: NetIPMask(octets: octets))
}

function net_ipv4_mask(a: integer, b: integer, c: integer, d: integer) -> Result<NetIPMask, Error> {
    if a < 0 or a > 255 or b < 0 or b > 255 or c < 0 or c > 255 or d < 0 or d > 255 then {
        return Result.error(problem: net_error("net: invalid IPv4 mask"))
    }
    let mutable octets = bytes.new()
    bytes.append(octets, a)
    bytes.append(octets, b)
    bytes.append(octets, c)
    bytes.append(octets, d)
    return Result.ok(value: NetIPMask(octets: octets))
}

function net_ip_mask_size(mask: NetIPMask) -> (integer, integer) {
    let total = bytes.length(mask.octets) * 8
    let mutable ones = 0
    let mutable seen_zero = false
    let mutable i = 0
    while i < bytes.length(mask.octets) {
        let b = _runtime_bytes_get(mask.octets, i) & 255
        let mutable bit = 7
        while bit >= 0 {
            if (b & (1 << bit)) != 0 then {
                if seen_zero then { return (0, 0) }
                ones += 1
            } else {
                seen_zero = true
            }
            bit -= 1
        }
        i += 1
    }
    return (ones, total)
}

function net_ip_mask_string(mask: NetIPMask) -> string {
    return hex.encode(mask.octets)
}

function net_ipnet_contains(net_value: NetIPNet, ip: NetIP) -> boolean {
    let masked = net_ip_mask(ip, net_value.mask)
    when masked is {
        Result.error(problem: e) => { return false }
        Result.ok(value: m) => { return net_ip_equal(m, net_value.ip) }
    }
}

function net_ipnet_network(net_value: NetIPNet) -> string {
    let size = net_ip_mask_size(net_value.mask)
    let (ones, total) = size
    return net_ip_string(net_value.ip) + "/" + string(ones)
}

function net_ipnet_string(net_value: NetIPNet) -> string {
    let size = net_ip_mask_size(net_value.mask)
    let (ones, total) = size
    return net_ip_string(net_value.ip) + "/" + string(ones)
}

function net_parse_cidr(text: string) -> Result<NetCIDR, Error> {
    let slash = strings.find(text, "/")
    let mutable ip_text = ""
    let mutable prefix_text = ""
    when slash is {
        Option.some(value: pos) => {
            ip_text = text[from 0 until pos]
            prefix_text = text[from pos + 1 until text.length()]
        }
        Option.none => { return Result.error(problem: net_error("net: invalid CIDR address: " + text)) }
    }
    let ip_result = net_parse_ip(ip_text)
    let mutable ip = NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4))
    when ip_result is {
        Result.error(problem: e) => { return Result.error(problem: net_error("net: invalid CIDR address: " + text)) }
        Result.ok(value: value) => { ip = value }
    }
    let prefix_result = parse.integer(prefix_text)
    let mutable ones = -1
    when prefix_result is {
        Result.ok(value: n) => { ones = n }
        Result.error(problem: e) => { return Result.error(problem: net_error("net: invalid CIDR address: " + text)) }
    }
    let mutable total = 128
    if network.ip_is_ipv4(ip.address) then { total = 32 }
    let mask_result = net_cidr_mask(ones, total)
    let mutable mask = NetIPMask(octets: bytes.new())
    when mask_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { mask = m }
    }
    let network_ip_result = net_ip_mask(ip, mask)
    let mutable ipnet_ip = ip
    when network_ip_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: m) => { ipnet_ip = m }
    }
    let built_ipnet = NetIPNet(ip: ipnet_ip, mask: mask)
    let built_cidr = NetCIDR(ip: ip, ipnet: built_ipnet)
    return Result.ok(value: built_cidr)
}

function net_ipv4(a: integer, b: integer, c: integer, d: integer) -> Result<NetIP, Error> {
    let parsed = netaddr.ipv4_new(a, b, c, d)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: address) => { return Result.ok(value: NetIP(address: address)) }
    }
}

function net_ipv4_zero() -> NetIP {
    return NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4))
}

function net_ipv4_bcast() -> NetIP {
    return NetIP(address: network.ip("255.255.255.255", IpFamily.ipv4))
}

function net_ipv4_allsys() -> NetIP {
    return NetIP(address: network.ip("224.0.0.1", IpFamily.ipv4))
}

function net_ipv4_allrouter() -> NetIP {
    return NetIP(address: network.ip("224.0.0.2", IpFamily.ipv4))
}

function net_ipv6_zero() -> NetIP {
    return NetIP(address: network.ip("::", IpFamily.ipv6))
}

function net_ipv6_unspecified() -> NetIP {
    return NetIP(address: network.ip("::", IpFamily.ipv6))
}

function net_ipv6_loopback() -> NetIP {
    return NetIP(address: network.ip("::1", IpFamily.ipv6))
}

function net_ipv6_linklocal_allnodes() -> NetIP {
    return NetIP(address: network.ip("ff02::1", IpFamily.ipv6))
}

function net_ipv6_linklocal_allrouters() -> NetIP {
    return NetIP(address: network.ip("ff02::2", IpFamily.ipv6))
}

function net_ipv6_interfacelocal_allnodes() -> NetIP {
    return NetIP(address: network.ip("ff01::1", IpFamily.ipv6))
}

// ------------------------------------------------------------------ host:port

function net_join_host_port(host: string, port: string) -> string {
    if strings.contains(host, ":") then {
        return "[" + host + "]:" + port
    }
    return host + ":" + port
}

function net_split_host_port(hostport: string) -> Result<(string, string), Error> {
    if hostport.length() == 0 then {
        return Result.error(problem: net_error("net: missing address"))
    }
    if hostport[0] == '[' then {
        let close = strings.find(hostport, "]")
        when close is {
            Option.none => { return Result.error(problem: net_error("net: missing ']' in address")) }
            Option.some(value: pos) => {
                if pos + 1 >= hostport.length() or hostport[pos + 1] != ':' then {
                    return Result.error(problem: net_error("net: missing port in address"))
                }
                return Result.ok(value: (hostport[from 1 until pos], hostport[from pos + 2 until hostport.length()]))
            }
        }
    }
    let first_colon = strings.find(hostport, ":")
    when first_colon is {
        Option.none => { return Result.error(problem: net_error("net: missing port in address")) }
        Option.some(value: pos) => { }
    }
    let last_colon = strings.last_index(hostport, ":")
    let mutable last = 0
    when last_colon is {
        Option.some(value: pos) => { last = pos }
        Option.none => { return Result.error(problem: net_error("net: missing port in address")) }
    }
    let mutable count = 0
    let mutable i = 0
    while i < hostport.length() {
        if hostport[i] == ':' then { count += 1 }
        i += 1
    }
    if count > 1 then {
        return Result.error(problem: net_error("net: too many colons in address"))
    }
    return Result.ok(value: (hostport[from 0 until last], hostport[from last + 1 until hostport.length()]))
}

function net_parse_mac(text: string) -> Result<NetHardwareAddr, Error> {
    let trimmed = strings.trim(text)
    let parts = strings.split(trimmed, ":")
    if parts.length() != 6 then {
        return Result.error(problem: net_error("net: invalid MAC address: " + text))
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < 6 {
        if parts[i].length() != 2 then {
            return Result.error(problem: net_error("net: invalid MAC address: " + text))
        }
        let ch0 = parts[i][0]
        let ch1 = parts[i][1]
        let hi = net_hex_digit(ch0)
        let lo = net_hex_digit(ch1)
        if hi < 0 or lo < 0 then {
            return Result.error(problem: net_error("net: invalid MAC address: " + text))
        }
        let value = hi * 16 + lo
        if i > 0 then { out.append_char(':') }
        out.append_char(net_digit_char(value / 16))
        out.append_char(net_digit_char(value % 16))
        i += 1
    }
    return Result.ok(value: NetHardwareAddr(text: strings.to_lower(out.to_string())))
}

function net_hex_digit(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 65 and code <= 70 then { return code - 55 }
    if code >= 97 and code <= 102 then { return code - 87 }
    return -1
}

function net_digit_char(value: integer) -> character {
    let digits = "0123456789abcdef"
    return digits[value]
}

function net_hardware_addr_string(hw: NetHardwareAddr) -> string {
    return hw.text
}

// ------------------------------------------------------------------ addresses

function net_unix_addr_network(addr: NetUnixAddr) -> string {
    if addr.net.length() > 0 then { return addr.net }
    return "unix"
}

function net_unix_addr_string(addr: NetUnixAddr) -> string {
    return addr.name
}

function net_ip_addr_network(addr: NetIPAddr) -> string {
    return "ip"
}

function net_ip_addr_string(addr: NetIPAddr) -> string {
    if addr.zone.length() > 0 then {
        return net_ip_string(addr.ip) + "%" + addr.zone
    }
    return net_ip_string(addr.ip)
}

function net_tcp_addr_network(addr: NetTCPAddr) -> string {
    return "tcp"
}

function net_tcp_addr_string(addr: NetTCPAddr) -> string {
    return net_join_host_port(net_ip_string(addr.ip), string(addr.port))
}

function net_udp_addr_network(addr: NetUDPAddr) -> string {
    return "udp"
}

function net_udp_addr_string(addr: NetUDPAddr) -> string {
    return net_join_host_port(net_ip_string(addr.ip), string(addr.port))
}

function net_tcp_addr_from_addr_port(address: SocketAddress) -> NetTCPAddr {
    return NetTCPAddr(ip: NetIP(address: address.ip), port: address.port, zone: "")
}

function net_udp_addr_from_addr_port(address: SocketAddress) -> NetUDPAddr {
    return NetUDPAddr(ip: NetIP(address: address.ip), port: address.port, zone: "")
}

function net_parse_address_ip(text: string, network_name: string) -> Result<NetIP, Error> {
    let mutable host = text
    let pipe = strings.find(text, "%")
    when pipe is {
        Option.some(value: pos) => { host = text[from 0 until pos] }
        Option.none => { }
    }
    let parsed = net_parse_ip(host)
    when parsed is {
        Result.ok(value: ip) => { return Result.ok(value: ip) }
        Result.error(problem: e) => { }
    }
    let lower = strings.to_lower(network_name)
    if strings.contains(lower, "6") then {
        return Result.ok(value: NetIP(address: network.ip("::", IpFamily.ipv6)))
    }
    return Result.ok(value: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)))
}

function net_resolve_tcp_addr(network_name: string, address: string) -> Result<NetTCPAddr, Error> {
    if address.length() == 0 then {
        let lower = strings.to_lower(network_name)
        if strings.contains(lower, "6") then {
            return Result.ok(value: NetTCPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), port: 0, zone: ""))
        }
        return Result.ok(value: NetTCPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: ""))
    }
    let split = net_split_host_port(address)
    let mutable host = ""
    let mutable port_text = ""
    when split is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (h, p) = pair
            host = h
            port_text = p
        }
    }
    let port_result = parse.integer(port_text)
    let mutable port = 0
    when port_result is {
        Result.error(problem: e) => { return Result.error(problem: net_error("net: invalid port: " + port_text)) }
        Result.ok(value: n) => { port = n }
    }
    if port < 0 or port > 65535 then {
        return Result.error(problem: net_error("net: invalid port: " + port_text))
    }
    let mutable zone = ""
    let pipe = strings.find(host, "%")
    let mutable host_only = host
    when pipe is {
        Option.some(value: pos) => {
            zone = host[from pos + 1 until host.length()]
            host_only = host[from 0 until pos]
        }
        Option.none => { }
    }
    if host_only.length() == 0 then {
        let lower = strings.to_lower(network_name)
        let mutable zero_text = "0.0.0.0"
        if strings.contains(lower, "6") then { zero_text = "::" }
        let zero = net_parse_ip(zero_text)
        when zero is {
            Result.ok(value: ip) => { return Result.ok(value: NetTCPAddr(ip: ip, port: port, zone: zone)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let literal = net_parse_ip(host_only)
    when literal is {
        Result.ok(value: ip) => { return Result.ok(value: NetTCPAddr(ip: ip, port: port, zone: zone)) }
        Result.error(problem: e) => { }
    }
    let resolved = network.resolve(host_only, port)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            if addresses.length() == 0 then {
                return Result.error(problem: net_error("net: no addresses found for " + host_only))
            }
            let first = addresses[0]
            return Result.ok(value: NetTCPAddr(ip: NetIP(address: first.ip), port: port, zone: zone))
        }
    }
}

function net_resolve_udp_addr(network_name: string, address: string) -> Result<NetUDPAddr, Error> {
    let tcp = net_resolve_tcp_addr(network_name, address)
    when tcp is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: t) => { return Result.ok(value: NetUDPAddr(ip: t.ip, port: t.port, zone: t.zone)) }
    }
}

function net_resolve_ip_addr(network_name: string, address: string) -> Result<NetIPAddr, Error> {
    if address.length() == 0 then {
        let lower = strings.to_lower(network_name)
        if strings.contains(lower, "6") then {
            return Result.ok(value: NetIPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), zone: ""))
        }
        return Result.ok(value: NetIPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), zone: ""))
    }
    let mutable host = address
    let mutable zone = ""
    let pipe = strings.find(address, "%")
    when pipe is {
        Option.some(value: pos) => {
            zone = address[from pos + 1 until address.length()]
            host = address[from 0 until pos]
        }
        Option.none => { }
    }
    let literal = net_parse_ip(host)
    when literal is {
        Result.ok(value: ip) => { return Result.ok(value: NetIPAddr(ip: ip, zone: zone)) }
        Result.error(problem: e) => { }
    }
    let resolved = network.resolve(host, 0)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            if addresses.length() == 0 then {
                return Result.error(problem: net_error("net: no addresses found for " + host))
            }
            return Result.ok(value: NetIPAddr(ip: NetIP(address: addresses[0].ip), zone: zone))
        }
    }
}

// ------------------------------------------------------------------ resolver

function net_service_port(service: string) -> integer {
    let lower = strings.to_lower(service)
    if lower == "http" then { return 80 }
    if lower == "https" then { return 443 }
    if lower == "smtp" then { return 25 }
    if lower == "domain" or lower == "dns" then { return 53 }
    if lower == "ssh" then { return 22 }
    if lower == "ftp" then { return 21 }
    if lower == "telnet" then { return 23 }
    if lower == "pop3" then { return 110 }
    if lower == "imap" then { return 143 }
    if lower == "ntp" then { return 123 }
    return -1
}

function net_lookup_port(network_name: string, service: string) -> Result<integer, Error> {
    let parsed = parse.integer(service)
    when parsed is {
        Result.ok(value: n) => {
            if n < 0 or n > 65535 then {
                return Result.error(problem: net_error("net: invalid port: " + service))
            }
            return Result.ok(value: n)
        }
        Result.error(problem: e) => { }
    }
    let known = net_service_port(service)
    if known >= 0 then { return Result.ok(value: known) }
    return Result.error(problem: net_error("net: unknown port: " + service))
}

function net_lookup_host(host: string) -> Result<[string], Error> {
    let literal = net_parse_ip(host)
    let mutable result: [string] = []
    when literal is {
        Result.ok(value: ip) => {
            result.push(net_ip_string(ip))
            return Result.ok(value: result)
        }
        Result.error(problem: e) => { }
    }
    let resolved = network.resolve(host, 0)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            let mutable i = 0
            while i < addresses.length() {
                result.push(network.ip_text(addresses[i].ip))
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function net_lookup_ip(host: string) -> Result<[NetIP], Error> {
    let literal = net_parse_ip(host)
    let mutable result: [NetIP] = []
    when literal is {
        Result.ok(value: ip) => {
            result.push(ip)
            return Result.ok(value: result)
        }
        Result.error(problem: e) => { }
    }
    let resolved = network.resolve(host, 0)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addresses) => {
            let mutable i = 0
            while i < addresses.length() {
                result.push(NetIP(address: addresses[i].ip))
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function net_lookup_ip_addr(host: string) -> Result<[NetIPAddr], Error> {
    let ips = net_lookup_ip(host)
    let mutable result: [NetIPAddr] = []
    when ips is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => {
            let mutable i = 0
            while i < list.length() {
                result.push(NetIPAddr(ip: list[i], zone: ""))
                i += 1
            }
            return Result.ok(value: result)
        }
    }
}

function net_default_resolver() -> NetResolver {
    return NetResolver(prefer_go: false, strict_errors: false, server: "")
}

function net_resolver_lookup_host(resolver: NetResolver, host: string) -> Result<[string], Error> {
    return net_lookup_host(host)
}

function net_resolver_lookup_ip(resolver: NetResolver, host: string) -> Result<[NetIP], Error> {
    return net_lookup_ip(host)
}

function net_resolver_lookup_ip_addr(resolver: NetResolver, host: string) -> Result<[NetIPAddr], Error> {
    return net_lookup_ip_addr(host)
}

function net_resolver_lookup_net_ip(resolver: NetResolver, host: string) -> Result<[NetIP], Error> {
    return net_lookup_ip(host)
}

function net_resolver_lookup_port(resolver: NetResolver, network_name: string, service: string) -> Result<integer, Error> {
    return net_lookup_port(network_name, service)
}

// ------------------------------------------------------------------ TCP

function net_tcp_addr_zero(network_name: string) -> NetTCPAddr {
    let lower = strings.to_lower(network_name)
    if strings.contains(lower, "6") then {
        return NetTCPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), port: 0, zone: "")
    }
    return NetTCPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
}

function net_tcp_addr_to_socket(address: NetTCPAddr) -> Result<SocketAddress, Error> {
    return network.socket_address(address.ip.address, address.port)
}

function net_dial_tcp(network_name: string, remote: NetTCPAddr) -> Result<NetTCPConn, Error> {
    let socket_result = net_tcp_addr_to_socket(remote)
    let mutable socket = SocketAddress(ip: network.ip("0.0.0.0", IpFamily.ipv4), port: 0)
    when socket_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sa) => { socket = sa }
    }
    let connected = network.tcp_connect(socket)
    when connected is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: stream) => {
            return Result.ok(value: NetTCPConn(stream: stream, remote: remote, local: net_tcp_addr_zero(network_name), closed: false))
        }
    }
}

function net_dial_tcp_address(network_name: string, address: string) -> Result<NetTCPConn, Error> {
    let resolved = net_resolve_tcp_addr(network_name, address)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: remote) => { return net_dial_tcp(network_name, remote) }
    }
}

function net_dial(network_name: string, address: string) -> Result<NetTCPConn, Error> {
    let lower = strings.to_lower(network_name)
    if lower == "tcp" or lower == "tcp4" or lower == "tcp6" then {
        return net_dial_tcp_address(network_name, address)
    }
    return Result.error(problem: net_error("net: unsupported network: " + network_name))
}

function net_dial_timeout(network_name: string, address: string, timeout_ms: integer) -> Result<NetTCPConn, Error> {
    let result = net_dial(network_name, address)
    when result is {
        Result.ok(value: conn_value) => {
            if timeout_ms > 0 then {
                let mutable conn = conn_value
                let set = network.stream_set_timeout(conn.stream, timeout_ms)
            }
            return Result.ok(value: conn_value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net_tcp_conn_remote_addr(conn: NetTCPConn) -> NetTCPAddr {
    return conn.remote
}

function net_tcp_conn_local_addr(conn: NetTCPConn) -> NetTCPAddr {
    return conn.local
}

function net_tcp_conn_read(mutable conn: NetTCPConn, max_bytes: integer) -> Result<Bytes, Error> {
    if conn.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    return network.stream_read(conn.stream, max_bytes)
}

function net_tcp_conn_write(mutable conn: NetTCPConn, data: Bytes) -> Result<integer, Error> {
    if conn.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    return network.stream_write_all(conn.stream, data)
}

function net_tcp_conn_close(mutable conn: NetTCPConn) -> Result<unit, Error> {
    conn.closed = true
    return network.stream_close(conn.stream)
}

function net_tcp_conn_close_write(mutable conn: NetTCPConn) -> Result<unit, Error> {
    if conn.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    return network.stream_shutdown_write(conn.stream)
}

function net_tcp_conn_set_deadline(mutable conn: NetTCPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function net_tcp_conn_set_read_deadline(mutable conn: NetTCPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function net_tcp_conn_set_write_deadline(mutable conn: NetTCPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.stream_set_timeout(conn.stream, deadline_ms)
}

function net_listen_tcp(network_name: string, local: NetTCPAddr) -> Result<NetTCPListener, Error> {
    let socket_result = net_tcp_addr_to_socket(local)
    let mutable socket = SocketAddress(ip: network.ip("0.0.0.0", IpFamily.ipv4), port: 0)
    when socket_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sa) => { socket = sa }
    }
    let listening = network.tcp_listen(socket)
    when listening is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: listener) => {
            let bound = NetTCPAddr(ip: NetIP(address: listener.address.ip), port: listener.address.port, zone: local.zone)
            return Result.ok(value: NetTCPListener(listener: listener, local: bound, closed: false))
        }
    }
}

function net_listen(network_name: string, address: string) -> Result<NetTCPListener, Error> {
    let lower = strings.to_lower(network_name)
    if lower == "tcp" or lower == "tcp4" or lower == "tcp6" then {
        let resolved = net_resolve_tcp_addr(network_name, address)
        when resolved is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: local) => { return net_listen_tcp(network_name, local) }
        }
    }
    return Result.error(problem: net_error("net: unsupported network: " + network_name))
}

function net_tcp_listener_accept(mutable listener: NetTCPListener) -> Result<NetTCPConn, Error> {
    if listener.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    let accepted = network.tcp_accept(listener.listener)
    when accepted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: connection) => {
            let peer = connection.peer
            let remote = NetTCPAddr(ip: NetIP(address: peer.ip), port: peer.port, zone: "")
            return Result.ok(value: NetTCPConn(stream: connection.stream, remote: remote, local: listener.local, closed: false))
        }
    }
}

function net_tcp_listener_accept_tcp(mutable listener: NetTCPListener) -> Result<NetTCPConn, Error> {
    return net_tcp_listener_accept(listener)
}

function net_tcp_listener_addr(listener: NetTCPListener) -> NetTCPAddr {
    return listener.local
}

function net_tcp_listener_close(mutable listener: NetTCPListener) -> Result<unit, Error> {
    listener.closed = true
    return network.listener_close(listener.listener)
}

function net_tcp_listener_set_deadline(mutable listener: NetTCPListener, deadline_ms: integer) -> Result<unit, Error> {
    return network.listener_set_timeout(listener.listener, deadline_ms)
}

// ------------------------------------------------------------------ UDP

function net_udp_addr_to_socket(address: NetUDPAddr) -> Result<SocketAddress, Error> {
    return network.socket_address(address.ip.address, address.port)
}

function net_udp_conn_local_addr(conn: NetUDPConn) -> NetUDPAddr {
    return conn.local
}

function net_udp_conn_remote_addr(conn: NetUDPConn) -> NetUDPAddr {
    return conn.remote
}

function net_udp_conn_read_from(mutable conn: NetUDPConn, max_bytes: integer) -> Result<(Bytes, NetUDPAddr), Error> {
    if conn.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    let received = network.udp_receive_from(conn.socket, max_bytes)
    when received is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: datagram) => {
            let addr = NetUDPAddr(ip: NetIP(address: datagram.sender.ip), port: datagram.sender.port, zone: "")
            return Result.ok(value: (datagram.data, addr))
        }
    }
}

function net_udp_conn_read_from_udp(mutable conn: NetUDPConn, max_bytes: integer) -> Result<(Bytes, NetUDPAddr), Error> {
    return net_udp_conn_read_from(conn, max_bytes)
}

function net_udp_conn_read(mutable conn: NetUDPConn, max_bytes: integer) -> Result<Bytes, Error> {
    let result = net_udp_conn_read_from(conn, max_bytes)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, sender) = pair
            return Result.ok(value: data)
        }
    }
}

function net_udp_conn_write_to(mutable conn: NetUDPConn, data: Bytes, address: NetUDPAddr) -> Result<integer, Error> {
    if conn.closed then { return Result.error(problem: net_error("net: use of closed network connection")) }
    let socket_result = net_udp_addr_to_socket(address)
    when socket_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sa) => { return network.udp_send_to(conn.socket, sa, data) }
    }
}

function net_udp_conn_write_to_udp(mutable conn: NetUDPConn, data: Bytes, address: NetUDPAddr) -> Result<integer, Error> {
    return net_udp_conn_write_to(conn, data, address)
}

function net_udp_conn_write(mutable conn: NetUDPConn, data: Bytes) -> Result<integer, Error> {
    if not conn.connected then {
        return Result.error(problem: net_error("net: use of WriteTo with pre-connected connection"))
    }
    return net_udp_conn_write_to(conn, data, conn.remote)
}

function net_udp_conn_close(mutable conn: NetUDPConn) -> Result<unit, Error> {
    conn.closed = true
    return network.udp_close(conn.socket)
}

function net_udp_conn_set_deadline(mutable conn: NetUDPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.udp_set_timeout(conn.socket, deadline_ms)
}

function net_udp_conn_set_read_deadline(mutable conn: NetUDPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.udp_set_timeout(conn.socket, deadline_ms)
}

function net_udp_conn_set_write_deadline(mutable conn: NetUDPConn, deadline_ms: integer) -> Result<unit, Error> {
    return network.udp_set_timeout(conn.socket, deadline_ms)
}

function net_listen_udp(network_name: string, local: NetUDPAddr) -> Result<NetUDPConn, Error> {
    let socket_result = net_udp_addr_to_socket(local)
    let mutable socket = SocketAddress(ip: network.ip("0.0.0.0", IpFamily.ipv4), port: 0)
    when socket_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sa) => { socket = sa }
    }
    let bound = network.udp_bind(socket)
    when bound is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: udp_socket) => {
            let local_address = network.udp_local_address(udp_socket)
            let local_udp = NetUDPAddr(ip: NetIP(address: local_address.ip), port: local_address.port, zone: local.zone)
            let remote_zero = NetUDPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
            return Result.ok(value: NetUDPConn(socket: udp_socket, local: local_udp, remote: remote_zero, connected: false, closed: false))
        }
    }
}

function net_listen_packet(network_name: string, address: string) -> Result<NetUDPConn, Error> {
    let lower = strings.to_lower(network_name)
    if not strings.starts_with(lower, "udp") then {
        return Result.error(problem: net_error("net: unsupported network: " + network_name))
    }
    let mutable addr_text = address
    if addr_text.length() == 0 then { addr_text = ":0" }
    let resolved = net_resolve_udp_addr(network_name, addr_text)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: local) => { return net_listen_udp(network_name, local) }
    }
}

function net_dial_udp(network_name: string, remote: NetUDPAddr) -> Result<NetUDPConn, Error> {
    let lower = strings.to_lower(network_name)
    let mutable bind_network = "udp"
    if strings.contains(lower, "4") then { bind_network = "udp4" }
    if strings.contains(lower, "6") then { bind_network = "udp6" }
    let mutable any_text = "0.0.0.0:0"
    if bind_network == "udp6" then { any_text = "[::]:0" }
    let local_result = net_resolve_udp_addr(bind_network, any_text)
    let mutable local = NetUDPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
    when local_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: l) => { local = l }
    }
    let bound = net_listen_udp(bind_network, local)
    when bound is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn_value) => {
            let mutable conn = conn_value
            conn.remote = remote
            conn.connected = true
            return Result.ok(value: conn)
        }
    }
}

function net_dial_udp_address(network_name: string, address: string) -> Result<NetUDPConn, Error> {
    let resolved = net_resolve_udp_addr(network_name, address)
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: remote) => { return net_dial_udp(network_name, remote) }
    }
}

// ------------------------------------------------------------------ dialer/listen config

function net_dialer_new() -> NetDialer {
    return NetDialer(timeout_ms: 0, local_ip: "", local_port: 0)
}

function net_dialer_dial(dialer: NetDialer, network_name: string, address: string) -> Result<NetTCPConn, Error> {
    return net_dial_timeout(network_name, address, dialer.timeout_ms)
}

function net_dialer_dial_tcp(dialer: NetDialer, network_name: string, address: string) -> Result<NetTCPConn, Error> {
    return net_dial_timeout(network_name, address, dialer.timeout_ms)
}

function net_dialer_dial_udp(dialer: NetDialer, network_name: string, address: string) -> Result<NetUDPConn, Error> {
    let result = net_dial_udp_address(network_name, address)
    when result is {
        Result.ok(value: conn_value) => {
            if dialer.timeout_ms > 0 then {
                let mutable conn = conn_value
                let set = network.udp_set_timeout(conn.socket, dialer.timeout_ms)
            }
            return Result.ok(value: conn_value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function net_listen_config_listen(config_value: NetListenConfig, network_name: string, address: string) -> Result<NetTCPListener, Error> {
    return net_listen(network_name, address)
}

function net_listen_config_listen_packet(config_value: NetListenConfig, network_name: string, address: string) -> Result<NetUDPConn, Error> {
    return net_listen_packet(network_name, address)
}


// ------------------------------------------------------ round-4 net helpers

function net_err_closed() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "use of closed network connection")
}

function net_err_write_to_connected() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "write to a connected socket")
}

// Buffers is a list of byte slices consumed sequentially by Read and WriteTo.
record NetBuffers {
    chunks: [Bytes],
    chunk_index: integer,
    chunk_offset: integer,
}

function net_buffers_new(chunks: [Bytes]) -> NetBuffers {
    let mutable copied: [Bytes] = []
    let mutable i = 0
    while i < chunks.length() {
        copied.push(chunks[i])
        i += 1
    }
    return NetBuffers(chunks: copied, chunk_index: 0, chunk_offset: 0)
}

function net_buffers_remaining(buffers: NetBuffers) -> integer {
    let mutable total = 0
    let mut_idx = buffers.chunk_index
    let mut_off = buffers.chunk_offset
    let mutable i = mut_idx
    while i < buffers.chunks.length() {
        let chunk_len = bytes.length(buffers.chunks[i])
        if i == mut_idx then {
            if chunk_len > mut_off then { total += chunk_len - mut_off }
        } else {
            total += chunk_len
        }
        i += 1
    }
    return total
}

function net_buffers_read(mutable buffers: NetBuffers, destination: Bytes) -> Result<integer, Error> {
    let mutable written = 0
    let mutable index = buffers.chunk_index
    let mutable offset = buffers.chunk_offset
    while index < buffers.chunks.length() {
        let chunk = buffers.chunks[index]
        let chunk_len = bytes.length(chunk)
        if offset < chunk_len then {
            let piece = bytes.slice(chunk, offset, chunk_len)
            bytes.append_bytes(destination, piece)
            written += chunk_len - offset
        }
        index += 1
        offset = 0
    }
    buffers.chunk_index = index
    buffers.chunk_offset = offset
    return Result.ok(value: written)
}

function net_buffers_write_to(mutable buffers: NetBuffers, writer: function(Bytes) -> Result<integer, Error>) -> Result<integer, Error> {
    let mutable total = 0
    let mutable index = buffers.chunk_index
    let mutable offset = buffers.chunk_offset
    while index < buffers.chunks.length() {
        let chunk = buffers.chunks[index]
        let chunk_len = bytes.length(chunk)
        if offset < chunk_len then {
            let piece = bytes.slice(chunk, offset, chunk_len)
            let result = writer(piece)
            when result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: count) => {
                    if count < 0 or count > bytes.length(piece) then {
                        return Result.error(problem: net_error("net: invalid write count"))
                    }
                    total += count
                    if count < bytes.length(piece) then {
                        // partial progress: update offset and stop
                        buffers.chunk_index = index
                        buffers.chunk_offset = offset + count
                        return Result.ok(value: total)
                    }
                }
            }
        }
        index += 1
        offset = 0
    }
    buffers.chunk_index = index
    buffers.chunk_offset = offset
    return Result.ok(value: total)
}

function net_tcp_addr_addr_port(addr: NetTCPAddr) -> Result<SocketAddress, Error> {
    return network.socket_address(addr.ip.address, addr.port)
}

function net_udp_addr_addr_port(addr: NetUDPAddr) -> Result<SocketAddress, Error> {
    return network.socket_address(addr.ip.address, addr.port)
}

function net_resolve_unix_addr(network_name: string, address: string) -> Result<NetUnixAddr, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "unix" and lower != "unixgram" and lower != "unixpacket" then {
        return Result.error(problem: net_error("net: unknown network " + network_name))
    }
    return Result.ok(value: NetUnixAddr(name: address, net: lower))
}
