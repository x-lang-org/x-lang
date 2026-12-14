// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_freebsd_test.go
module unix_test

import internal.syscall.unix
import syscall
import testing
import unsafe as _

//go:linkname test_support_copy_file_range internal/syscall/unix.TestSupportCopyFileRange
export function test_support_copy_file_range(mutable t: &testing::T) {
    let (major, minor) = unix::kernel_version()
    t.logf("Running on FreeBSD %d.%d\n", major, minor)
    let (_, err) = unix::copy_file_range(0, nil, 0, nil, 0, 0)
    let want = err != syscall::ENOSYS
    let got = unix::support_copy_file_range()
    if want != got {
        t.fatalf("SupportCopyFileRange, got %t; want %t", got, want)
    }
}
