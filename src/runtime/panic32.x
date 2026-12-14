// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || arm || mips || mipsle || (gccgo && (ppc || s390))

// Translated from go1.27.5 src/runtime/panic32.go
module runtime

import internal.abi
import internal.runtime.sys
import unsafe as _

//go:linkname go_panic_extend_index runtime.goPanicExtendIndex
// failures in the comparisons for s[x], 0 <= x < y (y == s.length())
function go_panic_extend_index(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "index out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_INDEX })
}

//go:linkname go_panic_extend_index_u runtime.goPanicExtendIndexU
function go_panic_extend_index_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "index out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_INDEX })
}

//go:linkname go_panic_extend_slice_alen runtime.goPanicExtendSliceAlen
// failures in the comparisons for s[:x], 0 <= x <= y (y == s.length() or s.capacity())
function go_panic_extend_slice_alen(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_ALEN })
}

//go:linkname go_panic_extend_slice_alen_u runtime.goPanicExtendSliceAlenU
function go_panic_extend_slice_alen_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_ALEN })
}

//go:linkname go_panic_extend_slice_acap runtime.goPanicExtendSliceAcap
function go_panic_extend_slice_acap(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_ACAP })
}

//go:linkname go_panic_extend_slice_acap_u runtime.goPanicExtendSliceAcapU
function go_panic_extend_slice_acap_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_ACAP })
}

//go:linkname go_panic_extend_slice_b runtime.goPanicExtendSliceB
// failures in the comparisons for s[x:y], 0 <= x <= y
function go_panic_extend_slice_b(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_B })
}

//go:linkname go_panic_extend_slice_bu runtime.goPanicExtendSliceBU
function go_panic_extend_slice_bu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_B })
}

//go:linkname go_panic_extend_slice3_alen runtime.goPanicExtendSlice3Alen
// failures in the comparisons for s[::x], 0 <= x <= y (y == s.length() or s.capacity())
function go_panic_extend_slice3_alen(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_ALEN })
}

//go:linkname go_panic_extend_slice3_alen_u runtime.goPanicExtendSlice3AlenU
function go_panic_extend_slice3_alen_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_ALEN })
}

//go:linkname go_panic_extend_slice3_acap runtime.goPanicExtendSlice3Acap
function go_panic_extend_slice3_acap(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_ACAP })
}

//go:linkname go_panic_extend_slice3_acap_u runtime.goPanicExtendSlice3AcapU
function go_panic_extend_slice3_acap_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_ACAP })
}

//go:linkname go_panic_extend_slice3_b runtime.goPanicExtendSlice3B
// failures in the comparisons for s[:x:y], 0 <= x <= y
function go_panic_extend_slice3_b(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_B })
}

//go:linkname go_panic_extend_slice3_bu runtime.goPanicExtendSlice3BU
function go_panic_extend_slice3_bu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_B })
}

//go:linkname go_panic_extend_slice3_c runtime.goPanicExtendSlice3C
// failures in the comparisons for s[x:y:], 0 <= x <= y
function go_panic_extend_slice3_c(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_C })
}

//go:linkname go_panic_extend_slice3_cu runtime.goPanicExtendSlice3CU
function go_panic_extend_slice3_cu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_C })
}

//go:linkname panic_extend_index runtime.panicExtendIndex
// Implemented in assembly, as they take arguments in registers.
// Declared here to mark them as ABIInternal.
extern function panic_extend_index(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_index_u runtime.panicExtendIndexU
extern function panic_extend_index_u(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice_alen runtime.panicExtendSliceAlen
extern function panic_extend_slice_alen(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice_alen_u runtime.panicExtendSliceAlenU
extern function panic_extend_slice_alen_u(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice_acap runtime.panicExtendSliceAcap
extern function panic_extend_slice_acap(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice_acap_u runtime.panicExtendSliceAcapU
extern function panic_extend_slice_acap_u(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice_b runtime.panicExtendSliceB
extern function panic_extend_slice_b(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice_bu runtime.panicExtendSliceBU
extern function panic_extend_slice_bu(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice3_alen runtime.panicExtendSlice3Alen
extern function panic_extend_slice3_alen(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice3_alen_u runtime.panicExtendSlice3AlenU
extern function panic_extend_slice3_alen_u(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice3_acap runtime.panicExtendSlice3Acap
extern function panic_extend_slice3_acap(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice3_acap_u runtime.panicExtendSlice3AcapU
extern function panic_extend_slice3_acap_u(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice3_b runtime.panicExtendSlice3B
extern function panic_extend_slice3_b(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice3_bu runtime.panicExtendSlice3BU
extern function panic_extend_slice3_bu(hi: uint, lo: uint, y: integer)

//go:linkname panic_extend_slice3_c runtime.panicExtendSlice3C
extern function panic_extend_slice3_c(hi: integer, lo: uint, y: integer)

//go:linkname panic_extend_slice3_cu runtime.panicExtendSlice3CU
extern function panic_extend_slice3_cu(hi: uint, lo: uint, y: integer)
