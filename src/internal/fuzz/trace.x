// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !libfuzzer

// Translated from go1.27.5 src/internal/fuzz/trace.go
module fuzz

import unsafe as _

function libfuzzer_trace_cmp1(arg0: uint8, arg1: uint8, fake_pc: uint) {
}

function libfuzzer_trace_cmp2(arg0: uint16, arg1: uint16, fake_pc: uint) {
}

function libfuzzer_trace_cmp4(arg0: uint32, arg1: uint32, fake_pc: uint) {
}

function libfuzzer_trace_cmp8(arg0: uint64, arg1: uint64, fake_pc: uint) {
}

function libfuzzer_trace_const_cmp1(arg0: uint8, arg1: uint8, fake_pc: uint) {
}

function libfuzzer_trace_const_cmp2(arg0: uint16, arg1: uint16, fake_pc: uint) {
}

function libfuzzer_trace_const_cmp4(arg0: uint32, arg1: uint32, fake_pc: uint) {
}

function libfuzzer_trace_const_cmp8(arg0: uint64, arg1: uint64, fake_pc: uint) {
}

function libfuzzer_hook_str_cmp(arg0: string, arg1: string, fake_pc: uint) {
}

function libfuzzer_hook_equal_fold(arg0: string, arg1: string, fake_pc: uint) {
}

//go:linkname libfuzzer_trace_cmp1 runtime.libfuzzerTraceCmp1
//go:linkname libfuzzer_trace_cmp2 runtime.libfuzzerTraceCmp2
//go:linkname libfuzzer_trace_cmp4 runtime.libfuzzerTraceCmp4
//go:linkname libfuzzer_trace_cmp8 runtime.libfuzzerTraceCmp8
//go:linkname libfuzzer_trace_const_cmp1 runtime.libfuzzerTraceConstCmp1
//go:linkname libfuzzer_trace_const_cmp2 runtime.libfuzzerTraceConstCmp2
//go:linkname libfuzzer_trace_const_cmp4 runtime.libfuzzerTraceConstCmp4
//go:linkname libfuzzer_trace_const_cmp8 runtime.libfuzzerTraceConstCmp8
//go:linkname libfuzzer_hook_str_cmp runtime.libfuzzerHookStrCmp
//go:linkname libfuzzer_hook_equal_fold runtime.libfuzzerHookEqualFold
