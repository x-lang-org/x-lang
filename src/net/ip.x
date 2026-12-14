// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// IP address manipulations
//
// IPv4 addresses are 4 bytes; IPv6 addresses are 16 bytes.
// An IPv4 address can be converted to an IPv6 address by
// adding a canonical prefix (10 zeros, 2 0xFFs).
// This library accepts either size of byte slice but always
// returns 16-byte addresses.

// Translated from go1.27.5 src/net/ip.go
module net

import internal.bytealg
import internal.strconv
import internal.stringslite
import net.netip

export const I_PV4LEN = 4

export const I_PV6LEN = 16

// An IP is a single IP address, a slice of bytes.
// Functions in this package accept either 4-byte (IPv4)
// or 16-byte (IPv6) slices as input.
// Note that in this documentation, referring to an
// IP address as an IPv4 address or an IPv6 address
// is a semantic property of the address, not just the
// length of the byte slice: a 16-byte slice can still
// be an IPv4 address.
export type IP = [byte]

// An IPMask is a bitmask that can be used to manipulate
// IP addresses for IP addressing and routing.
// See type `IPNet` and func `parse_cidr` for details.
export type IPMask = [byte]

// An IPNet represents an IP network.
export struct IPNet {
    export ip: IP,
    export mask: IPMask,
}

// i_pv4 returns the IP address (in 16-byte form) of the
// IPv4 address a.b.c.d.
export function i_pv4(a: byte, b: byte, c: byte, d: byte) -> IP {
    let mutable p = IP::with_length(I_PV6LEN)
    p.copy_from(v4_in_v6_prefix)
    p[12] = a
    p[13] = b
    p[14] = c
    p[15] = d
    return p
}

let v4_in_v6_prefix: [byte] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff]

// i_pv4_mask returns the IP mask (in 4-byte form) of the
// IPv4 mask a.b.c.d.
export function i_pv4_mask(a: byte, b: byte, c: byte, d: byte) -> IPMask {
    let mutable p = IPMask::with_length(I_PV4LEN)
    p[0] = a
    p[1] = b
    p[2] = c
    p[3] = d
    return p
}

// cidr_mask returns an `IPMask` consisting of 'ones' 1 bits
// followed by 0s up to a total length of 'bits' bits.
// For a mask of this form, CIDRMask is the inverse of `IPMask.size`.
export function cidr_mask(ones: integer, bits: integer) -> IPMask {
    if bits != 8 * I_PV4LEN and bits != 8 * I_PV6LEN {
        return nil
    }
    if ones < 0 or ones > bits {
        return nil
    }
    let l = bits / 8
    let mutable m = IPMask::with_length(l)
    let mutable n = ones as uint
    {
        let mutable i = 0
        while i < l {
            if n >= 8 {
                m[i] = 0xff
                n -= 8
                i += 1
                continue
            }
            m[i] = ~((0xff >> n) as byte)
            n = 0
            i += 1
        }
    }
    return m
}

export let i_pv4bcast = i_pv4(255, 255, 255, 255)

export let i_pv4allsys = i_pv4(224, 0, 0, 1)

export let i_pv4allrouter = i_pv4(224, 0, 0, 2)

export let i_pv4zero = i_pv4(0, 0, 0, 0)

export let i_pv6zero: IP = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

export let i_pv6unspecified: IP = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]

export let i_pv6loopback: IP = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]

export let i_pv6interfacelocalallnodes: IP = [0xff, 0x01, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01]

export let i_pv6linklocalallnodes: IP = [0xff, 0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x01]

export let i_pv6linklocalallrouters: IP = [0xff, 0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0x02]

// IP.is_unspecified reports whether ip is an unspecified address, either
// the IPv4 address "0.0.0.0" or the IPv6 address "::".
export function (ip: IP).is_unspecified() -> boolean {
    return ip.equal(i_pv4zero) or ip.equal(i_pv6unspecified)
}

// IP.is_loopback reports whether ip is a loopback address.
export function (ip: IP).is_loopback() -> boolean {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return ip4[0] == 127
        }
    }
    return ip.equal(i_pv6loopback)
}

// IP.is_private reports whether ip is a private address, according to
// RFC 1918 (IPv4 addresses) and RFC 4193 (IPv6 addresses).
// That is, it reports whether ip is in 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, or fc00::/7.
// IsPrivate does not describe a security property of addresses,
// and should not be used for access control.
export function (ip: IP).is_private() -> boolean {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return ip4[0] == 10 or (ip4[0] == 172 and ip4[1] & 0xf0 == 16) or (ip4[0] == 192 and ip4[1] == 168)
        }
    }
    return ip.length() == I_PV6LEN and ip[0] & 0xfe == 0xfc
}

// IP.is_multicast reports whether ip is a multicast address.
export function (ip: IP).is_multicast() -> boolean {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return ip4[0] & 0xf0 == 0xe0
        }
    }
    return ip.length() == I_PV6LEN and ip[0] == 0xff
}

// IP.is_interface_local_multicast reports whether ip is
// an interface-local multicast address.
export function (ip: IP).is_interface_local_multicast() -> boolean {
    return ip.length() == I_PV6LEN and ip[0] == 0xff and ip[1] & 0x0f == 0x01
}

// IP.is_link_local_multicast reports whether ip is a link-local
// multicast address.
export function (ip: IP).is_link_local_multicast() -> boolean {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return ip4[0] == 224 and ip4[1] == 0 and ip4[2] == 0
        }
    }
    return ip.length() == I_PV6LEN and ip[0] == 0xff and ip[1] & 0x0f == 0x02
}

// IP.is_link_local_unicast reports whether ip is a link-local
// unicast address.
export function (ip: IP).is_link_local_unicast() -> boolean {
    {
        let ip4 = ip.to4()
        if ip4 != nil {
            return ip4[0] == 169 and ip4[1] == 254
        }
    }
    return ip.length() == I_PV6LEN and ip[0] == 0xfe and ip[1] & 0xc0 == 0x80
}

// IP.is_global_unicast reports whether ip is a global unicast
// address.
// The identification of global unicast addresses uses address type
// identification as defined in RFC 1122, RFC 4632 and RFC 4291 with
// the exception of IPv4 directed broadcast addresses.
// It returns true even if ip is in IPv4 private address space or
// local IPv6 unicast address space.
export function (ip: IP).is_global_unicast() -> boolean {
    return (ip.length() == I_PV4LEN or ip.length() == I_PV6LEN) and not ip.equal(i_pv4bcast) and not ip.is_unspecified() and not ip.is_loopback() and not ip.is_multicast() and not ip.is_link_local_unicast()
}

// Is p all zeros?
function is_zeros(p: IP) -> boolean {
    {
        let mutable i = 0
        while i < p.length() {
            if p[i] != 0 {
                return false
            }
            i += 1
        }
    }
    return true
}

// IP.to4 converts the IPv4 address ip to a 4-byte representation.
// If ip is not an IPv4 address, To4 returns nil.
export function (ip: IP).to4() -> IP {
    if ip.length() == I_PV4LEN {
        return ip
    }
    if ip.length() == I_PV6LEN and is_zeros(ip[0..<10]) and ip[10] == 0xff and ip[11] == 0xff {
        return ip[12..<16]
    }
    return nil
}

// IP.to16 converts the IP address ip to a 16-byte representation.
// If ip is not an IP address (it is the wrong length), To16 returns nil.
export function (ip: IP).to16() -> IP {
    if ip.length() == I_PV4LEN {
        return i_pv4(ip[0], ip[1], ip[2], ip[3])
    }
    if ip.length() == I_PV6LEN {
        return ip
    }
    return nil
}

let class_a_mask = i_pv4_mask(0xff, 0, 0, 0)

let class_b_mask = i_pv4_mask(0xff, 0xff, 0, 0)

let class_c_mask = i_pv4_mask(0xff, 0xff, 0xff, 0)

// IP.default_mask returns the default IP mask for the IP address ip.
// Only IPv4 addresses have default masks; DefaultMask returns
// nil if ip is not a valid IPv4 address.
export function (mutable ip: IP).default_mask() -> IPMask {
    {
        ip = ip.to4()
        if ip == nil {
            return nil
        }
    }
    when {
        ip[0] < 0x80 => {
            return class_a_mask
        }
        ip[0] < 0xC0 => {
            return class_b_mask
        }
        _ => {
            return class_c_mask
        }
    }
}

function all_ff(b: [byte]) -> boolean {
    for c in b {
        if c != 0xff {
            return false
        }
    }
    return true
}

// IP.mask returns the result of masking the IP address ip with mask.
export function (mutable ip: IP).mask(mutable mask: IPMask) -> IP {
    if mask.length() == I_PV6LEN and ip.length() == I_PV4LEN and all_ff(mask[..<12]) {
        mask = mask[12..]
    }
    if mask.length() == I_PV4LEN and ip.length() == I_PV6LEN and bytealg::equal(ip[..<12], v4_in_v6_prefix) {
        ip = ip[12..]
    }
    let n = ip.length()
    if n != mask.length() {
        return nil
    }
    let mutable out = IP::with_length(n)
    {
        let mutable i = 0
        while i < n {
            out[i] = ip[i] & mask[i]
            i += 1
        }
    }
    return out
}

// IP.string returns the string form of the IP address ip.
// It returns one of 4 forms:
// - "<nil>", if ip has length 0
// - dotted decimal ("192.0.2.1"), if ip is an IPv4 or IP4-mapped IPv6 address
// - IPv6 conforming to RFC 5952 ("2001:db8::1"), if ip is a valid IPv6 address
// - the hexadecimal form of ip, without punctuation, if no other cases apply
export function (ip: IP).string() -> string {
    if ip.length() == 0 {
        return "<nil>"
    }
    if ip.length() != I_PV4LEN and ip.length() != I_PV6LEN {
        return "?" + hex_string(ip)
    }
    let mutable buf: [byte] = nil
    when ip.length() is {
        I_PV4LEN => {
            const MAX_CAP = "255.255.255.255".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
        I_PV6LEN => {
            const MAX_CAP = "ffff:ffff:ffff:ffff:ffff:ffff:ffff:ffff".length()
            buf = ([byte])::with_capacity(MAX_CAP)
        }
    }
    buf = ip.append_to(buf)
    return buf as string
}

function hex_string(b: [byte]) -> string {
    let mutable s = ([byte])::with_length(b.length() * 2)
    for (i, tn) in b {
        (s[i * 2], s[i * 2 + 1]) = (HEX_DIGIT[tn >> 4], HEX_DIGIT[tn & 0xf])
    }
    return s as string
}

// ip_empty_string is like ip.String except that it returns
// an empty string when ip is unset.
function ip_empty_string(ip: IP) -> string {
    if ip.length() == 0 {
        return ""
    }
    return ip.string()
}

// IP.append_to appends the string representation of ip to b and returns the expanded b
// If ip.length() != IPv4len or IPv6len, it appends nothing.
function (mutable ip: IP).append_to(b: [byte]) -> [byte] {
    {
        let p4 = ip.to4()
        if p4.length() == I_PV4LEN {
            ip = p4
        }
    }
    let (addr, _) = netip::addr_from_slice(ip)
    return addr.append_to(b)
}

// IP.append_text implements the [encoding.TextAppender] interface.
// The encoding is the same as returned by `IP.string`, with one exception:
// When ip.length() is zero, it appends nothing.
export function (ip: IP).append_text(b: [byte]) -> ([byte], Error) {
    if ip.length() == 0 {
        return (b, nil)
    }
    if ip.length() != I_PV4LEN and ip.length() != I_PV6LEN {
        return (b, &AddrError { err: "invalid IP address", addr: hex_string(ip) })
    }
    return (ip.append_to(b), nil)
}

// IP.marshal_text implements the [encoding.TextMarshaler] interface.
// The encoding is the same as returned by `IP.string`, with one exception:
// When ip.length() is zero, it returns an empty slice.
export function (ip: IP).marshal_text() -> ([byte], Error) {
    let (b, err) = ip.append_text(([byte])::with_capacity(24))
    if err != nil {
        return (nil, err)
    }
    return (b, nil)
}

// IP.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The IP address is expected in a form accepted by `parse_ip`.
export function (mutable ip: &IP).unmarshal_text(text: [byte]) -> Error {
    if text.length() == 0 {
        *ip = nil
        return nil
    }
    let s = text as string
    let x = parse_ip(s)
    if x == nil {
        return &ParseError { type: "IP address", text: s }
    }
    *ip = x
    return nil
}

// IP.equal reports whether ip and x are the same IP address.
// An IPv4 address and that same address in IPv6 form are
// considered to be equal.
export function (ip: IP).equal(x: IP) -> boolean {
    if ip.length() == x.length() {
        return bytealg::equal(ip, x)
    }
    if ip.length() == I_PV4LEN and x.length() == I_PV6LEN {
        return bytealg::equal(x[0..<12], v4_in_v6_prefix) and bytealg::equal(ip, x[12..])
    }
    if ip.length() == I_PV6LEN and x.length() == I_PV4LEN {
        return bytealg::equal(ip[0..<12], v4_in_v6_prefix) and bytealg::equal(ip[12..], x)
    }
    return false
}

function (ip: IP).match_addr_family(x: IP) -> boolean {
    return (ip.to4() != nil and x.to4() != nil) or (ip.to16() != nil and ip.to4() == nil and x.to16() != nil and x.to4() == nil)
}

// If mask is a sequence of 1 bits followed by 0 bits,
// return the number of 1 bits.
function simple_mask_length(mask: IPMask) -> integer {
    let mutable n: integer = 0
    for (i, v) in mask {
        if v == 0xff {
            n += 8
            continue
        }
        while v & 0x80 != 0 {
            n += 1
            v <<= 1
        }
        if v != 0 {
            return -1
        }
        {
            i += 1
            while i < mask.length() {
                if mask[i] != 0 {
                    return -1
                }
                i += 1
            }
        }
        break
    }
    return n
}

// IPMask.size returns the number of leading ones and total bits in the mask.
// If the mask is not in the canonical form--ones followed by zeros--then
// Size returns 0, 0.
export function (m: IPMask).size() -> (integer, integer) {
    let mutable ones: integer = 0
    let mutable bits: integer = 0
    (ones, bits) = (simple_mask_length(m), m.length() * 8)
    if ones == -1 {
        return (0, 0)
    }
    return (ones, bits)
}

// IPMask.string returns the hexadecimal form of m, with no punctuation.
export function (m: IPMask).string() -> string {
    if m.length() == 0 {
        return "<nil>"
    }
    return hex_string(m)
}

function network_number_and_mask(n: &IPNet) -> (IP, IPMask) {
    let mutable ip: IP = nil
    let mutable m: IPMask = nil
    {
        ip = n.ip.to4()
        if ip == nil {
            ip = n.ip
            if ip.length() != I_PV6LEN {
                return (nil, nil)
            }
        }
    }
    m = n.mask
    when m.length() is {
        I_PV4LEN => {
            if ip.length() != I_PV4LEN {
                return (nil, nil)
            }
        }
        I_PV6LEN => {
            if ip.length() == I_PV4LEN {
                m = m[12..]
            }
        }
        _ => {
            return (nil, nil)
        }
    }
    return (ip, m)
}

// IPNet.contains reports whether the network includes ip.
export function (n: &IPNet).contains(mutable ip: IP) -> boolean {
    let (nn, m) = network_number_and_mask(n)
    {
        let x = ip.to4()
        if x != nil {
            ip = x
        }
    }
    let l = ip.length()
    if l != nn.length() {
        return false
    }
    {
        let mutable i = 0
        while i < l {
            if nn[i] & m[i] != ip[i] & m[i] {
                return false
            }
            i += 1
        }
    }
    return true
}

// IPNet.network returns the address's network name, "ip+net".
export function (n: &IPNet).network() -> string {
    return "ip+net"
}

// IPNet.string returns the CIDR notation of n like "192.0.2.0/24"
// or "2001:db8::/48" as defined in RFC 4632 and RFC 4291.
// If the mask is not in the canonical form, it returns the
// string which consists of an IP address, followed by a slash
// character and a mask expressed as hexadecimal form with no
// punctuation like "198.51.100.0/c000ff00".
export function (n: &IPNet).string() -> string {
    if n == nil {
        return "<nil>"
    }
    let (nn, m) = network_number_and_mask(n)
    if nn == nil or m == nil {
        return "<nil>"
    }
    let l = simple_mask_length(m)
    if l == -1 {
        return nn.string() + "/" + m.string()
    }
    return nn.string() + "/" + strconv::itoa(l)
}

// parse_ip parses s as an IP address, returning the result.
// The string s can be in IPv4 dotted decimal ("192.0.2.1"), IPv6
// ("2001:db8::68"), or IPv4-mapped IPv6 ("::ffff:192.0.2.1") form.
// If s is not a valid textual representation of an IP address,
// ParseIP returns nil. The returned address is always 16 bytes,
// IPv4 addresses are returned in IPv4-mapped IPv6 form.
export function parse_ip(s: string) -> IP {
    {
        let (addr, valid) = parse_ip_inner(s)
        if valid {
            return addr[..] as IP
        }
    }
    return nil
}

function parse_ip_inner(s: string) -> ([byte; 16], boolean) {
    let (ip, err) = netip::parse_addr(s)
    if err != nil or ip.zone() != "" {
        return (([byte; 16])::zero(), false)
    }
    return (ip.as16(), true)
}

// parse_cidr parses s as a CIDR notation IP address and prefix length,
// like "192.0.2.0/24" or "2001:db8::/32", as defined in
// RFC 4632 and RFC 4291.
// It returns the IP address and the network implied by the IP and
// prefix length.
// For example, ParseCIDR("192.0.2.1/24") returns the IP address
// 192.0.2.1 and the network 192.0.2.0/24.
export function parse_cidr(s: string) -> (IP, &IPNet, Error) {
    let (addr, mask, found) = stringslite::cut(s, "/")
    if not found {
        return (nil, nil, &ParseError { type: "CIDR address", text: s })
    }
    let (ip_addr, err) = netip::parse_addr(addr)
    if err != nil or ip_addr.zone() != "" {
        return (nil, nil, &ParseError { type: "CIDR address", text: s })
    }
    let (n, i, ok) = dtoi(mask)
    if not ok or i != mask.length() or n < 0 or n > ip_addr.bit_len() {
        return (nil, nil, &ParseError { type: "CIDR address", text: s })
    }
    let m = cidr_mask(n, ip_addr.bit_len())
    let addr16 = ip_addr.as16()
    return (addr16[..] as IP, &IPNet { ip: (addr16[..] as IP).mask(m), mask: m }, nil)
}

function copy_ip(x: IP) -> IP {
    let y = IP::with_length(x.length())
    y.copy_from(x)
    return y
}
