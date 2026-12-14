// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (freebsd && 386) || (freebsd && arm)

// Translated from go1.27.5 src/syscall/route_freebsd_32bit.go
module syscall

import unsafe

function (any_val: &AnyMessage).parse_route_message(b: [byte]) -> &RouteMessage {
    let p = any_val as unsafe::Pointer as &RouteMessage
    let mutable off = (unsafe::offsetof(p.header.rmx) as integer) + SIZEOF_RT_METRICS
    if freebsd_conf_arch == "amd64" {
        off += SIZEOF_RT_METRICS
    }
    return &RouteMessage { header: p.header, data: b[rsa_align_of(off)..<any_val.msglen] }
}

function (any_val: &AnyMessage).parse_interface_message(b: [byte]) -> &InterfaceMessage {
    let mutable p = any_val as unsafe::Pointer as &InterfaceMessage
    let m = any_val as unsafe::Pointer as &IfMsghdr_inner
    p.header.data.hwassist = m.data.hwassist as uint32
    p.header.data.epoch = m.data.epoch
    p.header.data.lastchange = m.data.lastchange
    return &InterfaceMessage { header: p.header, data: b[(unsafe::offsetof(p.header.data) as integer) + (p.header.data.datalen as integer)..<any_val.msglen] }
}
