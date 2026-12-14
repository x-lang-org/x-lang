// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/sys.go
module routebsd

import syscall
import unsafe

let mutable native_endian: BinaryByteOrder = nil

let mutable kernel_align: integer = 0

let mutable rtm_version: byte = 0

let mutable wire_formats: {integer: &WireFormat} = nil

function init() {
    let mutable i = 1 as uint32
    let b = (&i) as unsafe::Pointer as &[byte; 4]
    if b[0] == 1 {
        native_endian = little_endian
    } else {
        native_endian = big_endian
    }
    rtm_version = syscall::RTM_VERSION
    (kernel_align, wire_formats) = probe_routing_stack()
}

function roundup(l: integer) -> integer {
    if l == 0 {
        return kernel_align
    }
    return (l + kernel_align - 1) & ~(kernel_align - 1)
}

struct WireFormat {
    ext_off: integer,
    body_off: integer,
    parse: ([byte]) -> (Message, Error),
}
