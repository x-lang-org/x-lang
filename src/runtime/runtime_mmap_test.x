// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/runtime/runtime_mmap_test.x
module runtime_test

import runtime
import testing
import unsafe

// Test that the error value returned by mmap is positive, as that is
// what the code in mem_bsd.go, mem_darwin.go, and mem_linux.go expects.
// See the uses of ENOMEM in sysMap in those files.
export function test_mmap_error_sign(mutable t: &testing::T) {
    let (p, err) = runtime::mmap(nil, ~(0 as uintptr) & ~(runtime::get_phys_page_size() - 1), 0, runtime::MAP_ANON | runtime::MAP_PRIVATE, -1, 0)
    if p != nil or err != runtime::ENOMEM {
        t.errorf("mmap = %v, %v, want nil, %v", p, err, runtime::ENOMEM)
    }
}

export function test_phys_page_size(mutable t: &testing::T) {
    let ps = runtime::get_phys_page_size()
    let (b, mutable err) = runtime::mmap(nil, 2 * ps, 0, runtime::MAP_ANON | runtime::MAP_PRIVATE, -1, 0)
    if err != 0 {
        t.fatalf("Mmap: %v", err)
    }
    if runtime::GOOS == "aix" {
        runtime::munmap(b as uintptr as unsafe::Pointer, 2 * ps)
    }
    (_, err) = runtime::mmap(((b as uintptr) + ps / 2) as unsafe::Pointer, ps, 0, runtime::MAP_ANON | runtime::MAP_PRIVATE | runtime::MAP_FIXED, -1, 0)
    if err == 0 {
        t.errorf("Mmap should have failed with half-page alignment %d, but succeeded: %v", ps / 2, err)
    }
    (_, err) = runtime::mmap(((b as uintptr) + ps) as unsafe::Pointer, ps, 0, runtime::MAP_ANON | runtime::MAP_PRIVATE | runtime::MAP_FIXED, -1, 0)
    if err != 0 {
        t.errorf("Mmap at full-page alignment %d failed: %v", ps, err)
    }
}
