// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/interface.go
module net

import errors
import internal.strconv
import sync
import time
import unsafe as _

let err_invalid_interface = errors::new("invalid network interface")

let err_invalid_interface_index = errors::new("invalid network interface index")

let err_invalid_interface_name = errors::new("invalid network interface name")

let err_no_such_interface = errors::new("no such network interface")

let err_no_such_multicast_interface = errors::new("no such multicast network interface")

// Interface represents a mapping between network interface name
// and index. It also represents network interface facility
// information.
export struct Interface {
    export index: integer,
    export mtu: integer,
    export name: string,
    export hardware_addr: HardwareAddr,
    export flags: Flags,
}

export type Flags = uint

export const FLAG_UP: Flags = 1

export const FLAG_BROADCAST: Flags = 2

export const FLAG_LOOPBACK: Flags = 4

export const FLAG_POINT_TO_POINT: Flags = 8

export const FLAG_MULTICAST: Flags = 16

export const FLAG_RUNNING: Flags = 32

let flag_names = ["up", "broadcast", "loopback", "pointtopoint", "multicast", "running"]

export function (f: Flags).string() -> string {
    let mutable s = ""
    for (i, name) in flag_names {
        if f & (1 << (i as uint)) != 0 {
            if s != "" {
                s += "|"
            }
            s += name
        }
    }
    if s == "" {
        s = "0"
    }
    return s
}

// Interface.addrs returns a list of unicast interface addresses for a specific
// interface.
export function (ifi: &Interface).addrs() -> ([Addr], Error) {
    if ifi == nil {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err_invalid_interface })
    }
    let (ifat, mutable err) = interface_addr_table(ifi)
    if err != nil {
        err = &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err }
    }
    return (ifat, err)
}

// Interface.multicast_addrs returns a list of multicast, joined group addresses
// for a specific interface.
export function (ifi: &Interface).multicast_addrs() -> ([Addr], Error) {
    if ifi == nil {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err_invalid_interface })
    }
    let (ifat, mutable err) = interface_multicast_addr_table(ifi)
    if err != nil {
        err = &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err }
    }
    return (ifat, err)
}

// interfaces returns a list of the system's network interfaces.
export function interfaces() -> ([Interface], Error) {
    let (ift, err) = interface_table(0)
    if err != nil {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err })
    }
    if ift.length() != 0 {
        zone_cache.update(ift, false)
    }
    return (ift, nil)
}

// interface_addrs returns a list of the system's unicast interface
// addresses.
// The returned list does not identify the associated interface; use
// Interfaces and `Interface.addrs` for more detail.
export function interface_addrs() -> ([Addr], Error) {
    let (ifat, mutable err) = interface_addr_table(nil)
    if err != nil {
        err = &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err }
    }
    return (ifat, err)
}

// interface_by_index returns the interface specified by index.
// On Solaris, it returns one of the logical network interfaces
// sharing the logical data link; for more precision use
// `interface_by_name`.
export function interface_by_index(index: integer) -> (&Interface, Error) {
    if index <= 0 {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err_invalid_interface_index })
    }
    let (ift, mutable err) = interface_table(index)
    if err != nil {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err })
    }
    let mutable ifi: &Interface = nil
    (ifi, err) = interface_by_index_inner(ift, index)
    if err != nil {
        err = &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err }
    }
    return (ifi, err)
}

function interface_by_index_inner(ift: [Interface], index: integer) -> (&Interface, Error) {
    for ifi in ift {
        if index == ifi.index {
            return (&ifi, nil)
        }
    }
    return (nil, err_no_such_interface)
}

// interface_by_name returns the interface specified by name.
export function interface_by_name(name: string) -> (&Interface, Error) {
    if name == "" {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err_invalid_interface_name })
    }
    let (ift, err) = interface_table(0)
    if err != nil {
        return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err })
    }
    if ift.length() != 0 {
        zone_cache.update(ift, false)
    }
    for ifi in ift {
        if name == ifi.name {
            return (&ifi, nil)
        }
    }
    return (nil, &OpError { op: "route", net: "ip+net", source: nil, addr: nil, err: err_no_such_interface })
}

// An ipv6ZoneCache represents a cache holding partial network
// interface information. It is used for reducing the cost of IPv6
// addressing scope zone resolution.
// Multiple names sharing the index are managed by first-come
// first-served basis for consistency.
struct Ipv6ZoneCache {
    export rw_mutex: sync::RWMutex,
    last_fetched: time::Time,
    to_index: {string: integer},
    to_name: {integer: string},
}

export function (self_recv: &Ipv6ZoneCache).lock() {
    self_recv.rw_mutex.lock()
}

export function (self_recv: &Ipv6ZoneCache).r_lock() {
    self_recv.rw_mutex.r_lock()
}

export function (self_recv: &Ipv6ZoneCache).r_locker() -> sync::Locker {
    return self_recv.rw_mutex.r_locker()
}

export function (self_recv: &Ipv6ZoneCache).r_unlock() {
    self_recv.rw_mutex.r_unlock()
}

export function (self_recv: &Ipv6ZoneCache).try_lock() -> boolean {
    return self_recv.rw_mutex.try_lock()
}

export function (self_recv: &Ipv6ZoneCache).try_r_lock() -> boolean {
    return self_recv.rw_mutex.try_r_lock()
}

export function (self_recv: &Ipv6ZoneCache).unlock() {
    self_recv.rw_mutex.unlock()
}

let mutable zone_cache = Ipv6ZoneCache { to_index: ({string: integer})::new(), to_name: ({integer: string})::new() }

// Ipv6ZoneCache.update refreshes the network interface information if the cache was last
// updated more than 1 minute ago, or if force is set. It reports whether the
// cache was updated.
function (mutable zc: &Ipv6ZoneCache).update(mutable ift: [Interface], force: boolean) -> boolean {
    zc.rw_mutex.lock()
    defer zc.rw_mutex.unlock()
    let now = time::now()
    if not force and zc.last_fetched.after(now.add(-60 * time::SECOND)) {
        return false
    }
    zc.last_fetched = now
    if ift.length() == 0 {
        let mutable err: Error = nil
        {
            (ift, err) = interface_table(0)
            if err != nil {
                return false
            }
        }
    }
    zc.to_index = ({string: integer})::with_capacity(ift.length())
    zc.to_name = ({integer: string})::with_capacity(ift.length())
    for ifi in ift {
        if ifi.name != "" {
            zc.to_index[ifi.name] = ifi.index
            {
                let (_, ok) = zc.to_name[ifi.index]
                if not ok {
                    zc.to_name[ifi.index] = ifi.name
                }
            }
        }
    }
    return true
}

function (zc: &Ipv6ZoneCache).name(index: integer) -> string {
    if index == 0 {
        return ""
    }
    let updated = zone_cache.update(nil, false)
    zone_cache.rw_mutex.r_lock()
    let (mutable name, mutable ok) = zone_cache.to_name[index]
    zone_cache.rw_mutex.r_unlock()
    if not ok and not updated {
        zone_cache.update(nil, true)
        zone_cache.rw_mutex.r_lock()
        (name, ok) = zone_cache.to_name[index]
        zone_cache.rw_mutex.r_unlock()
    }
    if not ok {
        name = strconv::itoa(index)
    }
    return name
}

function (zc: &Ipv6ZoneCache).index(name: string) -> integer {
    if name == "" {
        return 0
    }
    let updated = zone_cache.update(nil, false)
    zone_cache.rw_mutex.r_lock()
    let (mutable index, mutable ok) = zone_cache.to_index[name]
    zone_cache.rw_mutex.r_unlock()
    if not ok and not updated {
        zone_cache.update(nil, true)
        zone_cache.rw_mutex.r_lock()
        (index, ok) = zone_cache.to_index[name]
        zone_cache.rw_mutex.r_unlock()
    }
    if not ok {
        (index, _, _) = dtoi(name)
    }
    return index
}
