// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/os_solaris.x
module runtime

import internal.runtime.sys
import unsafe

struct Mts {
    tv_sec: int64,
    tv_nsec: int64,
}

struct Mscratch {
    v: [uintptr; 6],
}

struct MOS {
    waitsema: uintptr,
    perrno: &int32,
    libcall: Libcall,
    ts: Mts,
    scratch: Mscratch,
}

type LibcFunc = uintptr

//x:linkname asmsysvicall6x runtime.asmsysvicall6
let mutable asmsysvicall6x: LibcFunc

extern function asmsysvicall6()

//x:nosplit
function sysvicall0(fn: &LibcFunc) -> uintptr {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 0
    libcall.args = fn as unsafe::Pointer as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return libcall.r1
}

//x:nosplit
function sysvicall1(fn: &LibcFunc, a1: uintptr) -> uintptr {
    let (r1, _) = sysvicall1_err(fn, a1)
    return r1
}

//x:linkname sysvicall1_err runtime.sysvicall1Err
// sysvicall1_err returns both the system call result and the errno value.
// This is used by sysvicall1 and pipe.
//x:nosplit
function sysvicall1_err(fn: &LibcFunc, mutable a1: uintptr) -> (uintptr, uintptr) {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 1
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return (libcall.r1, libcall.err)
}

//x:nosplit
function sysvicall2(fn: &LibcFunc, a1: uintptr, a2: uintptr) -> uintptr {
    let (r1, _) = sysvicall2_err(fn, a1, a2)
    return r1
}

//x:linkname sysvicall2_err runtime.sysvicall2Err
// sysvicall2_err returns both the system call result and the errno value.
// This is used by sysvicall2 and pipe2.
function sysvicall2_err(fn: &LibcFunc, mutable a1: uintptr, a2: uintptr) -> (uintptr, uintptr) {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 2
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return (libcall.r1, libcall.err)
}

//x:nosplit
function sysvicall3(fn: &LibcFunc, a1: uintptr, a2: uintptr, a3: uintptr) -> uintptr {
    let (r1, _) = sysvicall3_err(fn, a1, a2, a3)
    return r1
}

//x:linkname sysvicall3_err runtime.sysvicall3Err
// sysvicall3_err returns both the system call result and the errno value.
// This is used by sysvicall3 and write1.
function sysvicall3_err(fn: &LibcFunc, mutable a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr) {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 3
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return (libcall.r1, libcall.err)
}

//x:nosplit
//x:cgo_unsafe_args
function sysvicall4(fn: &LibcFunc, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr) -> uintptr {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 4
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return libcall.r1
}

//x:nosplit
//x:cgo_unsafe_args
function sysvicall5(fn: &LibcFunc, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> uintptr {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 5
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return libcall.r1
}

//x:nosplit
//x:cgo_unsafe_args
function sysvicall6(fn: &LibcFunc, mutable a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> uintptr {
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
    let mutable libcall = Libcall {}
    libcall.fn = fn as unsafe::Pointer as uintptr
    libcall.n = 6
    libcall.args = noescape((&a1) as unsafe::Pointer) as uintptr
    asmcgocall((&asmsysvicall6x) as unsafe::Pointer, (&libcall) as unsafe::Pointer)
    if mp != nil {
        mp.libcallsp = 0
    }
    return libcall.r1
}

function issetugid() -> int32 {
    return sysvicall0(&libc_issetugid) as int32
}

//x:cgo_unsafe_args
//x:cgo_unsafe_args
