// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !plan9 && !wasm

// X 0.0.3 — src/runtime/mem_nonsbrk.x
module runtime

import unsafe

const IS_SBRK_PLATFORM = false

//x:linkname sys_reserve_aligned_sbrk runtime.sysReserveAlignedSbrk
function sys_reserve_aligned_sbrk(size: uintptr, align: uintptr) -> (unsafe::Pointer, uintptr) {
    panic("unreachable")
}
