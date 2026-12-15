// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/dial.x
module net

import context
import internal.bytealg
import internal.godebug
import internal.nettrace
import net.netip
import syscall
import time

// DEFAULT_TCP_KEEP_ALIVE_IDLE is a default constant value for TCP_KEEPIDLE.
// See go.dev/issue/31510 for details.
const DEFAULT_TCP_KEEP_ALIVE_IDLE = 15 * time::SECOND

// DEFAULT_TCP_KEEP_ALIVE_INTERVAL is a default constant value for TCP_KEEPINTVL.
// It is the same as defaultTCPKeepAliveIdle, see go.dev/issue/31510 for details.
const DEFAULT_TCP_KEEP_ALIVE_INTERVAL = 15 * time::SECOND

// DEFAULT_TCP_KEEP_ALIVE_COUNT is a default constant value for TCP_KEEPCNT.
const DEFAULT_TCP_KEEP_ALIVE_COUNT = 9

// For the moment, MultiPath TCP is used by default with listeners, if
// available, but not with dialers.
// See go.dev/issue/56539
const DEFAULT_MPTCP_ENABLED_LISTEN = true

const DEFAULT_MPTCP_ENABLED_DIAL = false

// The type of service offered
// 0 == MPTCP disabled
// 1 == MPTCP enabled
// 2 == MPTCP enabled on listeners only
// 3 == MPTCP enabled on dialers only
let mutable multipathtcp = godebug::new("multipathtcp")

// MptcpStatusDial is a tristate for Multipath TCP on clients,
// see go.dev/issue/56539
type MptcpStatusDial = uint8

// The value 0 is the system default, linked to defaultMPTCPEnabledDial
const MPTCP_USE_DEFAULT_DIAL: MptcpStatusDial = 0

const MPTCP_ENABLED_DIAL: MptcpStatusDial = 1

const MPTCP_DISABLED_DIAL: MptcpStatusDial = 2

function (m: &MptcpStatusDial).get() -> boolean {
    when *m is {
        MPTCP_ENABLED_DIAL => {
            return true
        }
        MPTCP_DISABLED_DIAL => {
            return false
        }
    }
    if multipathtcp.value() == "1" or multipathtcp.value() == "3" {
        multipathtcp.inc_non_default()
        return true
    }
    return DEFAULT_MPTCP_ENABLED_DIAL
}

function (mutable m: &MptcpStatusDial).set(use: boolean) {
    if use {
        *m = MPTCP_ENABLED_DIAL
    } else {
        *m = MPTCP_DISABLED_DIAL
    }
}

// MptcpStatusListen is a tristate for Multipath TCP on servers,
// see go.dev/issue/56539
type MptcpStatusListen = uint8

// The value 0 is the system default, linked to defaultMPTCPEnabledListen
const MPTCP_USE_DEFAULT_LISTEN: MptcpStatusListen = 0

const MPTCP_ENABLED_LISTEN: MptcpStatusListen = 1

const MPTCP_DISABLED_LISTEN: MptcpStatusListen = 2

function (m: &MptcpStatusListen).get() -> boolean {
    when *m is {
        MPTCP_ENABLED_LISTEN => {
            return true
        }
        MPTCP_DISABLED_LISTEN => {
            return false
        }
    }
    if multipathtcp.value() == "0" or multipathtcp.value() == "3" {
        multipathtcp.inc_non_default()
        return false
    }
    return DEFAULT_MPTCP_ENABLED_LISTEN
}

function (mutable m: &MptcpStatusListen).set(use: boolean) {
    if use {
        *m = MPTCP_ENABLED_LISTEN
    } else {
        *m = MPTCP_DISABLED_LISTEN
    }
}

// A Dialer contains options for connecting to an address.
// The zero value for each field is equivalent to dialing
// without that option. Dialing with the zero value of Dialer
// is therefore equivalent to just calling the `dial` function.
// It is safe to call Dialer's methods concurrently.
export struct Dialer {
    export timeout: time::Duration,
    export deadline: time::Time,
    export local_addr: Addr,
    export dual_stack: boolean,
    export fallback_delay: time::Duration,
    export keep_alive: time::Duration,
    export keep_alive_config: KeepAliveConfig,
    export resolver: &Resolver,
    export cancel: Channel<struct {}>,
    export control: (string, string, syscall::RawConn) -> Error,
    export control_context: (context::Context, string, string, syscall::RawConn) -> Error,
    mptcp_status: MptcpStatusDial,
}

function (d: &Dialer).dual_stack_inner() -> boolean {
    return d.fallback_delay >= 0
}

function min_nonzero_time(a: time::Time, b: time::Time) -> time::Time {
    if a.is_zero() {
        return b
    }
    if b.is_zero() or a.before(b) {
        return a
    }
    return b
}

// Dialer.deadline_inner returns the earliest of:
// - now+Timeout
// - d.Deadline
// - the context's deadline
// Or zero, if none of Timeout, Deadline, or context's deadline is set.
function (d: &Dialer).deadline_inner(ctx: context::Context, now: time::Time) -> time::Time {
    let mutable earliest = time::Time {}
    if d.timeout != 0 {
        earliest = now.add(d.timeout)
    }
    {
        let (d, ok) = ctx.deadline()
        if ok {
            earliest = min_nonzero_time(earliest, d)
        }
    }
    return min_nonzero_time(earliest, d.deadline)
}

function (d: &Dialer).resolver_inner() -> &Resolver {
    if d.resolver != nil {
        return d.resolver
    }
    return default_resolver
}

// partial_deadline returns the deadline to use for a single address,
// when multiple addresses are pending.
function partial_deadline(now: time::Time, deadline: time::Time, addrs_remaining: integer) -> (time::Time, Error) {
    if deadline.is_zero() {
        return (deadline, nil)
    }
    let time_remaining = deadline.sub(now)
    if time_remaining <= 0 {
        return (time::Time {}, err_timeout)
    }
    let mutable timeout = time_remaining / (addrs_remaining as time::Duration)
    // If the time per address is too short, steal from the end of the list.
    const SANE_MINIMUM = 2 * time::SECOND
    if timeout < SANE_MINIMUM {
        if time_remaining < SANE_MINIMUM {
            timeout = time_remaining
        } else {
            timeout = SANE_MINIMUM
        }
    }
    return (now.add(timeout), nil)
}

function (d: &Dialer).fallback_delay_inner() -> time::Duration {
    if d.fallback_delay > 0 {
        return d.fallback_delay
    } else {
        return 300 * time::MILLISECOND
    }
}

function parse_network(ctx: context::Context, network: string, needs_proto: boolean) -> (string, integer, Error) {
    let mutable afnet: string = ""
    let mutable err: Error = nil
    let i = bytealg::last_index_byte_string(network, ':')
    if i < 0 {
        when network is {
            "tcp" | "tcp4" | "tcp6" => {
            }
            "udp" | "udp4" | "udp6" => {
            }
            "ip" | "ip4" | "ip6" => {
                if needs_proto {
                    return ("", 0, network as UnknownNetworkError)
                }
            }
            "unix" | "unixgram" | "unixpacket" => {
            }
            _ => {
                return ("", 0, network as UnknownNetworkError)
            }
        }
        return (network, 0, nil)
    }
    afnet = network[..<i]
    when afnet is {
        "ip" | "ip4" | "ip6" => {
            let protostr = network[i + 1..]
            let (mutable proto, i, ok) = dtoi(protostr)
            if not ok or i != protostr.length() {
                (proto, err) = lookup_protocol(ctx, protostr)
                if err != nil {
                    return ("", 0, err)
                }
            }
            return (afnet, proto, nil)
        }
    }
    return ("", 0, network as UnknownNetworkError)
}

// Resolver.resolve_addr_list resolves addr using hint and returns a list of
// addresses. The result contains at least one address when error is
// nil.
function (mutable r: &Resolver).resolve_addr_list(ctx: context::Context, op: string, network: string, addr: string, hint: Addr) -> (AddrList, Error) {
    let (afnet, _, mutable err) = parse_network(ctx, network, true)
    if err != nil {
        return (nil, err)
    }
    if op == "dial" and addr == "" {
        return (nil, err_missing_address)
    }
    when afnet is {
        "unix" | "unixgram" | "unixpacket" => {
            let (mutable addr, err) = resolve_unix_addr(afnet, addr)
            if err != nil {
                return (nil, err)
            }
            if op == "dial" and hint != nil and addr.network() != hint.network() {
                return (nil, &AddrError { err: "mismatched local address type", addr: hint.string() })
            }
            return (AddrList { addr }, nil)
        }
    }
    let (addrs, _re_0_1) = r.internet_addr_list(ctx, afnet, addr)
    err = _re_0_1
    if err != nil or op != "dial" or hint == nil {
        return (addrs, err)
    }
    let mutable tcp: &TCPAddr = nil
    let mutable udp: &UDPAddr = nil
    let mutable ip: &IPAddr = nil
    let mutable wildcard: boolean = false
    when hint is {
        &TCPAddr as hint => {
            tcp = hint
            wildcard = tcp.is_wildcard()
        }
        &UDPAddr as hint => {
            udp = hint
            wildcard = udp.is_wildcard()
        }
        &IPAddr as hint => {
            ip = hint
            wildcard = ip.is_wildcard()
        }
    }
    let mutable naddrs = addrs[..<0]
    for addr in addrs {
        if addr.network() != hint.network() {
            return (nil, &AddrError { err: "mismatched local address type", addr: hint.string() })
        }
        when addr is {
            &TCPAddr as addr => {
                if not wildcard and not addr.is_wildcard() and not addr.ip.match_addr_family(tcp.ip) {
                    continue
                }
                naddrs = naddrs.appending(addr)
            }
            &UDPAddr as addr => {
                if not wildcard and not addr.is_wildcard() and not addr.ip.match_addr_family(udp.ip) {
                    continue
                }
                naddrs = naddrs.appending(addr)
            }
            &IPAddr as addr => {
                if not wildcard and not addr.is_wildcard() and not addr.ip.match_addr_family(ip.ip) {
                    continue
                }
                naddrs = naddrs.appending(addr)
            }
        }
    }
    if naddrs.length() == 0 {
        return (nil, &AddrError { err: err_no_suitable_address.error(), addr: hint.string() })
    }
    return (naddrs, nil)
}

// Dialer.multipath_tcp reports whether MPTCP will be used.
// This method doesn't check if MPTCP is supported by the operating
// system or not.
export function (mutable d: &Dialer).multipath_tcp() -> boolean {
    return d.mptcp_status.get()
}

// Dialer.set_multipath_tcp directs the `dial` methods to use, or not use, MPTCP,
// if supported by the operating system. This method overrides the
// system default and the GODEBUG=multipathtcp=... setting if any.
// If MPTCP is not available on the host or not supported by the server,
// the Dial methods will fall back to TCP.
export function (mutable d: &Dialer).set_multipath_tcp(use: boolean) {
    d.mptcp_status.set(use)
}

// dial connects to the address on the named network.
// Known networks are "tcp", "tcp4" (IPv4-only), "tcp6" (IPv6-only),
// "udp", "udp4" (IPv4-only), "udp6" (IPv6-only), "ip", "ip4"
// (IPv4-only), "ip6" (IPv6-only), "unix", "unixgram" and
// "unixpacket".
// For TCP and UDP networks, the address has the form "host:port".
// The host must be a literal IP address, or a host name that can be
// resolved to IP addresses.
// The port must be a literal port number or a service name.
// If the host is a literal IPv6 address it must be enclosed in square
// brackets, as in "[2001:db8::1]:80" or "[fe80::1%zone]:80".
// The zone specifies the scope of the literal IPv6 address as defined
// in RFC 4007.
// The functions `join_host_port` and `split_host_port` manipulate a pair of
// host and port in this form.
// When using TCP, and the host resolves to multiple IP addresses,
// Dial will try each IP address in order until one succeeds.
// Examples:
// Dial("tcp", "golang.org:http")
// Dial("tcp", "192.0.2.1:http")
// Dial("tcp", "198.51.100.1:80")
// Dial("udp", "[2001:db8::1]:domain")
// Dial("udp", "[fe80::1%lo0]:53")
// Dial("tcp", ":80")
// For IP networks, the network must be "ip", "ip4" or "ip6" followed
// by a colon and a literal protocol number or a protocol name, and
// the address has the form "host". The host must be a literal IP
// address or a literal IPv6 address with zone.
// It depends on each operating system how the operating system
// behaves with a non-well known protocol number such as "0" or "255".
// Examples:
// Dial("ip4:1", "192.0.2.1")
// Dial("ip6:ipv6-icmp", "2001:db8::1")
// Dial("ip6:58", "fe80::1%lo0")
// For TCP, UDP and IP networks, if the host is empty or a literal
// unspecified IP address, as in ":80", "0.0.0.0:80" or "[::]:80" for
// TCP and UDP, "", "0.0.0.0" or "::" for IP, the local system is
// assumed.
// For Unix networks, the address must be a file system path.
export function dial(network: string, address: string) -> (Conn, Error) {
    let mutable d = Dialer {}
    return d.dial(network, address)
}

// dial_timeout acts like `dial` but takes a timeout.
// The timeout includes name resolution, if required.
// When using TCP, and the host in the address parameter resolves to
// multiple IP addresses, the timeout is spread over each consecutive
// dial, such that each is given an appropriate fraction of the time
// to connect.
// See func Dial for a description of the network and address
// parameters.
export function dial_timeout(network: string, address: string, timeout: time::Duration) -> (Conn, Error) {
    let mutable d = Dialer { timeout: timeout }
    return d.dial(network, address)
}

// SysDialer contains a Dial's parameters and configuration.
struct SysDialer {
    export dialer: Dialer,
    network: string,
    address: string,
    test_hook_dial_tcp: (context::Context, string, &TCPAddr, &TCPAddr) -> (&TCPConn, Error),
}

export function (self_recv: &SysDialer).dial(network: string, address: string) -> (Conn, Error) {
    return self_recv.dialer.dial(network, address)
}

export function (self_recv: &SysDialer).dial_context(ctx: context::Context, network: string, address: string) -> (Conn, Error) {
    return self_recv.dialer.dial_context(ctx, network, address)
}

export function (self_recv: &SysDialer).multipath_tcp() -> boolean {
    return self_recv.dialer.multipath_tcp()
}

export function (self_recv: &SysDialer).set_multipath_tcp(use: boolean) {
    self_recv.dialer.set_multipath_tcp(use)
}

function (self_recv: &SysDialer).deadline_inner(ctx: context::Context, now: time::Time) -> time::Time {
    return self_recv.dialer.deadline_inner(ctx, now)
}

function (self_recv: &SysDialer).dial_ctx(ctx: context::Context) -> (context::Context, context::CancelFunc) {
    return self_recv.dialer.dial_ctx(ctx)
}

function (self_recv: &SysDialer).dual_stack_inner() -> boolean {
    return self_recv.dialer.dual_stack_inner()
}

function (self_recv: &SysDialer).fallback_delay_inner() -> time::Duration {
    return self_recv.dialer.fallback_delay_inner()
}

function (self_recv: &SysDialer).resolver_inner() -> &Resolver {
    return self_recv.dialer.resolver_inner()
}

// Dialer.dial connects to the address on the named network.
// See func Dial for a description of the network and address
// parameters.
// Dial uses `context::background` internally; to specify the context, use
// `Dialer.dial_context`.
export function (mutable d: &Dialer).dial(network: string, address: string) -> (Conn, Error) {
    return d.dial_context(context::background(), network, address)
}

// Dialer.dial_context connects to the address on the named network using
// the provided context.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// When using TCP, and the host in the address parameter resolves to multiple
// network addresses, any dial timeout (from d.Timeout or ctx) is spread
// over each consecutive dial, such that each is given an appropriate
// fraction of the time to connect.
// For example, if a host has 4 IP addresses and the timeout is 1 minute,
// the connect to each single address will be given 15 seconds to complete
// before trying the next one.
// See func `dial` for a description of the network and address
// parameters.
export function (mutable d: &Dialer).dial_context(mutable ctx: context::Context, network: string, address: string) -> (Conn, Error) {
    let (_re_1_0, cancel) = d.dial_ctx(ctx)
    ctx = _re_1_0
    defer cancel()
    let mutable resolve_ctx = ctx
    {
        let (trace, _) = try_as<&nettrace::Trace>(ctx.value(nettrace::TraceKey {}))
        if trace != nil {
            let mutable shadow = *trace
            shadow.connect_start = nil
            shadow.connect_done = nil
            resolve_ctx = context::with_value(resolve_ctx, nettrace::TraceKey {}, &shadow)
        }
    }
    let (addrs, err) = d.resolver_inner().resolve_addr_list(resolve_ctx, "dial", network, address, d.local_addr)
    if err != nil {
        return (nil, &OpError { op: "dial", net: network, source: nil, addr: nil, err: err })
    }
    let mutable sd = &SysDialer { dialer: *d, network: network, address: address }
    let mutable primaries: AddrList = nil
    let mutable fallbacks: AddrList = nil
    if d.dual_stack_inner() and network == "tcp" {
        (primaries, fallbacks) = addrs.partition(is_i_pv4)
    } else {
        primaries = addrs
    }
    return sd.dial_parallel(ctx, primaries, fallbacks)
}

function (mutable d: &Dialer).dial_ctx(mutable ctx: context::Context) -> (context::Context, context::CancelFunc) {
    if ctx == nil {
        panic("nil context")
    }
    let deadline = d.deadline_inner(ctx, time::now())
    let mutable cancel1: context::CancelFunc = nil
    let mutable cancel2: context::CancelFunc = nil
    if not deadline.is_zero() {
        test_hook_step_time()
        {
            let (d, ok) = ctx.deadline()
            if not ok or deadline.before(d) {
                let mutable sub_ctx: context::Context = nil
                (sub_ctx, cancel1) = context::with_deadline(ctx, deadline)
                ctx = sub_ctx
            }
        }
    }
    {
        let old_cancel = d.cancel
        if old_cancel != nil {
            let mutable sub_ctx: context::Context = nil
            (sub_ctx, cancel2) = context::with_cancel(ctx)
            concurrently { function() {
                wait race {
                    old_cancel.receive() => {
                        cancel2()
                    }
                    sub_ctx.done().receive() => {
                    }
                }
            }() }
            ctx = sub_ctx
        }
    }
    return (ctx, function() {
        if cancel1 != nil {
            cancel1()
        }
        if cancel2 != nil {
            cancel2()
        }
    })
}

// Dialer.dial_tcp acts like Dial for TCP networks using the provided context.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// The network must be a TCP network name; see func Dial for details.
export function (mutable d: &Dialer).dial_tcp(mutable ctx: context::Context, network: string, laddr: netip::AddrPort, raddr: netip::AddrPort) -> (&TCPConn, Error) {
    let (_re_2_0, cancel) = d.dial_ctx(ctx)
    ctx = _re_2_0
    defer cancel()
    let mutable laddr_tcp: &TCPAddr = nil
    let mutable raddr_tcp: &TCPAddr = nil
    if laddr.is_valid() {
        laddr_tcp = tcp_addr_from_addr_port(laddr)
    }
    if raddr.is_valid() {
        raddr_tcp = tcp_addr_from_addr_port(raddr)
    }
    return dial_tcp_inner(ctx, d, network, laddr_tcp, raddr_tcp)
}

// Dialer.dial_udp acts like Dial for UDP networks using the provided context.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// The network must be a UDP network name; see func Dial for details.
export function (mutable d: &Dialer).dial_udp(mutable ctx: context::Context, network: string, laddr: netip::AddrPort, raddr: netip::AddrPort) -> (&UDPConn, Error) {
    let (_re_3_0, cancel) = d.dial_ctx(ctx)
    ctx = _re_3_0
    defer cancel()
    let mutable laddr_udp: &UDPAddr = nil
    let mutable raddr_udp: &UDPAddr = nil
    if laddr.is_valid() {
        laddr_udp = udp_addr_from_addr_port(laddr)
    }
    if raddr.is_valid() {
        raddr_udp = udp_addr_from_addr_port(raddr)
    }
    return dial_udp_inner(ctx, d, network, laddr_udp, raddr_udp)
}

// Dialer.dial_ip acts like Dial for IP networks using the provided context.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// The network must be an IP network name; see func Dial for details.
export function (mutable d: &Dialer).dial_ip(mutable ctx: context::Context, network: string, laddr: netip::Addr, raddr: netip::Addr) -> (&IPConn, Error) {
    let (_re_4_0, cancel) = d.dial_ctx(ctx)
    ctx = _re_4_0
    defer cancel()
    let mutable laddr_ip: &IPAddr = nil
    let mutable raddr_ip: &IPAddr = nil
    if laddr.is_valid() {
        laddr_ip = ip_addr_from_addr(laddr)
    }
    if raddr.is_valid() {
        raddr_ip = ip_addr_from_addr(raddr)
    }
    return dial_ip_inner(ctx, d, network, laddr_ip, raddr_ip)
}

// Dialer.dial_unix acts like Dial for Unix networks using the provided context.
// The provided Context must be non-nil. If the context expires before
// the connection is complete, an error is returned. Once successfully
// connected, any expiration of the context will not affect the
// connection.
// The network must be a Unix network name; see func Dial for details.
export function (mutable d: &Dialer).dial_unix(mutable ctx: context::Context, network: string, laddr: &UnixAddr, raddr: &UnixAddr) -> (&UnixConn, Error) {
    let (_re_5_0, cancel) = d.dial_ctx(ctx)
    ctx = _re_5_0
    defer cancel()
    return dial_unix_inner(ctx, d, network, laddr, raddr)
}

// SysDialer.dial_parallel races two copies of dialSerial, giving the first a
// head start. It returns the first established connection and
// closes the others. Otherwise it returns an error from the first
// primary address.
function (mutable sd: &SysDialer).dial_parallel(ctx: context::Context, primaries: AddrList, fallbacks: AddrList) -> (Conn, Error) {
    if fallbacks.length() == 0 {
        return sd.dial_serial(ctx, primaries)
    }
    let returned = Channel<struct {}>::new()
    defer returned.close()
    let results = Channel<DialResult_dial_6>::new()
    let start_racer = function(ctx: context::Context, primary: boolean) {
        let mutable ras = primaries
        if not primary {
            ras = fallbacks
        }
        let (c, err) = sd.dial_serial(ctx, ras)
        wait race {
            results.send(DialResult_dial_6 { conn: c, error: err, primary: primary, done: true }) => {
            }
            returned.receive() => {
                if c != nil {
                    c.close()
                }
            }
        }
    }
    let mutable primary = DialResult_dial_6 {}
    let mutable fallback = DialResult_dial_6 {}
    let (primary_ctx, primary_cancel) = context::with_cancel(ctx)
    defer primary_cancel()
    concurrently { start_racer(primary_ctx, true) }
    let mutable fallback_timer = time::new_timer(sd.dialer.fallback_delay_inner())
    defer fallback_timer.stop()
    loop {
        wait race {
            fallback_timer.c.receive() => {
                let (fallback_ctx, fallback_cancel) = context::with_cancel(ctx)
                defer fallback_cancel()
                concurrently { start_racer(fallback_ctx, false) }
            }
            let res = results.receive() => {
                if res.error == nil {
                    return (res.conn, nil)
                }
                if res.primary {
                    primary = res
                } else {
                    fallback = res
                }
                if primary.done and fallback.done {
                    return (nil, primary.error)
                }
                if res.primary and fallback_timer.stop() {
                    fallback_timer.reset(0)
                }
            }
        }
    }
}

// SysDialer.dial_serial connects to a list of addresses in sequence, returning
// either the first successful connection, or the first error.
function (mutable sd: &SysDialer).dial_serial(ctx: context::Context, ras: AddrList) -> (Conn, Error) {
    let mutable first_err: Error = nil
    for (i, ra) in ras {
        wait race {
            ctx.done().receive() => {
                return (nil, &OpError { op: "dial", net: sd.network, source: sd.dialer.local_addr, addr: ra, err: map_err(ctx.err()) })
            }
            _ => {
            }
        }
        let mutable dial_ctx = ctx
        {
            let (deadline, has_deadline) = ctx.deadline()
            if has_deadline {
                let (partial_deadline_1, err) = partial_deadline(time::now(), deadline, ras.length() - i)
                if err != nil {
                    if first_err == nil {
                        first_err = &OpError { op: "dial", net: sd.network, source: sd.dialer.local_addr, addr: ra, err: err }
                    }
                    break
                }
                if partial_deadline_1.before(deadline) {
                    let mutable cancel: context::CancelFunc = nil
                    (dial_ctx, cancel) = context::with_deadline(ctx, partial_deadline_1)
                    defer cancel()
                }
            }
        }
        let (c, err) = sd.dial_single(dial_ctx, ra)
        if err == nil {
            return (c, nil)
        }
        if first_err == nil {
            first_err = err
        }
    }
    if first_err == nil {
        first_err = &OpError { op: "dial", net: sd.network, source: nil, addr: nil, err: err_missing_address }
    }
    return (nil, first_err)
}

// SysDialer.dial_single attempts to establish and returns a single connection to
// the destination address.
function (mutable sd: &SysDialer).dial_single(ctx: context::Context, ra: Addr) -> (mutable c: Conn, mutable err: Error) {
    let (trace, _) = try_as<&nettrace::Trace>(ctx.value(nettrace::TraceKey {}))
    if trace != nil {
        let ra_str = ra.string()
        if trace.connect_start != nil {
            trace.connect_start(sd.network, ra_str)
        }
        if trace.connect_done != nil {
            defer function() {
                trace.connect_done(sd.network, ra_str, err)
            }()
        }
    }
    let la = sd.dialer.local_addr
    {
        let ra = ra
        when ra is {
            &TCPAddr as ra => {
                let (la, _) = try_as<&TCPAddr>(la)
                if sd.dialer.multipath_tcp() {
                    (c, err) = sd.dial_mptcp(ctx, la, ra)
                } else {
                    (c, err) = sd.dial_tcp(ctx, la, ra)
                }
            }
            &UDPAddr as ra => {
                let (la, _) = try_as<&UDPAddr>(la)
                (c, err) = sd.dial_udp(ctx, la, ra)
            }
            &IPAddr as ra => {
                let (la, _) = try_as<&IPAddr>(la)
                (c, err) = sd.dial_ip(ctx, la, ra)
            }
            &UnixAddr as ra => {
                let (la, _) = try_as<&UnixAddr>(la)
                (c, err) = sd.dial_unix(ctx, la, ra)
            }
            _ => {
                return (nil, &OpError {
                    op: "dial",
                    net: sd.network,
                    source: la,
                    addr: ra,
                    err: &AddrError { err: "unexpected address type", addr: sd.address },
                })
            }
        }
    }
    if err != nil {
        return (nil, &OpError { op: "dial", net: sd.network, source: la, addr: ra, err: err })
    }
    return (c, nil)
}

// ListenConfig contains options for listening to an address.
export struct ListenConfig {
    export control: (string, string, syscall::RawConn) -> Error,
    export keep_alive: time::Duration,
    export keep_alive_config: KeepAliveConfig,
    mptcp_status: MptcpStatusListen,
}

// ListenConfig.multipath_tcp reports whether MPTCP will be used.
// This method doesn't check if MPTCP is supported by the operating
// system or not.
export function (mutable lc: &ListenConfig).multipath_tcp() -> boolean {
    return lc.mptcp_status.get()
}

// ListenConfig.set_multipath_tcp directs the `listen` method to use, or not use, MPTCP,
// if supported by the operating system. This method overrides the
// system default and the GODEBUG=multipathtcp=... setting if any.
// If MPTCP is not available on the host or not supported by the client,
// the Listen method will fall back to TCP.
export function (mutable lc: &ListenConfig).set_multipath_tcp(use: boolean) {
    lc.mptcp_status.set(use)
}

// ListenConfig.listen announces on the local network address.
// See func Listen for a description of the network and address
// parameters.
// The ctx argument is used while resolving the address on which to listen;
// it does not affect the returned Listener.
export function (lc: &ListenConfig).listen(ctx: context::Context, network: string, address: string) -> (Listener, Error) {
    let (addrs, mutable err) = default_resolver.resolve_addr_list(ctx, "listen", network, address, nil)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: nil, err: err })
    }
    let mutable sl = &SysListener { listen_config: *lc, network: network, address: address }
    let mutable l: Listener = nil
    let la = addrs.first(is_i_pv4)
    {
        let la = la
        when la is {
            &TCPAddr as la => {
                if sl.listen_config.multipath_tcp() {
                    (l, err) = sl.listen_mptcp(ctx, la)
                } else {
                    (l, err) = sl.listen_tcp(ctx, la)
                }
            }
            &UnixAddr as la => {
                (l, err) = sl.listen_unix(ctx, la)
            }
            _ => {
                return (nil, &OpError {
                    op: "listen",
                    net: sl.network,
                    source: nil,
                    addr: la,
                    err: &AddrError { err: "unexpected address type", addr: address },
                })
            }
        }
    }
    if err != nil {
        return (nil, &OpError { op: "listen", net: sl.network, source: nil, addr: la, err: err })
    }
    return (l, nil)
}

// ListenConfig.listen_packet announces on the local network address.
// See func ListenPacket for a description of the network and address
// parameters.
// The ctx argument is used while resolving the address on which to listen;
// it does not affect the returned PacketConn.
export function (lc: &ListenConfig).listen_packet(ctx: context::Context, network: string, address: string) -> (PacketConn, Error) {
    let (addrs, mutable err) = default_resolver.resolve_addr_list(ctx, "listen", network, address, nil)
    if err != nil {
        return (nil, &OpError { op: "listen", net: network, source: nil, addr: nil, err: err })
    }
    let mutable sl = &SysListener { listen_config: *lc, network: network, address: address }
    let mutable c: PacketConn = nil
    let la = addrs.first(is_i_pv4)
    {
        let la = la
        when la is {
            &UDPAddr as la => {
                (c, err) = sl.listen_udp(ctx, la)
            }
            &IPAddr as la => {
                (c, err) = sl.listen_ip(ctx, la)
            }
            &UnixAddr as la => {
                (c, err) = sl.listen_unixgram(ctx, la)
            }
            _ => {
                return (nil, &OpError {
                    op: "listen",
                    net: sl.network,
                    source: nil,
                    addr: la,
                    err: &AddrError { err: "unexpected address type", addr: address },
                })
            }
        }
    }
    if err != nil {
        return (nil, &OpError { op: "listen", net: sl.network, source: nil, addr: la, err: err })
    }
    return (c, nil)
}

// SysListener contains a Listen's parameters and configuration.
struct SysListener {
    export listen_config: ListenConfig,
    network: string,
    address: string,
}

export function (self_recv: &SysListener).listen(ctx: context::Context, network: string, address: string) -> (Listener, Error) {
    return self_recv.listen_config.listen(ctx, network, address)
}

export function (self_recv: &SysListener).listen_packet(ctx: context::Context, network: string, address: string) -> (PacketConn, Error) {
    return self_recv.listen_config.listen_packet(ctx, network, address)
}

export function (self_recv: &SysListener).multipath_tcp() -> boolean {
    return self_recv.listen_config.multipath_tcp()
}

export function (self_recv: &SysListener).set_multipath_tcp(use: boolean) {
    self_recv.listen_config.set_multipath_tcp(use)
}

// listen announces on the local network address.
// The network must be "tcp", "tcp4", "tcp6", "unix" or "unixpacket".
// For TCP networks, if the host in the address parameter is empty or
// a literal unspecified IP address, Listen listens on all available
// unicast and anycast IP addresses of the local system.
// To only use IPv4, use network "tcp4".
// The address can use a host name, but this is not recommended,
// because it will create a listener for at most one of the host's IP
// addresses.
// If the port in the address parameter is empty or "0", as in
// "127.0.0.1:" or "[::1]:0", a port number is automatically chosen.
// The `Addr` method of `Listener` can be used to discover the chosen
// port.
// See func `dial` for a description of the network and address
// parameters.
// Listen uses context.Background internally; to specify the context, use
// `ListenConfig.listen`.
export function listen(network: string, address: string) -> (Listener, Error) {
    let mutable lc = ListenConfig {}
    return lc.listen(context::background(), network, address)
}

// listen_packet announces on the local network address.
// The network must be "udp", "udp4", "udp6", "unixgram", or an IP
// transport. The IP transports are "ip", "ip4", or "ip6" followed by
// a colon and a literal protocol number or a protocol name, as in
// "ip:1" or "ip:icmp".
// For UDP and IP networks, if the host in the address parameter is
// empty or a literal unspecified IP address, ListenPacket listens on
// all available IP addresses of the local system except multicast IP
// addresses.
// To only use IPv4, use network "udp4" or "ip4:proto".
// The address can use a host name, but this is not recommended,
// because it will create a listener for at most one of the host's IP
// addresses.
// If the port in the address parameter is empty or "0", as in
// "127.0.0.1:" or "[::1]:0", a port number is automatically chosen.
// The LocalAddr method of `PacketConn` can be used to discover the
// chosen port.
// See func `dial` for a description of the network and address
// parameters.
// ListenPacket uses context.Background internally; to specify the context, use
// `ListenConfig.listen_packet`.
export function listen_packet(network: string, address: string) -> (PacketConn, Error) {
    let mutable lc = ListenConfig {}
    return lc.listen_packet(context::background(), network, address)
}

struct DialResult_dial_6 {
    export conn: Conn,
    error: Error,
    primary: boolean,
    done: boolean,
}

export function (self_recv: DialResult_dial_6).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: DialResult_dial_6).local_addr() -> Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: DialResult_dial_6).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: DialResult_dial_6).remote_addr() -> Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: DialResult_dial_6).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: DialResult_dial_6).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: DialResult_dial_6).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: DialResult_dial_6).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}
