// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package netip defines an IP address type that's a small value type.
// Building on that [Addr] type, the package also defines [AddrPort] (an
// IP address and a port) and [Prefix] (an IP address and a bit length
// prefix).
//
// Compared to the [net.IP] type, [Addr] type takes less memory, is immutable,
// and is comparable (supports == and being a map key).

// X 0.0.2 — src/net/netip/netip.x
module netip

import cmp
import errors
import internal.bytealg
import internal.byteorder
import math
import strconv
import unique

// Addr represents an IPv4 or IPv6 address (with or without a scoped
// addressing zone), similar to [net.IP] or [net.IPAddr].
// Unlike [net.IP] or [net.IPAddr], Addr is a comparable value
// type (it supports == and can be a map key) and is immutable.
// The zero Addr is not a valid IP address.
// Addr{} is distinct from both 0.0.0.0 and ::.
export struct Addr {
    addr: Uint128_inner,
    z: unique::Handle<AddrDetail_inner>,
}

// AddrDetail_inner represents the details of an Addr, like address family and IPv6 zone.
struct AddrDetail_inner {
    is_v6: boolean,
    zone_v6: string,
}

let mutable z0_inner: unique::Handle<AddrDetail_inner>

let z4_inner = unique::make(AddrDetail_inner {})

let z6noz_inner = unique::make(AddrDetail_inner { is_v6: true })

// i_pv6_link_local_all_nodes returns the IPv6 link-local all nodes multicast
// address ff02::1.
export function i_pv6_link_local_all_nodes() -> Addr {
    return addr_from16(([byte; 16]) { 0xff, 0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01 })
}

// i_pv6_link_local_all_routers returns the IPv6 link-local all routers multicast
// address ff02::2.
export function i_pv6_link_local_all_routers() -> Addr {
    return addr_from16(([byte; 16]) { 0xff, 0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x02 })
}

// i_pv6_loopback returns the IPv6 loopback address ::1.
export function i_pv6_loopback() -> Addr {
    return addr_from16(([byte; 16]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01 })
}

// i_pv6_unspecified returns the IPv6 unspecified address "::".
export function i_pv6_unspecified() -> Addr {
    return Addr { z: z6noz_inner }
}

// i_pv4_unspecified returns the IPv4 unspecified address "0.0.0.0".
export function i_pv4_unspecified() -> Addr {
    return addr_from4(([byte; 4])::zero())
}

// addr_from4 returns the address of the IPv4 address given by the bytes in addr.
export function addr_from4(addr: [byte; 4]) -> Addr {
    return Addr { addr: Uint128_inner { hi: 0, lo: 0xffff00000000 | ((addr[0] as uint64) << 24) | ((addr[1] as uint64) << 16) | ((addr[2] as uint64) << 8) | (addr[3] as uint64) }, z: z4_inner }
}

// addr_from16 returns the IPv6 address given by the bytes in addr.
// An IPv4-mapped IPv6 address is left as an IPv6 address.
// (Use `Addr.unmap` to convert them if needed.)
export function addr_from16(addr: [byte; 16]) -> Addr {
    return Addr { addr: Uint128_inner { hi: byteorder::be_uint64(addr[..<8]), lo: byteorder::be_uint64(addr[8..]) }, z: z6noz_inner }
}

// parse_addr parses s as an IP address, returning the result. The string
// s can be in dotted decimal ("192.0.2.1"), IPv6 ("2001:db8::68"),
// or IPv6 with a scoped addressing zone ("fe80::1cc0:3e8c:119f:c2e1%ens18").
export function parse_addr(s: string) -> (Addr, Error) {
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '.' => {
                    return parse_i_pv4(s)
                }
                ':' => {
                    return parse_i_pv6(s)
                }
                '%' => {
                    return (Addr {}, ParseAddrError { in: s, msg: "missing IPv6 address" })
                }
            }
            i += 1
        }
    }
    return (Addr {}, ParseAddrError { in: s, msg: "unable to parse IP" })
}

// must_parse_addr calls [ParseAddr](s) and panics on error.
// It is intended for use in tests with hard-coded strings.
export function must_parse_addr(s: string) -> Addr {
    let (ip, err) = parse_addr(s)
    if err != nil {
        panic(err)
    }
    return ip
}

struct ParseAddrError {
    in: string,
    msg: string,
    at: string,
}

export function (err: ParseAddrError).error() -> string {
    let q = strconv::quote
    if err.at != "" {
        return "ParseAddr(" + q(err.in) + "): " + err.msg + " (at " + q(err.at) + ")"
    }
    return "ParseAddr(" + q(err.in) + "): " + err.msg
}

function parse_i_pv4_fields(in: string, off: integer, end: integer, mutable fields: [uint8]) -> Error {
    let mutable val: integer = 0
    let mutable pos: integer = 0
    let mutable dig_len: integer = 0
    let s = in[off..<end]
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] >= '0' and s[i] <= '9' {
                if dig_len == 1 and val == 0 {
                    return ParseAddrError { in: in, msg: "IPv4 field has octet with leading zero" }
                }
                val = val * 10 + (s[i] as integer) - '0'
                dig_len += 1
                if val > 255 {
                    return ParseAddrError { in: in, msg: "IPv4 field has value >255" }
                }
            } else if s[i] == '.' {
                if i == 0 or i == s.length() - 1 or s[i - 1] == '.' {
                    return ParseAddrError { in: in, msg: "IPv4 field must have at least one digit", at: s[i..] }
                }
                if pos == 3 {
                    return ParseAddrError { in: in, msg: "IPv4 address too long" }
                }
                fields[pos] = val as uint8
                pos += 1
                val = 0
                dig_len = 0
            } else {
                return ParseAddrError { in: in, msg: "unexpected character", at: s[i..] }
            }
            i += 1
        }
    }
    if pos < 3 {
        return ParseAddrError { in: in, msg: "IPv4 address too short" }
    }
    fields[3] = val as uint8
    return nil
}

// parse_i_pv4 parses s as an IPv4 address (in form "192.168.0.1").
function parse_i_pv4(s: string) -> (Addr, Error) {
    let mutable err: Error = nil
    let fields: [uint8; 4] = ([byte; 4])::zero()
    err = parse_i_pv4_fields(s, 0, s.length(), fields[..])
    if err != nil {
        return (Addr {}, err)
    }
    return (addr_from4(fields), nil)
}

// parse_i_pv6 parses s as an IPv6 address (in form "2001:db8::68").
function parse_i_pv6(in: string) -> (Addr, Error) {
    let mutable s = in
    let mutable zone = ""
    let mutable i = bytealg::index_byte_string(s, '%')
    if i != -1 {
        (s, zone) = (s[..<i], s[i + 1..])
        if zone == "" {
            return (Addr {}, ParseAddrError { in: in, msg: "zone must be a non-empty string" })
        }
    }
    let mutable ip: [byte; 16] = ([byte; 16])::zero()
    let mutable ellipsis = -1
    if s.length() >= 2 and s[0] == ':' and s[1] == ':' {
        ellipsis = 0
        s = s[2..]
        if s.length() == 0 {
            return (i_pv6_unspecified().with_zone(zone), nil)
        }
    }
    i = 0
    while i < 16 {
        let mutable off = 0
        let mutable acc = 0 as uint32
        while off < s.length() {
            let c = s[off]
            if c >= '0' and c <= '9' {
                acc = (acc << 4) + ((c - '0') as uint32)
            } else if c >= 'a' and c <= 'f' {
                acc = (acc << 4) + ((c - 'a' + 10) as uint32)
            } else if c >= 'A' and c <= 'F' {
                acc = (acc << 4) + ((c - 'A' + 10) as uint32)
            } else {
                break
            }
            if off > 3 {
                return (Addr {}, ParseAddrError { in: in, msg: "each group must have 4 or less digits", at: s })
            }
            if acc > math::MAX_UINT16 {
                return (Addr {}, ParseAddrError { in: in, msg: "IPv6 field has value >=2^16", at: s })
            }
            off += 1
        }
        if off == 0 {
            return (Addr {}, ParseAddrError { in: in, msg: "each colon-separated field must have at least one digit", at: s })
        }
        if off < s.length() and s[off] == '.' {
            if ellipsis < 0 and i != 12 {
                return (Addr {}, ParseAddrError { in: in, msg: "embedded IPv4 address must replace the final 2 fields of the address", at: s })
            }
            if i + 4 > 16 {
                return (Addr {}, ParseAddrError { in: in, msg: "too many hex fields to fit an embedded IPv4 at the end of the address", at: s })
            }
            let mutable end = in.length()
            if zone.length() > 0 {
                end -= zone.length() + 1
            }
            let err = parse_i_pv4_fields(in, end - s.length(), end, ip[i..<i + 4])
            if err != nil {
                return (Addr {}, err)
            }
            s = ""
            i += 4
            break
        }
        ip[i] = (acc >> 8) as byte
        ip[i + 1] = acc as byte
        i += 2
        s = s[off..]
        if s.length() == 0 {
            break
        }
        if s[0] != ':' {
            return (Addr {}, ParseAddrError { in: in, msg: "unexpected character, want colon", at: s })
        } else if s.length() == 1 {
            return (Addr {}, ParseAddrError { in: in, msg: "colon must be followed by more characters", at: s })
        }
        s = s[1..]
        if s[0] == ':' {
            if ellipsis >= 0 {
                return (Addr {}, ParseAddrError { in: in, msg: "multiple :: in address", at: s })
            }
            ellipsis = i
            s = s[1..]
            if s.length() == 0 {
                break
            }
        }
    }
    if s.length() != 0 {
        return (Addr {}, ParseAddrError { in: in, msg: "trailing garbage after address", at: s })
    }
    if i < 16 {
        if ellipsis < 0 {
            return (Addr {}, ParseAddrError { in: in, msg: "address string too short" })
        }
        let n = 16 - i
        {
            let mutable j = i - 1
            while j >= ellipsis {
                ip[j + n] = ip[j]
                j -= 1
            }
        }
        ip[ellipsis..<ellipsis + n].clear()
    } else if ellipsis >= 0 {
        return (Addr {}, ParseAddrError { in: in, msg: "the :: must expand to at least one field of zeros" })
    }
    return (addr_from16(ip).with_zone(zone), nil)
}

// addr_from_slice parses the 4- or 16-byte byte slice as an IPv4 or IPv6 address.
// Note that a [net.IP] can be passed directly as the [byte] argument.
// If slice's length is not 4 or 16, AddrFromSlice returns `Addr`{}, false.
export function addr_from_slice(slice: [byte]) -> (Addr, boolean) {
    when slice.length() is {
        4 => {
            return (addr_from4(slice as [byte; 4]), true)
        }
        16 => {
            return (addr_from16(slice as [byte; 16]), true)
        }
    }
    return (Addr {}, false)
}

// Addr.v4 returns the i'th byte of ip. If ip is not an IPv4, v4 returns
// unspecified garbage.
function (ip: Addr).v4(i: uint8) -> uint8 {
    return (ip.addr.lo >> ((3 - i) * 8)) as uint8
}

// Addr.v6 returns the i'th byte of ip. If ip is an IPv4 address, this
// accesses the IPv4-mapped IPv6 address form of the IP.
function (mutable ip: Addr).v6(i: uint8) -> uint8 {
    return (*ip.addr.halves()[i / 8 % 2] >> ((7 - i % 8) * 8)) as uint8
}

// Addr.v6u16 returns the i'th 16-bit word of ip. If ip is an IPv4 address,
// this accesses the IPv4-mapped IPv6 address form of the IP.
function (mutable ip: Addr).v6u16(i: uint8) -> uint16 {
    return (*ip.addr.halves()[i / 4 % 2] >> ((3 - i % 4) * 16)) as uint16
}

// Addr.is_zero_inner reports whether ip is the zero value of the IP type.
// The zero value is not a valid IP address of any type.
// Note that "0.0.0.0" and "::" are not the zero value. Use IsUnspecified to
// check for these values instead.
function (ip: Addr).is_zero_inner() -> boolean {
    return ip.z == z0_inner
}

// Addr.is_valid reports whether the `Addr` is an initialized address (not the zero Addr).
// Note that "0.0.0.0" and "::" are both valid values.
export function (ip: Addr).is_valid() -> boolean {
    return ip.z != z0_inner
}

// Addr.bit_len returns the number of bits in the IP address:
// 128 for IPv6, 32 for IPv4, and 0 for the zero `Addr`.
// Note that IPv4-mapped IPv6 addresses are considered IPv6 addresses
// and therefore have bit length 128.
export function (ip: Addr).bit_len() -> integer {
    when ip.z is {
        z0_inner => {
            return 0
        }
        z4_inner => {
            return 32
        }
    }
    return 128
}

// Addr.zone returns ip's IPv6 scoped addressing zone, if any.
export function (ip: Addr).zone() -> string {
    if ip.z == z0_inner {
        return ""
    }
    return ip.z.value().zone_v6
}

// Addr.compare returns an integer comparing two IPs.
// The result will be 0 if ip == ip2, -1 if ip < ip2, and +1 if ip > ip2.
// The definition of "less than" is the same as the `Addr.less` method.
export function (ip: Addr).compare(ip2: Addr) -> integer {
    let f1 = ip.bit_len()
    let f2 = ip2.bit_len()
    if f1 < f2 {
        return -1
    }
    if f1 > f2 {
        return 1
    }
    let hi1 = ip.addr.hi
    let hi2 = ip2.addr.hi
    if hi1 < hi2 {
        return -1
    }
    if hi1 > hi2 {
        return 1
    }
    let lo1 = ip.addr.lo
    let lo2 = ip2.addr.lo
    if lo1 < lo2 {
        return -1
    }
    if lo1 > lo2 {
        return 1
    }
    if ip.is6() {
        let za = ip.zone()
        let zb = ip2.zone()
        if za < zb {
            return -1
        }
        if za > zb {
            return 1
        }
    }
    return 0
}

// Addr.less reports whether ip sorts before ip2.
// IP addresses sort first by length, then their address.
// IPv6 addresses with zones sort just after the same address without a zone.
export function (ip: Addr).less(ip2: Addr) -> boolean {
    return ip.compare(ip2) == -1
}

// Addr.is4 reports whether ip is an IPv4 address.
// It returns false for IPv4-mapped IPv6 addresses. See `Addr.unmap`.
export function (ip: Addr).is4() -> boolean {
    return ip.z == z4_inner
}

// Addr.is4_in6 reports whether ip is an "IPv4-mapped IPv6 address"
// as defined by RFC 4291.
// That is, it reports whether ip is in ::ffff:0:0/96.
export function (ip: Addr).is4_in6() -> boolean {
    return ip.is6() and ip.addr.hi == 0 and ip.addr.lo >> 32 == 0xffff
}

// Addr.is6 reports whether ip is an IPv6 address, including IPv4-mapped
// IPv6 addresses.
export function (ip: Addr).is6() -> boolean {
    return ip.z != z0_inner and ip.z != z4_inner
}

// Addr.unmap returns ip with any IPv4-mapped IPv6 address prefix removed.
// That is, if ip is an IPv6 address wrapping an IPv4 address, it
// returns the wrapped IPv4 address. Otherwise it returns ip unmodified.
export function (mutable ip: Addr).unmap() -> Addr {
    if ip.is4_in6() {
        ip.z = z4_inner
    }
    return ip
}

// Addr.with_zone returns an IP that's the same as ip but with the provided
// zone. If zone is empty, the zone is removed. If ip is an IPv4
// address, WithZone is a no-op and returns ip unchanged.
export function (mutable ip: Addr).with_zone(zone: string) -> Addr {
    if not ip.is6() {
        return ip
    }
    if zone == "" {
        ip.z = z6noz_inner
        return ip
    }
    ip.z = unique::make(AddrDetail_inner { is_v6: true, zone_v6: zone })
    return ip
}

// Addr.without_zone unconditionally strips the zone from ip.
// It's similar to WithZone, but small enough to be inlinable.
function (mutable ip: Addr).without_zone() -> Addr {
    if not ip.is6() {
        return ip
    }
    ip.z = z6noz_inner
    return ip
}

// Addr.has_zone reports whether ip has an IPv6 zone.
function (ip: Addr).has_zone() -> boolean {
    return ip.z != z0_inner and ip.z != z4_inner and ip.z != z6noz_inner
}

// Addr.is_link_local_unicast reports whether ip is a link-local unicast address.
export function (mutable ip: Addr).is_link_local_unicast() -> boolean {
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() {
        return ip.v4(0) == 169 and ip.v4(1) == 254
    }
    if ip.is6() {
        return ip.v6u16(0) & 0xffc0 == 0xfe80
    }
    return false
}

// Addr.is_loopback reports whether ip is a loopback address.
export function (mutable ip: Addr).is_loopback() -> boolean {
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() {
        return ip.v4(0) == 127
    }
    if ip.is6() {
        return ip.addr.hi == 0 and ip.addr.lo == 1
    }
    return false
}

// Addr.is_multicast reports whether ip is a multicast address.
export function (mutable ip: Addr).is_multicast() -> boolean {
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() {
        return ip.v4(0) & 0xf0 == 0xe0
    }
    if ip.is6() {
        return ip.addr.hi >> (64 - 8) == 0xff
    }
    return false
}

// Addr.is_interface_local_multicast reports whether ip is an IPv6 interface-local
// multicast address.
export function (ip: Addr).is_interface_local_multicast() -> boolean {
    if ip.is6() and not ip.is4_in6() {
        return ip.v6u16(0) & 0xff0f == 0xff01
    }
    return false
}

// Addr.is_link_local_multicast reports whether ip is a link-local multicast address.
export function (mutable ip: Addr).is_link_local_multicast() -> boolean {
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() {
        return ip.v4(0) == 224 and ip.v4(1) == 0 and ip.v4(2) == 0
    }
    if ip.is6() {
        return ip.v6u16(0) & 0xff0f == 0xff02
    }
    return false
}

// Addr.is_global_unicast reports whether ip is a global unicast address.
// It returns true for IPv6 addresses which fall outside of the current
// IANA-allocated 2000::/3 global unicast space, with the exception of the
// link-local address space. It also returns true even if ip is in the IPv4
// private address space or IPv6 unique local address space.
// It returns false for the zero `Addr`.
// For reference, see RFC 1122, RFC 4291, and RFC 4632.
export function (mutable ip: Addr).is_global_unicast() -> boolean {
    if ip.z == z0_inner {
        return false
    }
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() and (ip == i_pv4_unspecified() or ip == addr_from4(([byte; 4]) { 255, 255, 255, 255 })) {
        return false
    }
    return ip != i_pv6_unspecified() and not ip.is_loopback() and not ip.is_multicast() and not ip.is_link_local_unicast()
}

// Addr.is_private reports whether ip is a private address, according to RFC 1918
// (IPv4 addresses) and RFC 4193 (IPv6 addresses). That is, it reports whether
// ip is in 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, or fc00::/7. This is the
// same as [net.IP.IsPrivate].
// IsPrivate does not describe a security property of addresses,
// and should not be used for access control.
export function (mutable ip: Addr).is_private() -> boolean {
    if ip.is4_in6() {
        ip = ip.unmap()
    }
    if ip.is4() {
        return ip.v4(0) == 10 or (ip.v4(0) == 172 and ip.v4(1) & 0xf0 == 16) or (ip.v4(0) == 192 and ip.v4(1) == 168)
    }
    if ip.is6() {
        return ip.v6(0) & 0xfe == 0xfc
    }
    return false
}

// Addr.is_unspecified reports whether ip is an unspecified address, either the IPv4
// address "0.0.0.0" or the IPv6 address "::".
// Note that the zero `Addr` is not an unspecified address.
export function (ip: Addr).is_unspecified() -> boolean {
    return ip == i_pv4_unspecified() or ip == i_pv6_unspecified()
}

// Addr.prefix keeps only the top b bits of IP, producing a Prefix
// of the specified length.
// If ip is a zero `Addr`, Prefix always returns a zero Prefix and a nil error.
// Otherwise, if bits is less than zero or greater than ip.BitLen(),
// Prefix returns an error.
export function (mutable ip: Addr).prefix(b: integer) -> (Prefix, Error) {
    if b < 0 {
        return (Prefix {}, errors::new("negative Prefix bits"))
    }
    let mutable effective_bits = b
    when ip.z is {
        z0_inner => {
            return (Prefix {}, nil)
        }
        z4_inner => {
            if b > 32 {
                return (Prefix {}, errors::new("prefix length " + strconv::itoa(b) + " too large for IPv4"))
            }
            effective_bits += 96
        }
        _ => {
            if b > 128 {
                return (Prefix {}, errors::new("prefix length " + strconv::itoa(b) + " too large for IPv6"))
            }
        }
    }
    ip.addr = ip.addr.and(mask6(effective_bits))
    return (prefix_from(ip, b), nil)
}

// Addr.as16 returns the IP address in its 16-byte representation.
// IPv4 addresses are returned as IPv4-mapped IPv6 addresses.
// IPv6 addresses with zones are returned without their zone (use the
// `Addr.zone` method to get it).
// The ip zero value returns all zeroes.
export function (ip: Addr).as16() -> [byte; 16] {
    let a16: [byte; 16] = ([byte; 16])::zero()
    byteorder::be_put_uint64(a16[..<8], ip.addr.hi)
    byteorder::be_put_uint64(a16[8..], ip.addr.lo)
    return a16
}

// Addr.as4 returns an IPv4 or IPv4-in-IPv6 address in its 4-byte representation.
// If ip is the zero `Addr` or an IPv6 address, As4 panics.
// Note that 0.0.0.0 is not the zero Addr.
export function (ip: Addr).as4() -> [byte; 4] {
    let a4: [byte; 4] = ([byte; 4])::zero()
    if ip.z == z4_inner or ip.is4_in6() {
        byteorder::be_put_uint32(a4[..], ip.addr.lo as uint32)
        return a4
    }
    if ip.z == z0_inner {
        panic("As4 called on IP zero value")
    }
    panic("As4 called on IPv6 address")
}

// Addr.as_slice returns an IPv4 or IPv6 address in its respective 4-byte or 16-byte representation.
export function (ip: Addr).as_slice() -> [byte] {
    when ip.z is {
        z0_inner => {
            return nil
        }
        z4_inner => {
            let ret: [byte; 4] = ([byte; 4])::zero()
            byteorder::be_put_uint32(ret[..], ip.addr.lo as uint32)
            return ret[..]
        }
        _ => {
            let ret: [byte; 16] = ([byte; 16])::zero()
            byteorder::be_put_uint64(ret[..<8], ip.addr.hi)
            byteorder::be_put_uint64(ret[8..], ip.addr.lo)
            return ret[..]
        }
    }
}

// Addr.next returns the address following ip.
// If there is none, it returns the zero `Addr`.
export function (mutable ip: Addr).next() -> Addr {
    ip.addr = ip.addr.add_one()
    if ip.is4() {
        if ip.addr.lo as uint32 == 0 {
            return Addr {}
        }
    } else {
        if ip.addr.is_zero() {
            return Addr {}
        }
    }
    return ip
}

// Addr.prev returns the IP before ip.
// If there is none, it returns the IP zero value.
export function (mutable ip: Addr).prev() -> Addr {
    if ip.is4() {
        if ip.addr.lo as uint32 == 0 {
            return Addr {}
        }
    } else if ip.addr.is_zero() {
        return Addr {}
    }
    ip.addr = ip.addr.sub_one()
    return ip
}

// Addr.string returns the string form of the IP address ip.
// It returns one of 5 forms:
// - "invalid IP", if ip is the zero `Addr`
// - IPv4 dotted decimal ("192.0.2.1")
// - IPv6 ("2001:db8::1")
// - "::ffff:1.2.3.4" (if `Addr.is4_in6`)
// - IPv6 with zone ("fe80:db8::1%eth0")
// Note that unlike package net's IP.String method,
// IPv4-mapped IPv6 addresses format with a "::ffff:"
// prefix before the dotted quad.
export function (ip: Addr).string() -> string {
    if not ip.is_valid() {
        return "invalid IP"
    }
    let mutable b: [byte] = nil
    when {
        ip.z == z4_inner => {
            const MAX = "255.255.255.255".length()
            b = ([byte])::with_capacity(MAX)
            b = ip.append_to4(b)
        }
        ip.is4_in6() => {
            const MAX = "::ffff:255.255.255.255%enp5s0".length()
            b = ([byte])::with_capacity(MAX)
            b = ip.append_to4_in6(b)
        }
        _ => {
            // Use a zone with a "plausibly long" name, so that most zone-ful
            // IP addresses won't require additional allocation.
            // The compiler does a cool optimization here, where b ends up
            // stack-allocated and so the only allocation this function does
            // is to construct the returned string. As such, it's okay to be a
            // bit greedy here, size-wise.
            const MAX = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff%enp5s0".length()
            b = ([byte])::with_capacity(MAX)
            b = ip.append_to6(b)
        }
    }
    return b as string
}

// Addr.append_to appends a text encoding of ip,
// as generated by `Addr.marshal_text`,
// to b and returns the extended buffer.
export function (ip: Addr).append_to(b: [byte]) -> [byte] {
    when ip.z is {
        z0_inner => {
            return b
        }
        z4_inner => {
            return ip.append_to4(b)
        }
        _ => {
            if ip.is4_in6() {
                return ip.append_to4_in6(b)
            }
            return ip.append_to6(b)
        }
    }
}

// DIGITS is a string of the hex digits from 0 to f. It's used in
// appendDecimal and appendHex to format IP addresses.
const DIGITS = "0123456789abcdef"

// append_decimal appends the decimal string representation of x to b.
function append_decimal(mutable b: [byte], x: uint8) -> [byte] {
    if x >= 100 {
        b = b.appending(DIGITS[x / 100])
    }
    if x >= 10 {
        b = b.appending(DIGITS[x / 10 % 10])
    }
    return b.appending(DIGITS[x % 10])
}

// append_hex appends the hex string representation of x to b.
function append_hex(mutable b: [byte], x: uint16) -> [byte] {
    if x >= 0x1000 {
        b = b.appending(DIGITS[x >> 12])
    }
    if x >= 0x100 {
        b = b.appending(DIGITS[(x >> 8) & 0xf])
    }
    if x >= 0x10 {
        b = b.appending(DIGITS[(x >> 4) & 0xf])
    }
    return b.appending(DIGITS[x & 0xf])
}

// append_hex_pad appends the fully padded hex string representation of x to b.
function append_hex_pad(b: [byte], x: uint16) -> [byte] {
    return b.appending_all([DIGITS[x >> 12], DIGITS[(x >> 8) & 0xf], DIGITS[(x >> 4) & 0xf], DIGITS[x & 0xf]])
}

function (ip: Addr).append_to4(mutable ret: [byte]) -> [byte] {
    ret = append_decimal(ret, ip.v4(0))
    ret = ret.appending('.')
    ret = append_decimal(ret, ip.v4(1))
    ret = ret.appending('.')
    ret = append_decimal(ret, ip.v4(2))
    ret = ret.appending('.')
    ret = append_decimal(ret, ip.v4(3))
    return ret
}

function (ip: Addr).append_to4_in6(mutable ret: [byte]) -> [byte] {
    ret = ret.extend("::ffff:")
    ret = ip.unmap().append_to4(ret)
    if ip.z != z6noz_inner {
        ret = ret.appending('%')
        ret = ret.extend(ip.zone())
    }
    return ret
}

// Addr.append_to6 formats ip in IPv6 textual representation, appends the result to
// the byte slice, and returns the updated slice. It follows the guidelines in
// section 4 of RFC 5952 (https://tools.ietf.org/html/rfc5952#section-4): no
// unnecessary zeros, use :: to elide the longest run of zeros, and don't use ::
// to compact a single zero field.
function (ip: Addr).append_to6(mutable ret: [byte]) -> [byte] {
    let mutable zero_start = 255 as uint8
    let mutable zero_end = 255 as uint8
    {
        let mutable i = 0 as uint8
        while i < 8 {
            let mutable j = i
            while j < 8 and ip.v6u16(j) == 0 {
                j += 1
            }
            {
                let l = j - i
                if l >= 2 and l > zero_end - zero_start {
                    (zero_start, zero_end) = (i, j)
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0 as uint8
        while i < 8 {
            if i == zero_start {
                ret = ret.appending_all([':', ':'])
                i = zero_end
                if i >= 8 {
                    break
                }
            } else if i > 0 {
                ret = ret.appending(':')
            }
            ret = append_hex(ret, ip.v6u16(i))
            i += 1
        }
    }
    if ip.z != z6noz_inner {
        ret = ret.appending('%')
        ret = ret.extend(ip.zone())
    }
    return ret
}

// Addr.string_expanded is like `Addr.string` but IPv6 addresses are expanded with leading
// zeroes and no "::" compression. For example, "2001:db8::1" becomes
// "2001:0db8:0000:0000:0000:0000:0000:0001".
export function (ip: Addr).string_expanded() -> string {
    when ip.z is {
        z0_inner | z4_inner => {
            return ip.string()
        }
    }
    const SIZE = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff".length()
    let mutable ret = ([byte])::with_capacity(SIZE)
    {
        let mutable i = 0 as uint8
        while i < 8 {
            if i > 0 {
                ret = ret.appending(':')
            }
            ret = append_hex_pad(ret, ip.v6u16(i))
            i += 1
        }
    }
    if ip.z != z6noz_inner {
        ret = ret.appending('%')
        ret = ret.extend(ip.zone())
    }
    return ret as string
}

// Addr.append_text implements the [encoding.TextAppender] interface.
// The encoding is the same as returned by `Addr.append_to`.
export function (ip: Addr).append_text(b: [byte]) -> ([byte], Error) {
    return (ip.append_to(b), nil)
}

// Addr.marshal_text implements the [encoding.TextMarshaler] interface.
// The encoding is the same as returned by `Addr.string`, with one exception:
// If ip is the zero `Addr`, the encoding is the empty string.
export function (ip: Addr).marshal_text() -> ([byte], Error) {
    let mutable buf = ([byte])::with_length(0)
    when ip.z is {
        z0_inner => {
        }
        z4_inner => {
            const MAX_CAP = "255.255.255.255".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
        _ => {
            if ip.is4_in6() {
                const MAX_CAP = "::ffff:255.255.255.255%enp5s0".length()
                buf = ([byte])::with_capacity(MAX_CAP)
                break
            }
            const MAX_CAP = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff%enp5s0".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
    }
    return ip.append_text(buf)
}

// Addr.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The IP address is expected in a form accepted by `parse_addr`.
// If text is empty, UnmarshalText sets *ip to the zero `Addr` and
// returns no error.
export function (mutable ip: &Addr).unmarshal_text(text: [byte]) -> Error {
    if text.length() == 0 {
        *ip = Addr {}
        return nil
    }
    let mutable err: Error = nil
    (*ip, err) = parse_addr(text as string)
    return err
}

// Addr.append_binary implements the [encoding.BinaryAppender] interface.
export function (ip: Addr).append_binary(mutable b: [byte]) -> ([byte], Error) {
    when ip.z is {
        z0_inner => {
        }
        z4_inner => {
            b = byteorder::be_append_uint32(b, ip.addr.lo as uint32)
        }
        _ => {
            b = byteorder::be_append_uint64(b, ip.addr.hi)
            b = byteorder::be_append_uint64(b, ip.addr.lo)
            b = b.extend(ip.zone())
        }
    }
    return (b, nil)
}

function (ip: Addr).marshal_binary_size() -> integer {
    when ip.z is {
        z0_inner => {
            return 0
        }
        z4_inner => {
            return 4
        }
        _ => {
            return 16 + ip.zone().length()
        }
    }
}

// Addr.marshal_binary implements the [encoding.BinaryMarshaler] interface.
// It returns a zero-length slice for the zero `Addr`,
// the 4-byte form for an IPv4 address,
// and the 16-byte form with zone appended for an IPv6 address.
export function (ip: Addr).marshal_binary() -> ([byte], Error) {
    return ip.append_binary(([byte])::with_capacity(ip.marshal_binary_size()))
}

// Addr.unmarshal_binary implements the [encoding.BinaryUnmarshaler] interface.
// It expects data in the form generated by `Addr.marshal_binary`.
export function (mutable ip: &Addr).unmarshal_binary(b: [byte]) -> Error {
    let n = b.length()
    when {
        n == 0 => {
            *ip = Addr {}
            return nil
        }
        n == 4 => {
            *ip = addr_from4(b as [byte; 4])
            return nil
        }
        n == 16 => {
            *ip = addr_from16(b as [byte; 16])
            return nil
        }
        n > 16 => {
            *ip = addr_from16(b[..<16] as [byte; 16]).with_zone(b[16..] as string)
            return nil
        }
    }
    return errors::new("unexpected slice size")
}

// AddrPort is an IP and a port number.
export struct AddrPort {
    ip: Addr,
    port_field: uint16,
}

// addr_port_from returns an `AddrPort` with the provided IP and port.
// It does not allocate.
export function addr_port_from(ip: Addr, port: uint16) -> AddrPort {
    return AddrPort { ip: ip, port_field: port }
}

// AddrPort.addr returns p's IP address.
export function (p: AddrPort).addr() -> Addr {
    return p.ip
}

// AddrPort.port returns p's port.
export function (p: AddrPort).port() -> uint16 {
    return p.port_field
}

// split_addr_port splits s into an IP address string and a port
// string. It splits strings shaped like "foo:bar" or "[foo]:bar",
// without further validating the substrings. v6 indicates whether the
// ip string should parse as an IPv6 address or an IPv4 address, in
// order for s to be a valid ip:port string.
function split_addr_port(s: string) -> (string, string, boolean, Error) {
    let mutable ip: string = ""
    let mutable port: string = ""
    let mutable v6: boolean = false
    let i = bytealg::last_index_byte_string(s, ':')
    if i == -1 {
        return ("", "", false, errors::new("not an ip:port"))
    }
    (ip, port) = (s[..<i], s[i + 1..])
    if ip.length() == 0 {
        return ("", "", false, errors::new("no IP"))
    }
    if port.length() == 0 {
        return ("", "", false, errors::new("no port"))
    }
    if ip[0] == '[' {
        if ip.length() < 2 or ip[ip.length() - 1] != ']' {
            return ("", "", false, errors::new("missing ]"))
        }
        ip = ip[1..<ip.length() - 1]
        v6 = true
    }
    return (ip, port, v6, nil)
}

// parse_addr_port parses s as an `AddrPort`.
// It doesn't do any name resolution: both the address and the port
// must be numeric.
export function parse_addr_port(s: string) -> (AddrPort, Error) {
    let mutable ipp = AddrPort {}
    let (ip, port, v6, mutable err) = split_addr_port(s)
    if err != nil {
        return (ipp, err)
    }
    let (port16, _re_0_1) = strconv::parse_uint(port, 10, 16)
    err = _re_0_1
    if err != nil {
        return (ipp, errors::new("invalid port " + strconv::quote(port) + " parsing " + strconv::quote(s)))
    }
    ipp.port_field = port16 as uint16
    (ipp.ip, err) = parse_addr(ip)
    if err != nil {
        return (AddrPort {}, err)
    }
    if v6 and ipp.ip.is4() {
        return (AddrPort {}, errors::new("invalid ip:port " + strconv::quote(s) + ", square brackets can only be used with IPv6 addresses"))
    } else if not v6 and ipp.ip.is6() {
        return (AddrPort {}, errors::new("invalid ip:port " + strconv::quote(s) + ", IPv6 addresses must be surrounded by square brackets"))
    }
    return (ipp, nil)
}

// must_parse_addr_port calls [ParseAddrPort](s) and panics on error.
// It is intended for use in tests with hard-coded strings.
export function must_parse_addr_port(s: string) -> AddrPort {
    let (ip, err) = parse_addr_port(s)
    if err != nil {
        panic(err)
    }
    return ip
}

// AddrPort.is_valid reports whether p.Addr() is valid.
// All ports are valid, including zero.
export function (p: AddrPort).is_valid() -> boolean {
    return p.ip.is_valid()
}

// AddrPort.compare returns an integer comparing two AddrPorts.
// The result will be 0 if p == p2, -1 if p < p2, and +1 if p > p2.
// AddrPorts sort first by IP address, then port.
export function (p: AddrPort).compare(p2: AddrPort) -> integer {
    {
        let c = p.addr().compare(p2.addr())
        if c != 0 {
            return c
        }
    }
    return cmp::compare(p.port(), p2.port())
}

export function (p: AddrPort).string() -> string {
    let mutable b: [byte] = nil
    when p.ip.z is {
        z0_inner => {
            return "invalid AddrPort"
        }
        z4_inner => {
            const MAX = "255.255.255.255:65535".length()
            b = ([byte])::with_capacity(MAX)
            b = p.ip.append_to4(b)
        }
        _ => {
            if p.ip.is4_in6() {
                const MAX = "[::ffff:255.255.255.255%enp5s0]:65535".length()
                b = ([byte])::with_capacity(MAX)
                b = b.appending('[')
                b = p.ip.append_to4_in6(b)
            } else {
                const MAX = "[ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff%enp5s0]:65535".length()
                b = ([byte])::with_capacity(MAX)
                b = b.appending('[')
                b = p.ip.append_to6(b)
            }
            b = b.appending(']')
        }
    }
    b = b.appending(':')
    b = strconv::append_uint(b, p.port_field as uint64, 10)
    return b as string
}

// AddrPort.append_to appends a text encoding of p,
// as generated by `AddrPort.marshal_text`,
// to b and returns the extended buffer.
export function (p: AddrPort).append_to(mutable b: [byte]) -> [byte] {
    when p.ip.z is {
        z0_inner => {
            return b
        }
        z4_inner => {
            b = p.ip.append_to4(b)
        }
        _ => {
            b = b.appending('[')
            if p.ip.is4_in6() {
                b = p.ip.append_to4_in6(b)
            } else {
                b = p.ip.append_to6(b)
            }
            b = b.appending(']')
        }
    }
    b = b.appending(':')
    b = strconv::append_uint(b, p.port_field as uint64, 10)
    return b
}

// AddrPort.append_text implements the [encoding.TextAppender] interface.
// The encoding is the same as returned by `AddrPort.append_to`.
export function (p: AddrPort).append_text(b: [byte]) -> ([byte], Error) {
    return (p.append_to(b), nil)
}

// AddrPort.marshal_text implements the [encoding.TextMarshaler] interface.
// The encoding is the same as returned by `AddrPort.string`, with one exception:
// If p.Addr() is the zero `Addr`, the encoding is the empty string.
export function (p: AddrPort).marshal_text() -> ([byte], Error) {
    let mutable buf = ([byte])::with_length(0)
    when p.ip.z is {
        z0_inner => {
        }
        z4_inner => {
            const MAX_CAP = "255.255.255.255:65535".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
        _ => {
            const MAX_CAP = "[ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff%enp5s0]:65535".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
    }
    return p.append_text(buf)
}

// AddrPort.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The `AddrPort` is expected in a form generated by `AddrPort.marshal_text` or
// accepted by `parse_addr_port`.
export function (mutable p: &AddrPort).unmarshal_text(text: [byte]) -> Error {
    if text.length() == 0 {
        *p = AddrPort {}
        return nil
    }
    let mutable err: Error = nil
    (*p, err) = parse_addr_port(text as string)
    return err
}

// AddrPort.append_binary implements the [encoding.BinaryAppender] interface.
// It returns `Addr.append_binary` with an additional two bytes appended
// containing the port in little-endian.
export function (p: AddrPort).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let (_re_1_0, err) = p.addr().append_binary(b)
    b = _re_1_0
    if err != nil {
        return (nil, err)
    }
    return (byteorder::le_append_uint16(b, p.port()), nil)
}

// AddrPort.marshal_binary implements the [encoding.BinaryMarshaler] interface.
// It returns `Addr.marshal_binary` with an additional two bytes appended
// containing the port in little-endian.
export function (p: AddrPort).marshal_binary() -> ([byte], Error) {
    return p.append_binary(([byte])::with_capacity(p.addr().marshal_binary_size() + 2))
}

// AddrPort.unmarshal_binary implements the [encoding.BinaryUnmarshaler] interface.
// It expects data in the form generated by `AddrPort.marshal_binary`.
export function (mutable p: &AddrPort).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < 2 {
        return errors::new("unexpected slice size")
    }
    let mutable addr = Addr {}
    let err = addr.unmarshal_binary(b[..<b.length() - 2])
    if err != nil {
        return err
    }
    *p = addr_port_from(addr, byteorder::le_uint16(b[b.length() - 2..]))
    return nil
}

// Prefix is an IP address prefix (CIDR) representing an IP network.
// The first [Prefix.Bits]() of [Addr]() are specified. The remaining bits match any address.
// The range of Bits() is [0,32] for IPv4 or [0,128] for IPv6.
export struct Prefix {
    ip: Addr,
    bits_plus_one: uint8,
}

// prefix_from returns a `Prefix` with the provided IP address and bit
// prefix length.
// It does not allocate. Unlike `Addr.prefix`, `prefix_from` does not mask
// off the host bits of ip.
// If bits is less than zero or greater than ip.BitLen, `Prefix.bits`
// will return an invalid value -1.
export function prefix_from(ip: Addr, bits: integer) -> Prefix {
    let mutable bits_plus_one: uint8 = 0
    if not ip.is_zero_inner() and bits >= 0 and bits <= ip.bit_len() {
        bits_plus_one = (bits as uint8) + 1
    }
    return Prefix { ip: ip.without_zone(), bits_plus_one: bits_plus_one }
}

// Prefix.addr returns p's IP address.
export function (p: Prefix).addr() -> Addr {
    return p.ip
}

// Prefix.bits returns p's prefix length.
// It reports -1 if invalid.
export function (p: Prefix).bits() -> integer {
    return (p.bits_plus_one as integer) - 1
}

// Prefix.is_valid reports whether p.Bits() has a valid range for p.Addr().
// If p.Addr() is the zero `Addr`, IsValid returns false.
// Note that if p is the zero `Prefix`, then p.IsValid() == false.
export function (p: Prefix).is_valid() -> boolean {
    return p.bits_plus_one > 0
}

function (p: Prefix).is_zero_inner() -> boolean {
    return p == Prefix {}
}

// Prefix.is_single_ip reports whether p contains exactly one IP.
export function (p: Prefix).is_single_ip() -> boolean {
    return p.is_valid() and p.bits() == p.ip.bit_len()
}

// Prefix.compare returns an integer comparing two prefixes.
// The result will be 0 if p == p2, -1 if p < p2, and +1 if p > p2.
// Prefixes sort first by validity (invalid before valid), then
// address family (IPv4 before IPv6), then masked prefix address, then
// prefix length, then unmasked address.
export function (p: Prefix).compare(p2: Prefix) -> integer {
    {
        let c = p.masked().addr().compare(p2.masked().addr())
        if c != 0 {
            return c
        }
    }
    {
        let c = cmp::compare(p.bits(), p2.bits())
        if c != 0 {
            return c
        }
    }
    return p.addr().compare(p2.addr())
}

struct ParsePrefixError {
    in: string,
    msg: string,
}

export function (err: ParsePrefixError).error() -> string {
    return "netip.ParsePrefix(" + strconv::quote(err.in) + "): " + err.msg
}

// parse_prefix parses s as an IP address prefix.
// The string can be in the form "192.168.1.0/24" or "2001:db8::/32",
// the CIDR notation defined in RFC 4632 and RFC 4291.
// IPv6 zones are not permitted in prefixes, and an error will be returned if a
// zone is present.
// Note that masked address bits are not zeroed. Use Masked for that.
export function parse_prefix(s: string) -> (Prefix, Error) {
    let i = bytealg::last_index_byte_string(s, '/')
    if i < 0 {
        return (Prefix {}, ParsePrefixError { in: s, msg: "no '/'" })
    }
    let (ip, mutable err) = parse_addr(s[..<i])
    if err != nil {
        return (Prefix {}, ParsePrefixError { in: s, msg: err.error() })
    }
    if ip.is6() and ip.z != z6noz_inner {
        return (Prefix {}, ParsePrefixError { in: s, msg: "IPv6 zones cannot be present in a prefix" })
    }
    let bits_str = s[i + 1..]
    if bits_str.length() > 1 and (bits_str[0] < '1' or bits_str[0] > '9') {
        return (Prefix {}, ParsePrefixError { in: s, msg: "bad bits after slash: " + strconv::quote(bits_str) })
    }
    let (bits, _re_2_1) = strconv::atoi(bits_str)
    err = _re_2_1
    if err != nil {
        return (Prefix {}, ParsePrefixError { in: s, msg: "bad bits after slash: " + strconv::quote(bits_str) })
    }
    let mutable max_bits = 32
    if ip.is6() {
        max_bits = 128
    }
    if bits < 0 or bits > max_bits {
        return (Prefix {}, ParsePrefixError { in: s, msg: "prefix length out of range" })
    }
    return (prefix_from(ip, bits), nil)
}

// must_parse_prefix calls [ParsePrefix](s) and panics on error.
// It is intended for use in tests with hard-coded strings.
export function must_parse_prefix(s: string) -> Prefix {
    let (ip, err) = parse_prefix(s)
    if err != nil {
        panic(err)
    }
    return ip
}

// Prefix.masked returns p in its canonical form, with all but the high
// p.Bits() bits of p.Addr() masked off.
// If p is zero or otherwise invalid, Masked returns the zero `Prefix`.
export function (p: Prefix).masked() -> Prefix {
    let (m, _) = p.ip.prefix(p.bits())
    return m
}

// Prefix.contains reports whether the network p includes ip.
// An IPv4 address will not match an IPv6 prefix.
// An IPv4-mapped IPv6 address will not match an IPv4 prefix.
// A zero-value IP will not match any prefix.
// If ip has an IPv6 zone, Contains returns false,
// because Prefixes strip zones.
export function (p: Prefix).contains(ip: Addr) -> boolean {
    if not p.is_valid() or ip.has_zone() {
        return false
    }
    {
        let f1 = p.ip.bit_len()
        let f2 = ip.bit_len()
        if f1 == 0 or f2 == 0 or f1 != f2 {
            return false
        }
    }
    if ip.is4() {
        return ((ip.addr.lo ^ p.ip.addr.lo) >> ((32 - p.bits()) & 63)) as uint32 == 0
    } else {
        return ip.addr.xor(p.ip.addr).and(mask6(p.bits())).is_zero()
    }
}

// Prefix.overlaps reports whether p and o contain any IP addresses in common.
// If p and o are of different address families or either have a zero
// IP, it reports false. Like the Contains method, a prefix with an
// IPv4-mapped IPv6 address is still treated as an IPv6 mask.
export function (mutable p: Prefix).overlaps(mutable o: Prefix) -> boolean {
    if not p.is_valid() or not o.is_valid() {
        return false
    }
    if p == o {
        return true
    }
    if p.ip.is4() != o.ip.is4() {
        return false
    }
    let mutable min_bits: integer = 0
    {
        let pb = p.bits()
        let ob = o.bits()
        if pb < ob {
            min_bits = pb
        } else {
            min_bits = ob
        }
    }
    if min_bits == 0 {
        return true
    }
    let mutable err: Error = nil
    {
        (p, err) = p.ip.prefix(min_bits)
        if err != nil {
            return false
        }
    }
    {
        (o, err) = o.ip.prefix(min_bits)
        if err != nil {
            return false
        }
    }
    return p.ip == o.ip
}

// Prefix.append_to appends a text encoding of p,
// as generated by `Prefix.marshal_text`,
// to b and returns the extended buffer.
export function (p: Prefix).append_to(mutable b: [byte]) -> [byte] {
    if p.is_zero_inner() {
        return b
    }
    if not p.is_valid() {
        return b.extend("invalid Prefix")
    }
    if p.ip.z == z4_inner {
        b = p.ip.append_to4(b)
    } else {
        if p.ip.is4_in6() {
            b = b.extend("::ffff:")
            b = p.ip.unmap().append_to4(b)
        } else {
            b = p.ip.append_to6(b)
        }
    }
    b = b.appending('/')
    b = append_decimal(b, p.bits() as uint8)
    return b
}

// Prefix.append_text implements the [encoding.TextAppender] interface.
// It is the same as `Prefix.append_to`.
export function (p: Prefix).append_text(b: [byte]) -> ([byte], Error) {
    return (p.append_to(b), nil)
}

// Prefix.marshal_text implements the [encoding.TextMarshaler] interface.
// The encoding is the same as returned by `Prefix.string`, with one exception:
// If p is the zero `Prefix`, the encoding is the empty string.
export function (p: Prefix).marshal_text() -> ([byte], Error) {
    let mutable buf = ([byte])::with_length(0)
    when p.ip.z is {
        z0_inner => {
        }
        z4_inner => {
            const MAX_CAP = "255.255.255.255/32".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
        _ => {
            const MAX_CAP = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff%enp5s0/128".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
    }
    return p.append_text(buf)
}

// Prefix.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The IP address is expected in a form accepted by `parse_prefix`
// or generated by `Prefix.marshal_text`.
export function (mutable p: &Prefix).unmarshal_text(text: [byte]) -> Error {
    if text.length() == 0 {
        *p = Prefix {}
        return nil
    }
    let mutable err: Error = nil
    (*p, err) = parse_prefix(text as string)
    return err
}

// Prefix.append_binary implements the [encoding.BinaryAppender] interface.
// It returns `Addr.append_binary` with an additional byte appended
// containing the prefix bits.
export function (p: Prefix).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let (_re_3_0, err) = p.addr().without_zone().append_binary(b)
    b = _re_3_0
    if err != nil {
        return (nil, err)
    }
    return (b.appending(p.bits() as uint8), nil)
}

// Prefix.marshal_binary implements the [encoding.BinaryMarshaler] interface.
// It returns `Addr.marshal_binary` with an additional byte appended
// containing the prefix bits.
export function (p: Prefix).marshal_binary() -> ([byte], Error) {
    return p.append_binary(([byte])::with_capacity(p.addr().without_zone().marshal_binary_size() + 1))
}

// Prefix.unmarshal_binary implements the [encoding.BinaryUnmarshaler] interface.
// It expects data in the form generated by `Prefix.marshal_binary`.
export function (mutable p: &Prefix).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < 1 {
        return errors::new("unexpected slice size")
    }
    let mutable addr = Addr {}
    let err = addr.unmarshal_binary(b[..<b.length() - 1])
    if err != nil {
        return err
    }
    *p = prefix_from(addr, b[b.length() - 1] as integer)
    return nil
}

// Prefix.string returns the CIDR notation of p: "<ip>/<bits>".
export function (p: Prefix).string() -> string {
    if not p.is_valid() {
        return "invalid Prefix"
    }
    let mutable b: [byte] = nil
    when {
        p.ip.z == z4_inner => {
            const MAX_CAP = "255.255.255.255/32".length()
            b = ([byte])::with_capacity(MAX_CAP)
            b = p.ip.append_to4(b)
        }
        p.ip.is4_in6() => {
            const MAX_CAP = "::ffff:255.255.255.255/32".length()
            b = ([byte])::with_capacity(MAX_CAP)
            b = b.extend("::ffff:")
            b = p.ip.unmap().append_to4(b)
        }
        _ => {
            const MAX_CAP = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff/128".length()
            b = ([byte])::with_capacity(MAX_CAP)
            b = p.ip.append_to6(b)
        }
    }
    b = b.appending('/')
    b = append_decimal(b, p.bits() as uint8)
    return b as string
}
