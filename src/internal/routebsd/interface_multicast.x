// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd

// Translated from go1.27.5 src/internal/routebsd/interface_multicast.go
module routebsd

function (w: &WireFormat).parse_interface_multicast_addr_message(b: [byte]) -> (Message, Error) {
    if b.length() < w.body_off {
        return (nil, err_message_too_short)
    }
    let l = native_endian.uint16(b[..<2]) as integer
    if b.length() < l {
        return (nil, err_invalid_message)
    }
    let mutable m = &InterfaceMulticastAddrMessage {
        version: b[2] as integer,
        type: b[3] as integer,
        flags: native_endian.uint32(b[8..<12]) as integer,
        index: native_endian.uint16(b[12..<14]) as integer,
        raw: b[..<l],
    }
    let mutable err: Error = nil
    (m.addrs, err) = parse_addrs(native_endian.uint32(b[4..<8]) as uint, b[w.body_off..])
    if err != nil {
        return (nil, err)
    }
    return (m, nil)
}
