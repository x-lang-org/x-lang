// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (ppc64le || ppc64) && linux

// Translated from go1.27.5 src/runtime/export_debug_ppc64x_test.go
module runtime

import internal.abi
import internal.goarch
import math
import unsafe

struct SigContext {
    saved_regs: Sigcontext,
}

//go:linkname sigctxt_set_context_register runtime.sigctxtSetContextRegister
function sigctxt_set_context_register(mutable ctxt: &Sigctxt, x: uint64) {
    ctxt.regs().gpr[11] = x
}

//go:linkname sigctxt_at_trap_instruction runtime.sigctxtAtTrapInstruction
function sigctxt_at_trap_instruction(mutable ctxt: &Sigctxt) -> boolean {
    return *(ctxt.sigpc() as unsafe::Pointer as &uint32) == 0x7fe00008
}

//go:linkname sigctxt_status runtime.sigctxtStatus
function sigctxt_status(mutable ctxt: &Sigctxt) -> uint64 {
    return ctxt.r20()
}

function (mutable h: &DebugCallHandler).save_sig_context(mutable ctxt: &Sigctxt) {
    let mutable sp = ctxt.sp()
    sp -= 4 * goarch::PTR_SIZE
    ctxt.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = ctxt.link()
    ctxt.set_link(ctxt.pc())
    *((sp - 32) as uintptr as unsafe::Pointer as &uintptr) = h.arg_size
    h.sig_ctxt.saved_regs = *ctxt.cregs()
}

// case 0
function (h: &DebugCallHandler).debug_call_run(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner(((sp as uintptr) + 32) as unsafe::Pointer, h.argp, h.arg_size)
    if h.reg_args != nil {
        store_reg_args(ctxt.cregs(), h.reg_args)
    }
    ctxt.set_link(ctxt.pc() + 4)
    ctxt.set_pc(h.fv.fn as uint64)
    sigctxt_set_context_register(ctxt, h.fv as unsafe::Pointer as uintptr as uint64)
}

// case 1
function (h: &DebugCallHandler).debug_call_return(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner(h.argp, ((sp as uintptr) + 32) as unsafe::Pointer, h.arg_size)
    if h.reg_args != nil {
        load_reg_args(h.reg_args, ctxt.cregs())
    }
    let olr = *(sp as uintptr as unsafe::Pointer as &uint64)
    ctxt.set_link(olr)
    let pc = ctxt.pc()
    ctxt.set_pc(pc + 4)
}

// case 2
function (mutable h: &DebugCallHandler).debug_call_panic_out(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner((&h.panic) as unsafe::Pointer, ((sp as uintptr) + 32) as unsafe::Pointer, 2 * goarch::PTR_SIZE)
    ctxt.set_pc(ctxt.pc() + 4)
}

// case 8
function (mutable h: &DebugCallHandler).debug_call_unsafe(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    let reason = *(((sp as uintptr) + 40) as unsafe::Pointer as &string)
    h.err = reason as PlainError
    ctxt.set_pc(ctxt.pc() + 4)
}

// case 16
function (h: &DebugCallHandler).restore_sig_context(mutable ctxt: &Sigctxt) {
    let pc = ctxt.pc()
    let sp = ctxt.sp()
    *ctxt.cregs() = h.sig_ctxt.saved_regs
    ctxt.set_pc(pc + 4)
    ctxt.set_sp(sp)
}

//go:linkname store_reg_args runtime.storeRegArgs
// store_reg_args sets up argument registers in the signal
// context state from an abi.RegArgs.
// Both src and dst must be non-nil.
function store_reg_args(mutable dst: &Sigcontext, src: &abi::RegArgs) {
    {
        let mutable i = 0
        while i < 12 {
            if i > 7 {
                dst.gp_regs[i + 6] = src.ints[i] as uint64
            } else {
                dst.gp_regs[i + 3] = src.ints[i] as uint64
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 12 {
            dst.fp_regs[i + 1] = math::float64frombits(src.floats[i])
            i += 1
        }
    }
}

//go:linkname load_reg_args runtime.loadRegArgs
function load_reg_args(mutable dst: &abi::RegArgs, src: &Sigcontext) {
    for i in 0..<([integer; 12])::zero().length() {
        if i > 7 {
            dst.ints[i] = src.gp_regs[i + 6] as uintptr
        } else {
            dst.ints[i] = src.gp_regs[i + 3] as uintptr
        }
    }
    for i in 0..<([integer; 12])::zero().length() {
        dst.floats[i] = math::float64bits(src.fp_regs[i + 1])
    }
}
