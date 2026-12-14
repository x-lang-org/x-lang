// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 && linux

// Translated from go1.27.5 src/runtime/export_debug_amd64_test.go
module runtime

import internal.abi
import internal.goarch
import unsafe

struct SigContext {
    saved_regs: Sigcontext,
    saved_fp: Fpstate1,
}

//go:linkname sigctxt_set_context_register runtime.sigctxtSetContextRegister
function sigctxt_set_context_register(mutable ctxt: &Sigctxt, x: uint64) {
    ctxt.regs().rdx = x
}

//go:linkname sigctxt_at_trap_instruction runtime.sigctxtAtTrapInstruction
function sigctxt_at_trap_instruction(mutable ctxt: &Sigctxt) -> boolean {
    return *((ctxt.rip() - 1) as uintptr as unsafe::Pointer as &byte) == 0xcc
}

//go:linkname sigctxt_status runtime.sigctxtStatus
function sigctxt_status(mutable ctxt: &Sigctxt) -> uint64 {
    return ctxt.r12()
}

function (mutable h: &DebugCallHandler).save_sig_context(mutable ctxt: &Sigctxt) {
    let rsp = ctxt.rsp() - goarch::PTR_SIZE
    *(rsp as uintptr as unsafe::Pointer as &uint64) = ctxt.rip()
    ctxt.set_rsp(rsp)
    *((rsp - 16) as uintptr as unsafe::Pointer as &uintptr) = h.arg_size
    h.sig_ctxt.saved_regs = *ctxt.regs()
    h.sig_ctxt.saved_fp = *h.sig_ctxt.saved_regs.fpstate
    h.sig_ctxt.saved_regs.fpstate = nil
}

// case 0
function (h: &DebugCallHandler).debug_call_run(mutable ctxt: &Sigctxt) {
    let mutable rsp = ctxt.rsp()
    memmove_inner(rsp as uintptr as unsafe::Pointer, h.argp, h.arg_size)
    if h.reg_args != nil {
        store_reg_args(ctxt.regs(), h.reg_args)
    }
    rsp -= goarch::PTR_SIZE
    ctxt.set_rsp(rsp)
    *(rsp as uintptr as unsafe::Pointer as &uint64) = ctxt.rip()
    ctxt.set_rip(h.fv.fn as uint64)
    sigctxt_set_context_register(ctxt, h.fv as unsafe::Pointer as uintptr as uint64)
}

// case 1
function (h: &DebugCallHandler).debug_call_return(mutable ctxt: &Sigctxt) {
    let rsp = ctxt.rsp()
    memmove_inner(h.argp, rsp as uintptr as unsafe::Pointer, h.arg_size)
    if h.reg_args != nil {
        load_reg_args(h.reg_args, ctxt.regs())
    }
}

// case 2
function (mutable h: &DebugCallHandler).debug_call_panic_out(mutable ctxt: &Sigctxt) {
    let rsp = ctxt.rsp()
    memmove_inner((&h.panic) as unsafe::Pointer, rsp as uintptr as unsafe::Pointer, 2 * goarch::PTR_SIZE)
}

// case 8
function (mutable h: &DebugCallHandler).debug_call_unsafe(mutable ctxt: &Sigctxt) {
    let rsp = ctxt.rsp()
    let reason = *(rsp as uintptr as unsafe::Pointer as &string)
    h.err = reason as PlainError
}

// case 16
function (h: &DebugCallHandler).restore_sig_context(mutable ctxt: &Sigctxt) {
    let rip = ctxt.rip()
    let rsp = ctxt.rsp()
    let mutable fp = ctxt.regs().fpstate
    *ctxt.regs() = h.sig_ctxt.saved_regs
    ctxt.regs().fpstate = fp
    *fp = h.sig_ctxt.saved_fp
    ctxt.set_rip(rip)
    ctxt.set_rsp(rsp)
}

//go:linkname store_reg_args runtime.storeRegArgs
// store_reg_args sets up argument registers in the signal
// context state from an abi.RegArgs.
// Both src and dst must be non-nil.
function store_reg_args(mutable dst: &Sigcontext, src: &abi::RegArgs) {
    dst.rax = src.ints[0] as uint64
    dst.rbx = src.ints[1] as uint64
    dst.rcx = src.ints[2] as uint64
    dst.rdi = src.ints[3] as uint64
    dst.rsi = src.ints[4] as uint64
    dst.r8 = src.ints[5] as uint64
    dst.r9 = src.ints[6] as uint64
    dst.r10 = src.ints[7] as uint64
    dst.r11 = src.ints[8] as uint64
    for i in 0..<src.floats.length() {
        dst.fpstate.xmm[i].element[0] = (src.floats[i] >> 0) as uint32
        dst.fpstate.xmm[i].element[1] = (src.floats[i] >> 32) as uint32
    }
}

//go:linkname load_reg_args runtime.loadRegArgs
function load_reg_args(mutable dst: &abi::RegArgs, src: &Sigcontext) {
    dst.ints[0] = src.rax as uintptr
    dst.ints[1] = src.rbx as uintptr
    dst.ints[2] = src.rcx as uintptr
    dst.ints[3] = src.rdi as uintptr
    dst.ints[4] = src.rsi as uintptr
    dst.ints[5] = src.r8 as uintptr
    dst.ints[6] = src.r9 as uintptr
    dst.ints[7] = src.r10 as uintptr
    dst.ints[8] = src.r11 as uintptr
    for i in 0..<dst.floats.length() {
        dst.floats[i] = (src.fpstate.xmm[i].element[0] as uint64) << 0
        dst.floats[i] |= (src.fpstate.xmm[i].element[1] as uint64) << 32
    }
}
