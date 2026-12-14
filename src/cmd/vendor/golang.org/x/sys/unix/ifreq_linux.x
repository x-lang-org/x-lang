// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/ifreq_linux.go
module unix

import unsafe

// An Ifreq is a type-safe wrapper around the raw ifreq struct. An Ifreq
// contains an interface name and a union of arbitrary data which can be
// accessed using the Ifreq's methods. To create an Ifreq, use the NewIfreq
// function.
// Use the Name method to access the stored interface name. The union data
// fields can be get and set using the following methods:
// - Uint16/SetUint16: flags
// - Uint32/SetUint32: ifindex, metric, mtu
export struct Ifreq {
    raw: Ifreq_inner,
}

//go:linkname new_ifreq golang.org/x/sys/unix.NewIfreq
// new_ifreq creates an Ifreq with the input network interface name after
// validating the name does not exceed IFNAMSIZ-1 (trailing NULL required)
// bytes.
export function new_ifreq(name: string) -> (&Ifreq, Error) {
    if name.length() >= IFNAMSIZ {
        return (nil, EINVAL)
    }
    let ifr = Ifreq_inner {}
    ifr.ifrn[..].copy_from(name)
    return (&Ifreq { raw: ifr }, nil)
}

// Ifreq.name returns the interface name associated with the Ifreq.
export function (ifr: &Ifreq).name() -> string {
    return byte_slice_to_string(ifr.raw.ifrn[..])
}

// Ifreq.inet4_addr returns the Ifreq union data from an embedded sockaddr as a C
// in_addr/Go [byte] (4-byte IPv4 address) value. If the sockaddr family is not
// AF_INET, an error is returned.
export function (mutable ifr: &Ifreq).inet4_addr() -> ([byte], Error) {
    let raw = *((&ifr.raw.ifru[..<SIZEOF_SOCKADDR_INET4][0]) as unsafe::Pointer as &RawSockaddrInet4)
    if raw.family != AF_INET {
        return (nil, EINVAL)
    }
    return (raw.addr[..], nil)
}

// Ifreq.set_inet4_addr sets a C in_addr/Go [byte] (4-byte IPv4 address) value in an
// embedded sockaddr within the Ifreq's union data. v must be 4 bytes in length
// or an error will be returned.
export function (mutable ifr: &Ifreq).set_inet4_addr(v: [byte]) -> Error {
    if v.length() != 4 {
        return EINVAL
    }
    let addr: [byte; 4] = ([byte; 4])::zero()
    addr[..].copy_from(v)
    ifr.clear()
    *((&ifr.raw.ifru[..<SIZEOF_SOCKADDR_INET4][0]) as unsafe::Pointer as &RawSockaddrInet4) = RawSockaddrInet4 { family: AF_INET, addr: addr }
    return nil
}

// Ifreq.uint16 returns the Ifreq union data as a C short/Go uint16 value.
export function (mutable ifr: &Ifreq).uint16() -> uint16 {
    return *((&ifr.raw.ifru[..<2][0]) as unsafe::Pointer as &uint16)
}

// Ifreq.set_uint16 sets a C short/Go uint16 value as the Ifreq's union data.
export function (mutable ifr: &Ifreq).set_uint16(v: uint16) {
    ifr.clear()
    *((&ifr.raw.ifru[..<2][0]) as unsafe::Pointer as &uint16) = v
}

// Ifreq.uint32 returns the Ifreq union data as a C int/Go uint32 value.
export function (mutable ifr: &Ifreq).uint32() -> uint32 {
    return *((&ifr.raw.ifru[..<4][0]) as unsafe::Pointer as &uint32)
}

// Ifreq.set_uint32 sets a C int/Go uint32 value as the Ifreq's union data.
export function (mutable ifr: &Ifreq).set_uint32(v: uint32) {
    ifr.clear()
    *((&ifr.raw.ifru[..<4][0]) as unsafe::Pointer as &uint32) = v
}

// Ifreq.clear zeroes the ifreq's union field to prevent trailing garbage data from
// being sent to the kernel if an ifreq is reused.
function (ifr: &Ifreq).clear() {
    ifr.raw.ifru[..].clear()
}

// An ifreqData is an Ifreq which carries pointer data. To produce an ifreqData,
// use the Ifreq.withData method.
struct IfreqData {
    name: [byte; IFNAMSIZ],
    data: unsafe::Pointer,
    _pad0: [byte; Ifreq_inner {}.ifru.length() - SIZEOF_PTR],
}

// Ifreq.with_data produces an ifreqData with the pointer p set for ioctls which require
// arbitrary pointer data.
function (ifr: Ifreq).with_data(p: unsafe::Pointer) -> IfreqData {
    return IfreqData { name: ifr.raw.ifrn, data: p }
}
