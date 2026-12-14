// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fixed-size object allocator. Returned memory is not zeroed.
//
// See malloc.go for overview.

// Translated from go1.27.5 src/runtime/mfixalloc.go
module runtime

import internal.runtime.sys
import unsafe

// Fixalloc is a simple free-list allocator for fixed size objects.
// Malloc uses a FixAlloc wrapped around sysAlloc to manage its
// mcache and mspan objects.
// Memory returned by fixalloc.alloc is zeroed by default, but the
// caller may take responsibility for zeroing allocations by setting
// the zero flag to false. This is only safe if the memory never
// contains heap pointers.
// The caller is responsible for locking around FixAlloc calls.
// Callers can keep state in the object but the first word is
// smashed by freeing and reallocating.
// Consider marking fixalloc'd types not in heap by embedding
// internal/runtime/sys.NotInHeap.
struct Fixalloc {
    size: uintptr,
    first: (unsafe::Pointer, unsafe::Pointer) -> unit,
    arg: unsafe::Pointer,
    list: &Mlink,
    chunk: uintptr,
    nchunk: uint32,
    nalloc: uint32,
    inuse: uintptr,
    stat: &SysMemStat,
    zero: boolean,
}

// A generic linked list of blocks.  (Typically the block is bigger than sizeof(MLink).)
// Since assignments to mlink.next will result in a write barrier being performed
// this cannot be used by some of the internal GC structures. For example when
// the sweeper is placing an unmarked object on the free list it does not want the
// write barrier to be called since that could result in the object being reachable.
struct Mlink {
    _not_in_heap: sys::NotInHeap,
    next: &Mlink,
}

// Initialize f to allocate objects of the given size,
// using the allocator to obtain chunks of memory.
function (mutable f: &Fixalloc).init(mutable size: uintptr, first: (unsafe::Pointer, unsafe::Pointer) -> unit, arg: unsafe::Pointer, stat: &SysMemStat) {
    if size > FIX_ALLOC_CHUNK {
        throw("runtime: fixalloc size too large")
    }
    size = max(size, unsafe::sizeof(Mlink {}))
    f.size = size
    f.first = first
    f.arg = arg
    f.list = nil
    f.chunk = 0
    f.nchunk = 0
    f.nalloc = (FIX_ALLOC_CHUNK / size * size) as uint32
    f.inuse = 0
    f.stat = stat
    f.zero = true
}

function (mutable f: &Fixalloc).alloc() -> unsafe::Pointer {
    if f.size == 0 {
        print("runtime: use of FixAlloc_Alloc before FixAlloc_Init\n")
        throw("runtime: internal error")
    }
    if f.list != nil {
        let v = f.list as unsafe::Pointer
        f.list = f.list.next
        f.inuse += f.size
        if f.zero {
            memclr_no_heap_pointers(v, f.size)
        }
        return v
    }
    if f.nchunk as uintptr < f.size {
        f.chunk = persistentalloc(f.nalloc as uintptr, 0, f.stat) as uintptr
        f.nchunk = f.nalloc
    }
    let v = f.chunk as unsafe::Pointer
    if f.first != nil {
        f.first(f.arg, v)
    }
    f.chunk = f.chunk + f.size
    f.nchunk -= f.size as uint32
    f.inuse += f.size
    return v
}

function (mutable f: &Fixalloc).free(p: unsafe::Pointer) {
    f.inuse -= f.size
    let mutable v = p as &Mlink
    v.next = f.list
    f.list = v
}
