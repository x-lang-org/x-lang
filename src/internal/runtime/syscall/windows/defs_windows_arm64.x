// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/windows/defs_windows_arm64.go
module windows

import internal.goarch
import unsafe

// NOTE(rsc): CONTEXT_CONTROL is actually 0x400001 and should include PC, SP, and LR.
// However, empirically, LR doesn't come along on Windows 10
// unless you also set CONTEXT_INTEGER (0x400002).
// Without LR, we skip over the next-to-bottom function in profiles
// when the bottom function is frameless.
// So we set both here, to make a working CONTEXT_CONTROL.
export const CONTEXT_CONTROL = 0x400003

export struct Neon128 {
    export low: uint64,
    export high: int64,
}

// See https://docs.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-arm64_nt_context
export struct Context {
    export context_flags: uint32,
    export cpsr: uint32,
    export x: [uint64; 31],
    export x_sp: uint64,
    export pc: uint64,
    export v: [Neon128; 32],
    export fpcr: uint32,
    export fpsr: uint32,
    export bcr: [uint32; 8],
    export bvr: [uint64; 8],
    export wcr: [uint32; 2],
    export wvr: [uint64; 2],
}

export function (c: &Context).pc_inner() -> uintptr {
    return c.pc as uintptr
}

export function (c: &Context).sp() -> uintptr {
    return c.x_sp as uintptr
}

export function (c: &Context).lr() -> uintptr {
    return c.x[30] as uintptr
}

export function (mutable c: &Context).set_pc(x: uintptr) {
    c.pc = x as uint64
}

export function (mutable c: &Context).set_sp(x: uintptr) {
    c.x_sp = x as uint64
}

export function (mutable c: &Context).set_lr(x: uintptr) {
    c.x[30] = x as uint64
}

export function (mutable c: &Context).set_fp(x: uintptr) {
    c.x[29] = x as uint64
}

export function (mutable c: &Context).push_call(target_pc: uintptr, resume_pc: uintptr) {
    let sp = c.sp() - goarch::STACK_ALIGN
    c.set_sp(sp)
    *(sp as unsafe::Pointer as &uint64) = c.lr() as uint64
    c.set_lr(resume_pc)
    c.set_pc(target_pc)
}

export struct DISPATCHER_CONTEXT {
    export control_pc: uint64,
    export image_base: uint64,
    export function_entry: uintptr,
    export establisher_frame: uint64,
    export target_ip: uint64,
    export context: &Context,
    export language_handler: uintptr,
    export handler_data: uintptr,
}

export function (c: &DISPATCHER_CONTEXT).ctx() -> &Context {
    return c.context
}
