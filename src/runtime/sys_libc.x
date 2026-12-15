// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || openbsd

// X 0.0.2 — src/runtime/sys_libc.x
module runtime

import internal.runtime.sys
import unsafe

//x:linkname libc_call runtime.libcCall
// Call fn with arg as its argument. Return what fn returns.
// fn is the raw pc value of the entry point of the desired function.
// Switches to the system stack, if not already there.
// Preserves the calling point as the location where a profiler traceback will begin.
//x:nosplit
function libc_call(fn: unsafe::Pointer, arg: unsafe::Pointer) -> int32 {
    let gp = getg_inner()
    let mutable mp: &M_inner = nil
    if gp != nil {
        mp = gp.m
    }
    if mp != nil and mp.libcallsp == 0 {
        mp.libcallg.set(gp)
        mp.libcallpc = sys::get_caller_pc()
        mp.libcallsp = sys::get_caller_sp()
    } else {
        mp = nil
    }
    let res = asmcgocall(fn, arg)
    if mp != nil {
        mp.libcallsp = 0
    }
    return res
}
