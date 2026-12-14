// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package windows provides the syscall primitives required for the runtime.

// Translated from go1.27.5 src/internal/runtime/syscall/windows/syscall_windows.go
module windows

import internal.abi
import unsafe as _

// StdCallInfo is a structure used to pass parameters to the system call.
export struct StdCallInfo {
    export fn: uintptr,
    export n: uintptr,
    export args: uintptr,
    export r1: uintptr,
    export r2: uintptr,
}

//go:linkname std_call internal/runtime/syscall/windows.StdCall
// std_call calls a function using Windows' stdcall convention.
// The calling thread's last-error code value is cleared before calling the function,
// and stored in the return value.
//go:noescape
export extern function std_call(fn: &StdCallInfo) -> uint32

// asmstdcall is the function pointer for `asm_std_call_addr`.
// The calling thread's last-error code value is cleared before calling the function,
// and returned in the C ABI return register (not via Go stack convention).
// This function is not called directly from Go; it is either jumped to from
// `std_call` or called from C via `asm_std_call_addr`.
extern function asmstdcall(fn: &StdCallInfo)

//go:linkname asm_std_call_addr internal/runtime/syscall/windows.AsmStdCallAddr
// asm_std_call_addr is the address of a function that accepts a pointer
// to `StdCallInfo` stored on the stack following the C calling convention,
// and calls the function using Windows' stdcall calling convention.
// Shouldn't be called directly from Go.
export function asm_std_call_addr() -> uintptr {
    return abi::func_pcabi0(asmstdcall)
}
