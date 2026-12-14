// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_mmap_test.go
module runtime

export let mmap = mmap_inner

export let munmap = munmap_inner

export const ENOMEM = ENOMEM_inner

export const MAP_ANON = MAP_ANON_inner

export const MAP_PRIVATE = MAP_PRIVATE_inner

export const MAP_FIXED = MAP_FIXED_inner

export function get_phys_page_size() -> uintptr {
    return phys_page_size_inner
}
