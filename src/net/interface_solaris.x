// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_solaris.go
module net

import syscall
import "golang.org/x/net/lif"

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    let (lls, err) = lif::links(syscall::AF_UNSPEC, "")
    if err != nil {
        return (nil, err)
    }
    let mutable ift: [Interface] = nil
    for ll in lls {
        if ifindex != 0 and ifindex != ll.index {
            continue
        }
        let mutable ifi = Interface { index: ll.index, mtu: ll.mtu, name: ll.name, flags: link_flags(ll.flags) }
        if ll.addr.length() > 0 {
            ifi.hardware_addr = ll.addr as HardwareAddr
        }
        ift = ift.appending(ifi)
    }
    return (ift, nil)
}

function link_flags(raw_flags: integer) -> Flags {
    let mutable f: Flags = 0
    if raw_flags & syscall::IFF_UP != 0 {
        f |= FLAG_UP
    }
    if raw_flags & syscall::IFF_RUNNING != 0 {
        f |= FLAG_RUNNING
    }
    if raw_flags & syscall::IFF_BROADCAST != 0 {
        f |= FLAG_BROADCAST
    }
    if raw_flags & syscall::IFF_LOOPBACK != 0 {
        f |= FLAG_LOOPBACK
    }
    if raw_flags & syscall::IFF_POINTOPOINT != 0 {
        f |= FLAG_POINT_TO_POINT
    }
    if raw_flags & syscall::IFF_MULTICAST != 0 {
        f |= FLAG_MULTICAST
    }
    return f
}

// If the ifi is nil, interfaceAddrTable returns addresses for all
// network interfaces. Otherwise it returns addresses for a specific
// interface.
function interface_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let mutable name: string = ""
    if ifi != nil {
        name = ifi.name
    }
    let (as, err) = lif::addrs(syscall::AF_UNSPEC, name)
    if err != nil {
        return (nil, err)
    }
    let mutable ifat: [Addr] = nil
    for a in as {
        let mutable ip: IP = nil
        let mutable mask: IPMask = nil
        when a is {
            &lif::Inet4Addr as a => {
                ip = i_pv4(a.ip[0], a.ip[1], a.ip[2], a.ip[3])
                mask = cidr_mask(a.prefix_len, 8 * I_PV4LEN)
            }
            &lif::Inet6Addr as a => {
                ip = IP::with_length(I_PV6LEN)
                ip.copy_from(a.ip[..])
                mask = cidr_mask(a.prefix_len, 8 * I_PV6LEN)
            }
        }
        ifat = ifat.appending(&IPNet { ip: ip, mask: mask })
    }
    return (ifat, nil)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    return (nil, nil)
}
