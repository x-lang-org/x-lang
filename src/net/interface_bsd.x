// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/net/interface_bsd.go
module net

import internal.routebsd
import syscall

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    let (msgs, err) = interface_messages(ifindex)
    if err != nil {
        return (nil, err)
    }
    let mutable n = msgs.length()
    if ifindex != 0 {
        n = 1
    }
    let mutable ift = ([Interface])::with_length(n)
    n = 0
    for m in msgs {
        when m is {
            &routebsd::InterfaceMessage as m => {
                if ifindex != 0 and ifindex != m.index {
                    continue
                }
                ift[n].index = m.index
                ift[n].name = m.name
                ift[n].flags = link_flags(m.flags)
                {
                    let (sa, ok) = try_as<&routebsd::LinkAddr>(m.addrs[syscall::RTAX_IFP])
                    if ok and sa.addr.length() > 0 {
                        ift[n].hardware_addr = ([byte])::with_length(sa.addr.length())
                        ift[n].hardware_addr.copy_from(sa.addr)
                    }
                }
                ift[n].mtu = m.mtu()
                n += 1
                if ifindex == m.index {
                    return (ift[..<n], nil)
                }
            }
        }
    }
    return (ift[..<n], nil)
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
    let mutable index = 0
    if ifi != nil {
        index = ifi.index
    }
    let (msgs, err) = interface_messages(index)
    if err != nil {
        return (nil, err)
    }
    let mutable ifat = ([Addr])::with_capacity(msgs.length())
    for m in msgs {
        when m is {
            &routebsd::InterfaceAddrMessage as m => {
                if index != 0 and index != m.index {
                    continue
                }
                let mutable mask: IPMask = nil
                when m.addrs[syscall::RTAX_NETMASK] is {
                    &routebsd::InetAddr as sa => {
                        if sa.ip.is4() {
                            let a = sa.ip.as4()
                            mask = i_pv4_mask(a[0], a[1], a[2], a[3])
                        } else if sa.ip.is6() {
                            let a = sa.ip.as16()
                            mask = IPMask::with_length(I_PV6LEN)
                            mask.copy_from(a[..])
                        }
                    }
                }
                let mutable ip: IP = nil
                when m.addrs[syscall::RTAX_IFA] is {
                    &routebsd::InetAddr as sa => {
                        if sa.ip.is4() {
                            let a = sa.ip.as4()
                            ip = i_pv4(a[0], a[1], a[2], a[3])
                        } else if sa.ip.is6() {
                            let a = sa.ip.as16()
                            ip = IP::with_length(I_PV6LEN)
                            ip.copy_from(a[..])
                        }
                    }
                }
                if ip != nil and mask != nil {
                    ifat = ifat.appending(&IPNet { ip: ip, mask: mask })
                }
            }
        }
    }
    return (ifat, nil)
}
