// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || netbsd

// Translated from go1.27.5 src/internal/routebsd/interface_classic.go
module routebsd

import runtime
import syscall

function (w: &WireFormat).parse_interface_message(b: [byte]) -> (Message, Error) {
    if b.length() < w.body_off {
        return (nil, err_message_too_short)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let attrs = native_endian.uint32(b[4..<8]) as uint
    let mutable m = &InterfaceMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        addrs: ([Addr])::with_length(syscall::RTAX_MAX),
        flags: native_endian.uint32(b[8..<12]) as integer,
        index: native_endian.uint16(b[12..<14]) as integer,
        ext_off: w.ext_off,
        raw: b[..<l],
    }
    if attrs & syscall::RTA_IFP != 0 {
        let (a, err) = parse_link_addr(b[w.body_off..])
        if err != nil {
            return (nil, err)
        }
        m.addrs[syscall::RTAX_IFP] = a
        m.name = (assert_as<&LinkAddr>(a)).name
    } else {
        if runtime::GOOS == "dragonfly" {
            return (nil, nil)
        }
    }
    return (m, nil)
}

function (w: &WireFormat).parse_interface_addr_message(b: [byte]) -> (Message, Error) {
    if b.length() < w.body_off {
        return (nil, err_message_too_short)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let mutable m = &InterfaceAddrMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[8..<12]) as integer,
        raw: b[..<l],
    }
    if runtime::GOOS == "netbsd" {
        m.index = native_endian.uint16(b[16..<18]) as integer
    } else {
        m.index = native_endian.uint16(b[12..<14]) as integer
    }
    let mutable err: Error = nil
    (m.addrs, err) = parse_addrs(native_endian.uint32(b[4..<8]) as uint, b[w.body_off..])
    if err != nil {
        return (nil, err)
    }
    return (m, nil)
}
