// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/vendor/golang.org/x/net/lif/address.go
module lif

import errors
import syscall
import unsafe

// An Addr represents an address associated with packet routing.
export interface Addr {
    function family() -> integer
}

// An Inet4Addr represents an internet address for IPv4.
export struct Inet4Addr {
    export ip: [byte; 4],
    export prefix_len: integer,
}

// Inet4Addr.family implements the Family method of Addr interface.
export function (a: &Inet4Addr).family() -> integer {
    return syscall::AF_INET
}

// An Inet6Addr represents an internet address for IPv6.
export struct Inet6Addr {
    export ip: [byte; 16],
    export prefix_len: integer,
    export zone_id: integer,
}

// Inet6Addr.family implements the Family method of Addr interface.
export function (a: &Inet6Addr).family() -> integer {
    return syscall::AF_INET6
}

//go:linkname addrs golang.org/x/net/lif.Addrs
// addrs returns a list of interface addresses.
// The provided af must be an address family and name must be a data
// link name. The zero value of af or name means a wildcard.
export function addrs(af: integer, name: string) -> ([Addr], Error) {
    let (eps, mutable err) = new_endpoints(af)
    if eps.length() == 0 {
        return (nil, err)
    }
    defer function() {
        for ep in eps {
            ep.close()
        }
    }()
    let mutable lls: [Link] = nil
    (lls, err) = links_inner(eps, name)
    if lls.length() == 0 {
        return (nil, err)
    }
    let mutable as: [Addr] = nil
    for ll in lls {
        let mutable lifr = Lifreq {}
        {
            let mutable i = 0
            while i < ll.name.length() {
                lifr.name[i] = ll.name[i] as int8
                i += 1
            }
        }
        for ep in eps {
            let ioc = syscall::SIOCGLIFADDR as int64
            let err = ioctl(ep.s, ioc as uintptr, (&lifr) as unsafe::Pointer)
            if err != nil {
                continue
            }
            let sa = (&lifr.lifru[0]) as unsafe::Pointer as &SockaddrStorage
            let l = native_endian.uint32(lifr.lifru1[..<4]) as integer
            if l == 0 {
                continue
            }
            when sa.family is {
                syscall::AF_INET => {
                    let a = &Inet4Addr { prefix_len: l }
                    a.ip[..].copy_from(lifr.lifru[4..<8])
                    as = as.appending(a)
                }
                syscall::AF_INET6 => {
                    let a = &Inet6Addr { prefix_len: l, zone_id: native_endian.uint32(lifr.lifru[24..<28]) as integer }
                    a.ip[..].copy_from(lifr.lifru[8..<24])
                    as = as.appending(a)
                }
            }
        }
    }
    return (as, nil)
}

//go:linkname parse_link_addr golang.org/x/net/lif.parseLinkAddr
function parse_link_addr(mutable b: [byte]) -> ([byte], Error) {
    let nlen = b[1] as integer
    let alen = b[2] as integer
    let slen = b[3] as integer
    let l = 4 + nlen + alen + slen
    if b.length() < l {
        return (nil, errors::new("invalid address"))
    }
    b = b[4..]
    let mutable addr: [byte] = nil
    if nlen > 0 {
        b = b[nlen..]
    }
    if alen > 0 {
        addr = ([byte])::with_length(alen)
        addr.copy_from(b[..<alen])
    }
    return (addr, nil)
}
