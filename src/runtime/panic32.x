// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || arm || mips || mipsle || (gccgo && (ppc || s390))

// Translated from go1.27.5 src/runtime/panic32.go
module runtime

import internal.abi
import internal.runtime.sys

// failures in the comparisons for s[x], 0 <= x < y (y == s.length())
function go_panic_extend_index(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "index out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_INDEX })
}

function go_panic_extend_index_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "index out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_INDEX })
}

// failures in the comparisons for s[:x], 0 <= x <= y (y == s.length() or s.capacity())
function go_panic_extend_slice_alen(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_ALEN })
}

function go_panic_extend_slice_alen_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_ALEN })
}

function go_panic_extend_slice_acap(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_ACAP })
}

function go_panic_extend_slice_acap_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_ACAP })
}

// failures in the comparisons for s[x:y], 0 <= x <= y
function go_panic_extend_slice_b(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE_B })
}

function go_panic_extend_slice_bu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE_B })
}

// failures in the comparisons for s[::x], 0 <= x <= y (y == s.length() or s.capacity())
function go_panic_extend_slice3_alen(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_ALEN })
}

function go_panic_extend_slice3_alen_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_ALEN })
}

function go_panic_extend_slice3_acap(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_ACAP })
}

function go_panic_extend_slice3_acap_u(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_ACAP })
}

// failures in the comparisons for s[:x:y], 0 <= x <= y
function go_panic_extend_slice3_b(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_B })
}

function go_panic_extend_slice3_bu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_B })
}

// failures in the comparisons for s[x:y:], 0 <= x <= y
function go_panic_extend_slice3_c(hi: integer, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: true, y: y, code: abi::BOUNDS_SLICE3_C })
}

function go_panic_extend_slice3_cu(hi: uint, lo: uint, y: integer) {
    panic_check1(sys::get_caller_pc(), "slice bounds out of range")
    panic(BoundsError { x: ((hi as int64) << 32) + (lo as int64), signed: false, y: y, code: abi::BOUNDS_SLICE3_C })
}

// Implemented in assembly, as they take arguments in registers.
// Declared here to mark them as ABIInternal.
extern function panic_extend_index(hi: integer, lo: uint, y: integer)

extern function panic_extend_index_u(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice_alen(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice_alen_u(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice_acap(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice_acap_u(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice_b(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice_bu(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice3_alen(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice3_alen_u(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice3_acap(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice3_acap_u(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice3_b(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice3_bu(hi: uint, lo: uint, y: integer)

extern function panic_extend_slice3_c(hi: integer, lo: uint, y: integer)

extern function panic_extend_slice3_cu(hi: uint, lo: uint, y: integer)
