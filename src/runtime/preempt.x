// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Goroutine preemption
//
// A goroutine can be preempted at any safe-point. Currently, there
// are a few categories of safe-points:
//
// 1. A blocked safe-point occurs for the duration that a goroutine is
//    descheduled, blocked on synchronization, or in a system call.
//
// 2. Synchronous safe-points occur when a running goroutine checks
//    for a preemption request.
//
// 3. Asynchronous safe-points occur at any instruction in user code
//    where the goroutine can be safely paused and a conservative
//    stack and register scan can find stack roots. The runtime can
//    stop a goroutine at an async safe-point using a signal.
//
// At both blocked and synchronous safe-points, a goroutine's CPU
// state is minimal and the garbage collector has complete information
// about its entire stack. This makes it possible to deschedule a
// goroutine with minimal space, and to precisely scan a goroutine's
// stack.
//
// Synchronous safe-points are implemented by overloading the stack
// bound check in function prologues. To preempt a goroutine at the
// next synchronous safe-point, the runtime poisons the goroutine's
// stack bound to a value that will cause the next stack bound check
// to fail and enter the stack growth implementation, which will
// detect that it was actually a preemption and redirect to preemption
// handling.
//
// Preemption at asynchronous safe-points is implemented by suspending
// the thread using an OS mechanism (e.g., signals) and inspecting its
// state to determine if the goroutine was at an asynchronous
// safe-point. Since the thread suspension itself is generally
// asynchronous, it also checks if the running goroutine wants to be
// preempted, since this could have changed. If all conditions are
// satisfied, it adjusts the signal context to make it look like the
// signaled thread just called asyncPreempt and resumes the thread.
// asyncPreempt spills all registers and enters the scheduler.
//
// (An alternative would be to preempt in the signal handler itself.
// This would let the OS save and restore the register state and the
// runtime would only need to know how to extract potentially
// pointer-containing registers from the signal context. However, this
// would consume an M for every preempted G, and the scheduler itself
// is not designed to run from a signal handler, as it tends to
// allocate memory and start threads in the preemption path.)

// X 0.0.2 — src/runtime/preempt.x
module runtime

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.stringslite
import unsafe as _

struct SuspendGState {
    g: &G_inner,
    dead: boolean,
    stopped: boolean,
}

//x:linkname suspend_g runtime.suspendG
// suspend_g suspends task gp at a safe-point and returns the
// state of the suspended task. The caller gets read access to
// the task until it calls resumeG.
// It is safe for multiple callers to attempt to suspend the same
// task at the same time. The task may execute between
// subsequent successful suspend operations. The current
// implementation grants exclusive access to the task, and hence
// multiple callers will serialize. However, the intent is to grant
// shared read access, so please don't depend on exclusive access.
// This must be called from the system stack and the user task on
// the current M (if any) must be in a preemptible state. This
// prevents deadlocks where two tasks attempt to suspend each
// other and both are in non-preemptible states. There are other ways
// to resolve this deadlock, but this seems simplest.
// TODO(austin): What if we instead required this to be called from a
// user task? Then we could deschedule the task while
// waiting instead of blocking the thread. If two tasks tried to
// suspend each other, one of them would win and the other wouldn't
// complete the suspend until it was resumed. We would have to be
// careful that they couldn't actually queue up suspend for each other
// and then both be suspended. This would also avoid the need for a
// kernel context switch in the synchronous case because we could just
// directly schedule the waiter. The context switch is unavoidable in
// the signal case.
//x:systemstack
function suspend_g(mutable gp: &G_inner) -> SuspendGState {
    {
        let mp = getg_inner().m
        if mp.curg != nil and readgstatus(mp.curg) == GRUNNING {
            throw("suspendG from non-preemptible goroutine")
        }
    }
    // See https://golang.org/cl/21503 for justification of the yield delay.
    const YIELD_DELAY = 10 * 1000
    let mutable next_yield: int64 = 0
    let mutable stopped = false
    let mutable async_m: &M_inner = nil
    let mutable async_gen: uint32 = 0
    let mutable next_preempt_m: int64 = 0
    {
        let mutable i = 0
        loop {
            {
                let mutable s = readgstatus(gp)
                when s is {
                    GDEAD | GDEADEXTRA => {
                        return SuspendGState { dead: true }
                    }
                    GCOPYSTACK => {
                    }
                    GPREEMPTED => {
                        if not cas_g_from_preempted(gp, GPREEMPTED, GWAITING) {
                            break
                        }
                        stopped = true
                        s = GWAITING
                        {
                            if not castogscanstatus(gp, s, s | GSCAN) {
                                break
                            }
                            gp.preempt_stop = false
                            gp.preempt = false
                            gp.stackguard0 = gp.stack.lo + STACK_GUARD
                            return SuspendGState { g: gp, stopped: stopped }
                        }
                    }
                    GRUNNABLE | GSYSCALL | GWAITING | GLEAKED => {
                        if not castogscanstatus(gp, s, s | GSCAN) {
                            break
                        }
                        gp.preempt_stop = false
                        gp.preempt = false
                        gp.stackguard0 = gp.stack.lo + STACK_GUARD
                        return SuspendGState { g: gp, stopped: stopped }
                    }
                    GRUNNING => {
                        if gp.preempt_stop and gp.preempt and gp.stackguard0 == STACK_PREEMPT and async_m == gp.m and async_m.preempt_gen.load() == async_gen {
                            break
                        }
                        if not castogscanstatus(gp, GRUNNING, GSCANRUNNING) {
                            break
                        }
                        gp.preempt_stop = true
                        gp.preempt = true
                        gp.stackguard0 = STACK_PREEMPT
                        let mutable async_m2 = gp.m
                        let async_gen2 = async_m2.preempt_gen.load()
                        let need_async = async_m != async_m2 or async_gen != async_gen2
                        async_m = async_m2
                        async_gen = async_gen2
                        casfrom_gscanstatus(gp, GSCANRUNNING, GRUNNING)
                        if PREEMPT_M_SUPPORTED_inner and debug.asyncpreemptoff == 0 and need_async {
                            let now = nanotime_inner()
                            if now >= next_preempt_m {
                                next_preempt_m = now + YIELD_DELAY / 2
                                preempt_m(async_m)
                            }
                        }
                    }
                    _ => {
                        if s & GSCAN != 0 {
                            break
                        }
                        dumpgstatus(gp)
                        throw("invalid g status")
                    }
                }
            }
            if i == 0 {
                next_yield = nanotime_inner() + YIELD_DELAY
            }
            if nanotime_inner() < next_yield {
                procyield(10)
            } else {
                osyield()
                next_yield = nanotime_inner() + YIELD_DELAY / 2
            }
            i += 1
        }
    }
}

//x:linkname resume_g runtime.resumeG
// resume_g undoes the effects of suspendG, allowing the suspended
// task to continue from its current safe-point.
function resume_g(state: SuspendGState) {
    if state.dead {
        return
    }
    let gp = state.g
    {
        let s = readgstatus(gp)
        when s is {
            (GRUNNABLE | GSCAN) | (GWAITING | GSCAN) | (GLEAKED | GSCAN) | (GSYSCALL | GSCAN) => {
                casfrom_gscanstatus(gp, s, s & ~(GSCAN as uint32))
            }
            _ => {
                dumpgstatus(gp)
                throw("unexpected g status")
            }
        }
    }
    if state.stopped {
        ready(gp, 0, true)
    }
}

//x:linkname can_preempt_m runtime.canPreemptM
// can_preempt_m reports whether mp is in a state that is safe to preempt.
// It is nosplit because it has nosplit callers.
//x:nosplit
function can_preempt_m(mp: &M_inner) -> boolean {
    return mp.locks == 0 and mp.mallocing == 0 and mp.preemptoff == "" and mp.p.ptr().status == PRUNNING and mp.curg != nil and readgstatus(mp.curg) & ~(GSCAN as uint32) != GSYSCALL
}

//x:linkname async_preempt runtime.asyncPreempt
// async_preempt saves all user registers and calls asyncPreempt2.
// It saves GP registers (anything that might contain a pointer) to the G stack.
// Hence, when stack scanning encounters an asyncPreempt frame, it scans that
// frame and its parent frame conservatively.
// On some platforms, it saves large additional scalar-only register state such
// as vector registers to an "extended register state" on the P.
// asyncPreempt is implemented in assembly.
extern function async_preempt()

//x:linkname async_preempt2 runtime.asyncPreempt2
// async_preempt2 is the Go continuation of asyncPreempt.
// It must be deeply nosplit because there's untyped data on the stack from
// asyncPreempt.
// It must not have any write barriers because we need to limit the amount of
// stack it uses.
//x:nosplit
//x:nowritebarrierrec
function async_preempt2() {
    mcall(function(mutable gp: &G_inner) {
        gp.async_safe_point = true
        x_reg_save(gp)
        if gp.preempt_stop {
            preempt_park(gp)
        } else {
            gopreempt_m(gp)
        }
    })
    let mutable gp = getg_inner()
    x_reg_restore(gp)
    gp.async_safe_point = false
}

//x:linkname async_preempt_stack runtime.asyncPreemptStack
// async_preempt_stack is the bytes of stack space required to inject an
// asyncPreempt call.
let mutable async_preempt_stack = ~(0 as uintptr)

function init() {
    let mutable f = findfunc(abi::func_pcabi0(async_preempt))
    let mutable total = func_max_sp_delta(f)
    f = findfunc(abi::func_pcabi_internal(async_preempt2))
    total += func_max_sp_delta(f)
    f = findfunc(abi::func_pcabi_internal(x_reg_restore))
    total += func_max_sp_delta(f)
    async_preempt_stack = (total as uintptr) + 8 * goarch::PTR_SIZE
    if async_preempt_stack > STACK_NOSPLIT {
        print("runtime: asyncPreemptStack=", async_preempt_stack, "\n")
        throw("async stack too large")
    }
}

//x:linkname want_async_preempt runtime.wantAsyncPreempt
// want_async_preempt returns whether an asynchronous preemption is
// queued for gp.
function want_async_preempt(gp: &G_inner) -> boolean {
    return (gp.preempt or (gp.m.p != 0 and gp.m.p.ptr().preempt)) and readgstatus(gp) & ~(GSCAN as uint32) == GRUNNING
}

//x:linkname is_async_safe_point runtime.isAsyncSafePoint
// is_async_safe_point reports whether gp at instruction PC is an
// asynchronous safe point. This indicates that:
// 1. It's safe to suspend gp and conservatively scan its stack and
// registers. There are no potentially hidden pointer values and it's
// not in the middle of an atomic sequence like a write barrier.
// 2. gp has enough stack space to inject the asyncPreempt call.
// 3. It's generally safe to interact with the runtime, even if we're
// in a signal handler stopped here. For example, there are no runtime
// locks held, so acquiring a runtime lock won't self-deadlock.
// In some cases the PC is safe for asynchronous preemption but it
// also needs to adjust the resumption PC. The new PC is returned in
// the second result.
function is_async_safe_point(gp: &G_inner, pc: uintptr, sp: uintptr, lr: uintptr) -> (boolean, uintptr) {
    let mp = gp.m
    if mp.curg != gp {
        return (false, 0)
    }
    if mp.p == 0 or not can_preempt_m(mp) {
        return (false, 0)
    }
    if sp < gp.stack.lo or sp - gp.stack.lo < async_preempt_stack {
        return (false, 0)
    }
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        return (false, 0)
    }
    let f = findfunc(pc)
    if not f.valid() {
        return (false, 0)
    }
    if (GOARCH == "mips" or GOARCH == "mipsle" or GOARCH == "mips64" or GOARCH == "mips64le") and lr == pc + 8 and funcspdelta(f, pc) == 0 {
        return (false, 0)
    }
    let (up, startpc) = pcdatavalue2(f, abi::PCDATA_UNSAFE_POINT, pc)
    if up == abi::UNSAFE_POINT_UNSAFE {
        return (false, 0)
    }
    {
        let fd = funcdata(f, abi::FUNCDATA_LOCALS_POINTER_MAPS)
        if fd == nil or f.func_field.flag & abi::FUNC_FLAG_ASM != 0 {
            return (false, 0)
        }
    }
    let (mutable u, uf) = new_inline_unwinder(f, pc)
    let name = u.src_func(uf).name()
    if stringslite::has_prefix(name, "runtime.") or stringslite::has_prefix(name, "internal/runtime/") or stringslite::has_prefix(name, "reflect.") {
        return (false, 0)
    }
    when up is {
        abi::UNSAFE_POINT_RESTART1 | abi::UNSAFE_POINT_RESTART2 => {
            if startpc == 0 or startpc > pc or pc - startpc > 20 {
                throw("bad restart PC")
            }
            return (true, startpc)
        }
        abi::UNSAFE_POINT_RESTART_AT_ENTRY => {
            return (true, f.entry())
        }
    }
    return (true, pc)
}
