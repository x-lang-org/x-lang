// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/xchg8.go
module atomic

import internal.goarch
import unsafe

//go:linkname go_xchg8 internal/runtime/atomic.goXchg8
//go:nosplit
function go_xchg8(addr: &uint8, v: uint8) -> uint8 {
    let addr32 = ((addr as unsafe::Pointer as uintptr) & ~(3 as uintptr)) as unsafe::Pointer as &uint32
    let mutable shift = (addr as unsafe::Pointer as uintptr) & 3
    if goarch::BIG_ENDIAN {
        shift = shift ^ 3
    }
    shift = shift * 8
    let word = (v as uint32) << shift
    let mask = (0xFF as uint32) << shift
    loop {
        let old = *addr32
        if cas(addr32, old, (old & ~mask) | word) {
            return ((old & mask) >> shift) as uint8
        }
    }
}
