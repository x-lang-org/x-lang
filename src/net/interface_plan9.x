// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface_plan9.go
module net

import errors
import internal.strconv
import internal.stringslite
import os

// If the ifindex is zero, interfaceTable returns mappings of all
// network interfaces. Otherwise it returns a mapping of a specific
// interface.
function interface_table(ifindex: integer) -> ([Interface], Error) {
    if ifindex == 0 {
        let (n, err) = interface_count()
        if err != nil {
            return (nil, err)
        }
        let mutable ifcs = ([Interface])::with_length(n)
        for i in 0..<ifcs.length() {
            let (ifc, err) = read_interface(i)
            if err != nil {
                return (nil, err)
            }
            ifcs[i] = *ifc
        }
        return (ifcs, nil)
    }
    let (ifc, err) = read_interface(ifindex - 1)
    if err != nil {
        return (nil, err)
    }
    return ([*ifc], nil)
}

function read_interface(i: integer) -> (&Interface, Error) {
    let mutable ifc = &Interface { index: i + 1, name: netdir + "/ipifc/" + strconv::itoa(i) }
    let ifcstat = ifc.name + "/status"
    let (mutable ifcstatf, err) = open(ifcstat)
    if err != nil {
        return (nil, err)
    }
    defer ifcstatf.close()
    let (mutable line, mutable ok) = ifcstatf.read_line()
    if not ok {
        return (nil, errors::new("invalid interface status file: " + ifcstat))
    }
    let mutable fields = get_fields(line)
    if stringslite::has_prefix(line, "device  maxtu ") {
        fields = fields.appending("")
        fields[2..].copy_from(fields[1..])
        fields[1] = ""
    }
    if fields.length() < 4 {
        return (nil, errors::new("invalid interface status file: " + ifcstat))
    }
    let device = fields[1]
    let mtustr = fields[3]
    let mutable mtu: integer = 0
    (mtu, _, ok) = dtoi(mtustr)
    if not ok {
        return (nil, errors::new("invalid status file of interface: " + ifcstat))
    }
    ifc.mtu = mtu
    if stringslite::has_prefix(device, netdir + "/") {
        let (mutable deviceaddrf, err) = open(device + "/addr")
        if err != nil {
            return (nil, err)
        }
        defer deviceaddrf.close()
        (line, ok) = deviceaddrf.read_line()
        if not ok {
            return (nil, errors::new("invalid address file for interface: " + device + "/addr"))
        }
        if line.length() > 0 and line.length() % 2 == 0 {
            ifc.hardware_addr = ([byte])::with_length(line.length() / 2)
            let mutable ok: boolean = false
            for i in 0..<ifc.hardware_addr.length() {
                let j = (i + 1) * 2
                (ifc.hardware_addr[i], ok) = xtoi2(line[i * 2..<j], 0)
                if not ok {
                    ifc.hardware_addr = ifc.hardware_addr[..<i]
                    break
                }
            }
        }
        ifc.flags = FLAG_UP | FLAG_RUNNING | FLAG_BROADCAST | FLAG_MULTICAST
    } else {
        ifc.flags = FLAG_UP | FLAG_RUNNING | FLAG_MULTICAST | FLAG_LOOPBACK
    }
    return (ifc, nil)
}

function interface_count() -> (integer, Error) {
    let (mutable d, mutable err) = os::open(netdir + "/ipifc")
    if err != nil {
        return (-1, err)
    }
    defer d.close()
    let mutable names: [string] = nil
    (names, err) = d.readdirnames(0)
    if err != nil {
        return (-1, err)
    }
    let mutable c = 0
    for name in names {
        {
            let (_, _, ok) = dtoi(name)
            if not ok {
                continue
            }
        }
        c += 1
    }
    return (c, nil)
}

// If the ifi is nil, interfaceAddrTable returns addresses for all
// network interfaces. Otherwise it returns addresses for a specific
// interface.
function interface_addr_table(ifi: &Interface) -> ([Addr], Error) {
    let mutable ifcs: [Interface] = nil
    if ifi == nil {
        let mutable err: Error = nil
        (ifcs, err) = interface_table(0)
        if err != nil {
            return (nil, err)
        }
    } else {
        ifcs = [*ifi]
    }
    let mutable addrs: [Addr] = nil
    for ifc in ifcs {
        let status = ifc.name + "/status"
        let (mutable statusf, err) = open(status)
        if err != nil {
            return (nil, err)
        }
        defer statusf.close()
        {
            let (_, ok) = statusf.read_line()
            if not ok {
                return (nil, errors::new("cannot read header line for interface: " + status))
            }
        }
        {
            let (mutable line, mutable ok) = statusf.read_line()
            while ok {
                let fields = get_fields(line)
                if fields.length() < 1 {
                    (line, ok) = statusf.read_line()
                    continue
                }
                let addr = fields[0]
                let ip = parse_ip(addr)
                if ip == nil {
                    return (nil, errors::new("cannot parse IP address for interface: " + status))
                }
                let mutable maskfld = fields[1]
                maskfld = maskfld[1..]
                let (pfxlen, _, ok) = dtoi(maskfld)
                if not ok {
                    return (nil, errors::new("cannot parse network mask for interface: " + status))
                }
                let mutable mask: IPMask = nil
                if ip.to4() != nil {
                    mask = cidr_mask(pfxlen - 8 * v4_in_v6_prefix.length(), 8 * I_PV4LEN)
                }
                if ip.to16() != nil and ip.to4() == nil {
                    mask = cidr_mask(pfxlen, 8 * I_PV6LEN)
                }
                addrs = addrs.appending(&IPNet { ip: ip, mask: mask })
                (line, ok) = statusf.read_line()
            }
        }
    }
    return (addrs, nil)
}

// interface_multicast_addr_table returns addresses for a specific
// interface.
function interface_multicast_addr_table(ifi: &Interface) -> ([Addr], Error) {
    return (nil, nil)
}
