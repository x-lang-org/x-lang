// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !wasm

// Translated from go1.27.5 src/runtime/mem_nonsbrk.go
module runtime

import unsafe

const IS_SBRK_PLATFORM = false

//go:linkname sys_reserve_aligned_sbrk runtime.sysReserveAlignedSbrk
function sys_reserve_aligned_sbrk(size: uintptr, align: uintptr) -> (unsafe::Pointer, uintptr) {
    panic("unreachable")
}
