// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mem_wasm.go
module runtime

import unsafe

function sbrk(mutable n: uintptr) -> unsafe::Pointer {
    let bl = bloc
    n = mem_round(n)
    if bl + n > bloc_max {
        let grow = (bl + n - bloc_max) / phys_page_size
        let size = grow_memory(grow as int32)
        if size < 0 {
            return nil
        }
        reset_memory_data_view()
        bloc_max = bl + n
    }
    bloc += n
    return bl as unsafe::Pointer
}

//go:linkname grow_memory runtime.growMemory
// Implemented in src/runtime/sys_wasm.s
extern function grow_memory(pages: int32) -> int32

//go:linkname current_memory runtime.currentMemory
extern function current_memory() -> int32
