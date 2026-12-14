// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/routebsd/interface_openbsd.go
module routebsd

import syscall

function (&WireFormat).parse_interface_message(b: [byte]) -> (Message, Error) {
    if b.length() < 32 {
        return (nil, err_message_too_short)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let attrs = native_endian.uint32(b[12..<16]) as uint
    if attrs & syscall::RTA_IFP == 0 {
        return (nil, nil)
    }
    let mutable m = &InterfaceMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[16..<20]) as integer,
        index: native_endian.uint16(b[6..<8]) as integer,
        addrs: ([Addr])::with_length(syscall::RTAX_MAX),
        raw: b[..<l],
    }
    let ll = native_endian.uint16(b[4..<6]) as integer
    if b.length() < ll {
        return (nil, err_invalid_message)
    }
    let (a, err) = parse_link_addr(b[ll..])
    if err != nil {
        return (nil, err)
    }
    m.addrs[syscall::RTAX_IFP] = a
    m.name = (assert_as<&LinkAddr>(a)).name
    return (m, nil)
}

function (&WireFormat).parse_interface_addr_message(b: [byte]) -> (Message, Error) {
    if b.length() < 24 {
        return (nil, err_message_too_short)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let body_off = native_endian.uint16(b[4..<6]) as integer
    if b.length() < body_off {
        return (nil, err_invalid_message)
    }
    let mutable m = &InterfaceAddrMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[12..<16]) as integer,
        index: native_endian.uint16(b[6..<8]) as integer,
        raw: b[..<l],
    }
    let mutable err: Error = nil
    (m.addrs, err) = parse_addrs(native_endian.uint32(b[12..<16]) as uint, b[body_off..])
    if err != nil {
        return (nil, err)
    }
    return (m, nil)
}
