// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/syscall/route_bsd.go
module syscall

import runtime
import unsafe

//go:linkname freebsd_conf_arch syscall.freebsdConfArch
let mutable freebsd_conf_arch: string

//go:linkname min_routing_sockaddr_len syscall.minRoutingSockaddrLen
let min_routing_sockaddr_len = rsa_align_of(0)

//go:linkname rsa_align_of syscall.rsaAlignOf
// Round the length of a raw sockaddr up to align it properly.
function rsa_align_of(salen: integer) -> integer {
    let mutable salign = SIZEOF_PTR
    if DARWIN64_BIT {
        salign = 4
    } else if NETBSD32_BIT {
        salign = 8
    } else if runtime::GOOS == "freebsd" {
        if freebsd_conf_arch == "amd64" {
            salign = 8
        }
    }
    if salen == 0 {
        return salign
    }
    return (salen + salign - 1) & ~(salign - 1)
}

//go:linkname parse_sockaddr_link syscall.parseSockaddrLink
// parse_sockaddr_link parses b as a datalink socket address.
function parse_sockaddr_link(mutable b: [byte]) -> (&SockaddrDatalink, Error) {
    if b.length() < 8 {
        return (nil, EINVAL)
    }
    let (mutable sa, _, err) = parse_link_layer_addr(b[4..])
    if err != nil {
        return (nil, err)
    }
    let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddrDatalink
    sa.len = rsa.len
    sa.family = rsa.family
    sa.index = rsa.index
    return (sa, nil)
}

//go:linkname parse_link_layer_addr syscall.parseLinkLayerAddr
// parse_link_layer_addr parses b as a datalink socket address in
// conventional BSD kernel form.
function parse_link_layer_addr(mutable b: [byte]) -> (&SockaddrDatalink, integer, Error) {
    // The encoding looks like the following:
    // +----------------------------+
    // | Type             (1 octet) |
    // +----------------------------+
    // | Name length      (1 octet) |
    // +----------------------------+
    // | Address length   (1 octet) |
    // +----------------------------+
    // | Selector length  (1 octet) |
    // +----------------------------+
    // | Data            (variable) |
    // +----------------------------+
    struct LinkLayerAddr {
        export type: byte,
        export nlen: byte,
        export alen: byte,
        export slen: byte,
    }
    let lla = (&b[0]) as unsafe::Pointer as &LinkLayerAddr
    let l = 4 + (lla.nlen as integer) + (lla.alen as integer) + (lla.slen as integer)
    if b.length() < l {
        return (nil, 0, EINVAL)
    }
    b = b[4..]
    let mutable sa = &SockaddrDatalink { type: lla.type, nlen: lla.nlen, alen: lla.alen, slen: lla.slen }
    {
        let mutable i = 0
        while sa.data.length() > i and i < l - 4 {
            sa.data[i] = b[i] as int8
            i += 1
        }
    }
    return (sa, rsa_align_of(l), nil)
}

//go:linkname parse_sockaddr_inet syscall.parseSockaddrInet
// parse_sockaddr_inet parses b as an internet socket address.
function parse_sockaddr_inet(mutable b: [byte], family: byte) -> (Sockaddr, Error) {
    when family is {
        AF_INET => {
            if b.length() < SIZEOF_SOCKADDR_INET4 {
                return (nil, EINVAL)
            }
            let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddrAny
            return any_to_sockaddr(rsa)
        }
        AF_INET6 => {
            if b.length() < SIZEOF_SOCKADDR_INET6 {
                return (nil, EINVAL)
            }
            let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddrAny
            return any_to_sockaddr(rsa)
        }
        _ => {
            return (nil, EINVAL)
        }
    }
}

const OFFSETOF_INET4 = unsafe::offsetof(RawSockaddrInet4 {}.addr) as integer

const OFFSETOF_INET6 = unsafe::offsetof(RawSockaddrInet6 {}.addr) as integer

//go:linkname parse_network_layer_addr syscall.parseNetworkLayerAddr
// parse_network_layer_addr parses b as an internet socket address in
// conventional BSD kernel form.
function parse_network_layer_addr(b: [byte], family: byte) -> (Sockaddr, Error) {
    let l = rsa_align_of(b[0] as integer) as integer
    if b.length() < l {
        return (nil, EINVAL)
    }
    when {
        b[0] == SIZEOF_SOCKADDR_INET6 => {
            let sa = &SockaddrInet6 {}
            sa.addr[..].copy_from(b[OFFSETOF_INET6..])
            return (sa, nil)
        }
        family == AF_INET6 => {
            let sa = &SockaddrInet6 {}
            if l - 1 < OFFSETOF_INET6 {
                sa.addr[..].copy_from(b[1..<l])
            } else {
                sa.addr[..].copy_from(b[l - OFFSETOF_INET6..<l])
            }
            return (sa, nil)
        }
        b[0] == SIZEOF_SOCKADDR_INET4 => {
            let sa = &SockaddrInet4 {}
            sa.addr[..].copy_from(b[OFFSETOF_INET4..])
            return (sa, nil)
        }
        _ => {
            let sa = &SockaddrInet4 {}
            if l - 1 < OFFSETOF_INET4 {
                sa.addr[..].copy_from(b[1..<l])
            } else {
                sa.addr[..].copy_from(b[l - OFFSETOF_INET4..<l])
            }
            return (sa, nil)
        }
    }
}

//go:linkname route_rib syscall.RouteRIB
// route_rib returns routing information base, as known as RIB,
// which consists of network facility information, states and
// parameters.
// Deprecated: Use golang.org/x/net/route instead.
export function route_rib(facility: integer, param: integer) -> ([byte], Error) {
    let mib: [C_int] = [CTL_NET, AF_ROUTE, 0, 0, facility as C_int, param as C_int]
    let mutable n = 0 as uintptr
    {
        let err = sysctl_inner(mib, nil, &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    if n == 0 {
        return (nil, nil)
    }
    let mutable tab = ([byte])::with_length(n)
    {
        let err = sysctl_inner(mib, &tab[0], &n, nil, 0)
        if err != nil {
            return (nil, err)
        }
    }
    return (tab[..<n], nil)
}

// RoutingMessage represents a routing message.
// Deprecated: Use golang.org/x/net/route instead.
export interface RoutingMessage {
    private function sockaddr() -> ([Sockaddr], Error)
}

const ANY_MESSAGE_LEN = unsafe::sizeof(AnyMessage {}) as integer

struct AnyMessage {
    export msglen: uint16,
    export version: uint8,
    export type: uint8,
}

// RouteMessage represents a routing message containing routing
// entries.
// Deprecated: Use golang.org/x/net/route instead.
export struct RouteMessage {
    export header: RtMsghdr,
    export data: [byte],
}

function (m: &RouteMessage).sockaddr() -> ([Sockaddr], Error) {
    let mutable sas: [Sockaddr; RTAX_MAX] = ([Sockaddr; 8])::zero()
    let mutable b = m.data[..]
    let mutable family = AF_UNSPEC as uint8
    {
        let mutable i = 0 as uint
        while i < RTAX_MAX and b.length() >= min_routing_sockaddr_len {
            if m.header.addrs & (1 << i) == 0 {
                i += 1
                continue
            }
            let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddr
            when rsa.family is {
                AF_LINK => {
                    let (sa, err) = parse_sockaddr_link(b)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                }
                AF_INET | AF_INET6 => {
                    let (sa, err) = parse_sockaddr_inet(b, rsa.family)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                    family = rsa.family
                }
                _ => {
                    let (sa, err) = parse_network_layer_addr(b, family)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(b[0] as integer)..]
                }
            }
            i += 1
        }
    }
    return (sas[..], nil)
}

// InterfaceMessage represents a routing message containing
// network interface entries.
// Deprecated: Use golang.org/x/net/route instead.
export struct InterfaceMessage {
    export header: IfMsghdr,
    export data: [byte],
}

function (m: &InterfaceMessage).sockaddr() -> ([Sockaddr], Error) {
    let mutable sas: [Sockaddr; RTAX_MAX] = ([Sockaddr; 8])::zero()
    if m.header.addrs & RTA_IFP == 0 {
        return (nil, nil)
    }
    let (sa, err) = parse_sockaddr_link(m.data[..])
    if err != nil {
        return (nil, err)
    }
    sas[RTAX_IFP] = sa
    return (sas[..], nil)
}

// InterfaceAddrMessage represents a routing message containing
// network interface address entries.
// Deprecated: Use golang.org/x/net/route instead.
export struct InterfaceAddrMessage {
    export header: IfaMsghdr,
    export data: [byte],
}

function (m: &InterfaceAddrMessage).sockaddr() -> ([Sockaddr], Error) {
    let mutable sas: [Sockaddr; RTAX_MAX] = ([Sockaddr; 8])::zero()
    let mutable b = m.data[..]
    let mutable family = AF_UNSPEC as uint8
    {
        let mutable i = 0 as uint
        while i < RTAX_MAX and b.length() >= min_routing_sockaddr_len {
            if m.header.addrs & (1 << i) == 0 {
                i += 1
                continue
            }
            let rsa = (&b[0]) as unsafe::Pointer as &RawSockaddr
            when rsa.family is {
                AF_LINK => {
                    let (sa, err) = parse_sockaddr_link(b)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                }
                AF_INET | AF_INET6 => {
                    let (sa, err) = parse_sockaddr_inet(b, rsa.family)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(rsa.len as integer)..]
                    family = rsa.family
                }
                _ => {
                    let (sa, err) = parse_network_layer_addr(b, family)
                    if err != nil {
                        return (nil, err)
                    }
                    sas[i] = sa
                    b = b[rsa_align_of(b[0] as integer)..]
                }
            }
            i += 1
        }
    }
    return (sas[..], nil)
}

//go:linkname parse_routing_message syscall.ParseRoutingMessage
// parse_routing_message parses b as routing messages and returns the
// slice containing the `RoutingMessage` interfaces.
// Deprecated: Use golang.org/x/net/route instead.
export function parse_routing_message(mutable b: [byte]) -> ([RoutingMessage], Error) {
    let mutable msgs: [RoutingMessage] = nil
    let mutable nmsgs = 0
    let mutable nskips = 0
    while b.length() >= ANY_MESSAGE_LEN {
        nmsgs += 1
        let mutable any_val = (&b[0]) as unsafe::Pointer as &AnyMessage
        if any_val.version != RTM_VERSION {
            b = b[any_val.msglen..]
            continue
        }
        {
            let m = any_val.to_routing_message(b)
            if m == nil {
                nskips += 1
            } else {
                msgs = msgs.appending(m)
            }
        }
        b = b[any_val.msglen..]
    }
    if nmsgs != msgs.length() + nskips {
        return (nil, EINVAL)
    }
    return (msgs, nil)
}

//go:linkname parse_routing_sockaddr syscall.ParseRoutingSockaddr
// parse_routing_sockaddr parses msg's payload as raw sockaddrs and
// returns the slice containing the `Sockaddr` interfaces.
// Deprecated: Use golang.org/x/net/route instead.
export function parse_routing_sockaddr(msg: RoutingMessage) -> ([Sockaddr], Error) {
    let (sas, err) = msg.sockaddr()
    if err != nil {
        return (nil, err)
    }
    return (sas, nil)
}
