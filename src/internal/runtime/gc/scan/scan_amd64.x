// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/scan_amd64.go
module scan

import internal.cpu
import internal.runtime.gc
import unsafe

export function scan_span_packed(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    if can_avx512() {
        return scan_span_packed_avx512(mem, bufp, obj_marks, size_class, ptr_mask)
    }
    panic("not implemented")
}

export function has_fast_scan_span_packed() -> boolean {
    return avx512_scan_packed_reqs_met
}

export function can_avx512() -> boolean {
    return avx512_scan_packed_reqs_met
}

export function scan_span_packed_avx512(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    return filter_nil_avx512(bufp, scan_span_packed_avx512_inner(mem, bufp, obj_marks, size_class, ptr_mask))
}

//go:noescape
extern function scan_span_packed_avx512_inner(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32

let avx512_scan_packed_reqs_met = cpu::x86.has_avx512_vl and cpu::x86.has_avx512_bw and cpu::x86.has_gfni and cpu::x86.has_avx512_bitalg and cpu::x86.has_avx512_dq and cpu::x86.has_avx512_vbmi and cpu::x86.has_popcnt
