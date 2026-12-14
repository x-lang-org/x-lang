// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Malloc small size classes.
//
// See malloc.go for overview.
// See also mksizeclasses.go for how we decide what size classes to use.

// Translated from go1.27.5 src/runtime/msize.go
module runtime

import internal.runtime.gc

// Returns size of the memory block that mallocgc will allocate if you ask for the size,
// minus any inline space for metadata.
function roundupsize(size: uintptr, noscan: boolean) -> uintptr {
    let mutable req_size: uintptr = 0
    req_size = size
    if req_size <= MAX_SMALL_SIZE - gc::MALLOC_HEADER_SIZE {
        if not noscan and req_size > gc::MIN_SIZE_FOR_MALLOC_HEADER {
            req_size += gc::MALLOC_HEADER_SIZE
        }
        if req_size <= gc::SMALL_SIZE_MAX - 8 {
            return (gc::size_class_to_size[gc::size_to_size_class8[div_round_up(req_size, gc::SMALL_SIZE_DIV)]] as uintptr) - (req_size - size)
        }
        return (gc::size_class_to_size[gc::size_to_size_class128[div_round_up(req_size - gc::SMALL_SIZE_MAX, gc::LARGE_SIZE_DIV)]] as uintptr) - (req_size - size)
    }
    req_size += PAGE_SIZE_inner - 1
    if req_size < size {
        return size
    }
    return req_size & ~((PAGE_SIZE_inner - 1) as uintptr)
}
