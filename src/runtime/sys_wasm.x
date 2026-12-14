// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sys_wasm.go
module runtime

import internal.goarch
import internal.runtime.sys
import unsafe

struct M0Stack {
    _pad0: [byte; 8192 * sys::STACK_GUARD_MULTIPLIER],
}

//go:linkname wasm_stack runtime.wasmStack
let mutable wasm_stack: M0Stack

//go:linkname wasm_div runtime.wasmDiv
extern function wasm_div()

//go:linkname wasm_trunc_s runtime.wasmTruncS
extern function wasm_trunc_s()

//go:linkname wasm_trunc_u runtime.wasmTruncU
extern function wasm_trunc_u()

//go:linkname wasm_exit runtime.wasmExit
//go:wasmimport gojs runtime.wasmExit
extern function wasm_exit(code: int32)

// adjust Gobuf as it if executed a call to fn with context ctxt
// and then stopped before the first instruction in fn.
function gostartcall(mutable buf: &Gobuf, fn: unsafe::Pointer, ctxt: unsafe::Pointer) {
    let mutable sp = buf.sp
    sp -= goarch::PTR_SIZE
    *(sp as unsafe::Pointer as &uintptr) = buf.pc
    buf.sp = sp
    buf.pc = fn as uintptr
    buf.ctxt = ctxt
}

//go:linkname not_initialized runtime.notInitialized
extern function not_initialized()

//go:linkname not_initialized1 runtime.notInitialized1
// Called if a wasmexport function is called before runtime initialization
//go:nosplit
function not_initialized1() {
    write_err_str("runtime: wasmexport function called before runtime initialization\n")
    if isarchive or islibrary {
        write_err_str("\tcall _initialize first\n")
    } else {
        write_err_str("\tcall _start first\n")
    }
}
