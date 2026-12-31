// X standard library: raw-fd TCP and UDP connections with socket options
// (module netconn)
//
// Implements the Go net.TCPConn, TCPListener and UDPConn option/deadline
// surface on top of the raw _runtime_socket_* primitives, plus the
// KeepAliveConfig record and socket helpers shared by netfinal/netraw/netunix.

module netconn

import bytes
import errors
import filesystem
import net
import netdns
import network
import netsock
import strings
import time
import io

// ------------------------------------------------------------------ errors

function netconn_closed_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "use of closed network connection")
}

function netconn_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netconn_write_to_connected_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "use of WriteTo with pre-connected connection")
}

// ------------------------------------------------------------------ KeepAliveConfig

record NetfinalKeepAliveConfig {
    enable: boolean,
    idle: Duration,
    interval: Duration,
    count: integer,
}

function netconn_keepalive_config_new() -> NetfinalKeepAliveConfig {
    return NetfinalKeepAliveConfig(
        enable: false,
        idle: time.nanoseconds(0),
        interval: time.nanoseconds(0),
        count: 0)
}

function netconn_keepalive_config_enable(config: NetfinalKeepAliveConfig) -> boolean {
    return config.enable
}

function netconn_keepalive_config_idle(config: NetfinalKeepAliveConfig) -> Duration {
    return config.idle
}

function netconn_keepalive_config_interval(config: NetfinalKeepAliveConfig) -> Duration {
    return config.interval
}

function netconn_keepalive_config_count(config: NetfinalKeepAliveConfig) -> integer {
    return config.count
}

// ------------------------------------------------------------------ RawConn

record NetfinalRawConn {
    fd: integer,
    network_name: string,
    closed: [boolean],
}

function netconn_raw_conn_fd(conn: NetfinalRawConn) -> integer {
    return conn.fd
}

function netconn_raw_conn_control(conn: NetfinalRawConn, hook: function(integer) -> Result<unit, Error>) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return hook(conn.fd)
}

function netconn_raw_conn_read(conn: NetfinalRawConn, hook: function(integer) -> Result<boolean, Error>) -> Result<unit, Error> {
    let mutable closed = conn.closed
    let mutable done = false
    while not done {
        if closed[0] then { return Result.error(problem: netconn_closed_error()) }
        when hook(conn.fd) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: finished) => { done = finished }
        }
    }
    return Result.ok(value: ())
}

function netconn_raw_conn_write(conn: NetfinalRawConn, hook: function(integer) -> Result<boolean, Error>) -> Result<unit, Error> {
    let mutable closed = conn.closed
    let mutable done = false
    while not done {
        if closed[0] then { return Result.error(problem: netconn_closed_error()) }
        when hook(conn.fd) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: finished) => { done = finished }
        }
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------------ raw primitives

function netconn_raw_conn_new(fd: integer, network_name: string) -> NetfinalRawConn {
    return NetfinalRawConn(fd: fd, network_name: network_name, closed: [false])
}

function netconn_socket_open(family: string, kind: string, proto: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_open(family, kind, proto)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netconn_socket_close(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_close(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netconn_socket_bind(fd: integer, host: string, port: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_bind(fd, host, port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netconn_socket_connect(fd: integer, host: string, port: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_connect(fd, host, port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netconn_socket_listen(fd: integer, backlog: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_socket_listen(fd, backlog)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function netconn_socket_accept(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_accept(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netconn_socket_send(fd: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_send(fd, data)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netconn_socket_send_all(fd: integer, data: Bytes) -> Result<integer, Error> {
    let total = bytes.length(data)
    let mutable written = 0
    while written < total {
        let chunk = bytes.slice(data, written, total)
        when netconn_socket_send(fd, chunk) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: count) => {
                if count <= 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.io_failure,
                        message: "net: write made no progress"))
                }
                written += count
            }
        }
    }
    return Result.ok(value: written)
}

function netconn_socket_recv(fd: integer, max_bytes: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_socket_recv(fd, max_bytes)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netconn_socket_sendto(fd: integer, data: Bytes, host: string, port: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_sendto(fd, data, host, port)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

// ------------------------------------------------------------------ address helpers

function netconn_ip_from_info(info: NetsockSockAddr) -> NetIP {
    when net.parse_ip(info.host) is {
        Result.ok(value: ip) => { return ip }
        Result.error(problem: _) => {}
    }
    if info.family_code == 2 then {
        return NetIP(address: network.ip(info.host, IpFamily.ipv4))
    }
    return NetIP(address: network.ip(info.host, IpFamily.ipv6))
}

function netconn_tcp_addr_from_info(info: NetsockSockAddr) -> NetTCPAddr {
    return NetTCPAddr(ip: netconn_ip_from_info(info), port: info.port, zone: "")
}

function netconn_udp_addr_from_info(info: NetsockSockAddr) -> NetUDPAddr {
    return NetUDPAddr(ip: netconn_ip_from_info(info), port: info.port, zone: "")
}

function netconn_ip_addr_from_info(info: NetsockSockAddr) -> NetIPAddr {
    return NetIPAddr(ip: netconn_ip_from_info(info), zone: "")
}

function netconn_zero_tcp_addr(family6: boolean) -> NetTCPAddr {
    if family6 then {
        return NetTCPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), port: 0, zone: "")
    }
    return NetTCPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
}

function netconn_zero_udp_addr(family6: boolean) -> NetUDPAddr {
    if family6 then {
        return NetUDPAddr(ip: NetIP(address: network.ip("::", IpFamily.ipv6)), port: 0, zone: "")
    }
    return NetUDPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), port: 0, zone: "")
}

function netconn_family_name(ip: NetIP) -> string {
    if network.ip_is_ipv6(ip.address) then { return "inet6" }
    return "inet"
}

function netconn_parse_host_port(network_name: string, address: string) -> Result<(string, integer), Error> {
    let mutable text = address
    if text.length() == 0 then {
        return Result.error(problem: netconn_invalid("net: missing address"))
    }
    when net.split_host_port(text) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (host, port_text) = pair
            when net.lookup_port(network_name, port_text) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: port) => {
                    return Result.ok(value: (host, port))
                }
            }
        }
    }
    return Result.error(problem: netconn_invalid("net: invalid address " + address))
}

function netconn_matches_family(network_name: string, ip: NetIP) -> boolean {
    let lower = strings.to_lower(network_name)
    let v6 = network.ip_is_ipv6(ip.address)
    let has4 = strings.contains(lower, "4")
    let has6 = strings.contains(lower, "6")
    if has4 and has6 then { return true }
    if has4 then { return not v6 }
    if has6 then { return v6 }
    return true
}

function netconn_resolve_host(network_name: string, host: string, port: integer, resolver: Option<NetfinalResolver>) -> Result<[NetIP], Error> {
    let lower = strings.to_lower(network_name)
    let mutable result: [NetIP] = []
    if host.length() == 0 then {
        if strings.contains(lower, "6") then {
            result.push(NetIP(address: network.ip("::", IpFamily.ipv6)))
        } else {
            result.push(NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)))
        }
        return Result.ok(value: result)
    }
    when net.parse_ip(host) is {
        Result.ok(value: ip) => {
            if netconn_matches_family(network_name, ip) then {
                result.push(ip)
            }
            return Result.ok(value: result)
        }
        Result.error(problem: _) => {}
    }
    let mutable resolved: [NetIP] = []
    let mutable failed = false
    let mutable failure: Error = netconn_invalid("net: lookup failed")
    when resolver is {
        Option.some(value: custom) => {
            when netdns.resolver_lookup_ip(custom, host) is {
                Result.error(problem: e) => {
                    failed = true
                    failure = e
                }
                Result.ok(value: list) => {
                    let mutable i = 0
                    while i < list.length() {
                        resolved.push(list[i])
                        i += 1
                    }
                }
            }
        }
        Option.none => {
            when network.resolve(host, port) is {
                Result.error(problem: e) => {
                    failed = true
                    failure = e
                }
                Result.ok(value: list) => {
                    let mutable i = 0
                    while i < list.length() {
                        resolved.push(NetIP(address: list[i].ip))
                        i += 1
                    }
                }
            }
        }
    }
    if failed then { return Result.error(problem: failure) }
    let mutable i = 0
    while i < resolved.length() {
        if netconn_matches_family(network_name, resolved[i]) then {
            result.push(resolved[i])
        }
        i += 1
    }
    return Result.ok(value: result)
}

function netconn_socket_address_to_udp(address: SocketAddress) -> NetUDPAddr {
    return NetUDPAddr(ip: NetIP(address: address.ip), port: address.port, zone: "")
}

function netconn_udp_to_socket_address(address: NetUDPAddr) -> SocketAddress {
    return SocketAddress(ip: address.ip.address, port: address.port)
}

// ------------------------------------------------------------------ keep-alive

function netconn_seconds_ceil(d: Duration) -> integer {
    let ns = time.duration_nanoseconds(d)
    if ns <= 0 then { return 0 }
    let sec = (ns + 999999999) / 1000000000
    if sec < 1 then { return 1 }
    return sec
}

function netconn_apply_keepalive_config(fd: integer, config: NetfinalKeepAliveConfig) -> Result<unit, Error> {
    if not config.enable then {
        return netsock.set_keepalive(fd, false)
    }
    when netsock.set_keepalive(fd, true) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    let idle_sec = netconn_seconds_ceil(config.idle)
    if idle_sec > 0 then {
        when netsock.set_tcp_option_seconds(fd, netsock.keepalive_idle_option(), idle_sec) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => {}
        }
    }
    let interval_sec = netconn_seconds_ceil(config.interval)
    if interval_sec > 0 then {
        when netsock.set_tcp_option_seconds(fd, netsock.keepalive_interval_option(), interval_sec) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => {}
        }
    }
    if config.count > 0 then {
        when netsock.set_tcp_option_count(fd, netsock.keepalive_count_option(), config.count) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => {}
        }
    }
    return Result.ok(value: ())
}

function netconn_apply_keepalive(fd: integer, keep_alive: Duration, config: NetfinalKeepAliveConfig) -> Result<unit, Error> {
    let idle_ns = time.duration_nanoseconds(config.idle)
    let interval_ns = time.duration_nanoseconds(config.interval)
    let configured = config.enable or idle_ns != 0 or interval_ns != 0 or config.count != 0
    if configured then {
        return netconn_apply_keepalive_config(fd, config)
    }
    let keep_ns = time.duration_nanoseconds(keep_alive)
    if keep_ns < 0 then {
        return netsock.set_keepalive(fd, false)
    }
    when netsock.set_keepalive(fd, true) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    let mutable seconds = 15
    if keep_ns > 0 then {
        seconds = (keep_ns + 999999999) / 1000000000
        if seconds < 1 then { seconds = 1 }
    }
    when netsock.set_tcp_option_seconds(fd, netsock.keepalive_idle_option(), seconds) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    when netsock.set_tcp_option_seconds(fd, netsock.keepalive_interval_option(), seconds) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return Result.ok(value: ())
}

// ------------------------------------------------------------------ TCP connections

record NetfinalTCPConn {
    fd: integer,
    local: NetTCPAddr,
    remote: NetTCPAddr,
    network_name: string,
    multipath: boolean,
    closed: [boolean],
}

function netconn_tcp_conn_from_fd(fd: integer, network_name: string, multipath: boolean) -> Result<NetfinalTCPConn, Error> {
    let mutable local = netconn_zero_tcp_addr(strings.contains(network_name, "6"))
    let mutable remote = netconn_zero_tcp_addr(strings.contains(network_name, "6"))
    when netsock.get_addr(fd, false) is {
        Result.ok(value: info) => { local = netconn_tcp_addr_from_info(info) }
        Result.error(problem: _) => {}
    }
    when netsock.get_addr(fd, true) is {
        Result.ok(value: info) => { remote = netconn_tcp_addr_from_info(info) }
        Result.error(problem: _) => {}
    }
    return Result.ok(value: NetfinalTCPConn(
        fd: fd,
        local: local,
        remote: remote,
        network_name: network_name,
        multipath: multipath,
        closed: [false]))
}

function netconn_tcp_conn_local_addr(conn: NetfinalTCPConn) -> NetTCPAddr {
    return conn.local
}

function netconn_tcp_conn_remote_addr(conn: NetfinalTCPConn) -> NetTCPAddr {
    return conn.remote
}

function netconn_tcp_conn_multipath_tcp(conn: NetfinalTCPConn) -> boolean {
    return conn.multipath
}

function netconn_tcp_conn_syscall_conn(conn: NetfinalTCPConn) -> NetfinalRawConn {
    return NetfinalRawConn(fd: conn.fd, network_name: conn.network_name, closed: conn.closed)
}

function netconn_tcp_conn_read(conn: NetfinalTCPConn, max_bytes: integer = 65536) -> Result<Bytes, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netconn_invalid("net: negative read size")) }
    return netconn_socket_recv(conn.fd, max_bytes)
}

function netconn_tcp_conn_write(conn: NetfinalTCPConn, data: Bytes) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netconn_socket_send_all(conn.fd, data)
}

function netconn_tcp_conn_close(conn: NetfinalTCPConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    closed[0] = true
    return netconn_socket_close(conn.fd)
}

function netconn_tcp_conn_close_read(conn: NetfinalTCPConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.shutdown(conn.fd, 0)
}

function netconn_tcp_conn_close_write(conn: NetfinalTCPConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.shutdown(conn.fd, 1)
}

function netconn_tcp_conn_set_deadline(conn: NetfinalTCPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    when netsock.set_timeout(conn.fd, true, timeout_ms) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netconn_tcp_conn_set_read_deadline(conn: NetfinalTCPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_timeout(conn.fd, true, timeout_ms)
}

function netconn_tcp_conn_set_write_deadline(conn: NetfinalTCPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netconn_tcp_conn_set_no_delay(conn: NetfinalTCPConn, enabled: boolean) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_nodelay(conn.fd, enabled)
}

function netconn_tcp_conn_set_linger(conn: NetfinalTCPConn, seconds: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_linger(conn.fd, seconds)
}

function netconn_tcp_conn_set_keep_alive(conn: NetfinalTCPConn, enabled: boolean) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_keepalive(conn.fd, enabled)
}

function netconn_tcp_conn_set_keep_alive_period(conn: NetfinalTCPConn, period: Duration) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    let ns = time.duration_nanoseconds(period)
    if ns <= 0 then {
        return netsock.set_keepalive(conn.fd, false)
    }
    when netsock.set_keepalive(conn.fd, true) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    let mutable seconds = (ns + 999999999) / 1000000000
    if seconds < 1 then { seconds = 1 }
    when netsock.set_tcp_option_seconds(conn.fd, netsock.keepalive_idle_option(), seconds) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return netsock.set_tcp_option_seconds(conn.fd, netsock.keepalive_interval_option(), seconds)
}

function netconn_tcp_conn_set_keep_alive_config(conn: NetfinalTCPConn, config: NetfinalKeepAliveConfig) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netconn_apply_keepalive_config(conn.fd, config)
}

function netconn_tcp_conn_set_read_buffer(conn: NetfinalTCPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_read_buffer(conn.fd, size)
}

function netconn_tcp_conn_set_write_buffer(conn: NetfinalTCPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_write_buffer(conn.fd, size)
}

function netconn_tcp_conn_read_from(conn: NetfinalTCPConn, read_chunk: function(integer) -> Result<Bytes, Error>) -> Result<integer, Error> {
    let mutable total = 0
    let mutable done = false
    while not done {
        when read_chunk(65536) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    done = true
                } else {
                    when netconn_tcp_conn_write(conn, chunk) is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: written) => { total += written }
                    }
                }
            }
        }
    }
    return Result.ok(value: total)
}

function netconn_tcp_conn_write_to(conn: NetfinalTCPConn, write_chunk: function(Bytes) -> Result<integer, Error>) -> Result<integer, Error> {
    let mutable total = 0
    let mutable done = false
    while not done {
        when netconn_tcp_conn_read(conn, 65536) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) == 0 then {
                    done = true
                } else {
                    let mutable offset = 0
                    let chunk_len = bytes.length(chunk)
                    while offset < chunk_len {
                        let piece = bytes.slice(chunk, offset, chunk_len)
                        when write_chunk(piece) is {
                            Result.error(problem: e) => { return Result.error(problem: e) }
                            Result.ok(value: written) => {
                                if written <= 0 then {
                                    return Result.error(problem: errors.new(
                                        kind: ErrorKind.io_failure,
                                        message: "net: writer made no progress"))
                                }
                                if written > bytes.length(piece) then {
                                    return Result.error(problem: errors.new(
                                        kind: ErrorKind.io_failure,
                                        message: "net: writer returned an invalid count"))
                                }
                                offset += written
                                total += written
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: total)
}

// ------------------------------------------------------------------ TCP listeners

record NetfinalTCPListener {
    fd: integer,
    local: NetTCPAddr,
    network_name: string,
    multipath: boolean,
    keep_alive: Duration,
    keep_alive_config: NetfinalKeepAliveConfig,
    closed: [boolean],
}

function netconn_tcp_listener_from_fd(fd: integer, network_name: string, multipath: boolean, keep_alive: Duration, config: NetfinalKeepAliveConfig) -> Result<NetfinalTCPListener, Error> {
    let mutable local = netconn_zero_tcp_addr(strings.contains(network_name, "6"))
    when netsock.get_addr(fd, false) is {
        Result.ok(value: info) => { local = netconn_tcp_addr_from_info(info) }
        Result.error(problem: e) => {
            let ignored = netconn_socket_close(fd)
            return Result.error(problem: e)
        }
    }
    return Result.ok(value: NetfinalTCPListener(
        fd: fd,
        local: local,
        network_name: network_name,
        multipath: multipath,
        keep_alive: keep_alive,
        keep_alive_config: config,
        closed: [false]))
}

function netconn_tcp_listener_addr(listener: NetfinalTCPListener) -> NetTCPAddr {
    return listener.local
}

function netconn_tcp_listener_accept(listener: NetfinalTCPListener) -> Result<NetfinalTCPConn, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    let accepted = netconn_socket_accept(listener.fd)
    let mutable cfd = 0
    when accepted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: fd) => { cfd = fd }
    }
    let conn_result = netconn_tcp_conn_from_fd(cfd, listener.network_name, listener.multipath)
    let mutable conn_value = NetfinalTCPConn(
        fd: cfd,
        local: listener.local,
        remote: netconn_zero_tcp_addr(strings.contains(listener.network_name, "6")),
        network_name: listener.network_name,
        multipath: listener.multipath,
        closed: [false])
    when conn_result is {
        Result.ok(value: conn) => { conn_value = conn }
        Result.error(problem: e) => {
            let ignored = netconn_socket_close(cfd)
            return Result.error(problem: e)
        }
    }
    when netconn_apply_keepalive(cfd, listener.keep_alive, listener.keep_alive_config) is {
        Result.error(problem: e) => {
            let ignored = netconn_tcp_conn_close(conn_value)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    return Result.ok(value: conn_value)
}

function netconn_tcp_listener_close(listener: NetfinalTCPListener) -> Result<unit, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    closed[0] = true
    return netconn_socket_close(listener.fd)
}

function netconn_tcp_listener_set_deadline(listener: NetfinalTCPListener, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_timeout(listener.fd, true, timeout_ms)
}

function netconn_tcp_listener_syscall_conn(listener: NetfinalTCPListener) -> NetfinalRawConn {
    return NetfinalRawConn(fd: listener.fd, network_name: listener.network_name, closed: listener.closed)
}

// ------------------------------------------------------------------ UDP connections

record NetfinalUDPConn {
    fd: integer,
    local: NetUDPAddr,
    remote: NetUDPAddr,
    connected: boolean,
    network_name: string,
    closed: [boolean],
}

function netconn_udp_conn_from_fd(fd: integer, network_name: string, connected: boolean) -> Result<NetfinalUDPConn, Error> {
    let family6 = strings.contains(network_name, "6")
    let mutable local = netconn_zero_udp_addr(family6)
    let mutable remote = netconn_zero_udp_addr(family6)
    when netsock.get_addr(fd, false) is {
        Result.ok(value: info) => { local = netconn_udp_addr_from_info(info) }
        Result.error(problem: e) => {
            let ignored = netconn_socket_close(fd)
            return Result.error(problem: e)
        }
    }
    if connected then {
        when netsock.get_addr(fd, true) is {
            Result.ok(value: info) => { remote = netconn_udp_addr_from_info(info) }
            Result.error(problem: e) => {
                let ignored = netconn_socket_close(fd)
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: NetfinalUDPConn(
        fd: fd,
        local: local,
        remote: remote,
        connected: connected,
        network_name: network_name,
        closed: [false]))
}

function netconn_udp_conn_local_addr(conn: NetfinalUDPConn) -> NetUDPAddr {
    return conn.local
}

function netconn_udp_conn_remote_addr(conn: NetfinalUDPConn) -> NetUDPAddr {
    if not conn.connected then {
        return netconn_zero_udp_addr(strings.contains(conn.network_name, "6"))
    }
    return conn.remote
}

function netconn_udp_conn_syscall_conn(conn: NetfinalUDPConn) -> NetfinalRawConn {
    return NetfinalRawConn(fd: conn.fd, network_name: conn.network_name, closed: conn.closed)
}

function netconn_udp_conn_read(conn: NetfinalUDPConn, max_bytes: integer = 65535) -> Result<Bytes, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netconn_invalid("net: negative read size")) }
    return netconn_socket_recv(conn.fd, max_bytes)
}

function netconn_udp_recvfrom(fd: integer, max_bytes: integer) -> Result<(Bytes, NetUDPAddr), Error> {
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
    return Result.ok(value: (data, NetUDPAddr(ip: ip, port: port, zone: "")))
}

function netconn_udp_conn_read_from(conn: NetfinalUDPConn, max_bytes: integer = 65535) -> Result<(Bytes, NetUDPAddr), Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if max_bytes < 0 then { return Result.error(problem: netconn_invalid("net: negative read size")) }
    return netconn_udp_recvfrom(conn.fd, max_bytes)
}

function netconn_udp_conn_read_from_udp_addr_port(conn: NetfinalUDPConn, max_bytes: integer = 65535) -> Result<(Bytes, SocketAddress), Error> {
    when netconn_udp_conn_read_from(conn, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, sender) = pair
            return Result.ok(value: (data, netconn_udp_to_socket_address(sender)))
        }
    }
}

function netconn_udp_conn_read_msg_udp(conn: NetfinalUDPConn, max_bytes: integer = 65535) -> Result<(Bytes, Bytes, integer, NetUDPAddr), Error> {
    when netconn_udp_conn_read_from(conn, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (data, sender) = pair
            return Result.ok(value: (data, bytes.new(), 0, sender))
        }
    }
}

function netconn_udp_conn_read_msg_udp_addr_port(conn: NetfinalUDPConn, max_bytes: integer = 65535) -> Result<(Bytes, Bytes, integer, SocketAddress), Error> {
    when netconn_udp_conn_read_msg_udp(conn, max_bytes) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: quad) => {
            let (data, oob, flags, sender) = quad
            return Result.ok(value: (data, oob, flags, netconn_udp_to_socket_address(sender)))
        }
    }
}

function netconn_udp_conn_write(conn: NetfinalUDPConn, data: Bytes) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if not conn.connected then {
        return Result.error(problem: netconn_invalid("net: use of Write on unconnected UDP connection"))
    }
    return netconn_socket_send_all(conn.fd, data)
}

function netconn_udp_conn_write_to_udp_addr_port(conn: NetfinalUDPConn, data: Bytes, address: SocketAddress) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if conn.connected then { return Result.error(problem: netconn_write_to_connected_error()) }
    return netconn_socket_sendto(conn.fd, data, address.ip.text, address.port)
}

function netconn_udp_conn_write_to(conn: NetfinalUDPConn, data: Bytes, address: NetUDPAddr) -> Result<integer, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    if conn.connected then { return Result.error(problem: netconn_write_to_connected_error()) }
    return netconn_socket_sendto(conn.fd, data, address.ip.address.text, address.port)
}

function netconn_udp_conn_write_msg_udp_addr_port(conn: NetfinalUDPConn, data: Bytes, oob: Bytes, address: SocketAddress) -> Result<(integer, integer), Error> {
    if bytes.length(oob) > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "net: UDP ancillary data is not supported"))
    }
    when netconn_udp_conn_write_to_udp_addr_port(conn, data, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: (n, 0)) }
    }
}

function netconn_udp_conn_write_msg_udp(conn: NetfinalUDPConn, data: Bytes, oob: Bytes, address: NetUDPAddr) -> Result<(integer, integer), Error> {
    if bytes.length(oob) > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.unsupported,
            message: "net: UDP ancillary data is not supported"))
    }
    when netconn_udp_conn_write_to(conn, data, address) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: n) => { return Result.ok(value: (n, 0)) }
    }
}

function netconn_udp_conn_close(conn: NetfinalUDPConn) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    closed[0] = true
    return netconn_socket_close(conn.fd)
}

function netconn_udp_conn_set_deadline(conn: NetfinalUDPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    when netsock.set_timeout(conn.fd, true, timeout_ms) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {}
    }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netconn_udp_conn_set_read_deadline(conn: NetfinalUDPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_timeout(conn.fd, true, timeout_ms)
}

function netconn_udp_conn_set_write_deadline(conn: NetfinalUDPConn, timeout_ms: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_timeout(conn.fd, false, timeout_ms)
}

function netconn_udp_conn_set_read_buffer(conn: NetfinalUDPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_read_buffer(conn.fd, size)
}

function netconn_udp_conn_set_write_buffer(conn: NetfinalUDPConn, size: integer) -> Result<unit, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netsock.set_write_buffer(conn.fd, size)
}

function netconn_fd_to_file(fd: integer) -> Result<File, Error> {
    when io.from_fd(fd) is {
        Result.ok(value: handle) => { return Result.ok(value: File(handle: handle)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: File(handle: 0))
}

function netconn_tcp_conn_file(conn: NetfinalTCPConn) -> Result<File, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netconn_fd_to_file(conn.fd)
}

function netconn_tcp_listener_file(listener: NetfinalTCPListener) -> Result<File, Error> {
    let mutable closed = listener.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netconn_fd_to_file(listener.fd)
}

function netconn_udp_conn_file(conn: NetfinalUDPConn) -> Result<File, Error> {
    let mutable closed = conn.closed
    if closed[0] then { return Result.error(problem: netconn_closed_error()) }
    return netconn_fd_to_file(conn.fd)
}
