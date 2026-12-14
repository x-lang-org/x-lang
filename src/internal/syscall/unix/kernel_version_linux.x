// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/syscall/unix/kernel_version_linux.x
module unix

import syscall
import unsafe as _

//x:linkname kernel_version internal/syscall/unix.KernelVersion
// kernel_version returns major and minor kernel version numbers
// parsed from the syscall.Uname's Release field, or (0, 0) if
// the version can't be obtained or parsed.
export function kernel_version() -> (integer, integer) {
    let major: integer = 0
    let minor: integer = 0
    let mutable uname = syscall::Utsname {}
    {
        let err = syscall::uname(&uname)
        if err != nil {
            return (major, minor)
        }
    }
    let mutable values: [integer; 2] = ([integer; 2])::zero()
    let mutable value: integer = 0
    let mutable vi: integer = 0
    for c in uname.release {
        if '0' <= c and c <= '9' {
            value = value * 10 + ((c - '0') as integer)
        } else {
            values[vi] = value
            vi += 1
            if vi >= values.length() {
                break
            }
            value = 0
        }
    }
    return (values[0], values[1])
}
