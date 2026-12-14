// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/interface_freebsd.go
module routebsd

import syscall

function (w: &WireFormat).parse_interface_message(b: [byte]) -> (Message, Error) {
    let ext_off = w.ext_off
    let body_off = w.body_off
    if b.length() < ext_off or b.length() < body_off {
        return (nil, err_invalid_message)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let attrs = native_endian.uint32(b[4..<8]) as uint
    if attrs & syscall::RTA_IFP == 0 {
        return (nil, nil)
    }
    let mutable m = &InterfaceMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[8..<12]) as integer,
        index: native_endian.uint16(b[12..<14]) as integer,
        addrs: ([Addr])::with_length(syscall::RTAX_MAX),
        ext_off: ext_off,
        raw: b[..<l],
    }
    let (a, err) = parse_link_addr(b[body_off..])
    if err != nil {
        return (nil, err)
    }
    m.addrs[syscall::RTAX_IFP] = a
    m.name = (assert_as<&LinkAddr>(a)).name
    return (m, nil)
}

function (w: &WireFormat).parse_interface_addr_message(b: [byte]) -> (Message, Error) {
    let body_off = w.body_off
    if b.length() < body_off {
        return (nil, err_invalid_message)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let mutable m = &InterfaceAddrMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[8..<12]) as integer,
        index: native_endian.uint16(b[12..<14]) as integer,
        raw: b[..<l],
    }
    let mutable err: Error = nil
    (m.addrs, err) = parse_addrs(native_endian.uint32(b[4..<8]) as uint, b[body_off..])
    if err != nil {
        return (nil, err)
    }
    return (m, nil)
}
