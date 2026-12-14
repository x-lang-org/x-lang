// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build libfuzzer

// Translated from go1.27.5 src/runtime/libfuzzer.go
module runtime

import unsafe

//go:linkname libfuzzer_call_with_two_byte_buffers runtime.libfuzzerCallWithTwoByteBuffers
extern function libfuzzer_call_with_two_byte_buffers(fn: &byte, start: &byte, end: &byte)

//go:linkname libfuzzer_call_trace_int_cmp runtime.libfuzzerCallTraceIntCmp
extern function libfuzzer_call_trace_int_cmp(fn: &byte, arg0: uintptr, arg1: uintptr, fake_pc: uintptr)

//go:linkname libfuzzer_call4 runtime.libfuzzerCall4
extern function libfuzzer_call4(fn: &byte, fake_pc: uintptr, s1: unsafe::Pointer, s2: unsafe::Pointer, result: uintptr)

// Keep in sync with the definition of ret_sled in src/runtime/libfuzzer_amd64.s
const RET_SLED_SIZE = 512

//go:linkname libfuzzer_trace_cmp1 runtime.libfuzzerTraceCmp1
// In libFuzzer mode, the compiler inserts calls to libfuzzerTraceCmpN and libfuzzerTraceConstCmpN
// (where N can be 1, 2, 4, or 8) for encountered integer comparisons in the code to be instrumented.
// This may result in these functions having callers that are nosplit. That is why they must be nosplit.
//go:nosplit
function libfuzzer_trace_cmp1(arg0: uint8, arg1: uint8, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_cmp1, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_cmp2 runtime.libfuzzerTraceCmp2
//go:nosplit
function libfuzzer_trace_cmp2(arg0: uint16, arg1: uint16, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_cmp2, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_cmp4 runtime.libfuzzerTraceCmp4
//go:nosplit
function libfuzzer_trace_cmp4(arg0: uint32, arg1: uint32, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_cmp4, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_cmp8 runtime.libfuzzerTraceCmp8
//go:nosplit
function libfuzzer_trace_cmp8(arg0: uint64, arg1: uint64, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_cmp8, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_const_cmp1 runtime.libfuzzerTraceConstCmp1
//go:nosplit
function libfuzzer_trace_const_cmp1(arg0: uint8, arg1: uint8, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_const_cmp1, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_const_cmp2 runtime.libfuzzerTraceConstCmp2
//go:nosplit
function libfuzzer_trace_const_cmp2(arg0: uint16, arg1: uint16, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_const_cmp2, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_const_cmp4 runtime.libfuzzerTraceConstCmp4
//go:nosplit
function libfuzzer_trace_const_cmp4(arg0: uint32, arg1: uint32, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_const_cmp4, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname libfuzzer_trace_const_cmp8 runtime.libfuzzerTraceConstCmp8
//go:nosplit
function libfuzzer_trace_const_cmp8(arg0: uint64, arg1: uint64, mutable fake_pc: uint) {
    fake_pc = fake_pc % RET_SLED_SIZE
    libfuzzer_call_trace_int_cmp(&sanitizer_cov_trace_const_cmp8, arg0 as uintptr, arg1 as uintptr, fake_pc as uintptr)
}

//go:linkname pc_tables runtime.pcTables
let mutable pc_tables: [byte]

function init() {
    libfuzzer_call_with_two_byte_buffers(&sanitizer_cov_8bit_counters_init, &start_sancov_cntrs, &stop_sancov_cntrs)
    let start = (&start_sancov_cntrs) as unsafe::Pointer
    let end = (&stop_sancov_cntrs) as unsafe::Pointer
    let size = ((end as uintptr) - (start as uintptr)) * unsafe::sizeof(0 as uintptr) * 2 + 1
    pc_tables = ([byte])::with_length(size)
    libfuzzer_call_with_two_byte_buffers(&sanitizer_cov_pcs_init, &pc_tables[0], &pc_tables[size - 1])
}

//go:linkname libfuzzer_hook_str_cmp runtime.libfuzzerHookStrCmp
// We call libFuzzer's __sanitizer_weak_hook_strcmp function which takes the
// following four arguments:
// 1. caller_pc: location of string comparison call site
// 2. s1: first string used in the comparison
// 3. s2: second string used in the comparison
// 4. result: an integer representing the comparison result. 0 indicates
// equality (comparison will ignored by libfuzzer), non-zero indicates a
// difference (comparison will be taken into consideration).
//go:nosplit
function libfuzzer_hook_str_cmp(s1: string, s2: string, fake_pc: integer) {
    if s1 != s2 {
        libfuzzer_call4(&sanitizer_weak_hook_strcmp, fake_pc as uintptr, cstring(s1), cstring(s2), 1 as uintptr)
    }
}

//go:linkname libfuzzer_hook_equal_fold runtime.libfuzzerHookEqualFold
// This function has now the same implementation as libfuzzerHookStrCmp because we lack better checks
// for case-insensitive string equality in the runtime package.
//go:nosplit
function libfuzzer_hook_equal_fold(s1: string, s2: string, fake_pc: integer) {
    if s1 != s2 {
        libfuzzer_call4(&sanitizer_weak_hook_strcmp, fake_pc as uintptr, cstring(s1), cstring(s2), 1 as uintptr)
    }
}

//go:linkname sanitizer_cov_trace_cmp1 __sanitizer_cov_trace_cmp1
//go:cgo_import_static __sanitizer_cov_trace_cmp1
let mutable sanitizer_cov_trace_cmp1: byte

//go:linkname sanitizer_cov_trace_cmp2 __sanitizer_cov_trace_cmp2
//go:cgo_import_static __sanitizer_cov_trace_cmp2
let mutable sanitizer_cov_trace_cmp2: byte

//go:linkname sanitizer_cov_trace_cmp4 __sanitizer_cov_trace_cmp4
//go:cgo_import_static __sanitizer_cov_trace_cmp4
let mutable sanitizer_cov_trace_cmp4: byte

//go:linkname sanitizer_cov_trace_cmp8 __sanitizer_cov_trace_cmp8
//go:cgo_import_static __sanitizer_cov_trace_cmp8
let mutable sanitizer_cov_trace_cmp8: byte

//go:linkname sanitizer_cov_trace_const_cmp1 __sanitizer_cov_trace_const_cmp1
//go:cgo_import_static __sanitizer_cov_trace_const_cmp1
let mutable sanitizer_cov_trace_const_cmp1: byte

//go:linkname sanitizer_cov_trace_const_cmp2 __sanitizer_cov_trace_const_cmp2
//go:cgo_import_static __sanitizer_cov_trace_const_cmp2
let mutable sanitizer_cov_trace_const_cmp2: byte

//go:linkname sanitizer_cov_trace_const_cmp4 __sanitizer_cov_trace_const_cmp4
//go:cgo_import_static __sanitizer_cov_trace_const_cmp4
let mutable sanitizer_cov_trace_const_cmp4: byte

//go:linkname sanitizer_cov_trace_const_cmp8 __sanitizer_cov_trace_const_cmp8
//go:cgo_import_static __sanitizer_cov_trace_const_cmp8
let mutable sanitizer_cov_trace_const_cmp8: byte

//go:linkname sanitizer_cov_8bit_counters_init __sanitizer_cov_8bit_counters_init
//go:cgo_import_static __sanitizer_cov_8bit_counters_init
let mutable sanitizer_cov_8bit_counters_init: byte

//go:linkname start_sancov_cntrs runtime.__start___sancov_cntrs
// start, stop markers of counters, set by the linker
let mutable start_sancov_cntrs: byte

//go:linkname stop_sancov_cntrs runtime.__stop___sancov_cntrs
let mutable stop_sancov_cntrs: byte

//go:linkname sanitizer_cov_pcs_init __sanitizer_cov_pcs_init
//go:cgo_import_static __sanitizer_cov_pcs_init
let mutable sanitizer_cov_pcs_init: byte

//go:linkname sanitizer_weak_hook_strcmp __sanitizer_weak_hook_strcmp
//go:cgo_import_static __sanitizer_weak_hook_strcmp
let mutable sanitizer_weak_hook_strcmp: byte
