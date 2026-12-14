// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/scan_go.go
module scan

import internal.goarch
import internal.runtime.gc
import internal.runtime.sys
import unsafe

//go:linkname scan_span_packed_go internal/runtime/gc/scan.ScanSpanPackedGo
// scan_span_packed_go is an optimized pure Go implementation of ScanSpanPacked.
export function scan_span_packed_go(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    let mutable buf = new_unsafe_buf(bufp)
    let obj_bytes = gc::size_class_to_size[size_class] as uintptr
    for (mark_i, mark_word) in obj_marks {
        for _ in 0..<sys::ones_count64(mark_word as uint64) {
            let bit_i = sys::trailing_zeros64(mark_word as uint64)
            mark_word &= ~(1 << bit_i)
            let obj_index = mark_i * goarch::PTR_BITS + bit_i
            let obj_start_in_span = obj_bytes * (obj_index as uintptr) / goarch::PTR_SIZE
            let obj_end_in_span = obj_start_in_span + obj_bytes / goarch::PTR_SIZE
            {
                let mutable word_i = obj_start_in_span
                while word_i < obj_end_in_span {
                    let val = *(unsafe::add(mem, word_i * goarch::PTR_SIZE) as &uintptr)
                    let is_ptr = bool2int(ptr_mask[word_i / goarch::PTR_BITS] & (1 << (word_i % goarch::PTR_BITS)) != 0)
                    let is_non_nil = bool2int(val >= 4096)
                    let pred = is_ptr & is_non_nil != 0
                    buf.add_if(val, pred)
                    word_i += 1
                }
            }
        }
    }
    buf.check(gc::PAGE_WORDS)
    return buf.n as int32
}

// UnsafeBuf allows for appending to a buffer without bounds-checks or branches.
struct UnsafeBuf<T> {
    base: &T,
    n: integer,
}

function new_unsafe_buf<T>(base: &T) -> UnsafeBuf<T> {
    return UnsafeBuf<T> { base: base, n: 0 }
}

// UnsafeBuf.add_if appends a value to the buffer if the predicate is true.
// addIf speculatively writes to the next index of the buffer, so the caller
// must be certain that such a write will still be in-bounds with respect
// to the buffer's true capacity.
function (mutable b: &UnsafeBuf<T>).add_if(val: T, pred: boolean) {
    *(unsafe::add(b.base as unsafe::Pointer, b.n * (unsafe::sizeof(val) as integer)) as &T) = val
    b.n += bool2int(pred)
}

// UnsafeBuf.check performs a bounds check on speculative writes into the buffer.
// Calling this shortly after a series of addIf calls is important to
// catch any misuse as fast as possible. Separating the bounds check from
// the append is more efficient, but one check to cover several appends is
// still efficient and much more memory safe.
function (b: UnsafeBuf<T>).check(cap: integer) {
    if b.n >= cap {
        panic("unsafeBuf overflow")
    }
}

function bool2int(x: boolean) -> integer {
    let mutable b: integer = 0
    if x {
        b = 1
    }
    return b
}
