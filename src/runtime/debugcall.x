// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64 || loong64 || ppc64le || ppc64

// Translated from go1.27.5 src/runtime/debugcall.go
module runtime

import internal.abi
import internal.runtime.sys
import unsafe

const DEBUG_CALL_SYSTEM_STACK = "executing on Go runtime stack"

const DEBUG_CALL_UNKNOWN_FUNC = "call from unknown function"

const DEBUG_CALL_RUNTIME = "call from within the Go runtime"

const DEBUG_CALL_UNSAFE_POINT = "call not at safe point"

//go:linkname debug_call_v2 runtime.debugCallV2
extern function debug_call_v2()

//go:linkname debug_call_panicked runtime.debugCallPanicked
extern function debug_call_panicked(val: any)

//go:linkname debug_call_check runtime.debugCallCheck
// debug_call_check checks whether it is safe to inject a debugger
// function call with return PC pc. If not, it returns a string
// explaining why.
//go:nosplit
function debug_call_check(mutable pc: uintptr) -> string {
    if getg() != getg().m.curg {
        return DEBUG_CALL_SYSTEM_STACK
    }
    {
        let sp = sys::get_caller_sp()
        if not (getg().stack.lo < sp and sp <= getg().stack.hi) {
            return DEBUG_CALL_SYSTEM_STACK
        }
    }
    let mutable ret: string = ""
    systemstack(function() {
        let f = findfunc(pc)
        if not f.valid() {
            ret = DEBUG_CALL_UNKNOWN_FUNC
            return
        }
        let name = funcname(f)
        when name is {
            "debugCall32" | "debugCall64" | "debugCall128" | "debugCall256" | "debugCall512" | "debugCall1024" | "debugCall2048" | "debugCall4096" | "debugCall8192" | "debugCall16384" | "debugCall32768" | "debugCall65536" => {
                return
            }
        }
        {
            let pfx = "runtime."
            if name.length() > pfx.length() and name[..<pfx.length()] == pfx {
                ret = DEBUG_CALL_RUNTIME
                return
            }
        }
        if pc != f.entry() {
            pc -= 1
        }
        let up = pcdatavalue(f, abi::PCDATA_UNSAFE_POINT, pc)
        if up != abi::UNSAFE_POINT_SAFE {
            ret = DEBUG_CALL_UNSAFE_POINT
        }
    })
    return ret
}

//go:linkname debug_call_wrap runtime.debugCallWrap
// debug_call_wrap starts a new task to run a debug call and blocks
// the calling task. On the task, it prepares to recover
// panics from the debug call, and then calls the call dispatching
// function at PC dispatch.
// This must be deeply nosplit because there are untyped values on the
// stack from debugCallV2.
//go:nosplit
function debug_call_wrap(dispatch: uintptr) {
    let mutable locked_ext: uint32 = 0
    let callerpc = sys::get_caller_pc()
    let mutable gp = getg()
    lock_os_thread_inner()
    systemstack(function() {
        let mutable fn = debug_call_wrap1
        let mutable newg = newproc1(*((&fn) as unsafe::Pointer as &&Funcval), gp, callerpc, false, WAIT_REASON_ZERO)
        let args = &DebugCallWrapArgs { dispatch: dispatch, calling_g: gp }
        newg.param = args as unsafe::Pointer
        let mutable mp = gp.m
        if mp != gp.lockedm.ptr() {
            throw("inconsistent lockedm")
        }
        locked_ext = mp.locked_ext
        mp.locked_ext = 0
        mp.lockedg.set(newg)
        newg.lockedm.set(mp)
        gp.lockedm = 0
        gp.async_safe_point = true
        gp.schedlink.set(newg)
    })
    mcall(function(mutable gp: &G) {
        let newg = gp.schedlink.ptr()
        gp.schedlink = 0
        let trace = trace_acquire()
        if trace.ok() {
            trace.go_park(TRACE_BLOCK_DEBUG_CALL, 1)
        }
        cas_g_to_waiting(gp, GRUNNING, WAIT_REASON_DEBUG_CALL)
        if trace.ok() {
            trace_release(trace)
        }
        dropg()
        execute(newg, true)
    })
    let mutable mp = gp.m
    mp.locked_ext = locked_ext
    mp.lockedg.set(gp)
    gp.lockedm.set(mp)
    unlock_os_thread_inner()
    gp.async_safe_point = false
}

struct DebugCallWrapArgs {
    dispatch: uintptr,
    calling_g: &G,
}

//go:linkname debug_call_wrap1 runtime.debugCallWrap1
// debug_call_wrap1 is the continuation of debugCallWrap on the callee
// task.
function debug_call_wrap1() {
    let mutable gp = getg()
    let args = gp.param as &DebugCallWrapArgs
    let dispatch = args.dispatch
    let calling_g = args.calling_g
    gp.param = nil
    debug_call_wrap2(dispatch)
    getg().schedlink.set(calling_g)
    mcall(function(mutable gp: &G) {
        let calling_g = gp.schedlink.ptr()
        gp.schedlink = 0
        if gp.lockedm != 0 {
            gp.lockedm = 0
            gp.m.lockedg = 0
        }
        let mutable trace = trace_acquire()
        if trace.ok() {
            trace.go_sched()
        }
        casgstatus(gp, GRUNNING, GRUNNABLE)
        if trace.ok() {
            trace_release(trace)
        }
        dropg()
        lock(&sched.lock)
        globrunqput(gp)
        unlock(&sched.lock)
        trace = trace_acquire()
        casgstatus(calling_g, GWAITING, GRUNNABLE)
        if trace.ok() {
            trace.go_unpark(calling_g, 0)
            trace_release(trace)
        }
        execute(calling_g, true)
    })
}

//go:linkname debug_call_wrap2 runtime.debugCallWrap2
function debug_call_wrap2(dispatch: uintptr) {
    let mutable dispatch_f: () -> unit = nil
    let mutable dispatch_fv = Funcval { fn: dispatch }
    *((&dispatch_f) as unsafe::Pointer as &unsafe::Pointer) = noescape((&dispatch_fv) as unsafe::Pointer)
    let mutable ok: boolean = false
    defer function() {
        if not ok {
            let err = recover()
            debug_call_panicked(err)
        }
    }()
    dispatch_f()
    ok = true
}
