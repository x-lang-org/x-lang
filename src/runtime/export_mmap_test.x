// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix
// Export guts for testing.

// X 0.0.2 — src/runtime/export_mmap_test.x
module runtime

import unsafe as _

//x:linkname mmap runtime.Mmap
export let mmap = mmap_inner

//x:linkname munmap runtime.Munmap
export let munmap = munmap_inner

export const ENOMEM = ENOMEM_inner

export const MAP_ANON = MAP_ANON_inner

export const MAP_PRIVATE = MAP_PRIVATE_inner

export const MAP_FIXED = MAP_FIXED_inner

//x:linkname get_phys_page_size runtime.GetPhysPageSize
export function get_phys_page_size() -> uintptr {
    return phys_page_size_inner
}
