// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Functions to access/create device major and minor numbers matching the
// encoding used in Darwin's sys/types.h header.

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/dev_darwin.x
module unix

import unsafe as _

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
// major returns the major component of a Darwin device number.
export function major(dev: uint64) -> uint32 {
    return ((dev >> 24) & 0xff) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
// minor returns the minor component of a Darwin device number.
export function minor(dev: uint64) -> uint32 {
    return (dev & 0xffffff) as uint32
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
// mkdev returns a Darwin device number generated from the given major and minor
// components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    return ((major as uint64) << 24) | (minor as uint64)
}
