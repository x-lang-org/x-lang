// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/runtime/gc/scan/scan_amd64.x
module scan

import internal.cpu
import internal.runtime.gc
import unsafe

//x:linkname scan_span_packed internal/runtime/gc/scan.ScanSpanPacked
export function scan_span_packed(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    if can_avx512() {
        return scan_span_packed_avx512(mem, bufp, obj_marks, size_class, ptr_mask)
    }
    panic("not implemented")
}

//x:linkname has_fast_scan_span_packed internal/runtime/gc/scan.HasFastScanSpanPacked
export function has_fast_scan_span_packed() -> boolean {
    return avx512_scan_packed_reqs_met
}

//x:linkname can_avx512 internal/runtime/gc/scan.CanAVX512
export function can_avx512() -> boolean {
    return avx512_scan_packed_reqs_met
}

//x:linkname scan_span_packed_avx512 internal/runtime/gc/scan.ScanSpanPackedAVX512
export function scan_span_packed_avx512(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    return filter_nil_avx512(bufp, scan_span_packed_avx512_inner(mem, bufp, obj_marks, size_class, ptr_mask))
}

//x:linkname scan_span_packed_avx512_inner internal/runtime/gc/scan.scanSpanPackedAVX512
//x:noescape
extern function scan_span_packed_avx512_inner(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32

//x:linkname avx512_scan_packed_reqs_met internal/runtime/gc/scan.avx512ScanPackedReqsMet
let avx512_scan_packed_reqs_met = cpu::x86.has_avx512_vl and cpu::x86.has_avx512_bw and cpu::x86.has_gfni and cpu::x86.has_avx512_bitalg and cpu::x86.has_avx512_dq and cpu::x86.has_avx512_vbmi and cpu::x86.has_popcnt
