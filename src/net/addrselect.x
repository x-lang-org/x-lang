// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Minimal RFC 6724 address selection.

// Translated from go1.27.5 src/net/addrselect.go
module net

import net.netip
import slices

function sort_by_rfc6724(addrs: [IPAddr]) {
    if addrs.length() < 2 {
        return
    }
    sort_by_rfc6724with_srcs(addrs, src_addrs(addrs))
}

function sort_by_rfc6724with_srcs(mutable addrs: [IPAddr], srcs: [netip::Addr]) {
    if addrs.length() != srcs.length() {
        panic("internal error")
    }
    let mutable addr_infos = ([ByRFC6724Info])::with_length(addrs.length())
    for (i, v) in addrs {
        let (addr_attr_ip, _) = netip::addr_from_slice(v.ip)
        addr_infos[i] = ByRFC6724Info { addr: addrs[i], addr_attr: ip_attr_of(addr_attr_ip), src: srcs[i], src_attr: ip_attr_of(srcs[i]) }
    }
    slices::sort_stable_func(addr_infos, compare_by_rfc6724)
    for i in 0..<addr_infos.length() {
        addrs[i] = addr_infos[i].addr
    }
}

// src_addrs tries to UDP-connect to each address to see if it has a
// route. (This doesn't send any packets). The destination port
// number is irrelevant.
function src_addrs(addrs: [IPAddr]) -> [netip::Addr] {
    let mutable srcs = ([netip::Addr])::with_length(addrs.length())
    let mutable dst = UDPAddr { port: 53 }
    for i in 0..<addrs.length() {
        dst.ip = addrs[i].ip
        dst.zone = addrs[i].zone
        let (mutable c, err) = dial_udp("udp", nil, &dst)
        if err == nil {
            {
                let (src, ok) = try_as<&UDPAddr>(c.conn.local_addr())
                if ok {
                    (srcs[i], _) = netip::addr_from_slice(src.ip)
                }
            }
            c.conn.close()
        }
    }
    return srcs
}

struct IpAttr {
    export scope: Scope,
    export precedence: uint8,
    export label: uint8,
}

function ip_attr_of(ip: netip::Addr) -> IpAttr {
    if not ip.is_valid() {
        return IpAttr {}
    }
    let match = rfc6724policy_table.classify(ip)
    return IpAttr { scope: classify_scope(ip), precedence: match.precedence, label: match.label }
}

struct ByRFC6724Info {
    addr: IPAddr,
    addr_attr: IpAttr,
    src: netip::Addr,
    src_attr: IpAttr,
}

// compare_by_rfc6724 compares two byRFC6724Info records and returns an integer
// indicating the order. It follows the algorithm and variable names from
// RFC 6724 section 6. Returns -1 if a is preferred, 1 if b is preferred,
// and 0 if they are equal.
function compare_by_rfc6724(mutable a: ByRFC6724Info, mutable b: ByRFC6724Info) -> integer {
    let da = a.addr.ip
    let db = b.addr.ip
    let source_da = a.src
    let source_db = b.src
    let attr_da = &a.addr_attr
    let attr_db = &b.addr_attr
    let attr_source_da = &a.src_attr
    let attr_source_db = &b.src_attr
    const PREFER_DA = -1
    const PREFER_DB = 1
    if not source_da.is_valid() and not source_db.is_valid() {
        return 0
    }
    if not source_db.is_valid() {
        return PREFER_DA
    }
    if not source_da.is_valid() {
        return PREFER_DB
    }
    if attr_da.scope == attr_source_da.scope and attr_db.scope != attr_source_db.scope {
        return PREFER_DA
    }
    if attr_da.scope != attr_source_da.scope and attr_db.scope == attr_source_db.scope {
        return PREFER_DB
    }
    if attr_source_da.label == attr_da.label and attr_source_db.label != attr_db.label {
        return PREFER_DA
    }
    if attr_source_da.label != attr_da.label and attr_source_db.label == attr_db.label {
        return PREFER_DB
    }
    if attr_da.precedence > attr_db.precedence {
        return PREFER_DA
    }
    if attr_da.precedence < attr_db.precedence {
        return PREFER_DB
    }
    if attr_da.scope < attr_db.scope {
        return PREFER_DA
    }
    if attr_da.scope > attr_db.scope {
        return PREFER_DB
    }
    if da.to4() == nil and db.to4() == nil {
        let common_a = common_prefix_len(source_da, da)
        let common_b = common_prefix_len(source_db, db)
        if common_a > common_b {
            return PREFER_DA
        }
        if common_a < common_b {
            return PREFER_DB
        }
    }
    return 0
}

struct PolicyTableEntry {
    export prefix: netip::Prefix,
    export precedence: uint8,
    export label: uint8,
}

type PolicyTable = [PolicyTableEntry]

// RFC 6724 section 2.1.
// Items are sorted by the size of their Prefix.Mask.Size,
let rfc6724policy_table: PolicyTable = [
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01 }), 128), precedence: 50, label: 0 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff }), 96), precedence: 35, label: 4 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16])::zero()), 96), precedence: 1, label: 3 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0x20, 0x01 }), 32), precedence: 5, label: 5 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0x20, 0x02 }), 16), precedence: 30, label: 2 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0x3f, 0xfe }), 16), precedence: 1, label: 12 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0xfe, 0xc0 }), 10), precedence: 1, label: 11 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16]) { 0xfc }), 7), precedence: 3, label: 13 },
    PolicyTableEntry { prefix: netip::prefix_from(netip::addr_from16(([byte; 16])::zero()), 0), precedence: 40, label: 1 }
]

// PolicyTable.classify returns the policyTableEntry of the entry with the longest
// matching prefix that contains ip.
// The table t must be sorted from largest mask size to smallest.
export function (t: PolicyTable).classify(mutable ip: netip::Addr) -> PolicyTableEntry {
    if ip.is4() {
        ip = netip::addr_from16(ip.as16())
    }
    for ent in t {
        if ent.prefix.contains(ip) {
            return ent
        }
    }
    return PolicyTableEntry {}
}

// RFC 6724 section 3.1.
type Scope = uint8

const SCOPE_INTERFACE_LOCAL: Scope = 0x1

const SCOPE_LINK_LOCAL: Scope = 0x2

const SCOPE_ADMIN_LOCAL: Scope = 0x4

const SCOPE_SITE_LOCAL: Scope = 0x5

const SCOPE_ORG_LOCAL: Scope = 0x8

const SCOPE_GLOBAL: Scope = 0xe

function classify_scope(ip: netip::Addr) -> Scope {
    if ip.is_loopback() or ip.is_link_local_unicast() {
        return SCOPE_LINK_LOCAL
    }
    let ipv6 = ip.is6() and not ip.is4_in6()
    let ipv6_as_bytes = ip.as16()
    if ipv6 and ip.is_multicast() {
        return (ipv6_as_bytes[1] & 0xf) as Scope
    }
    if ipv6 and ipv6_as_bytes[0] == 0xfe and ipv6_as_bytes[1] & 0xc0 == 0xc0 {
        return SCOPE_SITE_LOCAL
    }
    return SCOPE_GLOBAL
}

// common_prefix_len reports the length of the longest prefix (looking
// at the most significant, or leftmost, bits) that the
// two addresses have in common, up to the length of a's prefix (i.e.,
// the portion of the address not including the interface ID).
// If a or b is an IPv4 address as an IPv6 address, the IPv4 addresses
// are compared (with max common prefix length of 32).
// If a and b are different IP versions, 0 is returned.
// See https://tools.ietf.org/html/rfc6724#section-2.2
function common_prefix_len(a: netip::Addr, mutable b: IP) -> integer {
    let mutable cpl: integer = 0
    {
        let b4 = b.to4()
        if b4 != nil {
            b = b4
        }
    }
    let mutable a_as_slice = a.as_slice()
    if a_as_slice.length() != b.length() {
        return 0
    }
    if a_as_slice.length() > 8 {
        a_as_slice = a_as_slice[..<8]
        b = b[..<8]
    }
    while a_as_slice.length() > 0 {
        if a_as_slice[0] == b[0] {
            cpl += 8
            a_as_slice = a_as_slice[1..]
            b = b[1..]
            continue
        }
        let mutable bits = 8
        let mutable ab = a_as_slice[0]
        let mutable bb = b[0]
        loop {
            ab >>= 1
            bb >>= 1
            bits -= 1
            if ab == bb {
                cpl += bits
                return cpl
            }
        }
    }
    return cpl
}
