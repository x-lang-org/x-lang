// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Functions to access/create device major and minor numbers matching the
// encoding used in NetBSD's sys/types.h header.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/dev_netbsd.x
module unix

import unsafe as _

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
// major returns the major component of a NetBSD device number.
export function major(dev: uint64) -> uint32 {
    return ((dev & 0x000fff00) >> 8) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
// minor returns the minor component of a NetBSD device number.
export function minor(dev: uint64) -> uint32 {
    let mutable minor = ((dev & 0x000000ff) >> 0) as uint32
    minor |= ((dev & 0xfff00000) >> 12) as uint32
    return minor
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
// mkdev returns a NetBSD device number generated from the given major and minor
// components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    let mutable dev = ((major as uint64) << 8) & 0x000fff00
    dev |= ((minor as uint64) << 12) & 0xfff00000
    dev |= ((minor as uint64) << 0) & 0x000000ff
    return dev
}
