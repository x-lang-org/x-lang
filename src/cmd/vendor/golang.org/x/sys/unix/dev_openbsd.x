// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Functions to access/create device major and minor numbers matching the
// encoding used in OpenBSD's sys/types.h header.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/dev_openbsd.x
module unix

import unsafe as _

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
// major returns the major component of an OpenBSD device number.
export function major(dev: uint64) -> uint32 {
    return ((dev & 0x0000ff00) >> 8) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
// minor returns the minor component of an OpenBSD device number.
export function minor(dev: uint64) -> uint32 {
    let mutable minor = ((dev & 0x000000ff) >> 0) as uint32
    minor |= ((dev & 0xffff0000) >> 8) as uint32
    return minor
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
// mkdev returns an OpenBSD device number generated from the given major and minor
// components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    let mutable dev = ((major as uint64) << 8) & 0x0000ff00
    dev |= ((minor as uint64) << 8) & 0xffff0000
    dev |= ((minor as uint64) << 0) & 0x000000ff
    return dev
}
