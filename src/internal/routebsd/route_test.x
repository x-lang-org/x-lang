// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/route_test.go
module routebsd

import fmt
import runtime
import syscall

export function (m: &InterfaceMessage).string() -> string {
    let mutable attrs: AddrAttrs = 0
    if runtime::GOOS == "openbsd" {
        attrs = native_endian.uint32(m.raw[12..<16]) as AddrAttrs
    } else {
        attrs = native_endian.uint32(m.raw[4..<8]) as AddrAttrs
    }
    return fmt::sprintf("%s", attrs)
}

export function (m: &InterfaceAddrMessage).string() -> string {
    let mutable attrs: AddrAttrs = 0
    if runtime::GOOS == "openbsd" {
        attrs = native_endian.uint32(m.raw[12..<16]) as AddrAttrs
    } else {
        attrs = native_endian.uint32(m.raw[4..<8]) as AddrAttrs
    }
    return fmt::sprintf("%s", attrs)
}

export function (m: &InterfaceMulticastAddrMessage).string() -> string {
    return fmt::sprintf("%s", native_endian.uint32(m.raw[4..<8]) as AddrAttrs)
}

type AddrAttrs = uint

let addr_attr_names = ([string; 15]) { "dst", "gateway", "netmask", "genmask", "ifp", "ifa", "author", "brd", "df:mpls1-n:tag-o:src", "df:mpls2-o:srcmask", "df:mpls3-o:label", "o:bfd", "o:dns", "o:static", "o:search" }

export function (attrs: AddrAttrs).string() -> string {
    let mutable s: string = ""
    for (i, name) in addr_attr_names {
        if attrs & (1 << (i as uint)) != 0 {
            if s != "" {
                s += "|"
            }
            s += name
        }
    }
    if s == "" {
        return "<nil>"
    }
    return s
}

type Msgs = [Message]

function (ms: Msgs).validate() -> ([string], Error) {
    let mutable ss: [string] = nil
    for m in ms {
        {
            let m = m
            when m is {
                &InterfaceMessage as m => {
                    let mutable attrs: AddrAttrs = 0
                    if runtime::GOOS == "openbsd" {
                        attrs = native_endian.uint32(m.raw[12..<16]) as AddrAttrs
                    } else {
                        attrs = native_endian.uint32(m.raw[4..<8]) as AddrAttrs
                    }
                    {
                        let err = (m.addrs as Addrs).match(attrs)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    ss = ss.appending(m.string() + " " + (m.addrs as Addrs).string())
                }
                &InterfaceAddrMessage as m => {
                    let mutable attrs: AddrAttrs = 0
                    if runtime::GOOS == "openbsd" {
                        attrs = native_endian.uint32(m.raw[12..<16]) as AddrAttrs
                    } else {
                        attrs = native_endian.uint32(m.raw[4..<8]) as AddrAttrs
                    }
                    {
                        let err = (m.addrs as Addrs).match(attrs)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    ss = ss.appending(m.string() + " " + (m.addrs as Addrs).string())
                }
                &InterfaceMulticastAddrMessage as m => {
                    {
                        let err = (m.addrs as Addrs).match(native_endian.uint32(m.raw[4..<8]) as AddrAttrs)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    ss = ss.appending(m.string() + " " + (m.addrs as Addrs).string())
                }
                _ => {
                    ss = ss.appending(fmt::sprintf("%+v", m))
                }
            }
        }
    }
    return (ss, nil)
}

type AddrFamily = integer

export function (af: AddrFamily).string() -> string {
    when af is {
        syscall::AF_UNSPEC => {
            return "unspec"
        }
        syscall::AF_LINK => {
            return "link"
        }
        syscall::AF_INET => {
            return "inet4"
        }
        syscall::AF_INET6 => {
            return "inet6"
        }
        _ => {
            return fmt::sprintf("%d", af)
        }
    }
}

const HEX_DIGIT = "0123456789abcdef"

type LlAddr = [byte]

export function (a: LlAddr).string() -> string {
    if a.length() == 0 {
        return ""
    }
    let mutable buf = ([byte])::with_capacity(a.length() * 3 - 1)
    for (i, b) in a {
        if i > 0 {
            buf = buf.appending(':')
        }
        buf = buf.appending(HEX_DIGIT[b >> 4])
        buf = buf.appending(HEX_DIGIT[b & 0xF])
    }
    return buf as string
}

type IpAddr = [byte]

export function (a: IpAddr).string() -> string {
    if a.length() == 0 {
        return "<nil>"
    }
    if a.length() == 4 {
        return fmt::sprintf("%d.%d.%d.%d", a[0], a[1], a[2], a[3])
    }
    if a.length() == 16 {
        return fmt::sprintf("%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x:%02x%02x", a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10], a[11], a[12], a[13], a[14], a[15])
    }
    let mutable s = ([byte])::with_length(a.length() * 2)
    for (i, tn) in a {
        (s[i * 2], s[i * 2 + 1]) = (HEX_DIGIT[tn >> 4], HEX_DIGIT[tn & 0xf])
    }
    return s as string
}

export function (mutable a: &LinkAddr).string() -> string {
    let mutable name = a.name
    if name == "" {
        name = "<nil>"
    }
    let mutable lla = (a.addr as LlAddr).string()
    if lla == "" {
        lla = "<nil>"
    }
    return fmt::sprintf("(%v %d %s %s)", a.family() as AddrFamily, a.index, name, lla)
}

export function (mutable a: &InetAddr).string() -> string {
    return fmt::sprintf("(%v %v)", a.family() as AddrFamily, a.ip)
}

type Addrs = [Addr]

export function (as: Addrs).string() -> string {
    let mutable s: string = ""
    for a in as {
        if a == nil {
            continue
        }
        if s.length() > 0 {
            s += " "
        }
        when a is {
            &LinkAddr as a => {
                s += a.string()
            }
            &InetAddr as a => {
                s += a.string()
            }
        }
    }
    if s == "" {
        return "<nil>"
    }
    return s
}

function (as: Addrs).match(attrs: AddrAttrs) -> Error {
    let mutable ts: AddrAttrs = 0
    let mutable af = syscall::AF_UNSPEC
    for i in 0..<as.length() {
        if as[i] != nil {
            ts |= 1 << (i as uint)
        }
        when as[i] is {
            &InetAddr as addr => {
                let mutable got = 0
                if addr.ip.is4() {
                    got = syscall::AF_INET
                } else if addr.ip.is6() {
                    got = syscall::AF_INET6
                }
                if af == syscall::AF_UNSPEC {
                    if got != 0 {
                        af = got
                    }
                }
                if got != 0 and af != got {
                    return fmt::errorf("got %v; want %v", as as Addrs, af as AddrFamily)
                }
            }
        }
    }
    if ts != attrs and ts > attrs {
        return fmt::errorf("%v not included in %v", ts, attrs)
    }
    return nil
}
