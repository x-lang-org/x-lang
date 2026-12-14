// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/scan_reference.go
module scan

import internal.goarch
import internal.runtime.gc
import unsafe

//go:linkname scan_span_packed_reference internal/runtime/gc/scan.ScanSpanPackedReference
// scan_span_packed_reference is the reference implementation of ScanScanPacked. It prioritizes clarity over performance.
// Concretely, ScanScanPacked functions read pointers from mem, assumed to be gc.PageSize-aligned and gc.PageSize in size,
// and writes them to bufp, which is large enough to guarantee that even if pointer-word of mem is a pointer, it will fit.
// Therefore bufp, is always at least gc.PageSize in size.
// ScanSpanPacked is supposed to identify pointers by first filtering words by objMarks, where each bit of the mask
// represents gc.SizeClassToSize[sizeClass] bytes of memory, and then filtering again by the bits in ptrMask.
export function scan_span_packed_reference(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    let mutable count: int32 = 0
    let mutable buf = unsafe::slice(bufp, gc::PAGE_WORDS)
    let expand_by = (gc::size_class_to_size[size_class] as uintptr) / goarch::PTR_SIZE
    for word in 0..<gc::PAGE_WORDS {
        let obj_i = (word as uintptr) / expand_by
        if obj_marks[obj_i / goarch::PTR_BITS] & (1 << (obj_i % goarch::PTR_BITS)) == 0 {
            continue
        }
        if ptr_mask[word / goarch::PTR_BITS] & (1 << (word % goarch::PTR_BITS)) == 0 {
            continue
        }
        let ptr = *(unsafe::add(mem, word * goarch::PTR_SIZE) as &uintptr)
        if ptr == 0 {
            continue
        }
        buf[count] = ptr
        count += 1
    }
    return count
}
