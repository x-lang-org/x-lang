// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build loong64 && linux

// Translated from go1.27.5 src/runtime/export_debug_loong64_test.go
module runtime

import internal.abi
import internal.goarch
import unsafe

struct SigContext {
    saved_regs: Sigcontext,
}

//go:linkname sigctxt_set_context_register runtime.sigctxtSetContextRegister
function sigctxt_set_context_register(mutable ctxt: &Sigctxt, x: uint64) {
    ctxt.regs().sc_regs[29] = x
}

//go:linkname sigctxt_at_trap_instruction runtime.sigctxtAtTrapInstruction
function sigctxt_at_trap_instruction(mutable ctxt: &Sigctxt) -> boolean {
    return *(ctxt.sigpc() as unsafe::Pointer as &uint32) == 0x002a0000
}

//go:linkname sigctxt_status runtime.sigctxtStatus
function sigctxt_status(mutable ctxt: &Sigctxt) -> uint64 {
    return ctxt.r19()
}

function (mutable h: &DebugCallHandler).save_sig_context(mutable ctxt: &Sigctxt) {
    let mutable sp = ctxt.sp()
    sp -= goarch::PTR_SIZE
    ctxt.set_sp(sp)
    *(sp as uintptr as unsafe::Pointer as &uint64) = ctxt.link()
    ctxt.set_link(ctxt.pc())
    *((sp - 8) as uintptr as unsafe::Pointer as &uintptr) = h.arg_size
    h.sig_ctxt.saved_regs = *ctxt.regs()
}

// case 0
function (h: &DebugCallHandler).debug_call_run(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner(((sp as uintptr) + 8) as unsafe::Pointer, h.argp, h.arg_size)
    if h.reg_args != nil {
        store_reg_args(ctxt.regs(), h.reg_args)
    }
    ctxt.set_link(ctxt.pc() + 4)
    ctxt.set_pc(h.fv.fn as uint64)
    sigctxt_set_context_register(ctxt, h.fv as unsafe::Pointer as uintptr as uint64)
}

// case 1
function (h: &DebugCallHandler).debug_call_return(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner(h.argp, ((sp as uintptr) + 8) as unsafe::Pointer, h.arg_size)
    if h.reg_args != nil {
        load_reg_args(h.reg_args, ctxt.regs())
    }
    let olr = *(sp as uintptr as unsafe::Pointer as &uint64)
    ctxt.set_link(olr)
    let pc = ctxt.pc()
    ctxt.set_pc(pc + 4)
}

// case 2
function (mutable h: &DebugCallHandler).debug_call_panic_out(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    memmove_inner((&h.panic) as unsafe::Pointer, ((sp as uintptr) + 8) as unsafe::Pointer, 2 * goarch::PTR_SIZE)
    ctxt.set_pc(ctxt.pc() + 4)
}

// case 8
function (mutable h: &DebugCallHandler).debug_call_unsafe(mutable ctxt: &Sigctxt) {
    let sp = ctxt.sp()
    let reason = *(((sp as uintptr) + 8) as unsafe::Pointer as &string)
    h.err = reason as PlainError
    ctxt.set_pc(ctxt.pc() + 4)
}

// case 16
function (h: &DebugCallHandler).restore_sig_context(mutable ctxt: &Sigctxt) {
    let pc = ctxt.pc()
    let sp = ctxt.sp()
    *ctxt.regs() = h.sig_ctxt.saved_regs
    ctxt.set_pc(pc + 4)
    ctxt.set_sp(sp)
}

//go:linkname get_val32 runtime.getVal32
function get_val32(base: uintptr, off: uintptr) -> uint32 {
    return *((base + off) as unsafe::Pointer as &uint32)
}

//go:linkname get_val64 runtime.getVal64
function get_val64(base: uintptr, off: uintptr) -> uint64 {
    return *((base + off) as unsafe::Pointer as &uint64)
}

//go:linkname set_val64 runtime.setVal64
function set_val64(base: uintptr, off: uintptr, val: uint64) {
    *((base + off) as unsafe::Pointer as &uint64) = val
}

export const INVALID_MAGIC: uint32 = 0

export const FPU_CTX_MAGIC = 0x46505501

export const LSX_CTX_MAGIC = 0x53580001

export const LASX_CTX_MAGIC = 0x41535801

export const LBT_CTX_MAGIC = 0x42540001

export const SCTX_INFO_SIZE = 4 + 4 + 8

export const FPU_CTX_SIZE = 8 * 32 + 8 + 4

export const LSX_CTX_SIZE = 8 * 64 + 8 + 4

export const LASX_CTX_SIZE = 8 * 128 + 8 + 4

export const LBT_CTX_SIZE = 8 * 4 + 4 + 4

//go:linkname store_reg_args runtime.storeRegArgs
// store_reg_args sets up argument registers in the signal context state
// from an abi.RegArgs.
// Both src and dst must be non-nil.
function store_reg_args(mutable dst: &Sigcontext, src: &abi::RegArgs) {
    {
        let mutable i = 0
        while i < abi::INT_ARG_REGS {
            dst.sc_regs[i + 4] = src.ints[i] as uint64
            i += 1
        }
    }
    let mutable offset = 0 as uintptr
    let base_addr = (&dst.sc_extcontext) as unsafe::Pointer as uintptr
    loop {
        let magic = get_val32(base_addr, offset)
        let size = get_val32(base_addr, offset + 4)
        when magic is {
            INVALID_MAGIC => {
                return
            }
            FPU_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        set_val64(base_addr, ((i * 8) as uintptr) + offset, src.floats[i])
                        i += 1
                    }
                }
                return
            }
            LSX_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        set_val64(base_addr, ((i * 16) as uintptr) + offset, src.floats[i])
                        i += 1
                    }
                }
                return
            }
            LASX_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        set_val64(base_addr, ((i * 32) as uintptr) + offset, src.floats[i])
                        i += 1
                    }
                }
                return
            }
            LBT_CTX_MAGIC => {
                offset += size as uintptr
            }
        }
    }
}

//go:linkname load_reg_args runtime.loadRegArgs
function load_reg_args(mutable dst: &abi::RegArgs, mutable src: &Sigcontext) {
    {
        let mutable i = 0
        while i < abi::INT_ARG_REGS {
            dst.ints[i] = src.sc_regs[i + 4] as uintptr
            i += 1
        }
    }
    let mutable offset = 0 as uintptr
    let base_addr = (&src.sc_extcontext) as unsafe::Pointer as uintptr
    loop {
        let magic = get_val32(base_addr, offset)
        let size = get_val32(base_addr, offset + 4)
        when magic is {
            INVALID_MAGIC => {
                return
            }
            FPU_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        dst.floats[i] = get_val64(base_addr, ((i * 8) as uintptr) + offset)
                        i += 1
                    }
                }
                return
            }
            LSX_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        dst.floats[i] = get_val64(base_addr, ((i * 16) as uintptr) + offset)
                        i += 1
                    }
                }
                return
            }
            LASX_CTX_MAGIC => {
                offset += SCTX_INFO_SIZE
                {
                    let mutable i = 0
                    while i < abi::FLOAT_ARG_REGS {
                        dst.floats[i] = get_val64(base_addr, ((i * 32) as uintptr) + offset)
                        i += 1
                    }
                }
                return
            }
            LBT_CTX_MAGIC => {
                offset += size as uintptr
            }
        }
    }
}
