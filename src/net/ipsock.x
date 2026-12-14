// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/ipsock.go
module net

import context
import internal.bytealg
import runtime
import sync
import unsafe as _

struct IpStackCapabilities {
    export once: sync::Once,
    ipv4_enabled: boolean,
    ipv6_enabled: boolean,
    ipv4_mapped_i_pv6_enabled: boolean,
}

export function (self_recv: &IpStackCapabilities).do(f: () -> unit) {
    self_recv.once.do(f)
}

//go:linkname ip_stack_caps net.ipStackCaps
let mutable ip_stack_caps: IpStackCapabilities

//go:linkname supports_i_pv4 net.supportsIPv4
// supports_i_pv4 reports whether the platform supports IPv4 networking
// functionality.
function supports_i_pv4() -> boolean {
    ip_stack_caps.once.do(ip_stack_caps.probe)
    return ip_stack_caps.ipv4_enabled
}

//go:linkname supports_i_pv6 net.supportsIPv6
// supports_i_pv6 reports whether the platform supports IPv6 networking
// functionality.
function supports_i_pv6() -> boolean {
    ip_stack_caps.once.do(ip_stack_caps.probe)
    return ip_stack_caps.ipv6_enabled
}

//go:linkname supports_i_pv4map net.supportsIPv4map
// supports_i_pv4map reports whether the platform supports mapping an
// IPv4 address inside an IPv6 address at transport layer
// protocols. See RFC 4291, RFC 4038 and RFC 3493.
function supports_i_pv4map() -> boolean {
    when runtime::GOOS is {
        "dragonfly" | "openbsd" => {
            return false
        }
    }
    ip_stack_caps.once.do(ip_stack_caps.probe)
    return ip_stack_caps.ipv4_mapped_i_pv6_enabled
}

// An addrList represents a list of network endpoint addresses.
type AddrList = [Addr]

//go:linkname is_i_pv4 net.isIPv4
// is_i_pv4 reports whether addr contains an IPv4 address.
function is_i_pv4(addr: Addr) -> boolean {
    when addr is {
        &TCPAddr as addr => {
            return addr.ip.to4() != nil
        }
        &UDPAddr as addr => {
            return addr.ip.to4() != nil
        }
        &IPAddr as addr => {
            return addr.ip.to4() != nil
        }
    }
    return false
}

//go:linkname is_not_i_pv4 net.isNotIPv4
// is_not_i_pv4 reports whether addr does not contain an IPv4 address.
function is_not_i_pv4(addr: Addr) -> boolean {
    return not is_i_pv4(addr)
}

// AddrList.for_resolve returns the most appropriate address in address for
// a call to ResolveTCPAddr, ResolveUDPAddr, or ResolveIPAddr.
// IPv4 is preferred, unless addr contains an IPv6 literal.
function (addrs: AddrList).for_resolve(network: string, addr: string) -> Addr {
    let mutable want6: boolean = false
    when network is {
        "ip" => {
            want6 = bytealg::count_string(addr, ':') > 0
        }
        "tcp" | "udp" => {
            want6 = bytealg::count_string(addr, '[') > 0
        }
    }
    if want6 {
        return addrs.first(is_not_i_pv4)
    }
    return addrs.first(is_i_pv4)
}

// AddrList.first returns the first address which satisfies strategy, or if
// none do, then the first address of any kind.
function (addrs: AddrList).first(strategy: (Addr) -> boolean) -> Addr {
    for addr in addrs {
        if strategy(addr) {
            return addr
        }
    }
    return addrs[0]
}

// AddrList.partition divides an address list into two categories, using a
// strategy function to assign a boolean label to each address.
// The first address, and any with a matching label, are returned as
// primaries, while addresses with the opposite label are returned
// as fallbacks. For non-empty inputs, primaries is guaranteed to be
// non-empty.
function (addrs: AddrList).partition(strategy: (Addr) -> boolean) -> (AddrList, AddrList) {
    let mutable primaries: AddrList = nil
    let mutable fallbacks: AddrList = nil
    let mutable primary_label: boolean = false
    for (i, addr) in addrs {
        let label = strategy(addr)
        if i == 0 or label == primary_label {
            primary_label = label
            primaries = primaries.appending(addr)
        } else {
            fallbacks = fallbacks.appending(addr)
        }
    }
    return (primaries, fallbacks)
}

//go:linkname filter_addr_list net.filterAddrList
// filter_addr_list applies a filter to a list of IP addresses,
// yielding a list of Addr objects. Known filters are nil, ipv4only,
// and ipv6only. It returns every address when the filter is nil.
// The result contains at least one address when error is nil.
function filter_addr_list(filter: (IPAddr) -> boolean, ips: [IPAddr], inetaddr: (IPAddr) -> Addr, original_addr: string) -> (AddrList, Error) {
    let mutable addrs: AddrList = nil
    for ip in ips {
        if filter == nil or filter(ip) {
            addrs = addrs.appending(inetaddr(ip))
        }
    }
    if addrs.length() == 0 {
        return (nil, &AddrError { err: err_no_suitable_address.error(), addr: original_addr })
    }
    return (addrs, nil)
}

// ipv4only reports whether addr is an IPv4 address.
function ipv4only(addr: IPAddr) -> boolean {
    return addr.ip.to4() != nil
}

// ipv6only reports whether addr is an IPv6 address except IPv4-mapped IPv6 address.
function ipv6only(addr: IPAddr) -> boolean {
    return addr.ip.length() == I_PV6LEN and addr.ip.to4() == nil
}

//go:linkname split_host_port net.SplitHostPort
// split_host_port splits a network address of the form "host:port",
// "host%zone:port", "[host]:port" or "[host%zone]:port" into host or
// host%zone and port.
// A literal IPv6 address in hostport must be enclosed in square
// brackets, as in "[::1]:80", "[::1%lo0]:80".
// See func Dial for a description of the hostport parameter, and host
// and port results.
export function split_host_port(hostport: string) -> (string, string, Error) {
    let mutable host: string = ""
    let mutable port: string = ""
    const MISSING_PORT = "missing port in address"
    const TOO_MANY_COLONS = "too many colons in address"
    let addr_err = function(addr: string, why: string) -> (string, string, Error) {
        return ("", "", &AddrError { err: why, addr: addr })
    }
    let mutable j = 0
    let mutable k = 0
    let i = bytealg::last_index_byte_string(hostport, ':')
    if i < 0 {
        return addr_err(hostport, MISSING_PORT)
    }
    if hostport[0] == '[' {
        let end = bytealg::index_byte_string(hostport, ']')
        if end < 0 {
            return addr_err(hostport, "missing ']' in address")
        }
        when end + 1 is {
            hostport.length() => {
                return addr_err(hostport, MISSING_PORT)
            }
            i => {
            }
            _ => {
                if hostport[end + 1] == ':' {
                    return addr_err(hostport, TOO_MANY_COLONS)
                }
                return addr_err(hostport, MISSING_PORT)
            }
        }
        host = hostport[1..<end]
        (j, k) = (1, end + 1)
    } else {
        host = hostport[..<i]
        if bytealg::index_byte_string(host, ':') >= 0 {
            return addr_err(hostport, TOO_MANY_COLONS)
        }
    }
    if bytealg::index_byte_string(hostport[j..], '[') >= 0 {
        return addr_err(hostport, "unexpected '[' in address")
    }
    if bytealg::index_byte_string(hostport[k..], ']') >= 0 {
        return addr_err(hostport, "unexpected ']' in address")
    }
    port = hostport[i + 1..]
    return (host, port, nil)
}

//go:linkname split_host_zone net.splitHostZone
function split_host_zone(s: string) -> (string, string) {
    let mutable host: string = ""
    let mutable zone: string = ""
    {
        let i = bytealg::last_index_byte_string(s, '%')
        if i > 0 {
            (host, zone) = (s[..<i], s[i + 1..])
        } else {
            host = s
        }
    }
    return (host, zone)
}

//go:linkname join_host_port net.JoinHostPort
// join_host_port combines host and port into a network address of the
// form "host:port". If host contains a colon, as found in literal
// IPv6 addresses, then JoinHostPort returns "[host]:port".
// See func Dial for a description of the host and port parameters.
export function join_host_port(host: string, port: string) -> string {
    if bytealg::index_byte_string(host, ':') >= 0 {
        return "[" + host + "]:" + port
    }
    return host + ":" + port
}

// Resolver.internet_addr_list resolves addr, which may be a literal IP
// address or a DNS name, and returns a list of internet protocol
// family addresses. The result contains at least one address when
// error is nil.
function (mutable r: &Resolver).internet_addr_list(ctx: context::Context, net: string, addr: string) -> (AddrList, Error) {
    let mutable err: Error = nil
    let mutable host: string = ""
    let mutable port: string = ""
    let mutable portnum: integer = 0
    when net is {
        "tcp" | "tcp4" | "tcp6" | "udp" | "udp4" | "udp6" => {
            if addr != "" {
                {
                    (host, port, err) = split_host_port(addr)
                    if err != nil {
                        return (nil, err)
                    }
                }
                {
                    (portnum, err) = r.lookup_port(ctx, net, port)
                    if err != nil {
                        return (nil, err)
                    }
                }
            }
        }
        "ip" | "ip4" | "ip6" => {
            if addr != "" {
                host = addr
            }
        }
        _ => {
            return (nil, net as UnknownNetworkError)
        }
    }
    let inetaddr = function(ip: IPAddr) -> Addr {
        when net is {
            "tcp" | "tcp4" | "tcp6" => {
                return &TCPAddr { ip: ip.ip, port: portnum, zone: ip.zone }
            }
            "udp" | "udp4" | "udp6" => {
                return &UDPAddr { ip: ip.ip, port: portnum, zone: ip.zone }
            }
            "ip" | "ip4" | "ip6" => {
                return &IPAddr { ip: ip.ip, zone: ip.zone }
            }
            _ => {
                panic("unexpected network: " + net)
            }
        }
    }
    if host == "" {
        return ([inetaddr(IPAddr {})], nil)
    }
    let mutable ips: [IPAddr] = nil
    (ips, err) = r.lookup_ip_addr_inner(ctx, net, host)
    if err != nil {
        return (nil, err)
    }
    if ips.length() == 1 and ips[0].ip.equal(i_pv6unspecified) {
        ips = ips.appending(IPAddr { ip: i_pv4zero })
    }
    let mutable filter: (IPAddr) -> boolean = nil
    if net != "" and net[net.length() - 1] == '4' {
        filter = ipv4only
    }
    if net != "" and net[net.length() - 1] == '6' {
        filter = ipv6only
    }
    return filter_addr_list(filter, ips, inetaddr, host)
}

// loopback_ip should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/database64128/tfo-go/v2
// - github.com/metacubex/tfo-go
// - github.com/sagernet/tfo-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname loopback_ip net.loopbackIP
function loopback_ip(net: string) -> IP {
    if net != "" and net[net.length() - 1] == '6' {
        return i_pv6loopback
    }
    return [127, 0, 0, 1]
}
