// X standard library: raw IP sockets (module netraw)
//
// Implements Go net.IPConn, DialIP and ListenIP on top of the raw socket
// runtime primitives.  Protocol names (icmp, igmp, tcp, udp, ipv6-icmp) and
// numeric protocol values are accepted as "ip4:icmp" style networks.

module netraw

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
import parse
import strings
import io

record NetfinalIPConn {
    fd: integer,
    local: NetIPAddr,
    remote: NetIPAddr,
    network_name: string,
    connected: boolean,
    closed: [boolean],
}

record NetrawNetwork {
    lower: string,
    proto: integer,
}

function netraw_closed_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "use of closed network connection")
}

function netraw_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netraw_protocol_number(text: string) -> Result<integer, Error> {
    let lower = strings.to_lower(strings.trim(text))
    if lower == "icmp" then { return Result.ok(value: 1) }
    if lower == "igmp" then { return Result.ok(value: 2) }
    if lower == "tcp" then { return Result.ok(value: 6) }
    if lower == "udp" then { return Result.ok(value: 17) }
    if lower == "icmpv6" or lower == "ipv6-icmp" then { return Result.ok(value: 58) }
    let parsed = parse.integer(lower)
    when parsed is {
        Result.ok(value: n) => {
            if n < 0 or n > 255 then {
                return Result.error(problem: netraw_invalid("net: invalid IP protocol " + text))
            }
            return Result.ok(value: n)
        }
        Result.error(problem: _) => {
            return Result.error(problem: netraw_invalid("net: unknown IP protocol " + text))
        }
    }
}

function netraw_parse_network(network_name: string) -> Result<NetrawNetwork, Error> {
    let lower = strings.to_lower(network_name)
    let mutable base = lower
    let mutable proto_text = ""
    when strings.find(lower, ":") is {
        Option.some(value: pos) => {
            base = lower[from 0 until pos]
            proto_text = lower[from pos + 1 until lower.length()]
        }
        Option.none => {}
    }
    if base != "ip" and base != "ip4" and base != "ip6" then {
        return Result.error(problem: netraw_invalid("net: unknown network " + network_name))
    }
    let mutable proto = 0
    if proto_text.length() > 0 then {
        let parsed = netraw_protocol_number(proto_text)
        when parsed is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: n) => { proto = n }
        }
    }
    return Result.ok(value: NetrawNetwork(lower: base, proto: proto))
}

function netraw_ip_text(ip: NetIP) -> string {
    return ip.address.text
}

function netraw_ip_is_v6(ip: NetIP) -> boolean {
    return network.ip_is_ipv6(ip.address)
}

function netraw_zero_ip_addr(v6: boolean) -> NetIPAddr {
    if v6 then {
        return NetIPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), zone: "")
    }
    return NetIPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), zone: "")
}

function netraw_addr_from_fd(fd: integer, peer: boolean, fallback: NetIPAddr) -> NetIPAddr {
    when netsock.get_addr(fd, peer) is {
        Result.ok(value: info) => {
            return netconn.ip_addr_from_info(info)
        }
        Result.error(problem: _) => {}
    }
    return fallback
}

function netraw_open_socket(network_value: NetrawNetwork, v6: boolean) -> Result<integer, Error> {
    let mutable family = "inet"
    if v6 then { family = "inet6" }
    return netconn.socket_open(family, "raw", network_value.proto)
}

function netraw_dial_ip_core(dialer: Option<NetfinalDialer>, network_name: string, laddr: Option<NetIPAddr>, raddr: Option<NetIPAddr>) -> Result<NetfinalIPConn, Error> {
    let parsed_network = netraw_parse_network(network_name)
    let mutable network_value = NetrawNetwork(lower: "ip", proto: 0)
    when parsed_network is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { network_value = value }
    }
    let mutable remote_addr = NetIPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), zone: "")
    when raddr is {
        Option.some(value: addr) => { remote_addr = addr }
        Option.none => {
            return Result.error(problem: netraw_invalid("net: missing address"))
        }
    }
    if remote_addr.ip.address.text.length() == 0 then {
        return Result.error(problem: netraw_invalid("net: missing address"))
    }
    let remote_v6 = netraw_ip_is_v6(remote_addr.ip)
    if network_value.lower == "ip4" and remote_v6 then {
        return Result.error(problem: netraw_invalid("net: IPv6 address with ip4 network"))
    }
    if network_value.lower == "ip6" and not remote_v6 then {
        return Result.error(problem: netraw_invalid("net: IPv4 address with ip6 network"))
    }
    let mutable local_fallback = netraw_zero_ip_addr(remote_v6)
    when laddr is {
        Option.some(value: addr) => {
            if netraw_ip_is_v6(addr.ip) != remote_v6 then {
                return Result.error(problem: netraw_invalid("net: local and remote IP address families differ"))
            }
            if addr.ip.address.text.length() > 0 then {
                local_fallback = addr
            }
        }
        Option.none => {}
    }
    let opened = netraw_open_socket(network_value, remote_v6)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    when dialer is {
        Option.some(value: d) => {
            let ctx = context.background()
            let deadline_ns = netfinal.dialer_min_deadline(d, ctx)
            if netfinal.dialer_canceled(d, deadline_ns) then {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: errors.new(kind: ErrorKind.interrupted, message: "operation was canceled"))
            }
            let raw = netconn.raw_conn_new(fd, network_name)
            when netfinal.dialer_apply_control(d, ctx, network_name, remote_addr.ip.address.text, raw) is {
                Result.error(problem: e) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => {}
            }
        }
        Option.none => {}
    }
    when laddr is {
        Option.some(value: addr) => {
            if addr.ip.address.text.length() > 0 then {
                when netconn.socket_bind(fd, addr.ip.address.text, 0) is {
                    Result.error(problem: e) => {
                        let ignored = netconn.socket_close(fd)
                        return Result.error(problem: e)
                    }
                    Result.ok(value: _) => {}
                }
            }
        }
        Option.none => {}
    }
    when netconn.socket_connect(fd, remote_addr.ip.address.text, 0) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let local_addr = netraw_addr_from_fd(fd, false, local_fallback)
    let remote_bound = netraw_addr_from_fd(fd, true, remote_addr)
    return Result.ok(value: NetfinalIPConn(
        fd: fd,
        local: local_addr,
        remote: remote_bound,
        network_name: network_name,
        connected: true,
        closed: [false]))
}

function netraw_dial_ip(network_name: string, laddr: Option<NetIPAddr>, raddr: Option<NetIPAddr>) -> Result<NetfinalIPConn, Error> {
    return netraw_dial_ip_core(Option.none, network_name, laddr, raddr)
}

function netraw_dialer_dial_ip(dialer: NetfinalDialer, network_name: string, laddr: Option<NetIPAddr>, raddr: Option<NetIPAddr>) -> Result<NetfinalIPConn, Error> {
    return netraw_dial_ip_core(Option.some(value: dialer), network_name, laddr, raddr)
}

function netraw_listen_ip(network_name: string, laddr: Option<NetIPAddr>) -> Result<NetfinalIPConn, Error> {
    let parsed_network = netraw_parse_network(network_name)
    let mutable network_value = NetrawNetwork(lower: "ip", proto: 0)
    when parsed_network is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { network_value = value }
    }
    let mutable v6 = network_value.lower == "ip6"
    let mutable bind_ip = NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4))
    let mutable bound_fallback = netraw_zero_ip_addr(false)
    let mutable have_laddr = false
    when laddr is {
        Option.some(value: addr) => {
            have_laddr = true
            v6 = netraw_ip_is_v6(addr.ip)
            bind_ip = addr.ip
            bound_fallback = addr
        }
        Option.none => {}
    }
    if network_value.lower == "ip4" and v6 then {
        return Result.error(problem: netraw_invalid("net: IPv6 address with ip4 network"))
    }
    if network_value.lower == "ip6" then {
        v6 = true
        if not have_laddr then {
            bind_ip = NetIP(address: network.ip("::", IpFamily.ipv6))
            bound_fallback = netraw_zero_ip_addr(true)
        }
    }
    let mutable bind_text = bind_ip.address.text
    if bind_text.length() == 0 then {
        if v6 then { bind_text = "::" } else { bind_text = "0.0.0.0" }
    }
    let opened = netraw_open_socket(network_value, v6)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    when netconn.socket_bind(fd, bind_text, 0) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let local_addr = netraw_addr_from_fd(fd, false, bound_fallback)
    return Result.ok(value: NetfinalIPConn(
        fd: fd,
        local: local_addr,
        remote: netraw_zero_ip_addr(v6),
        network_name: network_name,
        connected: false,
        closed: [false]))
}

// ------------------------------------------------------------------ IPConn methods

function netraw_ip_conn_local_addr(conn: NetfinalIPConn) -> NetIPAddr {
    return conn.local
}

function netraw_ip_conn_remote_addr(conn: NetfinalIPConn) -> NetIPAddr {
    return conn.remote
}

function netraw_ip_conn_syscall_conn(conn: NetfinalIPConn) -> NetfinalRawConn {
    return NetfinalRawConn(fd: conn.fd, network_name: conn.network_name, closed: conn.closed)
}

function netraw_ip_conn_read(conn: NetfinalIPConn, max_bytes: integer = 65536) -> Result<Bytes, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netraw_invalid("net: negative read size")) }
    return netconn.socket_recv(conn.fd, max_bytes)
}

function netraw_ip_conn_write(conn: NetfinalIPConn, data: Bytes) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    if not conn.connected then {
        return Result.error(problem: netraw_invalid("net: use of Write on unconnected IP connection"))
    }
    return netconn.socket_send_all(conn.fd, data)
}

function netraw_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, NetIPAddr), Error> {
    let received = netsock.socket_recvfrom(fd, max_bytes)
    let mutable data = bytes.new()
    let mutable host = ""
    let mutable port = 0
    when received is {
        Result.ok(value: packet) => {
            let (contents, from_host, from_port) = packet
            data = contents
            host = from_host
            port = from_port
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable ip = NetIP(address: network.ip(host, IpFamily.ipv4))
    when net.parse_ip(host) is {
        Result.ok(value: parsed) => { ip = parsed }
        Result.error(problem: _) => {
            if strings.contains(host, ":") then {
                ip = NetIP(address: network.ip(host, IpFamily.ipv6))
            }
        }
    }
    return Result.ok(value: (data, NetIPAddr(ip: ip, zone: "")))
}

function netraw_ip_conn_read_from(conn: NetfinalIPConn, max_bytes: integer = 65535) -> Result<(Bytes, NetIPAddr), Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netraw_invalid("net: negative read size")) }
    return netraw_recvfrom(conn.fd, max_bytes)
}

function netraw_ip_conn_read_from_ip(conn: NetfinalIPConn, max_bytes: integer = 65535) -> Result<(Bytes, NetIPAddr), Error> {
    return netraw_ip_conn_read_from(conn, max_bytes)
}

function netraw_ip_conn_read_msg_ip(conn: NetfinalIPConn, max_bytes: integer = 65535) -> Result<(Bytes, Bytes, integer, NetIPAddr), Error> {
    when netraw_ip_conn_read_from(conn, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, sender) = pair
            return Result.ok(value: (data, bytes.new(), 0, sender))
        }
    }
}

function netraw_ip_conn_write_to(conn: NetfinalIPConn, data: Bytes, address: NetIPAddr) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    if conn.connected then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "use of WriteTo with pre-connected connection"))
    }
    if address.ip.address.text.length() == 0 then {
        return Result.error(problem: netraw_invalid("net: missing address"))
    }
    return netconn.socket_sendto(conn.fd, data, address.ip.address.text, 0)
}

function netraw_ip_conn_write_to_ip(conn: NetfinalIPConn, data: Bytes, address: NetIPAddr) -> Result<integer, Error> {
    return netraw_ip_conn_write_to(conn, data, address)
}

function netraw_ip_conn_write_msg_ip(conn: NetfinalIPConn, data: Bytes, oob: Bytes, address: NetIPAddr) -> Result<(integer, integer), Error> {
    if bytes.length(oob) > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "net: IP ancillary data is not supported"))
    }
    when netraw_ip_conn_write_to(conn, data, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: (n, 0)) }
    }
}

function netraw_ip_conn_close(conn: NetfinalIPConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    closed[0] = true
    return netconn.socket_close(conn.fd)
}

function netraw_ip_conn_set_deadline(conn: NetfinalIPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    when netsock.set_timeout(conn.fd, true, timeout_ms) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netraw_ip_conn_set_read_deadline(conn: NetfinalIPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    return netsock.set_timeout(conn.fd, true, timeout_ms)
}

function netraw_ip_conn_set_write_deadline(conn: NetfinalIPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netraw_ip_conn_set_read_buffer(conn: NetfinalIPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    return netsock.set_read_buffer(conn.fd, size)
}

function netraw_ip_conn_set_write_buffer(conn: NetfinalIPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    return netsock.set_write_buffer(conn.fd, size)
}

function netraw_ip_conn_file(conn: NetfinalIPConn) -> Result<File, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netraw_closed_error()) }
    when io.from_fd(conn.fd) is {
        Result.ok(value: handle) => { return Result.ok(value: File(handle: handle)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: File(handle: 0))
}
