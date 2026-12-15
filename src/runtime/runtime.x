// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/runtime.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

let mutable ticks: TicksType

struct TicksType {
    lock: Mutex_inner,
    start_ticks: int64,
    start_time: int64,
    val: atomic::Int64,
}

// TicksType.init initializes ticks to maximize the chance that we have a good ticksPerSecond reference.
// Must not run concurrently with ticksPerSecond.
function (mutable t: &TicksType).init() {
    lock_inner(&ticks.lock)
    t.start_time = nanotime_inner()
    t.start_ticks = cputicks_inner()
    unlock_inner(&ticks.lock)
}

// MIN_TIME_FOR_TICKS_PER_SECOND is the minimum elapsed time we require to consider our ticksPerSecond
// measurement to be of decent enough quality for profiling.
// There's a linear relationship here between minimum time and error from the true value.
// The error from the true ticks-per-second in a linux/amd64 VM seems to be:
// -   1 ms -> ~0.02% error
// -   5 ms -> ~0.004% error
// -  10 ms -> ~0.002% error
// -  50 ms -> ~0.0003% error
// - 100 ms -> ~0.0001% error
// We're willing to take 0.004% error here, because ticksPerSecond is intended to be used for
// converting durations, not timestamps. Durations are usually going to be much larger, and so
// the tiny error doesn't matter. The error is definitely going to be a problem when trying to
// use this for timestamps, as it'll make those timestamps much less likely to line up.
const MIN_TIME_FOR_TICKS_PER_SECOND = 5_000_000 * (1 - OS_HAS_LOW_RES_CLOCK_INT) + 100_000_000 * OS_HAS_LOW_RES_CLOCK_INT

//x:linkname ticks_per_second runtime.ticksPerSecond
// ticks_per_second returns a conversion rate between the cputicks clock and the nanotime clock.
// Note: Clocks are hard. Using this as an actual conversion rate for timestamps is ill-advised
// and should be avoided when possible. Use only for durations, where a tiny error term isn't going
// to make a meaningful difference in even a 1ms duration. If an accurate timestamp is needed,
// use nanotime instead. (The entire Windows platform is a broad exception to this rule, where nanotime
// produces timestamps on such a coarse granularity that the error from this conversion is actually
// preferable.)
// The strategy for computing the conversion rate is to write down nanotime and cputicks as
// early in process startup as possible. From then, we just need to wait until we get values
// from nanotime that we can use (some platforms have a really coarse system time granularity).
// We require some amount of time to pass to ensure that the conversion rate is fairly accurate
// in aggregate. But because we compute this rate lazily, there's a pretty good chance a decent
// amount of time has passed by the time we get here.
// Must be called from a normal task context (running regular task with a P).
// Called by runtime/pprof in addition to runtime code.
// TODO(mknyszek): This doesn't account for things like CPU frequency scaling. Consider
// a more sophisticated and general approach in the future.
function ticks_per_second() -> int64 {
    let mutable r = ticks.val.load()
    if r != 0 {
        return r
    }
    loop {
        lock_inner(&ticks.lock)
        r = ticks.val.load()
        if r != 0 {
            unlock_inner(&ticks.lock)
            return r
        }
        let now_time = nanotime_inner()
        let now_ticks = cputicks_inner()
        if now_ticks > ticks.start_ticks and now_time - ticks.start_time > MIN_TIME_FOR_TICKS_PER_SECOND {
            r = (((now_ticks - ticks.start_ticks) as float) * 1e9 / ((now_time - ticks.start_time) as float)) as int64
            if r == 0 {
                r += 1
            }
            ticks.val.store(r)
            unlock_inner(&ticks.lock)
            break
        }
        unlock_inner(&ticks.lock)
        time_sleep(1_000_000)
    }
    return r
}

//x:linkname envs_inner runtime.envs
let mutable envs_inner: [string]

let mutable argslice: [string]

//x:linkname syscall_runtime_envs syscall.runtime_envs
function syscall_runtime_envs() -> [string] {
    return ([string])::with_length(0).extend(envs_inner)
}

//x:linkname syscall_getpagesize syscall.Getpagesize
function syscall_getpagesize() -> integer {
    return phys_page_size_inner as integer
}

//x:linkname os_runtime_args os.runtime_args
function os_runtime_args() -> [string] {
    return ([string])::with_length(0).extend(argslice)
}

//x:linkname syscall_exit syscall.Exit
//x:nosplit
function syscall_exit(code: integer) {
    exit(code as int32)
}

//x:linkname godebug_default runtime.godebugDefault
let mutable godebug_default: string

//x:linkname godebug_update runtime.godebugUpdate
let mutable godebug_update: atomic::Pointer<(string, string) -> unit>

//x:linkname godebug_env runtime.godebugEnv
let mutable godebug_env: atomic::Pointer<string>

//x:linkname godebug_new_inc_non_default runtime.godebugNewIncNonDefault
let mutable godebug_new_inc_non_default: atomic::Pointer<(string) -> () -> unit>

//x:linkname godebug_set_update internal/godebug.setUpdate
function godebug_set_update(update: (string, string) -> unit) {
    let mutable p = &((string, string) -> unit)::zero()
    *p = update
    godebug_update.store(p)
    godebug_notify(false)
}

//x:linkname godebug_set_new_inc_non_default internal/godebug.setNewIncNonDefault
function godebug_set_new_inc_non_default(new_inc_non_default: (string) -> () -> unit) {
    let mutable p = &((string) -> () -> unit)::zero()
    *p = new_inc_non_default
    godebug_new_inc_non_default.store(p)
    default_gomaxprocs_update_godebug()
}

// A godebugInc provides access to internal/godebug's IncNonDefault function
// for a given GODEBUG setting.
// Calls before internal/godebug registers itself are dropped on the floor.
struct GodebugInc {
    name: string,
    inc: atomic::Pointer<() -> unit>,
}

export function (mutable g: &GodebugInc).inc_non_default() {
    let mutable inc = g.inc.load()
    if inc == nil {
        let new_inc = godebug_new_inc_non_default.load()
        if new_inc == nil {
            return
        }
        inc = &(() -> unit)::zero()
        *inc = (*new_inc)(g.name)
        if RACEENABLED_inner {
            racereleasemerge((&g.inc) as unsafe::Pointer)
        }
        if not g.inc.compare_and_swap(nil, inc) {
            inc = g.inc.load()
        }
    }
    if RACEENABLED_inner {
        raceacquire((&g.inc) as unsafe::Pointer)
    }
    (*inc)()
}

//x:linkname godebug_notify runtime.godebugNotify
function godebug_notify(env_changed: boolean) {
    let update = godebug_update.load()
    let mutable env: string = ""
    {
        let p = godebug_env.load()
        if p != nil {
            env = *p
        }
    }
    if env_changed {
        reparsedebugvars(env)
    }
    if update != nil {
        (*update)(godebug_default, env)
    }
}

//x:linkname syscall_runtime_setenv syscall.runtimeSetenv
function syscall_runtime_setenv(key: string, value: string) {
    setenv_c(key, value)
    if key == "GODEBUG" {
        let mutable p = &string::zero()
        *p = value
        godebug_env.store(p)
        godebug_notify(true)
    }
}

//x:linkname syscall_runtime_unsetenv syscall.runtimeUnsetenv
function syscall_runtime_unsetenv(key: string) {
    unsetenv_c(key)
    if key == "GODEBUG" {
        godebug_env.store(nil)
        godebug_notify(true)
    }
}

//x:linkname write_err_str runtime.writeErrStr
// write_err_str writes a string to descriptor 2.
// If SetCrashOutput(f) was called, it also writes to f.
//x:nosplit
function write_err_str(s: string) {
    write_err_data(unsafe::string_data(s), s.length() as int32)
}

//x:linkname write_err_data runtime.writeErrData
// write_err_data is the common parts of writeErr{,Str}.
//x:nosplit
function write_err_data(data: &byte, n: int32) {
    write_inner(2, data as unsafe::Pointer, n)
    let gp = getg_inner()
    if (gp != nil and gp.m.dying > 0) or (gp == nil and panicking.load() > 0) {
        {
            let fd = crash_fd.load()
            if fd != ~(0 as uintptr) {
                write_inner(fd, data as unsafe::Pointer, n)
            }
        }
    }
}

//x:linkname crash_fd runtime.crashFD
// crash_fd is an optional file descriptor to use for fatal panics, as
// set by debug.SetCrashOutput (see #42888). If it is a valid fd (not
// all ones), writeErr and related functions write to it in addition
// to standard error.
// Initialized to -1 in schedinit.
let mutable crash_fd: atomic::Uintptr

//x:linkname set_crash_fd runtime.setCrashFD
function set_crash_fd(fd: uintptr) -> uintptr {
    if panicking.load() > 0 {
        return ~(0 as uintptr)
    }
    let old = crash_fd.swap(fd)
    if panicking.load() > 0 {
        return ~(0 as uintptr)
    }
    return old
}

// auxv is populated on relevant platforms but defined here for all platforms
// so x/sys/cpu and x/sys/unix can assume the getAuxv symbol exists without
// keeping its list of auxv-using GOOS build tags in sync.
// It contains an even number of elements, (tag, value) pairs.
let mutable auxv: [uintptr]

// golang.org/x/sys/cpu and golang.org/x/sys/unix use getAuxv via linkname.
// Do not remove or change the type signature.
// See go.dev/issue/57336 and go.dev/issue/67401.
//x:linkname get_auxv runtime.getAuxv
function get_auxv() -> [uintptr] {
    return auxv
}

// zero_val is used by reflect via linkname.
// zeroVal should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname zero_val runtime.zeroVal
let mutable zero_val: [byte; abi::ZERO_VAL_SIZE]
