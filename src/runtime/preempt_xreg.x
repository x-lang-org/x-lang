// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64 || loong64
// This provides common support for architectures that use extended register
// state in asynchronous preemption.
//
// While asynchronous preemption stores general-purpose (GP) registers on the
// preempted goroutine's own stack, extended register state can be used to save
// non-GP state off the stack. In particular, this is meant for large vector
// register files. This memory is conservatively scanned to enable using
// non-GP registers for operations that may involve pointers.
//
// For an architecture to support extended register state, it must provide a Go
// definition of an xRegState type for storing the state, and its asyncPreempt
// implementation must write this register state to p.xRegs.scratch.

// X 0.0.2 — src/runtime/preempt_xreg.x
module runtime

import internal.abi
import internal.runtime.sys
import unsafe

// XRegState is long-lived extended register state. It is allocated off-heap and
// manually managed.
struct XRegState {
    _: sys::NotInHeap,
    regs: XRegs,
}

// XRegPerG_inner stores extended register state while a task is asynchronously
// preempted. This is nil otherwise, so we can reuse a (likely small) pool of
// xRegState objects.
struct XRegPerG_inner {
    state: &XRegState,
}

struct XRegPerP {
    scratch: XRegs,
    cache: &XRegState,
}

//x:linkname x_reg_alloc runtime.xRegAlloc
// x_reg_alloc allocates xRegState objects.
let mutable x_reg_alloc: struct { lock: Mutex_inner, alloc: Fixalloc }

//x:linkname x_reg_init_alloc runtime.xRegInitAlloc
function x_reg_init_alloc() {
    lock_init(&x_reg_alloc.lock, LOCK_RANK_X_REG_ALLOC)
    x_reg_alloc.alloc.init(unsafe::sizeof(XRegState {}), nil, nil, &memstats.other_sys)
}

//x:linkname x_reg_save runtime.xRegSave
// x_reg_save saves the extended register state on this P to gp.
// This must run on the system stack because it assumes the P won't change.
//x:systemstack
function x_reg_save(mutable gp: &G_inner) {
    if gp.x_regs.state != nil {
        throw("gp.xRegState.p != nil on async preempt")
    }
    let mutable dest: &XRegState = nil
    let mutable pp = gp.m.p.ptr()
    if pp.x_regs.cache != nil {
        dest = pp.x_regs.cache
        pp.x_regs.cache = nil
    } else {
        lock_inner(&x_reg_alloc.lock)
        dest = x_reg_alloc.alloc.alloc() as &XRegState
        unlock_inner(&x_reg_alloc.lock)
    }
    dest.regs = pp.x_regs.scratch
    gp.x_regs.state = dest
}

//x:linkname x_reg_restore runtime.xRegRestore
// x_reg_restore prepares the extended register state on gp to be restored.
// It moves the state to gp.m.p.xRegs.cache where `async_preempt` expects to find
// it. This means nothing else may use the cache between this call and the
// return to asyncPreempt. This is not quite symmetric with `x_reg_save`, which
// uses gp.m.p.xRegs.scratch. By using cache instead, we save a block copy.
// This is called with asyncPreempt on the stack and thus must not grow the
// stack.
//x:nosplit
function x_reg_restore(mutable gp: &G_inner) {
    if gp.x_regs.state == nil {
        throw("gp.xRegState.p == nil on return from async preempt")
    }
    let mutable pp = gp.m.p.ptr()
    if pp.x_regs.cache != nil {
        systemstack(function() {
            pp.x_regs.free()
        })
    }
    pp.x_regs.cache = gp.x_regs.state
    gp.x_regs.state = nil
}

function (mutable x_regs: &XRegPerP).free() {
    if x_regs.cache != nil {
        lock_inner(&x_reg_alloc.lock)
        x_reg_alloc.alloc.free(x_regs.cache as unsafe::Pointer)
        x_regs.cache = nil
        unlock_inner(&x_reg_alloc.lock)
    }
}

//x:linkname x_reg_scan runtime.xRegScan
// x_reg_scan conservatively scans the extended register state.
// This is supposed to be called only by scanstack when it handles async preemption.
function x_reg_scan(mutable gp: &G_inner, gcw: &GcWork, state: &StackScanState) {
    if gp.x_regs.state == nil {
        let mutable u = Unwinder {}
        {
            u.init(gp, 0)
            while u.valid() {
                if u.frame.fn.valid() and u.frame.fn.func_field.func_id == abi::FUNC_ID_DEBUG_CALL_V2 {
                    return
                }
                u.next()
            }
        }
        println("runtime: gp=", gp, ", goid=", gp.goid)
        throw("gp.xRegs.state == nil on a scanstack attempt during async preemption")
    }
    let b = (&gp.x_regs.state.regs) as unsafe::Pointer as uintptr
    let n = unsafe::sizeof(gp.x_regs.state.regs) as uintptr
    if DEBUG_SCAN_CONSERVATIVE {
        print("begin scan xRegs of goroutine ", gp.goid, " at [", b as hex, ",", (b + n) as hex, ")\n")
    }
    scan_conservative(b, n, nil, gcw, state)
    if DEBUG_SCAN_CONSERVATIVE {
        print("end scan xRegs of goroutine ", gp.goid, "\n")
    }
}
