// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (386 || amd64) && darwin && !ios

// Translated from go1.27.5 src/internal/cpu/cpu_x86_darwin.go
module cpu

function os_init() {
    if is_rosetta() and darwin_kernel_version_check(24, 0, 0) {
        x86.has_avx = true
        x86.has_avx2 = true
    }
}

function is_rosetta() -> boolean {
    return sysctl_enabled("sysctl.proc_translated\x00" as [byte])
}
