// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build solaris

// X 0.0.3 — src/vendor/golang.org/x/net/lif/link.x
module lif

import syscall
import unsafe

// A Link represents logical data link information.
// It also represents base information for logical network interface.
// On Solaris, each logical network interface represents network layer
// adjacency information and the interface has a only single network
// address or address pair for tunneling. It's usual that multiple
// logical network interfaces share the same logical data link.
export struct Link {
    export name: string,
    export index: integer,
    export type: integer,
    export flags: integer,
    export mtu: integer,
    export addr: [byte],
}

function (mutable ll: &Link).fetch(s: uintptr) {
    let mutable lifr = Lifreq {}
    {
        let mutable i = 0
        while i < ll.name.length() {
            lifr.name[i] = ll.name[i] as int8
            i += 1
        }
    }
    let mutable ioc = syscall::SIOCGLIFINDEX as int64
    {
        let err = ioctl(s, ioc as uintptr, (&lifr) as unsafe::Pointer)
        if err == nil {
            ll.index = native_endian.uint32(lifr.lifru[..<4]) as integer
        }
    }
    ioc = syscall::SIOCGLIFFLAGS as int64
    {
        let err = ioctl(s, ioc as uintptr, (&lifr) as unsafe::Pointer)
        if err == nil {
            ll.flags = native_endian.uint64(lifr.lifru[..<8]) as integer
        }
    }
    ioc = syscall::SIOCGLIFMTU as int64
    {
        let err = ioctl(s, ioc as uintptr, (&lifr) as unsafe::Pointer)
        if err == nil {
            ll.mtu = native_endian.uint32(lifr.lifru[..<4]) as integer
        }
    }
    when ll.type is {
        syscall::IFT_IPV4 | syscall::IFT_IPV6 | syscall::IFT_6_TO4 => {
        }
        _ => {
            ioc = syscall::SIOCGLIFHWADDR as int64
            {
                let err = ioctl(s, ioc as uintptr, (&lifr) as unsafe::Pointer)
                if err == nil {
                    (ll.addr, _) = parse_link_addr(lifr.lifru[4..])
                }
            }
        }
    }
}

//x:linkname links vendor/golang.org/x/net/lif.Links
// links returns a list of logical data links.
// The provided af must be an address family and name must be a data
// link name. The zero value of af or name means a wildcard.
export function links(af: integer, name: string) -> ([Link], Error) {
    let (eps, err) = new_endpoints(af)
    if eps.length() == 0 {
        return (nil, err)
    }
    defer function() {
        for ep in eps {
            ep.close()
        }
    }()
    return links_inner(eps, name)
}

//x:linkname links_inner vendor/golang.org/x/net/lif.links
function links_inner(eps: [Endpoint], name: string) -> ([Link], Error) {
    let mutable lls: [Link] = nil
    let mutable lifn = Lifnum { flags: SYS_LIFC_NOXMIT | SYS_LIFC_TEMPORARY | SYS_LIFC_ALLZONES | SYS_LIFC_UNDER_IPMP }
    let mutable lifc = Lifconf { flags: SYS_LIFC_NOXMIT | SYS_LIFC_TEMPORARY | SYS_LIFC_ALLZONES | SYS_LIFC_UNDER_IPMP }
    for ep in eps {
        lifn.family = ep.af as uint16
        let mutable ioc = syscall::SIOCGLIFNUM as int64
        {
            let err = ioctl(ep.s, ioc as uintptr, (&lifn) as unsafe::Pointer)
            if err != nil {
                continue
            }
        }
        if lifn.count == 0 {
            continue
        }
        let mutable b = ([byte])::with_length(lifn.count * SIZEOF_LIFREQ)
        lifc.family = ep.af as uint16
        lifc.len = lifn.count * SIZEOF_LIFREQ
        if lifc.lifcu.length() == 8 {
            native_endian.put_uint64(lifc.lifcu[..], (&b[0]) as unsafe::Pointer as uintptr as uint64)
        } else {
            native_endian.put_uint32(lifc.lifcu[..], (&b[0]) as unsafe::Pointer as uintptr as uint32)
        }
        ioc = syscall::SIOCGLIFCONF as int64
        {
            let err = ioctl(ep.s, ioc as uintptr, (&lifc) as unsafe::Pointer)
            if err != nil {
                continue
            }
        }
        let mutable nb = ([byte])::with_length(32)
        {
            let mutable i = 0
            while i < lifn.count as integer {
                let lifr = (&b[i * SIZEOF_LIFREQ]) as unsafe::Pointer as &Lifreq
                {
                    let mutable i = 0
                    while i < 32 {
                        if lifr.name[i] == 0 {
                            nb = nb[..<i]
                            break
                        }
                        nb[i] = lifr.name[i] as byte
                        i += 1
                    }
                }
                let llname = nb as string
                nb = nb[..<32]
                if is_dup_link(lls, llname) or (name != "" and name != llname) {
                    i += 1
                    continue
                }
                let mutable ll = Link { name: llname, type: lifr.type as integer }
                ll.fetch(ep.s)
                lls = lls.appending(ll)
                i += 1
            }
        }
    }
    return (lls, nil)
}

//x:linkname is_dup_link vendor/golang.org/x/net/lif.isDupLink
function is_dup_link(lls: [Link], name: string) -> boolean {
    for ll in lls {
        if ll.name == name {
            return true
        }
    }
    return false
}
