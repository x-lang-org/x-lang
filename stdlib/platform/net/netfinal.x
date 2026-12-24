// X standard library: final Go net API additions (module netfinal)
//
// Implements the remaining TCP/UDP address helpers, in-memory full-duplex
// net.Pipe connections with deadlines, Dialer/ListenConfig/KeepAliveConfig
// records and methods, and adapter helpers built on the runtime network
// primitives.  Socket options, Unix-domain sockets, DNS record queries and
// interface enumeration live in companion modules when backed by runtime
// capabilities.

module netfinal

import bytes
import context
import errors
import net
import netaddr
import netconn
import netdns
import netif
import network
import netsock
import os
import strings
import sync
import threadx
import time

// ------------------------------------------------------------------ interfaces

interface NetfinalConn {
    function local_addr(self) -> string,
    function remote_addr(self) -> string,
    function read(self, max_bytes: integer) -> Result<Bytes, Error>,
    function write(self, data: Bytes) -> Result<integer, Error>,
    function close(self) -> Result<unit, Error>,
    function set_deadline(self, deadline_ms: integer) -> Result<unit, Error>,
    function set_read_deadline(self, deadline_ms: integer) -> Result<unit, Error>,
    function set_write_deadline(self, deadline_ms: integer) -> Result<unit, Error>,
}

// ------------------------------------------------------------------ errors

function netfinal_invalid_input(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netfinal_unsupported(message: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: message)
}

function netfinal_closed_pipe_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_state, message: "io: read/write on closed pipe")
}

function netfinal_timeout_error() -> Error {
    return errors.new(kind: ErrorKind.would_block, message: "i/o timeout")
}

function netfinal_canceled_error() -> Error {
    return errors.new(kind: ErrorKind.interrupted, message: "operation was canceled")
}

// ------------------------------------------------------------------ sync helpers

function netfinal_lock(mutex: SyncMutex) {
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { _runtime_fail("netfinal: mutex lock failed: " + e.message) }
    }
}

function netfinal_unlock(mutex: SyncMutex) {
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { _runtime_fail("netfinal: mutex unlock failed: " + e.message) }
    }
}

// Wait on a condition variable while holding mutex.  deadline_ns is an
// absolute monotonic nanosecond timestamp, or 0/negative for no deadline.
// Returns an error with kind would_block when the deadline expires.
function netfinal_wait_cond(cond: Condvar, mutex: SyncMutex, deadline_ns: integer) -> Result<unit, Error> {
    if deadline_ns <= 0 then {
        return threadx_condvar_wait(cond, mutex)
    }
    let now = _runtime_time_monotonic_ns()
    if now >= deadline_ns then {
        return Result.error(problem: netfinal_timeout_error())
    }
    let remaining = deadline_ns - now
    when threadx_condvar_wait_timeout(cond, mutex, time.nanoseconds(remaining)) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function netfinal_deadline_from_ms(deadline_ms: integer) -> integer {
    if deadline_ms <= 0 then {
        return 0
    }
    let now = _runtime_time_monotonic_ns()
    let add = deadline_ms * 1000000
    if add < 0 then {
        return 0
    }
    return now + add
}

// ------------------------------------------------------------------ KeepAliveConfig

function netfinal_keepalive_config_new() -> NetfinalKeepAliveConfig {
    return NetfinalKeepAliveConfig(
        enable: false,
        idle: time.nanoseconds(0),
        interval: time.nanoseconds(0),
        count: 0)
}

function netfinal_keepalive_config_enable(config: NetfinalKeepAliveConfig) -> boolean {
    return config.enable
}

function netfinal_keepalive_config_idle(config: NetfinalKeepAliveConfig) -> Duration {
    return config.idle
}

function netfinal_keepalive_config_interval(config: NetfinalKeepAliveConfig) -> Duration {
    return config.interval
}

function netfinal_keepalive_config_count(config: NetfinalKeepAliveConfig) -> integer {
    return config.count
}

// ------------------------------------------------------------------ Dialer

choice NetfinalAddr {
    tcp_addr(value: NetTCPAddr),
    udp_addr(value: NetUDPAddr),
    ip_addr(value: NetIPAddr),
    unix_addr(value: NetUnixAddr),
}

record NetfinalDialer {
    timeout: Duration,
    deadline: Option<Instant>,
    cancel: Option<function() -> boolean>,
    control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>,
    control_context: Option<function(Context, string, string, NetfinalRawConn) -> Result<unit, Error>>,
    dual_stack: boolean,
    fallback_delay: Duration,
    keep_alive: Duration,
    keep_alive_config: NetfinalKeepAliveConfig,
    local_addr: Option<NetfinalAddr>,
    resolver: Option<NetfinalResolver>,
    multipath_tcp: boolean,
}

function netfinal_dialer_new() -> NetfinalDialer {
    return NetfinalDialer(
        timeout: time.nanoseconds(0),
        deadline: Option.none,
        cancel: Option.none,
        control: Option.none,
        control_context: Option.none,
        dual_stack: false,
        fallback_delay: time.milliseconds(300),
        keep_alive: time.nanoseconds(0),
        keep_alive_config: netfinal_keepalive_config_new(),
        local_addr: Option.none,
        resolver: Option.none,
        multipath_tcp: false)
}

function netfinal_dialer_multipath_tcp(dialer: NetfinalDialer) -> boolean {
    return dialer.multipath_tcp
}

function netfinal_dialer_set_multipath_tcp(mutable dialer: NetfinalDialer, enabled: boolean) -> Result<unit, Error> {
    dialer.multipath_tcp = enabled
    return Result.ok(value: ())
}

function netfinal_dialer_min_deadline(dialer: NetfinalDialer, ctx: Context) -> integer {
    let mutable deadline = 0
    when dialer.deadline is {
        Option.some(value: instant) => {
            if instant.nanoseconds > 0 then { deadline = instant.nanoseconds }
        }
        Option.none => {}
    }
    let timeout_ns = time.duration_nanoseconds(dialer.timeout)
    if timeout_ns > 0 then {
        let candidate = _runtime_time_monotonic_ns() + timeout_ns
        if deadline == 0 or candidate < deadline then { deadline = candidate }
    }
    when context.deadline(ctx) is {
        Option.some(value: instant) => {
            if instant.nanoseconds > 0 then {
                if deadline == 0 or instant.nanoseconds < deadline then {
                    deadline = instant.nanoseconds
                }
            }
        }
        Option.none => {}
    }
    return deadline
}

function netfinal_dialer_canceled(dialer: NetfinalDialer, deadline_ns: integer) -> boolean {
    when dialer.cancel is {
        Option.some(value: check) => {
            if check() then { return true }
        }
        Option.none => {}
    }
    if deadline_ns > 0 and _runtime_time_monotonic_ns() >= deadline_ns then {
        return true
    }
    return false
}

function netfinal_deadline_remaining_ms(deadline_ns: integer) -> integer {
    if deadline_ns <= 0 then { return 0 }
    let now = _runtime_time_monotonic_ns()
    if now >= deadline_ns then { return -1 }
    return (deadline_ns - now + 999999) / 1000000
}

function netfinal_dialer_apply_control(dialer: NetfinalDialer, ctx: Context, network_name: string, address: string, raw: NetfinalRawConn) -> Result<unit, Error> {
    when dialer.control is {
        Option.some(value: hook) => {
            when hook(network_name, address, raw) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => {}
            }
        }
        Option.none => {}
    }
    when dialer.control_context is {
        Option.some(value: hook) => {
            when hook(ctx, network_name, address, raw) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => {}
            }
        }
        Option.none => {}
    }
    return Result.ok(value: ())
}

function netfinal_dialer_dial_one(dialer: NetfinalDialer, ctx: Context, lower: string, address: string, ip: NetIP, port: integer, proto: integer, deadline_ns: integer) -> Result<NetfinalTCPConn, Error> {
    let family = netconn.family_name(ip)
    let opened = netconn.socket_open(family, "stream", proto)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let raw = netconn.raw_conn_new(fd, lower)
    when netfinal_dialer_apply_control(dialer, ctx, lower, address, raw) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    when dialer.local_addr is {
        Option.some(value: addr_choice) => {
            when addr_choice is {
                NetfinalAddr.tcp_addr(value: la) => {
                    let mismatch = (family == "inet" and network.ip_is_ipv6(la.ip.address)) or (family == "inet6" and network.ip_is_ipv4(la.ip.address))
                    if mismatch then {
                        let ignored = netconn.socket_close(fd)
                        return Result.error(problem: netfinal_invalid_input("netfinal.dialer: local address family does not match remote address"))
                    }
                    when netconn.socket_bind(fd, la.ip.address.text, la.port) is {
                        Result.error(problem: e) => {
                            let ignored = netconn.socket_close(fd)
                            return Result.error(problem: e)
                        }
                        Result.ok(value: _) => {}
                    }
                }
                NetfinalAddr.udp_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netfinal_unsupported("netfinal.dialer: local UDP address cannot be used for a TCP dial"))
                }
                NetfinalAddr.ip_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netfinal_unsupported("netfinal.dialer: local IP address cannot be used for a TCP dial"))
                }
                NetfinalAddr.unix_addr(value: _) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: netfinal_unsupported("netfinal.dialer: local Unix address cannot be used for a TCP dial"))
                }
            }
        }
        Option.none => {}
    }
    let remaining = netfinal_deadline_remaining_ms(deadline_ns)
    if remaining < 0 then {
        let ignored = netconn.socket_close(fd)
        return Result.error(problem: netfinal_timeout_error())
    }
    if remaining > 0 then {
        when netsock.set_timeout(fd, false, remaining) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    }
    when netconn.socket_connect(fd, ip.address.text, port) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    if netfinal_deadline_remaining_ms(deadline_ns) < 0 then {
        let ignored = netconn.socket_close(fd)
        return Result.error(problem: netfinal_timeout_error())
    }
    // Dialer timeouts cover the dial phase only; clear the temporary send timeout.
    let clear_result = netsock.set_timeout(fd, false, 0)
    when clear_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let conn_result = netconn.tcp_conn_from_fd(fd, lower, proto == 262)
    let mutable conn_value = NetfinalTCPConn(
        fd: fd,
        local: netconn.zero_tcp_addr(family == "inet6"),
        remote: NetTCPAddr(ip: ip, port: port, zone: ""),
        network_name: lower,
        multipath: proto == 262,
        closed: [false])
    when conn_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: conn) => { conn_value = conn }
    }
    when netconn.apply_keepalive(fd, dialer.keep_alive, dialer.keep_alive_config) is {
        Result.error(problem: e) => {
            let ignored = netconn.tcp_conn_close(conn_value)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    return Result.ok(value: conn_value)
}

function netfinal_dialer_dial_context(dialer: NetfinalDialer, ctx: Context, network_name: string, address: string) -> Result<NetfinalTCPConn, Error> {
    when context.err(ctx) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => {}
    }
    let lower = strings.to_lower(network_name)
    if lower != "tcp" and lower != "tcp4" and lower != "tcp6" then {
        return Result.error(problem: netfinal_unsupported("netfinal.dialer.dial_context: unsupported network " + network_name))
    }
    let deadline_ns = netfinal_dialer_min_deadline(dialer, ctx)
    if netfinal_dialer_canceled(dialer, deadline_ns) then {
        return Result.error(problem: netfinal_canceled_error())
    }
    let mutable proto = 0
    if dialer.multipath_tcp then {
        if not os.is_linux() then {
            return Result.error(problem: netfinal_unsupported("netfinal.dialer: Multipath TCP requires Linux MPTCP"))
        }
        proto = 262
    }
    let split = netconn.parse_host_port(network_name, address)
    let mutable host = ""
    let mutable port = 0
    when split is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (h, p) = pair
            host = h
            port = p
        }
    }
    let resolved = netconn.resolve_host(network_name, host, port, dialer.resolver)
    let mutable addresses: [NetIP] = []
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { addresses = list }
    }
    if addresses.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "netfinal.dialer: no suitable address found for " + address))
    }
    let mutable last_error = netfinal_timeout_error()
    let mutable index = 0
    while index < addresses.length() {
        if netfinal_dialer_canceled(dialer, deadline_ns) then {
            return Result.error(problem: netfinal_canceled_error())
        }
        if index > 0 and dialer.dual_stack then {
            let delay_ns = time.duration_nanoseconds(dialer.fallback_delay)
            if delay_ns > 0 then {
                let mutable sleep_ns = delay_ns
                if deadline_ns > 0 then {
                    let remaining = deadline_ns - _runtime_time_monotonic_ns()
                    if remaining <= 0 then { return Result.error(problem: netfinal_timeout_error()) }
                    if sleep_ns > remaining then { sleep_ns = remaining }
                }
                time.sleep(time.nanoseconds(sleep_ns))
            }
        }
        let attempt = netfinal_dialer_dial_one(dialer, ctx, lower, address, addresses[index], port, proto, deadline_ns)
        when attempt is {
            Result.ok(value: conn) => { return Result.ok(value: conn) }
            Result.error(problem: e) => {
                last_error = e
                if netfinal_dialer_canceled(dialer, deadline_ns) then {
                    return Result.error(problem: netfinal_canceled_error())
                }
            }
        }
        index += 1
    }
    return Result.error(problem: last_error)
}

// ------------------------------------------------------------------ ListenConfig

record NetfinalListenConfig {
    control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>,
    keep_alive: Duration,
    keep_alive_config: NetfinalKeepAliveConfig,
    multipath_tcp: boolean,
}

function netfinal_listen_config_new() -> NetfinalListenConfig {
    return NetfinalListenConfig(
        control: Option.none,
        keep_alive: time.nanoseconds(0),
        keep_alive_config: netfinal_keepalive_config_new(),
        multipath_tcp: false)
}

function netfinal_listen_config_multipath_tcp(config: NetfinalListenConfig) -> boolean {
    return config.multipath_tcp
}

function netfinal_listen_config_set_multipath_tcp(mutable config: NetfinalListenConfig, enabled: boolean) -> Result<unit, Error> {
    config.multipath_tcp = enabled
    return Result.ok(value: ())
}

function netfinal_listen_tcp_one(network_name: string, address: string, ip: NetIP, port: integer, proto: integer, control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>, keep_alive: Duration, config: NetfinalKeepAliveConfig, multipath: boolean) -> Result<NetfinalTCPListener, Error> {
    let family = netconn.family_name(ip)
    let opened = netconn.socket_open(family, "stream", proto)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let raw = netconn.raw_conn_new(fd, network_name)
    when control is {
        Option.some(value: hook) => {
            when hook(network_name, address, raw) is {
                Result.error(problem: e) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => {}
            }
        }
        Option.none => {}
    }
    if not os.is_windows() then {
        when netsock.set_reuseaddr(fd, true) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    }
    when netconn.socket_bind(fd, ip.address.text, port) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    when netconn.socket_listen(fd, 128) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    return netconn.tcp_listener_from_fd(fd, network_name, multipath, keep_alive, config)
}

function netfinal_listen_tcp_raw(network_name: string, address: string, control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>, keep_alive: Duration, config: NetfinalKeepAliveConfig, multipath: boolean) -> Result<NetfinalTCPListener, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "tcp" and lower != "tcp4" and lower != "tcp6" then {
        return Result.error(problem: netfinal_unsupported("netfinal.listen: unsupported network " + network_name))
    }
    let mutable proto = 0
    if multipath then {
        if not os.is_linux() then {
            return Result.error(problem: netfinal_unsupported("netfinal.listen: Multipath TCP requires Linux MPTCP"))
        }
        proto = 262
    }
    let mutable addr_text = address
    if addr_text.length() == 0 then { addr_text = ":0" }
    let split = netconn.parse_host_port(lower, addr_text)
    let mutable host = ""
    let mutable port = 0
    when split is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (h, p) = pair
            host = h
            port = p
        }
    }
    let resolved = netconn.resolve_host(lower, host, port, Option.none)
    let mutable addresses: [NetIP] = []
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { addresses = list }
    }
    if addresses.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "netfinal.listen: no suitable address found for " + address))
    }
    let mutable last_error = netfinal_invalid_input("netfinal.listen: could not bind " + address)
    let mutable index = 0
    while index < addresses.length() {
        let attempt = netfinal_listen_tcp_one(lower, address, addresses[index], port, proto, control, keep_alive, config, multipath)
        when attempt is {
            Result.ok(value: listener) => { return Result.ok(value: listener) }
            Result.error(problem: e) => { last_error = e }
        }
        index += 1
    }
    return Result.error(problem: last_error)
}

function netfinal_listen_config_listen(config_value: NetfinalListenConfig, network_name: string, address: string) -> Result<NetfinalTCPListener, Error> {
    return netfinal_listen_tcp_raw(network_name, address, config_value.control, config_value.keep_alive, config_value.keep_alive_config, config_value.multipath_tcp)
}

function netfinal_listen_udp_one(network_name: string, address: string, ip: NetIP, port: integer, control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>) -> Result<NetfinalUDPConn, Error> {
    let family = netconn.family_name(ip)
    let opened = netconn.socket_open(family, "dgram", 0)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let raw = netconn.raw_conn_new(fd, network_name)
    when control is {
        Option.some(value: hook) => {
            when hook(network_name, address, raw) is {
                Result.error(problem: e) => {
                    let ignored = netconn.socket_close(fd)
                    return Result.error(problem: e)
                }
                Result.ok(value: _) => {}
            }
        }
        Option.none => {}
    }
    when netconn.socket_bind(fd, ip.address.text, port) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    return netconn.udp_conn_from_fd(fd, network_name, false)
}

function netfinal_listen_packet_raw(network_name: string, address: string, control: Option<function(string, string, NetfinalRawConn) -> Result<unit, Error>>) -> Result<NetfinalUDPConn, Error> {
    let lower = strings.to_lower(network_name)
    if not strings.starts_with(lower, "udp") then {
        return Result.error(problem: netfinal_unsupported("netfinal.listen_packet: unsupported network " + network_name))
    }
    let mutable addr_text = address
    if addr_text.length() == 0 then { addr_text = ":0" }
    let split = netconn.parse_host_port(lower, addr_text)
    let mutable host = ""
    let mutable port = 0
    when split is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (h, p) = pair
            host = h
            port = p
        }
    }
    let resolved = netconn.resolve_host(lower, host, port, Option.none)
    let mutable addresses: [NetIP] = []
    when resolved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => { addresses = list }
    }
    if addresses.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "netfinal.listen_packet: no suitable address found for " + address))
    }
    let mutable last_error = netfinal_invalid_input("netfinal.listen_packet: could not bind " + address)
    let mutable index = 0
    while index < addresses.length() {
        let attempt = netfinal_listen_udp_one(lower, address, addresses[index], port, control)
        when attempt is {
            Result.ok(value: conn) => { return Result.ok(value: conn) }
            Result.error(problem: e) => { last_error = e }
        }
        index += 1
    }
    return Result.error(problem: last_error)
}

function netfinal_listen_config_listen_packet(config_value: NetfinalListenConfig, network_name: string, address: string) -> Result<NetfinalUDPConn, Error> {
    return netfinal_listen_packet_raw(network_name, address, config_value.control)
}

function netfinal_listen_multicast_udp(network_name: string, iface: Option<NetfinalInterface>, group: NetUDPAddr) -> Result<NetfinalUDPConn, Error> {
    let lower = strings.to_lower(network_name)
    if lower != "udp" and lower != "udp4" and lower != "udp6" then {
        return Result.error(problem: netfinal_unsupported("netfinal.listen_multicast_udp: unsupported network " + network_name))
    }
    if not net.ip_is_multicast(group.ip) then {
        return Result.error(problem: netfinal_invalid_input("netfinal.listen_multicast_udp: address is not multicast"))
    }
    let group_v6 = network.ip_is_ipv6(group.ip.address)
    if lower == "udp4" and group_v6 then {
        return Result.error(problem: netfinal_invalid_input("netfinal.listen_multicast_udp: IPv6 group with udp4 network"))
    }
    if lower == "udp6" and not group_v6 then {
        return Result.error(problem: netfinal_invalid_input("netfinal.listen_multicast_udp: IPv4 group with udp6 network"))
    }
    let mutable bind_network = "udp4"
    if group_v6 then { bind_network = "udp6" }
    let mutable iface_index = 0
    let mutable iface_v4: [integer] = [0, 0, 0, 0]
    let mutable iface_v6: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    when iface is {
        Option.some(value: iface_value) => {
            iface_index = iface_value.index
            let addrs = netif.interface_addrs(iface_value)
            when addrs is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: list) => {
                    let mutable found = false
                    let mutable i = 0
                    while i < list.length() and not found {
                        let addr_ip = list[i].ip
                        let is_v6 = network.ip_is_ipv6(addr_ip.address)
                        if group_v6 and is_v6 and not found then {
                            let octets = netaddr.ip_octets(addr_ip.address)
                            if octets.length() == 16 then {
                                let mutable j = 0
                                while j < 16 {
                                    iface_v6[j] = octets[j]
                                    j += 1
                                }
                                found = true
                            }
                        } else if not group_v6 and not is_v6 and not found then {
                            let octets = netaddr.ip_octets(addr_ip.address)
                            if octets.length() == 4 then {
                                let mutable j = 0
                                while j < 4 {
                                    iface_v4[j] = octets[j]
                                    j += 1
                                }
                                found = true
                            }
                        }
                        i += 1
                    }
                    if not group_v6 and not found then {
                        return Result.error(problem: netfinal_invalid_input("netfinal.listen_multicast_udp: interface has no IPv4 address"))
                    }
                }
            }
        }
        Option.none => {}
    }
    let family = "inet"
    let mutable open_family = family
    if group_v6 then { open_family = "inet6" }
    let opened = netconn.socket_open(open_family, "dgram", 0)
    let mutable fd = 0
    when opened is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    if not os.is_windows() then {
        when netsock.set_reuseaddr(fd, true) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    }
    let mutable bind_host = "0.0.0.0"
    if group_v6 then { bind_host = "::" }
    when netconn.socket_bind(fd, bind_host, group.port) is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: _) => {}
    }
    let group_octets = netaddr.ip_octets(group.ip.address)
    let payload = bytes.new()
    if group_v6 then {
        let mutable i = 0
        while i < 16 and i < group_octets.length() {
            bytes.append(payload, group_octets[i])
            i += 1
        }
        bytes.append_bytes(payload, netsock.le32(iface_index))
        let mutable join_option = 12
        if os.is_linux() then { join_option = 20 }
        when netsock.set_option_bytes(fd, 41, join_option, payload) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    } else {
        let mutable i = 0
        while i < 4 and i < group_octets.length() {
            bytes.append(payload, group_octets[i])
            i += 1
        }
        i = 0
        while i < 4 {
            bytes.append(payload, iface_v4[i])
            i += 1
        }
        let mutable join_option = 12
        if os.is_linux() then { join_option = 35 }
        when netsock.set_option_bytes(fd, 0, join_option, payload) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: _) => {}
        }
    }
    when netconn.udp_conn_from_fd(fd, bind_network, false) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn) => { return Result.ok(value: conn) }
    }
}

// ------------------------------------------------------------------ net.Pipe

record NetfinalPipeAddr {
    network_name: string,
    text: string,
}

record NetfinalPipeDirection {
    mutex: SyncMutex,
    read_cond: Condvar,
    write_cond: Condvar,
    pending: [Option<Bytes>],
    offset: [integer],
    remaining: [integer],
    write_active: [boolean],
    writer_closed: [boolean],
    reader_closed: [boolean],
}

record NetfinalPipeConn {
    out_dir: NetfinalPipeDirection,
    in_dir: NetfinalPipeDirection,
    local: NetfinalPipeAddr,
    remote: NetfinalPipeAddr,
    read_deadline: [integer],
    write_deadline: [integer],
    closed: [boolean],
}

function netfinal_pipe_direction_new() -> NetfinalPipeDirection {
    let mutable pending: [Option<Bytes>] = [Option.none]
    return NetfinalPipeDirection(
        mutex: sync.mutex(),
        read_cond: threadx_condvar_new(),
        write_cond: threadx_condvar_new(),
        pending: pending,
        offset: [0],
        remaining: [0],
        write_active: [false],
        writer_closed: [false],
        reader_closed: [false])
}

function netfinal_pipe_addr_network(addr: NetfinalPipeAddr) -> string {
    return addr.network_name
}

function netfinal_pipe_addr_string(addr: NetfinalPipeAddr) -> string {
    return addr.text
}

function netfinal_pipe() -> (NetfinalPipeConn, NetfinalPipeConn) {
    let ab = netfinal_pipe_direction_new()
    let ba = netfinal_pipe_direction_new()
    let addr = NetfinalPipeAddr(network_name: "pipe", text: "pipe")
    let first = NetfinalPipeConn(
        out_dir: ab,
        in_dir: ba,
        local: addr,
        remote: addr,
        read_deadline: [0],
        write_deadline: [0],
        closed: [false])
    let second = NetfinalPipeConn(
        out_dir: ba,
        in_dir: ab,
        local: addr,
        remote: addr,
        read_deadline: [0],
        write_deadline: [0],
        closed: [false])
    return (first, second)
}

function netfinal_pipe_conn_local_addr(conn: NetfinalPipeConn) -> NetfinalPipeAddr {
    return conn.local
}

function netfinal_pipe_conn_remote_addr(conn: NetfinalPipeConn) -> NetfinalPipeAddr {
    return conn.remote
}

function netfinal_pipe_conn_set_deadline(conn: NetfinalPipeConn, deadline_ms: integer) -> Result<unit, Error> {
    let deadline = netfinal_deadline_from_ms(deadline_ms)
    let mutable rd = conn.read_deadline
    let mutable wd = conn.write_deadline
    rd[0] = deadline
    wd[0] = deadline
    return Result.ok(value: ())
}

function netfinal_pipe_conn_set_read_deadline(conn: NetfinalPipeConn, deadline_ms: integer) -> Result<unit, Error> {
    let deadline = netfinal_deadline_from_ms(deadline_ms)
    let mutable rd = conn.read_deadline
    rd[0] = deadline
    return Result.ok(value: ())
}

function netfinal_pipe_conn_set_write_deadline(conn: NetfinalPipeConn, deadline_ms: integer) -> Result<unit, Error> {
    let deadline = netfinal_deadline_from_ms(deadline_ms)
    let mutable wd = conn.write_deadline
    wd[0] = deadline
    return Result.ok(value: ())
}

function netfinal_pipe_conn_read(conn: NetfinalPipeConn, max_bytes: integer) -> Result<Bytes, Error> {
    if max_bytes <= 0 then {
        return Result.error(problem: netfinal_invalid_input("netfinal.pipe: read size must be positive"))
    }
    let dir = conn.in_dir
    let deadline_ns = conn.read_deadline[0]
    netfinal_lock(dir.mutex)
    let mutable result: Result<Bytes, Error> = Result.ok(value: bytes.new())
    let mutable finished = false
    while not finished {
        let mutable remaining = 0
        let mutable rem_cell = dir.remaining
        remaining = rem_cell[0]
        let mutable reader_closed = false
        let mutable reader_cell = dir.reader_closed
        reader_closed = reader_cell[0]
        let mutable writer_closed = false
        let mutable writer_cell = dir.writer_closed
        writer_closed = writer_cell[0]
        if reader_closed then {
            result = Result.error(problem: netfinal_closed_pipe_error())
            finished = true
        } else if remaining > 0 then {
            let mutable pending_cell = dir.pending
            let mutable off_cell = dir.offset
            let mutable active_cell = dir.write_active
            when pending_cell[0] is {
                Option.some(value: buffer) => {
                    let available = remaining
                    let mutable take = max_bytes
                    if available < take then { take = available }
                    let start = off_cell[0]
                    let chunk = bytes.slice(buffer, start, start + take)
                    off_cell[0] = start + take
                    rem_cell[0] = available - take
                    if rem_cell[0] == 0 then {
                        active_cell[0] = false
                        pending_cell[0] = Option.none
                        threadx_condvar_notify_all(dir.write_cond)
                    }
                    result = Result.ok(value: chunk)
                    finished = true
                }
                Option.none => {
                    rem_cell[0] = 0
                }
            }
        } else if writer_closed then {
            result = Result.ok(value: bytes.new())
            finished = true
        } else {
            when netfinal_wait_cond(dir.read_cond, dir.mutex, deadline_ns) is {
                Result.error(problem: e) => {
                    result = Result.error(problem: e)
                    finished = true
                }
                Result.ok(value: _) => {}
            }
        }
    }
    netfinal_unlock(dir.mutex)
    return result
}

function netfinal_pipe_conn_write(conn: NetfinalPipeConn, data: Bytes) -> Result<integer, Error> {
    let length = bytes.length(data)
    let dir = conn.out_dir
    let deadline_ns = conn.write_deadline[0]
    netfinal_lock(dir.mutex)
    let mutable result: Result<integer, Error> = Result.ok(value: 0)
    let mutable acquired = false
    let mutable failed = false
    // Wait for exclusive writer ownership.
    while not acquired and not failed {
        let mutable active_cell = dir.write_active
        let mutable writer_closed_cell = dir.writer_closed
        let mutable reader_closed_cell = dir.reader_closed
        if writer_closed_cell[0] or reader_closed_cell[0] then {
            result = Result.error(problem: netfinal_closed_pipe_error())
            failed = true
        } else if not active_cell[0] then {
            acquired = true
        } else {
            when netfinal_wait_cond(dir.write_cond, dir.mutex, deadline_ns) is {
                Result.error(problem: e) => {
                    result = Result.error(problem: e)
                    failed = true
                }
                Result.ok(value: _) => {}
            }
        }
    }
    if acquired then {
        if length == 0 then {
            let mutable writer_closed_cell = dir.writer_closed
            let mutable reader_closed_cell = dir.reader_closed
            if writer_closed_cell[0] or reader_closed_cell[0] then {
                result = Result.error(problem: netfinal_closed_pipe_error())
            } else {
                result = Result.ok(value: 0)
            }
        } else {
            let copy = bytes.copy(data)
            let mutable pending_cell = dir.pending
            let mutable off_cell = dir.offset
            let mutable rem_cell = dir.remaining
            let mutable active_cell = dir.write_active
            pending_cell[0] = Option.some(value: copy)
            off_cell[0] = 0
            rem_cell[0] = length
            active_cell[0] = true
            threadx_condvar_notify_all(dir.read_cond)
            let mutable done = false
            // Wait until the reader consumes all bytes or the pipe closes/times out.
            while not done {
                let mutable remaining = 0
                let mutable rem_check = dir.remaining
                remaining = rem_check[0]
                let mutable writer_closed = false
                let mutable wc = dir.writer_closed
                writer_closed = wc[0]
                let mutable reader_closed = false
                let mutable rc = dir.reader_closed
                reader_closed = rc[0]
                if remaining == 0 then {
                    result = Result.ok(value: length)
                    done = true
                } else if writer_closed or reader_closed then {
                    let mutable p_cell = dir.pending
                    let mutable a_cell = dir.write_active
                    p_cell[0] = Option.none
                    rem_check[0] = 0
                    a_cell[0] = false
                    threadx_condvar_notify_all(dir.write_cond)
                    result = Result.error(problem: netfinal_closed_pipe_error())
                    done = true
                } else {
                    when netfinal_wait_cond(dir.write_cond, dir.mutex, deadline_ns) is {
                        Result.error(problem: e) => {
                            let mutable p_cell = dir.pending
                            let mutable a_cell = dir.write_active
                            p_cell[0] = Option.none
                            rem_check[0] = 0
                            a_cell[0] = false
                            threadx_condvar_notify_all(dir.write_cond)
                            result = Result.error(problem: e)
                            done = true
                        }
                        Result.ok(value: _) => {}
                    }
                }
            }
            let mutable a_clear = dir.write_active
            let mutable r_clear = dir.remaining
            if r_clear[0] == 0 then {
                a_clear[0] = false
                let mutable p_clear = dir.pending
                p_clear[0] = Option.none
            }
            threadx_condvar_notify_all(dir.write_cond)
        }
    }
    netfinal_unlock(dir.mutex)
    return result
}

function netfinal_pipe_conn_close(conn: NetfinalPipeConn) -> Result<unit, Error> {
    let out_dir = conn.out_dir
    let in_dir = conn.in_dir
    // Closing this end closes its write side and its read side.  The peer's
    // matching read observes EOF and its write observes a closed pipe.
    netfinal_lock(out_dir.mutex)
    let mutable out_writer_cell = out_dir.writer_closed
    out_writer_cell[0] = true
    let mutable out_rem = out_dir.remaining
    if out_rem[0] > 0 then {
        let mutable out_active = out_dir.write_active
        out_active[0] = false
    }
    threadx_condvar_notify_all(out_dir.read_cond)
    threadx_condvar_notify_all(out_dir.write_cond)
    netfinal_unlock(out_dir.mutex)
    netfinal_lock(in_dir.mutex)
    let mutable in_reader_cell = in_dir.reader_closed
    in_reader_cell[0] = true
    threadx_condvar_notify_all(in_dir.read_cond)
    threadx_condvar_notify_all(in_dir.write_cond)
    netfinal_unlock(in_dir.mutex)
    return Result.ok(value: ())
}
