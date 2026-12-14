// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Code to check that pointer writes follow the cgo rules.
// These functions are invoked when GOEXPERIMENT=cgocheck2 is enabled.

// Translated from go1.27.5 src/runtime/cgocheck.go
module runtime

import internal.goarch
import unsafe

const CGO_WRITE_BARRIER_FAIL = "unpinned Go pointer stored into non-Go memory"

//go:linkname cgo_check_ptr_write runtime.cgoCheckPtrWrite
// cgo_check_ptr_write is called whenever a pointer is stored into memory.
// It throws if the program is storing an unpinned Go pointer into non-Go
// memory.
// This is called from generated code when GOEXPERIMENT=cgocheck2 is enabled.
//go:nosplit
//go:nowritebarrier
function cgo_check_ptr_write(dst: &unsafe::Pointer, src: unsafe::Pointer) {
    if not main_started {
        return
    }
    if not cgo_is_go_pointer(src) {
        return
    }
    if cgo_is_go_pointer(dst as unsafe::Pointer) {
        return
    }
    let gp = getg()
    if gp == gp.m.g0 or gp == gp.m.gsignal {
        return
    }
    if gp.m.mallocing != 0 {
        return
    }
    if is_pinned(src) {
        return
    }
    if in_persistent_alloc(dst as unsafe::Pointer as uintptr) {
        return
    }
    systemstack(function() {
        println("write of unpinned Go pointer", src as uintptr as Hex, "to non-Go memory", dst as unsafe::Pointer as uintptr as Hex)
        throw(CGO_WRITE_BARRIER_FAIL)
    })
}

//go:linkname cgo_check_memmove runtime.cgoCheckMemmove
// cgo_check_memmove is called when moving a block of memory.
// It throws if the program is copying a block that contains an unpinned Go
// pointer into non-Go memory.
// This is called from generated code when GOEXPERIMENT=cgocheck2 is enabled.
//go:nosplit
//go:nowritebarrier
function cgo_check_memmove(typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    cgo_check_memmove2(typ, dst, src, 0, typ.size_)
}

//go:linkname cgo_check_memmove2 runtime.cgoCheckMemmove2
// cgo_check_memmove2 is called when moving a block of memory.
// dst and src point off bytes into the value to copy.
// size is the number of bytes to copy.
// It throws if the program is copying a block that contains an unpinned Go
// pointer into non-Go memory.
//go:nosplit
//go:nowritebarrier
function cgo_check_memmove2(mutable typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer, off: uintptr, size: uintptr) {
    if not typ.pointers() {
        return
    }
    if not cgo_is_go_pointer(src) {
        return
    }
    if cgo_is_go_pointer(dst) {
        return
    }
    cgo_check_typed_block(typ, src, off, size)
}

//go:linkname cgo_check_slice_copy runtime.cgoCheckSliceCopy
// cgo_check_slice_copy is called when copying n elements of a slice.
// src and dst are pointers to the first element of the slice.
// typ is the element type of the slice.
// It throws if the program is copying slice elements that contain unpinned Go
// pointers into non-Go memory.
//go:nosplit
//go:nowritebarrier
function cgo_check_slice_copy(mutable typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer, n: integer) {
    if not typ.pointers() {
        return
    }
    if not cgo_is_go_pointer(src) {
        return
    }
    if cgo_is_go_pointer(dst) {
        return
    }
    let mutable p = src
    {
        let mutable i = 0
        while i < n {
            cgo_check_typed_block(typ, p, 0, typ.size_)
            p = add(p, typ.size_)
            i += 1
        }
    }
}

//go:linkname cgo_check_typed_block runtime.cgoCheckTypedBlock
// cgo_check_typed_block checks the block of memory at src, for up to size bytes,
// and throws if it finds an unpinned Go pointer. The type of the memory is typ,
// and src is off bytes into that type.
//go:nosplit
//go:nowritebarrier
function cgo_check_typed_block(typ: &Type, src: unsafe::Pointer, off: uintptr, mutable size: uintptr) {
    if typ.ptr_bytes <= off {
        return
    }
    {
        let ptrdata_size = typ.ptr_bytes - off
        if size > ptrdata_size {
            size = ptrdata_size
        }
    }
    cgo_check_bits(src, get_gc_mask(typ), off, size)
}

//go:linkname cgo_check_bits runtime.cgoCheckBits
// cgo_check_bits checks the block of memory at src, for up to size
// bytes, and throws if it finds an unpinned Go pointer. The gcbits mark each
// pointer value. The src pointer is off bytes into the gcbits.
//go:nosplit
//go:nowritebarrier
function cgo_check_bits(mutable src: unsafe::Pointer, gcbits: &byte, mutable off: uintptr, mutable size: uintptr) {
    let skip_mask = off / goarch::PTR_SIZE / 8
    let skip_bytes = skip_mask * goarch::PTR_SIZE * 8
    let mutable ptrmask = addb(gcbits, skip_mask)
    src = add(src, skip_bytes)
    off -= skip_bytes
    size += off
    let mutable bits: uint32 = 0
    {
        let mutable i = 0 as uintptr
        while i < size {
            if i & (goarch::PTR_SIZE * 8 - 1) == 0 {
                bits = (*ptrmask) as uint32
                ptrmask = addb(ptrmask, 1)
            } else {
                bits >>= 1
            }
            if off > 0 {
                off -= goarch::PTR_SIZE
            } else {
                if bits & 1 != 0 {
                    let v = *(add(src, i) as &unsafe::Pointer)
                    if cgo_is_go_pointer(v) and not is_pinned(v) {
                        throw(CGO_WRITE_BARRIER_FAIL)
                    }
                }
            }
            i += goarch::PTR_SIZE
        }
    }
}
