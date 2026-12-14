// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_linux.go
module net

import os
import syscall
import unsafe

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    let (tab, mutable err) = syscall::netlink_rib(syscall::RTM_GETLINK, syscall::AF_UNSPEC)
    if err != nil {
        return (nil, os::new_syscall_error("netlinkrib", err))
    }
    let mutable msgs: [syscall::NetlinkMessage] = nil
    (msgs, err) = syscall::parse_netlink_message(tab)
    if err != nil {
        return (nil, os::new_syscall_error("parsenetlinkmessage", err))
    }
    let mutable ift: [Interface] = nil
    label 'loop:
    for m in msgs {
        when m.header.type is {
            syscall::NLMSG_DONE => {
                break 'loop
            }
            syscall::RTM_NEWLINK => {
                let ifim = (&m.data[0]) as unsafe::Pointer as &syscall::IfInfomsg
                if ifindex == 0 or ifindex == ifim.index as integer {
                    let (attrs, err) = syscall::parse_netlink_route_attr(&m)
                    if err != nil {
                        return (nil, os::new_syscall_error("parsenetlinkrouteattr", err))
                    }
                    ift = ift.appending(*new_link(ifim, attrs))
                    if ifindex == ifim.index as integer {
                        break 'loop
                    }
                }
            }
        }
    }
    return (ift, nil)
}

// See linux/if_arp.h.
// Note that Linux doesn't support IPv4 over IPv6 tunneling.
const SYS_ARP_HARDWARE_I_PV4_I_PV4 = 768

const SYS_ARP_HARDWARE_I_PV6_I_PV6 = 769

const SYS_ARP_HARDWARE_I_PV6_I_PV4 = 776

const SYS_ARP_HARDWARE_GREI_PV4 = 778

const SYS_ARP_HARDWARE_GREI_PV6 = 823

function new_link(ifim: &syscall::IfInfomsg, attrs: [syscall::NetlinkRouteAttr]) -> &Interface {
    let mutable ifi = &Interface { index: ifim.index as integer, flags: link_flags(ifim.flags) }
    for a in attrs {
        when a.attr.type is {
            syscall::IFLA_ADDRESS => {
                when a.value.length() is {
                    I_PV4LEN => {
                        when ifim.type is {
                            SYS_ARP_HARDWARE_I_PV4_I_PV4 | SYS_ARP_HARDWARE_GREI_PV4 | SYS_ARP_HARDWARE_I_PV6_I_PV4 => {
                                continue
                            }
                        }
                    }
                    I_PV6LEN => {
                        when ifim.type is {
                            SYS_ARP_HARDWARE_I_PV6_I_PV6 | SYS_ARP_HARDWARE_GREI_PV6 => {
                                continue
                            }
                        }
                    }
                }
                let mutable nonzero: boolean = false
                for b in a.value {
                    if b != 0 {
                        nonzero = true
                        break
                    }
                }
                if nonzero {
                    ifi.hardware_addr = a.value[..]
                }
            }
            syscall::IFLA_IFNAME => {
                ifi.name = a.value[..<a.value.length() - 1] as string
            }
            syscall::IFLA_MTU => {
                ifi.mtu = (*((&a.value[..<4][0]) as unsafe::Pointer as &uint32)) as integer
            }
        }
    }
    return ifi
}

function link_flags(raw_flags: uint32) -> Flags {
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
    let (tab, mutable err) = syscall::netlink_rib(syscall::RTM_GETADDR, syscall::AF_UNSPEC)
    if err != nil {
        return (nil, os::new_syscall_error("netlinkrib", err))
    }
    let mutable msgs: [syscall::NetlinkMessage] = nil
    (msgs, err) = syscall::parse_netlink_message(tab)
    if err != nil {
        return (nil, os::new_syscall_error("parsenetlinkmessage", err))
    }
    let mutable ifat: [Addr] = nil
    (ifat, err) = addr_table(ifi, msgs)
    if err != nil {
        return (nil, err)
    }
    return (ifat, nil)
}

function addr_table(ifi: &Interface, msgs: [syscall::NetlinkMessage]) -> ([Addr], Error) {
    let mutable ifat: [Addr] = nil
    label 'loop:
    for m in msgs {
        when m.header.type is {
            syscall::NLMSG_DONE => {
                break 'loop
            }
            syscall::RTM_NEWADDR => {
                let ifam = (&m.data[0]) as unsafe::Pointer as &syscall::IfAddrmsg
                if ifi == nil or ifi.index == ifam.index as integer {
                    let (attrs, err) = syscall::parse_netlink_route_attr(&m)
                    if err != nil {
                        return (nil, os::new_syscall_error("parsenetlinkrouteattr", err))
                    }
                    let ifa = new_addr(ifam, attrs)
                    if ifa != nil {
                        ifat = ifat.appending(ifa)
                    }
                }
            }
        }
    }
    return (ifat, nil)
}

function new_addr(ifam: &syscall::IfAddrmsg, attrs: [syscall::NetlinkRouteAttr]) -> Addr {
    let mutable ip_point_to_point: boolean = false
    for a in attrs {
        if a.attr.type == syscall::IFA_LOCAL {
            ip_point_to_point = true
            break
        }
    }
    for a in attrs {
        if ip_point_to_point and a.attr.type == syscall::IFA_ADDRESS {
            continue
        }
        when ifam.family is {
            syscall::AF_INET => {
                return &IPNet { ip: i_pv4(a.value[0], a.value[1], a.value[2], a.value[3]), mask: cidr_mask(ifam.prefixlen as integer, 8 * I_PV4LEN) }
            }
            syscall::AF_INET6 => {
                let ifa = &IPNet { ip: IP::with_length(I_PV6LEN), mask: cidr_mask(ifam.prefixlen as integer, 8 * I_PV6LEN) }
                ifa.ip.copy_from(a.value[..])
                return ifa
            }
        }
    }
    return nil
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let ifmat4 = parse_proc_net_igmp("/proc/net/igmp", ifi)
    let ifmat6 = parse_proc_net_igmp6("/proc/net/igmp6", ifi)
    return (ifmat4.extend(ifmat6), nil)
}

function parse_proc_net_igmp(path: string, ifi: &Interface) -> [Addr] {
    let (mutable fd, err) = open(path)
    if err != nil {
        return nil
    }
    defer fd.close()
    let mutable ifmat: [Addr] = nil
    let mutable name: string = ""
    fd.read_line()
    let mutable b = ([byte])::with_length(I_PV4LEN)
    {
        let (mutable l, mutable ok) = fd.read_line()
        while ok {
            let f = split_at_bytes(l, " :\r\t\n")
            if f.length() < 4 {
                (l, ok) = fd.read_line()
                continue
            }
            when {
                l[0] != ' ' and l[0] != '\t' => {
                    name = f[1]
                }
                f[0].length() == 8 => {
                    if ifi == nil or name == ifi.name {
                        {
                            let mutable i = 0
                            while i + 1 < f[0].length() {
                                (b[i / 2], _) = xtoi2(f[0][i..<i + 2], 0)
                                i += 2
                            }
                        }
                        let i = *((&b[..<4][0]) as unsafe::Pointer as &uint32)
                        let ifma = &IPAddr { ip: i_pv4((i >> 24) as byte, (i >> 16) as byte, (i >> 8) as byte, i as byte) }
                        ifmat = ifmat.appending(ifma)
                    }
                }
            }
            (l, ok) = fd.read_line()
        }
    }
    return ifmat
}

function parse_proc_net_igmp6(path: string, ifi: &Interface) -> [Addr] {
    let (mutable fd, err) = open(path)
    if err != nil {
        return nil
    }
    defer fd.close()
    let mutable ifmat: [Addr] = nil
    let mutable b = ([byte])::with_length(I_PV6LEN)
    {
        let (mutable l, mutable ok) = fd.read_line()
        while ok {
            let f = split_at_bytes(l, " \r\t\n")
            if f.length() < 6 {
                (l, ok) = fd.read_line()
                continue
            }
            if ifi == nil or f[1] == ifi.name {
                {
                    let mutable i = 0
                    while i + 1 < f[2].length() {
                        (b[i / 2], _) = xtoi2(f[2][i..<i + 2], 0)
                        i += 2
                    }
                }
                let ifma = &IPAddr { ip: [
                    b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13],
                    b[14], b[15]
                ] }
                ifmat = ifmat.appending(ifma)
            }
            (l, ok) = fd.read_line()
        }
    }
    return ifmat
}
