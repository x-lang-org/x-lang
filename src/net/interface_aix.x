// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_aix.go
module net

import internal.poll
import internal.syscall.unix
import syscall
import unsafe

struct RawSockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [byte; 120],
}

struct Ifreq {
    export name: [uint8; 16],
    export ifru: [byte; 16],
}

const KINFO_RT_IFLIST = (0x1 << 8) | 3 | (1 << 30)

const RTAX_NETMASK = 2

const RTAX_IFA = 5

const RTAX_MAX = 8

function get_if_list() -> ([byte], Error) {
    let (mutable needed, mutable err) = syscall::getkerninfo(KINFO_RT_IFLIST, 0, 0, 0)
    if err != nil {
        return (nil, err)
    }
    let mutable tab = ([byte])::with_length(needed)
    (_, err) = syscall::getkerninfo(KINFO_RT_IFLIST, (&tab[0]) as unsafe::Pointer as uintptr, (&needed) as unsafe::Pointer as uintptr, 0)
    if err != nil {
        return (nil, err)
    }
    return (tab[..<needed], nil)
}

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    let (mutable tab, mutable err) = get_if_list()
    if err != nil {
        return (nil, err)
    }
    let mutable sock: integer = 0
    (sock, err) = sys_socket(syscall::AF_INET, syscall::SOCK_DGRAM, 0)
    if err != nil {
        return (nil, err)
    }
    defer poll::close_func(sock)
    let mutable ift: [Interface] = nil
    while tab.length() > 0 {
        let ifm = (&tab[0]) as unsafe::Pointer as &syscall::IfMsgHdr
        if ifm.msglen == 0 {
            break
        }
        if ifm.type == syscall::RTM_IFINFO {
            if ifindex == 0 or ifindex == ifm.index as integer {
                let sdl = (&tab[syscall::SIZEOF_IF_MSGHDR]) as unsafe::Pointer as &RawSockaddrDatalink
                let mutable ifi = &Interface { index: ifm.index as integer, flags: link_flags(ifm.flags) }
                ifi.name = sdl.data[..<sdl.nlen] as string
                ifi.hardware_addr = sdl.data[sdl.nlen..<sdl.nlen + sdl.alen]
                let ifr = &Ifreq {}
                ifr.name[..].copy_from(ifi.name)
                err = unix::ioctl(sock, syscall::SIOCGIFMTU, ifr as unsafe::Pointer)
                if err != nil {
                    return (nil, err)
                }
                ifi.mtu = ((ifr.ifru[0] as integer) << 24) | ((ifr.ifru[1] as integer) << 16) | ((ifr.ifru[2] as integer) << 8) | (ifr.ifru[3] as integer)
                ift = ift.appending(*ifi)
                if ifindex == ifm.index as integer {
                    break
                }
            }
        }
        tab = tab[ifm.msglen..]
    }
    return (ift, nil)
}

function link_flags(raw_flags: int32) -> Flags {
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
    let (mutable tab, err) = get_if_list()
    if err != nil {
        return (nil, err)
    }
    let mutable ifat: [Addr] = nil
    while tab.length() > 0 {
        let ifm = (&tab[0]) as unsafe::Pointer as &syscall::IfMsgHdr
        if ifm.msglen == 0 {
            break
        }
        if ifm.type == syscall::RTM_NEWADDR {
            if ifi == nil or ifi.index == ifm.index as integer {
                let mask = ifm.addrs
                let mutable off = syscall::SIZEOF_IF_MSGHDR as uint
                let mutable iprsa: &syscall::RawSockaddr = nil
                let mutable nmrsa: &syscall::RawSockaddr = nil
                {
                    let mutable i = 0 as uint
                    while i < RTAX_MAX {
                        if mask & (1 << i) == 0 {
                            i += 1
                            continue
                        }
                        let rsa = (&tab[off]) as unsafe::Pointer as &syscall::RawSockaddr
                        if i == RTAX_NETMASK {
                            nmrsa = rsa
                        }
                        if i == RTAX_IFA {
                            iprsa = rsa
                        }
                        off += ((rsa.len as uint) + 3) & ~(3 as uint)
                        i += 1
                    }
                }
                if iprsa != nil and nmrsa != nil {
                    let mutable mask: IPMask = nil
                    let mutable ip: IP = nil
                    when iprsa.family is {
                        syscall::AF_INET => {
                            let ipsa = iprsa as unsafe::Pointer as &syscall::RawSockaddrInet4
                            let nmsa = nmrsa as unsafe::Pointer as &syscall::RawSockaddrInet4
                            ip = i_pv4(ipsa.addr[0], ipsa.addr[1], ipsa.addr[2], ipsa.addr[3])
                            mask = i_pv4_mask(nmsa.addr[0], nmsa.addr[1], nmsa.addr[2], nmsa.addr[3])
                        }
                        syscall::AF_INET6 => {
                            let ipsa = iprsa as unsafe::Pointer as &syscall::RawSockaddrInet6
                            let nmsa = nmrsa as unsafe::Pointer as &syscall::RawSockaddrInet6
                            ip = IP::with_length(I_PV6LEN)
                            ip.copy_from(ipsa.addr[..])
                            mask = IPMask::with_length(I_PV6LEN)
                            mask.copy_from(nmsa.addr[..])
                        }
                    }
                    let ifa = &IPNet { ip: ip, mask: mask }
                    ifat = ifat.appending(ifa)
                }
            }
        }
        tab = tab[ifm.msglen..]
    }
    return (ifat, nil)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    return (nil, nil)
}
