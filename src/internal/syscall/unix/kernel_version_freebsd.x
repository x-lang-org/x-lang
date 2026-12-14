// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_freebsd.go
module unix

import sync
import syscall
import unsafe as _

//go:linkname kernel_version internal/syscall/unix.KernelVersion
// kernel_version returns major and minor kernel version numbers
// parsed from the syscall.Sysctl("kern.osrelease")'s value,
// or (0, 0) if the version can't be obtained or parsed.
export function kernel_version() -> (integer, integer) {
    let mutable major: integer = 0
    let mutable minor: integer = 0
    let (mutable release, err) = syscall::sysctl("kern.osrelease")
    if err != nil {
        return (0, 0)
    }
    let parse_next = function() -> integer {
        let mutable n: integer = 0
        for (i, c) in release {
            if c == '.' {
                release = release[i + 1..]
                return n
            }
            if '0' <= c and c <= '9' {
                n = n * 10 + ((c - '0') as integer)
            }
        }
        release = ""
        return n
    }
    major = parse_next()
    minor = parse_next()
    return (major, minor)
}

//go:linkname support_copy_file_range internal/syscall/unix.SupportCopyFileRange
// support_copy_file_range reports whether the kernel supports the copy_file_range(2).
// This function will examine both the kernel version and the availability of the system call.
export let support_copy_file_range = sync::once_value(function() -> boolean {
    if not kernel_version_ge(13, 0) {
        return false
    }
    let (_, err) = copy_file_range(0, nil, 0, nil, 0, 0)
    return err != syscall::ENOSYS
})
