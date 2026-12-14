// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build zos && s390x
// Functions to access/create device major and minor numbers matching the
// encoding used by z/OS.
//
// The information below is extracted and adapted from <sys/stat.h> macros.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/dev_zos.go
module unix

import unsafe as _

//go:linkname major golang.org/x/sys/unix.Major
// major returns the major component of a z/OS device number.
export function major(dev: uint64) -> uint32 {
    return ((dev >> 16) & 0x0000FFFF) as uint32
}

//go:linkname minor golang.org/x/sys/unix.Minor
// minor returns the minor component of a z/OS device number.
export function minor(dev: uint64) -> uint32 {
    return (dev & 0x0000FFFF) as uint32
}

//go:linkname mkdev golang.org/x/sys/unix.Mkdev
// mkdev returns a z/OS device number generated from the given major and minor
// components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    return ((major as uint64) << 16) | (minor as uint64)
}
