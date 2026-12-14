// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_windows.go
module net

import internal.syscall.windows
import os
import syscall
import unsafe

// adapter_addresses returns a list of IP adapter and address
// structures. The structure contains an IP adapter and flattened
// multiple IP addresses including unicast, anycast and multicast
// addresses.
function adapter_addresses() -> ([&windows::IpAdapterAddresses], Error) {
    let mutable b: [byte] = nil
    let mutable l = 15000 as uint32
    loop {
        b = ([byte])::with_length(l)
        const FLAGS = windows::GAA_FLAG_INCLUDE_PREFIX | windows::GAA_FLAG_INCLUDE_GATEWAYS
        let err = windows::get_adapters_addresses(syscall::AF_UNSPEC, FLAGS, nil, (&b[0]) as unsafe::Pointer as &windows::IpAdapterAddresses, &l)
        if err == nil {
            if l == 0 {
                return (nil, nil)
            }
            break
        }
        if assert_as<syscall::Errno>(err) != syscall::ERROR_BUFFER_OVERFLOW {
            return (nil, os::new_syscall_error("getadaptersaddresses", err))
        }
        if l <= b.length() as uint32 {
            return (nil, os::new_syscall_error("getadaptersaddresses", err))
        }
    }
    let mutable aas: [&windows::IpAdapterAddresses] = nil
    {
        let mutable aa = (&b[0]) as unsafe::Pointer as &windows::IpAdapterAddresses
        while aa != nil {
            aas = aas.appending(aa)
            aa = aa.next
        }
    }
    return (aas, nil)
}

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    let (aas, err) = adapter_addresses()
    if err != nil {
        return (nil, err)
    }
    let mutable ift: [Interface] = nil
    for aa in aas {
        let mutable index = aa.if_index
        if index == 0 {
            index = aa.ipv6_if_index
        }
        if ifindex == 0 or ifindex == index as integer {
            let mutable ifi = Interface { index: index as integer, name: windows::utf16_ptr_to_string(aa.friendly_name) }
            if aa.oper_status == windows::IF_OPER_STATUS_UP {
                ifi.flags |= FLAG_UP
                ifi.flags |= FLAG_RUNNING
            }
            when aa.if_type is {
                windows::IF_TYPE_ETHERNET_CSMACD | windows::IF_TYPE_ISO88025_TOKENRING | windows::IF_TYPE_IEEE80211 | windows::IF_TYPE_IEEE1394 => {
                    ifi.flags |= FLAG_BROADCAST | FLAG_MULTICAST
                }
                windows::IF_TYPE_PPP | windows::IF_TYPE_TUNNEL => {
                    ifi.flags |= FLAG_POINT_TO_POINT | FLAG_MULTICAST
                }
                windows::IF_TYPE_SOFTWARE_LOOPBACK => {
                    ifi.flags |= FLAG_LOOPBACK | FLAG_MULTICAST
                }
                windows::IF_TYPE_ATM => {
                    ifi.flags |= FLAG_BROADCAST | FLAG_POINT_TO_POINT | FLAG_MULTICAST
                }
            }
            if aa.mtu == 0xffffffff {
                ifi.mtu = -1
            } else {
                ifi.mtu = aa.mtu as integer
            }
            if aa.physical_address_length > 0 {
                ifi.hardware_addr = HardwareAddr::with_length(aa.physical_address_length)
                ifi.hardware_addr.copy_from(aa.physical_address[..])
            }
            ift = ift.appending(ifi)
            if ifindex == ifi.index {
                break
            }
        }
    }
    return (ift, nil)
}

// If the ifi is nil, interfaceAddrTable returns addresses for all
// network interfaces. Otherwise it returns addresses for a specific
// interface.
function interface_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let (aas, err) = adapter_addresses()
    if err != nil {
        return (nil, err)
    }
    let mutable ifat: [Addr] = nil
    for aa in aas {
        let mutable index = aa.if_index
        if index == 0 {
            index = aa.ipv6_if_index
        }
        if ifi == nil or ifi.index == index as integer {
            {
                let mutable puni = aa.first_unicast_address
                while puni != nil {
                    let (sa, err) = puni.address.sockaddr.sockaddr()
                    if err != nil {
                        return (nil, os::new_syscall_error("sockaddr", err))
                    }
                    when sa is {
                        &syscall::SockaddrInet4 as sa => {
                            ifat = ifat.appending(&IPNet { ip: i_pv4(sa.addr[0], sa.addr[1], sa.addr[2], sa.addr[3]), mask: cidr_mask(puni.on_link_prefix_length as integer, 8 * I_PV4LEN) })
                        }
                        &syscall::SockaddrInet6 as sa => {
                            let ifa = &IPNet { ip: IP::with_length(I_PV6LEN), mask: cidr_mask(puni.on_link_prefix_length as integer, 8 * I_PV6LEN) }
                            ifa.ip.copy_from(sa.addr[..])
                            ifat = ifat.appending(ifa)
                        }
                    }
                    puni = puni.next
                }
            }
            {
                let mutable pany = aa.first_anycast_address
                while pany != nil {
                    let (sa, err) = pany.address.sockaddr.sockaddr()
                    if err != nil {
                        return (nil, os::new_syscall_error("sockaddr", err))
                    }
                    when sa is {
                        &syscall::SockaddrInet4 as sa => {
                            ifat = ifat.appending(&IPAddr { ip: i_pv4(sa.addr[0], sa.addr[1], sa.addr[2], sa.addr[3]) })
                        }
                        &syscall::SockaddrInet6 as sa => {
                            let ifa = &IPAddr { ip: IP::with_length(I_PV6LEN) }
                            ifa.ip.copy_from(sa.addr[..])
                            ifat = ifat.appending(ifa)
                        }
                    }
                    pany = pany.next
                }
            }
        }
    }
    return (ifat, nil)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let (aas, err) = adapter_addresses()
    if err != nil {
        return (nil, err)
    }
    let mutable ifat: [Addr] = nil
    for aa in aas {
        let mutable index = aa.if_index
        if index == 0 {
            index = aa.ipv6_if_index
        }
        if ifi == nil or ifi.index == index as integer {
            {
                let mutable pmul = aa.first_multicast_address
                while pmul != nil {
                    let (sa, err) = pmul.address.sockaddr.sockaddr()
                    if err != nil {
                        return (nil, os::new_syscall_error("sockaddr", err))
                    }
                    when sa is {
                        &syscall::SockaddrInet4 as sa => {
                            ifat = ifat.appending(&IPAddr { ip: i_pv4(sa.addr[0], sa.addr[1], sa.addr[2], sa.addr[3]) })
                        }
                        &syscall::SockaddrInet6 as sa => {
                            let ifa = &IPAddr { ip: IP::with_length(I_PV6LEN) }
                            ifa.ip.copy_from(sa.addr[..])
                            ifat = ifat.appending(ifa)
                        }
                    }
                    pmul = pmul.next
                }
            }
        }
    }
    return (ifat, nil)
}
