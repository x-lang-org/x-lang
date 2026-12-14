// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !amd64

// X 0.0.1 — src/internal/runtime/gc/scan/scan_generic.x
module scan

import internal.runtime.gc
import unsafe

//x:linkname has_fast_scan_span_packed internal/runtime/gc/scan.HasFastScanSpanPacked
export function has_fast_scan_span_packed() -> boolean {
    return false
}

//x:linkname scan_span_packed internal/runtime/gc/scan.ScanSpanPacked
export function scan_span_packed(mem: unsafe::Pointer, bufp: &uintptr, obj_marks: &gc::ObjMask, size_class: uintptr, ptr_mask: &gc::PtrMask) -> int32 {
    return scan_span_packed_go(mem, bufp, obj_marks, size_class, ptr_mask)
}
