// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Functions to access/create device major and minor numbers matching the
// encoding used in Dragonfly's sys/types.h header.
//
// The information below is extracted and adapted from sys/types.h:
//
// Minor gives a cookie instead of an index since in order to avoid changing the
// meanings of bits 0-15 or wasting time and space shifting bits 16-31 for
// devices that don't use them.

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/dev_dragonfly.x
module unix

import unsafe as _

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
// major returns the major component of a DragonFlyBSD device number.
export function major(dev: uint64) -> uint32 {
    return ((dev >> 8) & 0xff) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
// minor returns the minor component of a DragonFlyBSD device number.
export function minor(dev: uint64) -> uint32 {
    return (dev & 0xffff00ff) as uint32
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
// mkdev returns a DragonFlyBSD device number generated from the given major and
// minor components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    return ((major as uint64) << 8) | (minor as uint64)
}
