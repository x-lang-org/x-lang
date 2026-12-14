// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (freebsd && amd64) || (freebsd && arm64) || (freebsd && riscv64)

// Translated from go1.27.5 src/syscall/route_freebsd_64bit.go
module syscall

import unsafe

function (any_val: &AnyMessage).parse_route_message(b: [byte]) -> &RouteMessage {
    let p = any_val as unsafe::Pointer as &RouteMessage
    return &RouteMessage { header: p.header, data: b[rsa_align_of((unsafe::offsetof(p.header.rmx) as integer) + SIZEOF_RT_METRICS)..<any_val.msglen] }
}

function (any_val: &AnyMessage).parse_interface_message(b: [byte]) -> &InterfaceMessage {
    let p = any_val as unsafe::Pointer as &InterfaceMessage
    return &InterfaceMessage { header: p.header, data: b[(unsafe::offsetof(p.header.data) as integer) + (p.header.data.datalen as integer)..<any_val.msglen] }
}
