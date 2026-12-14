// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_ge_test.go
module unix_test

import internal.syscall.unix
import testing
import unsafe as _

//go:linkname test_kernel_version_ge internal/syscall/unix.TestKernelVersionGE
export function test_kernel_version_ge(mutable t: &testing::T) {
    let (major, minor) = unix::kernel_version()
    t.logf("Running on kernel %d.%d", major, minor)
    let tests: [struct { name: string, x: integer, y: integer, want: boolean }] = [struct { name: string, x: integer, y: integer, want: boolean } {
        name: "current version equals itself",
        x: major,
        y: minor,
        want: true,
    }, struct { name: string, x: integer, y: integer, want: boolean } {
        name: "older major version",
        x: major - 1,
        y: 0,
        want: true,
    }, struct { name: string, x: integer, y: integer, want: boolean } {
        name: "same major, older minor version",
        x: major,
        y: minor - 1,
        want: true,
    }, struct { name: string, x: integer, y: integer, want: boolean } {
        name: "newer major version",
        x: major + 1,
        y: 0,
        want: false,
    }, struct { name: string, x: integer, y: integer, want: boolean } {
        name: "same major, newer minor version",
        x: major,
        y: minor + 1,
        want: false,
    }, struct { name: string, x: integer, y: integer, want: boolean } { name: "min version (0.0)", x: 0, y: 0, want: true }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let got = unix::kernel_version_ge(tt.x, tt.y)
            if got != tt.want {
                t.errorf("KernelVersionGE(%d, %d): got %v, want %v", tt.x, tt.y, got, tt.want)
            }
        })
    }
}
