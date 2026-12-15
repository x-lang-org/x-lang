// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix && ppc
// Functions to access/create device major and minor numbers matching the
// encoding used by AIX.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/dev_aix_ppc.x
module unix

import unsafe as _

//x:linkname major cmd/vendor/golang.org/x/sys/unix.Major
// major returns the major component of a Linux device number.
export function major(dev: uint64) -> uint32 {
    return ((dev >> 16) & 0xffff) as uint32
}

//x:linkname minor cmd/vendor/golang.org/x/sys/unix.Minor
// minor returns the minor component of a Linux device number.
export function minor(dev: uint64) -> uint32 {
    return (dev & 0xffff) as uint32
}

//x:linkname mkdev cmd/vendor/golang.org/x/sys/unix.Mkdev
// mkdev returns a Linux device number generated from the given major and minor
// components.
export function mkdev(major: uint32, minor: uint32) -> uint64 {
    return ((major << 16) | minor) as uint64
}
