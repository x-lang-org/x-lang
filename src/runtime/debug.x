// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/debug.x
module runtime

import internal.runtime.atomic
import unsafe

//x:linkname gomaxprocs runtime.GOMAXPROCS
// gomaxprocs sets the maximum number of CPUs that can be executing
// simultaneously and returns the previous setting. If n < 1, it does not change
// the current setting.
// # Default
// If the GOMAXPROCS environment variable is set to a positive whole number,
// GOMAXPROCS defaults to that value.
// Otherwise, the Go runtime selects an appropriate default value from a combination of
// - the number of logical CPUs on the machine,
// - the process’s CPU affinity mask,
// - and, on Linux, the process’s average CPU throughput limit based on cgroup CPU
// quota, if any.
// If GODEBUG=containermaxprocs=0 is set and GOMAXPROCS is not set by the
// environment variable, then GOMAXPROCS instead defaults to the value of
// [runtime.NumCPU]. Note that GODEBUG=containermaxprocs=0 is [default] for
// language version 1.24 and below.
// # Updates
// The Go runtime periodically updates the default value based on changes to
// the total logical CPU count, the CPU affinity mask, or cgroup quota. Setting
// a custom value with the GOMAXPROCS environment variable or by calling
// GOMAXPROCS disables automatic updates. The default value and automatic
// updates can be restored by calling `set_default_gomaxprocs`.
// If GODEBUG=updatemaxprocs=0 is set, the Go runtime does not perform
// automatic GOMAXPROCS updating. Note that GODEBUG=updatemaxprocs=0 is
// [default] for language version 1.24 and below.
// # Compatibility
// Note that the default GOMAXPROCS behavior may change as the scheduler
// improves, especially the implementation detail below.
// # Implementation details
// When computing default GOMAXPROCS via cgroups, the Go runtime computes the
// "average CPU throughput limit" as the cgroup CPU quota / period. In cgroup
// v2, these values come from the cpu.max file. In cgroup v1, they come from
// cpu.cfs_quota_us and cpu.cfs_period_us, respectively. In container runtimes
// that allow configuring CPU limits, this value usually corresponds to the
// "CPU limit" option, not "CPU request".
// The Go runtime typically selects the default GOMAXPROCS as the minimum of
// the logical CPU count, the CPU affinity mask count, or the cgroup CPU
// throughput limit. However, it will never set GOMAXPROCS less than 2 unless
// the logical CPU count or CPU affinity mask count are below 2.
// If the cgroup CPU throughput limit is not a whole number, the Go runtime
// rounds up to the next whole number.
// GOMAXPROCS updates are performed up to once per second, or less if the
// application is idle.
// [default]: https://go.dev/doc/godebug#default
export function gomaxprocs(mutable n: integer) -> integer {
    if GOARCH == "wasm" and n > 1 {
        n = 1
    }
    lock_inner(&sched.lock)
    let ret = gomaxprocs_inner as integer
    if n <= 0 {
        unlock_inner(&sched.lock)
        return ret
    }
    sched.custom_gomaxprocs = true
    unlock_inner(&sched.lock)
    lock_inner(&compute_max_procs_lock)
    unlock_inner(&compute_max_procs_lock)
    if n == ret {
        return ret
    }
    let stw = stop_the_world_gc(STW_GOMAXPROCS)
    newprocs = n as int32
    start_the_world_gc(stw)
    return ret
}

//x:linkname set_default_gomaxprocs runtime.SetDefaultGOMAXPROCS
// set_default_gomaxprocs updates the GOMAXPROCS setting to the runtime
// default, as described by `gomaxprocs`, ignoring the GOMAXPROCS
// environment variable.
// SetDefaultGOMAXPROCS can be used to enable the default automatic updating
// GOMAXPROCS behavior if it has been disabled by the GOMAXPROCS
// environment variable or a prior call to `gomaxprocs`, or to force an immediate
// update if the caller is aware of a change to the total logical CPU count, CPU
// affinity mask or cgroup quota.
export function set_default_gomaxprocs() {
    let procs = default_gomaxprocs(0)
    lock_inner(&sched.lock)
    let curr = gomaxprocs_inner
    let custom = sched.custom_gomaxprocs
    unlock_inner(&sched.lock)
    if not custom and procs == curr {
        return
    }
    let stw = stop_the_world_gc(STW_GOMAXPROCS)
    newprocs = procs
    lock_inner(&sched.lock)
    sched.custom_gomaxprocs = false
    unlock_inner(&sched.lock)
    start_the_world_gc(stw)
}

//x:linkname num_cpu runtime.NumCPU
// num_cpu returns the number of logical CPUs usable by the current process.
// The set of available CPUs is checked by querying the operating system
// at process startup. Changes to operating system CPU allocation after
// process startup are not reflected.
export function num_cpu() -> integer {
    return num_cpu_startup as integer
}

//x:linkname num_cgo_call runtime.NumCgoCall
// num_cgo_call returns the number of cgo calls made by the current process.
export function num_cgo_call() -> int64 {
    let mutable n = atomic::load64(&ncgocall) as int64
    {
        let mutable mp = atomic::loadp((&allm) as unsafe::Pointer) as &M_inner
        while mp != nil {
            n += mp.ncgocall as int64
            mp = mp.alllink
        }
    }
    return n
}

//x:linkname total_mutex_wait_time_nanos runtime.totalMutexWaitTimeNanos
function total_mutex_wait_time_nanos() -> int64 {
    let mutable total = sched.total_mutex_wait_time.load()
    total += sched.total_runtime_lock_wait_time.load()
    {
        let mutable mp = atomic::loadp((&allm) as unsafe::Pointer) as &M_inner
        while mp != nil {
            total += mp.m_lock_profile.wait_time.load()
            mp = mp.alllink
        }
    }
    return total
}

//x:linkname num_goroutine runtime.NumGoroutine
// num_goroutine returns the number of tasks that currently exist.
export function num_goroutine() -> integer {
    return gcount(false) as integer
}

//x:linkname debug_modinfo runtime/debug.modinfo
function debug_modinfo() -> string {
    return modinfo
}

// may_more_stack_preempt is a maymorestack hook that forces a preemption
// at every possible cooperative preemption point.
// This is valuable to apply to the runtime, which can be sensitive to
// preemption points. To apply this to all preemption points in the
// runtime and runtime-like code, use the following in bash or zsh:
// X=(-{gc,asm}flags={runtime/...,reflect,sync}=-d=maymorestack=runtime.mayMoreStackPreempt) GOFLAGS=${X[@]}
// This must be deeply nosplit because it is called from a function
// prologue before the stack is set up and because the compiler will
// call it from any splittable prologue (leading to infinite
// recursion).
// Ideally it should also use very little stack because the linker
// doesn't currently account for this in nosplit stack depth checking.
// Ensure mayMoreStackPreempt can be called for all ABIs.
//x:nosplit
//x:linkname may_more_stack_preempt runtime.mayMoreStackPreempt
function may_more_stack_preempt() {
    let mutable gp = getg_inner()
    if gp == gp.m.g0 or gp == gp.m.gsignal {
        return
    }
    if gp.stackguard0 < STACK_POISON_MIN {
        gp.stackguard0 = STACK_PREEMPT
    }
}

// may_more_stack_move is a maymorestack hook that forces stack movement
// at every possible point.
// See mayMoreStackPreempt.
//x:nosplit
//x:linkname may_more_stack_move runtime.mayMoreStackMove
function may_more_stack_move() {
    let mutable gp = getg_inner()
    if gp == gp.m.g0 or gp == gp.m.gsignal {
        return
    }
    if gp.stackguard0 < STACK_POISON_MIN {
        gp.stackguard0 = STACK_FORCE_MOVE
    }
}

//x:linkname debug_pinner_keep_unpin runtime.debugPinnerKeepUnpin
// debug_pinner_keep_unpin is used to make runtime.(*Pinner).Unpin reachable.
let debug_pinner_keep_unpin: boolean = false

//x:linkname debug_pinner_v1 runtime.debugPinnerV1
// debug_pinner_v1 returns a new Pinner that pins itself. This function can be
// used by debuggers to easily obtain a Pinner that will not be garbage
// collected (or moved in memory) even if no references to it exist in the
// target program. This pinner in turn can be used to extend this property
// to other objects, which debuggers can use to simplify the evaluation of
// expressions involving multiple call injections.
function debug_pinner_v1() -> &Pinner {
    let mutable p = &Pinner {}
    p.pin(p as unsafe::Pointer)
    if debug_pinner_keep_unpin {
        p.unpin()
    }
    return p
}
