// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/address.go
module routebsd

import net.netip
import runtime
import syscall

// An Addr represents an address associated with packet routing.
export interface Addr {
    function family() -> integer
}

// A LinkAddr represents a link-layer address.
export struct LinkAddr {
    export index: integer,
    export name: string,
    export addr: [byte],
}

// LinkAddr.family implements the Family method of Addr interface.
export function (a: &LinkAddr).family() -> integer {
    return syscall::AF_LINK
}

function parse_link_addr(b: [byte]) -> (Addr, Error) {
    if b.length() < 8 {
        return (nil, err_invalid_addr)
    }
    let (_, a, err) = parse_kernel_link_addr(syscall::AF_LINK, b[4..])
    if err != nil {
        return (nil, err)
    }
    (assert_as<&LinkAddr>(a)).index = native_endian.uint16(b[2..<4]) as integer
    return (a, nil)
}

// parse_kernel_link_addr parses b as a link-layer address in
// conventional BSD kernel form.
function parse_kernel_link_addr(_: integer, b: [byte]) -> (integer, Addr, Error) {
    let mutable nlen = b[1] as integer
    let mutable alen = b[2] as integer
    let mutable slen = b[3] as integer
    if nlen == 0xff {
        nlen = 0
    }
    if alen == 0xff {
        alen = 0
    }
    if slen == 0xff {
        slen = 0
    }
    let l = 4 + nlen + alen + slen
    if b.length() < l {
        return (0, nil, err_invalid_addr)
    }
    let mutable data = b[4..]
    let mutable name: string = ""
    let mutable addr: [byte] = nil
    if nlen > 0 {
        name = data[..<nlen] as string
        data = data[nlen..]
    }
    if alen > 0 {
        addr = data[..<alen]
        data = data[alen..]
    }
    return (l, &LinkAddr { name: name, addr: addr }, nil)
}

// An InetAddr represent an internet address using IPv4 or IPv6.
export struct InetAddr {
    export ip: netip::Addr,
}

export function (a: &InetAddr).family() -> integer {
    if a.ip.is4() {
        return syscall::AF_INET
    } else {
        return syscall::AF_INET6
    }
}

// parse_inet_addr parses b as an internet address for IPv4 or IPv6.
function parse_inet_addr(af: integer, b: [byte]) -> (Addr, Error) {
    const OFF4 = 4
    const OFF6 = 8
    const IPV4_LEN = 4
    const IPV6_LEN = 16
    when af is {
        syscall::AF_INET => {
            if b.length() < OFF4 + 1 or b.length() < b[0] as integer {
                return (nil, err_invalid_addr)
            }
            let sock_addr_len = b[0] as integer
            let ip: [byte; IPV4_LEN] = ([byte; 4])::zero()
            if sock_addr_len != 0 {
                let mutable n = OFF4 + IPV4_LEN
                if sock_addr_len < n {
                    n = sock_addr_len
                }
                ip[..].copy_from(b[OFF4..<n])
            }
            let a = &InetAddr { ip: netip::addr_from4(ip) }
            return (a, nil)
        }
        syscall::AF_INET6 => {
            if b.length() < OFF6 + 1 or b.length() < b[0] as integer {
                return (nil, err_invalid_addr)
            }
            let mutable ip: [byte; IPV6_LEN] = ([byte; 16])::zero()
            let sock_addr_len = b[0] as integer
            if sock_addr_len != 0 {
                let mutable n = OFF6 + IPV6_LEN
                if sock_addr_len < n {
                    n = sock_addr_len
                }
                ip[..].copy_from(b[OFF6..<n])
                if (ip[0] == 0xfe and ip[1] & 0xc0 == 0x80) or (ip[0] == 0xff and (ip[1] & 0x0f == 0x01 or ip[1] & 0x0f == 0x02)) {
                    let id = big_endian.uint16(ip[2..<4]) as integer
                    if id != 0 {
                        (ip[2], ip[3]) = (0, 0)
                    }
                }
            }
            let a = &InetAddr { ip: netip::addr_from16(ip) }
            return (a, nil)
        }
        _ => {
            return (nil, err_invalid_addr)
        }
    }
}

// parse_kernel_inet_addr parses b as an internet address in conventional
// BSD kernel form.
function parse_kernel_inet_addr(af: integer, b: [byte]) -> (integer, Addr, Error) {
    let mutable l = b[0] as integer
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        if l == 0 or b.length() > roundup(l) {
            l = roundup(l)
        }
    } else {
        l = roundup(l)
    }
    if b.length() < l {
        return (0, nil, err_invalid_addr)
    }
    const OFF4 = 4
    const OFF6 = 8
    when {
        b[0] == syscall::SIZEOF_SOCKADDR_INET6 => {
            let a = &InetAddr { ip: netip::addr_from16(b[OFF6..<OFF6 + 16] as [byte; 16]) }
            return (b[0] as integer, a, nil)
        }
        af == syscall::AF_INET6 => {
            let ab: [byte; 16] = ([byte; 16])::zero()
            if l - 1 < OFF6 {
                ab[..].copy_from(b[1..<l])
            } else {
                ab[..].copy_from(b[l - OFF6..<l])
            }
            let a = &InetAddr { ip: netip::addr_from16(ab) }
            return (b[0] as integer, a, nil)
        }
        b[0] == syscall::SIZEOF_SOCKADDR_INET4 => {
            let a = &InetAddr { ip: netip::addr_from4(b[OFF4..<OFF4 + 4] as [byte; 4]) }
            return (b[0] as integer, a, nil)
        }
        _ => {
            let ab: [byte; 4] = ([byte; 4])::zero()
            if l - 1 < OFF4 {
                ab[..].copy_from(b[1..<l])
            } else {
                ab[..].copy_from(b[l - OFF4..<l])
            }
            let a = &InetAddr { ip: netip::addr_from4(ab) }
            return (b[0] as integer, a, nil)
        }
    }
}

function parse_addrs(attrs: uint, mutable b: [byte]) -> ([Addr], Error) {
    let mutable as: [Addr; syscall::RTAX_MAX] = ([Addr; 8])::zero()
    let mutable af = syscall::AF_UNSPEC as integer
    {
        let mutable i = 0 as uint
        while i < syscall::RTAX_MAX and b.length() >= roundup(0) {
            if attrs & (1 << i) == 0 {
                i += 1
                continue
            }
            if i <= syscall::RTAX_BRD {
                when b[1] is {
                    syscall::AF_LINK => {
                        let (a, err) = parse_link_addr(b)
                        if err != nil {
                            return (nil, err)
                        }
                        as[i] = a
                        let l = roundup(b[0] as integer)
                        if b.length() < l {
                            return (nil, err_message_too_short)
                        }
                        b = b[l..]
                    }
                    syscall::AF_INET | syscall::AF_INET6 => {
                        af = b[1] as integer
                        let (a, err) = parse_inet_addr(af, b)
                        if err != nil {
                            return (nil, err)
                        }
                        as[i] = a
                        let l = roundup(b[0] as integer)
                        if b.length() < l {
                            return (nil, err_message_too_short)
                        }
                        b = b[l..]
                    }
                    _ => {
                        let (l, a, err) = parse_kernel_inet_addr(af, b)
                        if err != nil {
                            return (nil, err)
                        }
                        as[i] = a
                        let ll = roundup(l)
                        if b.length() < ll {
                            b = b[l..]
                        } else {
                            b = b[ll..]
                        }
                    }
                }
            } else {
                let l = roundup(b[0] as integer)
                if b.length() < l {
                    return (nil, err_message_too_short)
                }
                b = b[l..]
            }
            i += 1
        }
    }
    return (as[..], nil)
}
