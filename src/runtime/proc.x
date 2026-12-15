// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/proc.x
module runtime

import internal.abi
import internal.cpu
import internal.goarch
import internal.goexperiment
import internal.goos
import internal.runtime.atomic
import internal.runtime.exithook
import internal.runtime.maps
import internal.runtime.sys
import internal.strconv
import internal.stringslite
import unsafe

// set using cmd/go/internal/modload.ModInfoProg
let mutable modinfo: string

let mutable m0: M_inner

let mutable g0: G_inner

let mutable mcache0: &Mcache

let mutable raceprocctx0: uintptr

//x:linkname race_fini_lock runtime.raceFiniLock
let mutable race_fini_lock: Mutex_inner

// This slice records the initializing tasks that need to be
// done to start up the runtime. It is built by the linker.
let mutable runtime_inittasks: [&InitTask]

//x:linkname main_init_done runtime.mainInitDone
// main_init_done is a signal used by cgocallbackg that initialization
// has been completed. If this is false, wait on mainInitDoneChan.
let mutable main_init_done: atomic::Bool

//x:linkname main_init_done_chan runtime.mainInitDoneChan
// main_init_done_chan is closed after initialization has been completed.
// It is made before _cgo_notify_runtime_init_done, so all cgo
// calls can rely on it existing.
let mutable main_init_done_chan: Channel<boolean>

//x:linkname main_main main.main
extern function main_main()

//x:linkname main_started runtime.mainStarted
// main_started indicates that the main M has started.
let mutable main_started: boolean

//x:linkname runtime_init_time runtime.runtimeInitTime
// runtime_init_time is the nanotime() at which the runtime started.
let mutable runtime_init_time: int64

//x:linkname init_sigmask runtime.initSigmask
// Value to use for signal mask for newly created M's.
let mutable init_sigmask: Sigset

// The main task.
function main() {
    let mutable mp = getg_inner().m
    mp.g0.racectx = 0
    if goarch::PTR_SIZE == 8 {
        maxstacksize = 1000000000
    } else {
        maxstacksize = 250000000
    }
    maxstackceiling = 2 * maxstacksize
    main_started = true
    if HAVE_SYSMON {
        systemstack(function() {
            newm(sysmon, nil, -1)
        })
    }
    lock_os_thread_inner()
    if mp != &m0 {
        throw("runtime.main not on m0")
    }
    runtime_init_time = nanotime_inner()
    if runtime_init_time == 0 {
        throw("nanotime returning zero")
    }
    if debug.inittrace != 0 {
        inittrace.id = getg_inner().goid
        inittrace.active = true
    }
    do_init(runtime_inittasks)
    let mutable need_unlock = true
    defer function() {
        if need_unlock {
            unlock_os_thread_inner()
        }
    }()
    gcenable()
    default_gomaxprocs_update_enable()
    {
        let k = invalid_godebug.key
        if k != "" {
            let v = invalid_godebug.value
            let r = strconv::itoa(invalid_godebug.removed)
            fatal("removed GODEBUG \"" + k + "\" set to old value \"" + v + "\" in environment (https://go.dev/doc/godebug#go-1" + r + ")")
        }
    }
    main_init_done_chan = Channel<boolean>::new()
    if iscgo {
        if cgo_pthread_key_created == nil {
            throw("_cgo_pthread_key_created missing")
        }
        if GOOS != "windows" {
            if cgo_thread_start == nil {
                throw("_cgo_thread_start missing")
            }
            if cgo_setenv == nil {
                throw("_cgo_setenv missing")
            }
            if cgo_unsetenv == nil {
                throw("_cgo_unsetenv missing")
            }
        }
        if cgo_notify_runtime_init_done == nil {
            throw("_cgo_notify_runtime_init_done missing")
        }
        if set_crosscall2 == nil {
            throw("set_crosscall2 missing")
        }
        set_crosscall2()
        start_template_thread()
        cgocall(cgo_notify_runtime_init_done, nil)
    }
    let last = lastmoduledatap
    {
        let mutable m = &firstmoduledata
        loop {
            do_init(m.inittasks)
            if m == last {
                break
            }
            m = m.next
        }
    }
    inittrace.active = false
    main_init_done.store(true)
    main_init_done_chan.close()
    need_unlock = false
    unlock_os_thread_inner()
    if isarchive or islibrary {
        if GOARCH == "wasm" {
            pause(sys::get_caller_sp() - 16)
            panic("unreachable")
        }
        return
    }
    let fn = main_main
    fn()
    let mutable exit_hooks_run = false
    if ASANENABLED and (isarchive or islibrary or num_cgo_call() > 1) {
        run_exit_hooks(0)
        exit_hooks_run = true
        lsandoleakcheck()
    }
    if running_panic_defers.load() != 0 {
        {
            let mutable c = 0
            while c < 1000 {
                if running_panic_defers.load() == 0 {
                    break
                }
                gosched()
                c += 1
            }
        }
    }
    if panicking.load() != 0 {
        gopark(nil, nil, WAIT_REASON_PANIC_WAIT, TRACE_BLOCK_FOREVER, 1)
    }
    if not exit_hooks_run {
        run_exit_hooks(0)
    }
    if RACEENABLED_inner {
        racefini()
    }
    exit(0)
    loop {
        let mutable x: &int32 = nil
        *x = 0
    }
}

// os_before_exit is called from os.Exit(0).
//x:linkname os_before_exit os.runtime_beforeExit
function os_before_exit(exit_code: integer) {
    run_exit_hooks(exit_code)
    if exit_code == 0 and RACEENABLED_inner {
        racefini()
    }
    if exit_code == 0 and ASANENABLED and (isarchive or islibrary or num_cgo_call() > 1) {
        lsandoleakcheck()
    }
}

function init() {
    exithook::gosched = gosched
    exithook::goid = function() -> uint64 {
        return getg_inner().goid
    }
    exithook::throw = throw
}

//x:linkname run_exit_hooks runtime.runExitHooks
function run_exit_hooks(code: integer) {
    exithook::run(code)
}

// start forcegc helper task
function init() {
    concurrently { forcegchelper() }
}

function forcegchelper() {
    forcegc.g = getg_inner()
    lock_init(&forcegc.lock, LOCK_RANK_FORCEGC)
    loop {
        lock_inner(&forcegc.lock)
        if forcegc.idle.load() {
            throw("forcegc: phase error")
        }
        forcegc.idle.store(true)
        goparkunlock(&forcegc.lock, WAIT_REASON_FORCE_GC_IDLE, TRACE_BLOCK_SYSTEM_GOROUTINE, 1)
        if debug.gctrace > 0 {
            println("GC forced")
        }
        gc_start(GcTrigger { kind: GC_TRIGGER_TIME, now: nanotime_inner() })
    }
}

//x:linkname gosched runtime.Gosched
// gosched yields the processor, allowing other tasks to run. It does not
// suspend the current task, so execution resumes automatically.
//x:nosplit
export function gosched() {
    check_timeouts()
    mcall(gosched_m)
}

// goschedguarded yields the processor like gosched, but also checks
// for forbidden states and opts out of the yield in those cases.
//x:nosplit
function goschedguarded() {
    mcall(goschedguarded_m)
}

//x:linkname gosched_if_busy_inner runtime.goschedIfBusy
// gosched_if_busy_inner yields the processor like gosched, but only does so if
// there are no idle Ps or if we're on the only P and there's nothing in
// the run queue. In both cases, there is freely available idle time.
//x:nosplit
function gosched_if_busy_inner() {
    let gp = getg_inner()
    if not gp.preempt and sched.npidle.load() > 0 {
        return
    }
    mcall(gosched_m)
}

// Puts the current task into a waiting state and calls unlockf on the
// system stack.
// If unlockf returns false, the task is resumed.
// unlockf must not access this G's stack, as it may be moved between
// the call to gopark and the call to unlockf.
// Note that because unlockf is called after putting the G into a waiting
// state, the G may have already been readied by the time unlockf is called
// unless there is external synchronization preventing the G from being
// readied. If unlockf returns false, it must guarantee that the G cannot be
// externally readied.
// Reason explains why the task has been parked. It is displayed in stack
// traces and heap dumps. Reasons should be unique and descriptive. Do not
// re-use reasons, add new ones.
// gopark should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname gopark runtime.gopark
function gopark(unlockf: (&G_inner, unsafe::Pointer) -> boolean, lock: unsafe::Pointer, reason: WaitReason, trace_reason: TraceBlockReason, traceskip: integer) {
    if reason != WAIT_REASON_SLEEP {
        check_timeouts()
    }
    let mutable mp = acquirem_inner()
    let mutable gp = mp.curg
    let status = readgstatus(gp)
    if status != GRUNNING and status != GSCANRUNNING {
        throw("gopark: bad g status")
    }
    mp.waitlock = lock
    mp.waitunlockf = unlockf
    gp.waitreason = reason
    mp.wait_trace_block_reason = trace_reason
    mp.wait_trace_skip = traceskip
    releasem_inner(mp)
    mcall(park_m)
}

// Puts the current task into a waiting state and unlocks the lock.
// The task can be made runnable again by calling goready(gp).
function goparkunlock(lock: &Mutex_inner, reason: WaitReason, trace_reason: TraceBlockReason, traceskip: integer) {
    gopark(parkunlock_c, lock as unsafe::Pointer, reason, trace_reason, traceskip)
}

// goready should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname goready runtime.goready
function goready(gp: &G_inner, traceskip: integer) {
    systemstack(function() {
        ready(gp, traceskip, true)
    })
}

//x:linkname acquire_sudog runtime.acquireSudog
//x:nosplit
function acquire_sudog() -> &Sudog {
    let mp = acquirem_inner()
    let mutable pp = mp.p.ptr()
    if pp.sudogcache.length() == 0 {
        lock_inner(&sched.sudoglock)
        while pp.sudogcache.length() < pp.sudogcache.capacity() / 2 and sched.sudogcache != nil {
            let mutable s = sched.sudogcache
            sched.sudogcache = s.next
            s.next = nil
            pp.sudogcache = pp.sudogcache.appending(s)
        }
        unlock_inner(&sched.sudoglock)
        if pp.sudogcache.length() == 0 {
            pp.sudogcache = pp.sudogcache.appending(&Sudog {})
        }
    }
    let n = pp.sudogcache.length()
    let mutable s = pp.sudogcache[n - 1]
    pp.sudogcache[n - 1] = nil
    pp.sudogcache = pp.sudogcache[..<n - 1]
    if s.elem.get() != nil {
        throw("acquireSudog: found s.elem != nil in cache")
    }
    releasem_inner(mp)
    return s
}

//x:linkname release_sudog runtime.releaseSudog
//x:nosplit
function release_sudog(mutable s: &Sudog) {
    if s.elem.get() != nil {
        throw("runtime: sudog with non-nil elem")
    }
    if s.is_select {
        throw("runtime: sudog with non-false isSelect")
    }
    if s.next != nil {
        throw("runtime: sudog with non-nil next")
    }
    if s.prev != nil {
        throw("runtime: sudog with non-nil prev")
    }
    if s.waitlink != nil {
        throw("runtime: sudog with non-nil waitlink")
    }
    if s.c.get() != nil {
        throw("runtime: sudog with non-nil c")
    }
    let gp = getg_inner()
    if gp.param != nil {
        throw("runtime: releaseSudog with non-nil gp.param")
    }
    let mp = acquirem_inner()
    let mutable pp = mp.p.ptr()
    if pp.sudogcache.length() == pp.sudogcache.capacity() {
        let mutable first: &Sudog = nil
        let mutable last: &Sudog = nil
        while pp.sudogcache.length() > pp.sudogcache.capacity() / 2 {
            let n = pp.sudogcache.length()
            let p = pp.sudogcache[n - 1]
            pp.sudogcache[n - 1] = nil
            pp.sudogcache = pp.sudogcache[..<n - 1]
            if first == nil {
                first = p
            } else {
                last.next = p
            }
            last = p
        }
        lock_inner(&sched.sudoglock)
        last.next = sched.sudogcache
        sched.sudogcache = first
        unlock_inner(&sched.sudoglock)
    }
    pp.sudogcache = pp.sudogcache.appending(s)
    releasem_inner(mp)
}

// called from assembly.
function badmcall(fn: (&G_inner) -> unit) {
    throw("runtime: mcall called on m->g0 stack")
}

function badmcall2(fn: (&G_inner) -> unit) {
    throw("runtime: mcall function returned")
}

function badreflectcall() {
    panic("arg size to reflect.call more than 1GB" as PlainError)
}

//x:nosplit
//x:nowritebarrierrec
function badmorestackg0() {
    if not CRASH_STACK_IMPLEMENTED_inner {
        write_err_str("fatal: morestack on g0\n")
        return
    }
    let mutable g = getg_inner()
    switch_to_crash_stack(function() {
        print("runtime: morestack on g0, stack [", g.stack.lo as Hex, " ", g.stack.hi as Hex, "], sp=", g.sched.sp as Hex, ", called from\n")
        g.m.traceback = 2
        traceback1(g.sched.pc, g.sched.sp, g.sched.lr, g, 0)
        print("\n")
        throw("morestack on g0")
    })
}

//x:nosplit
//x:nowritebarrierrec
function badmorestackgsignal() {
    write_err_str("fatal: morestack on gsignal\n")
}

//x:nosplit
function badctxt() {
    throw("ctxt != 0")
}

// gcrash is a fake g that can be used when crashing due to bad
// stack conditions.
let mutable gcrash: G_inner

//x:linkname crashing_g runtime.crashingG
let mutable crashing_g: atomic::Pointer<G_inner>

//x:linkname switch_to_crash_stack runtime.switchToCrashStack
// Switch to crashstack and call fn, with special handling of
// concurrent and recursive cases.
// Nosplit as it is called in a bad stack condition (we know
// morestack would fail).
//x:nosplit
//x:nowritebarrierrec
function switch_to_crash_stack(fn: () -> unit) {
    let me = getg_inner()
    if crashing_g.compare_and_swap_no_wb(nil, me) {
        switch_to_crash_stack0(fn)
        abort()
    }
    if crashing_g.load() == me {
        write_err_str("fatal: recursive switchToCrashStack\n")
        abort()
    }
    usleep_no_g(100)
    write_err_str("fatal: concurrent switchToCrashStack\n")
    abort()
}

// Disable crash stack on Windows for now. Apparently, throwing an exception
// on a non-system-allocated crash stack causes EXCEPTION_STACK_OVERFLOW and
// hangs the process (see issue 63938).
const CRASH_STACK_IMPLEMENTED_inner = GOOS != "windows"

//x:linkname switch_to_crash_stack0 runtime.switchToCrashStack0
//x:noescape
extern function switch_to_crash_stack0(fn: () -> unit)

function locked_os_thread_inner() -> boolean {
    let gp = getg_inner()
    return gp.lockedm != 0 and gp.m.lockedg != 0
}

// allgs contains all Gs ever created (including dead Gs), and thus
// never shrinks.
// Access via the slice is protected by allglock or stop-the-world.
// Readers that cannot take the lock may (carefully!) use the atomic
// variables below.
let mutable allglock: Mutex_inner

let mutable allgs: [&G_inner]

// allglen and allgptr are atomic variables that contain allgs.length() and
// &allgs[0] respectively. Proper ordering depends on totally-ordered
// loads and stores. Writes are protected by allglock.
// allgptr is updated before allglen. Readers should read allglen
// before allgptr to ensure that allglen is always <= allgptr.length(). New
// Gs appended during the race can be missed. For a consistent view of
// all Gs, allglock must be held.
// allgptr copies should always be stored as a concrete type or
// unsafe.Pointer, not uintptr, to ensure that GC can still reach it
// even if it points to a stale array.
let mutable allglen: uintptr

let mutable allgptr: &&G_inner

function allgadd(gp: &G_inner) {
    if readgstatus(gp) == GIDLE {
        throw("allgadd: bad status Gidle")
    }
    lock_inner(&allglock)
    allgs = allgs.appending(gp)
    if &allgs[0] != allgptr {
        atomicstorep((&allgptr) as unsafe::Pointer, (&allgs[0]) as unsafe::Pointer)
    }
    atomic::storeuintptr(&allglen, allgs.length() as uintptr)
    unlock_inner(&allglock)
}

//x:linkname all_gs_snapshot runtime.allGsSnapshot
// all_gs_snapshot returns a snapshot of the slice of all Gs.
// The world must be stopped or allglock must be held.
function all_gs_snapshot() -> [&G_inner] {
    assert_world_stopped_or_lock_held(&allglock)
    return allgs[..<allgs.length()].clip()
}

//x:linkname atomic_all_g runtime.atomicAllG
// atomic_all_g returns &allgs[0] and allgs.length() for use with atomicAllGIndex.
function atomic_all_g() -> (&&G_inner, uintptr) {
    let length = atomic::loaduintptr(&allglen)
    let ptr = atomic::loadp((&allgptr) as unsafe::Pointer) as &&G_inner
    return (ptr, length)
}

//x:linkname atomic_all_g_index runtime.atomicAllGIndex
// atomic_all_g_index returns ptr[i] with the allgptr returned from atomicAllG.
function atomic_all_g_index(ptr: &&G_inner, i: uintptr) -> &G_inner {
    return *(add(ptr as unsafe::Pointer, i * goarch::PTR_SIZE) as &&G_inner)
}

//x:linkname for_each_g runtime.forEachG
// for_each_g calls fn on every G from allgs.
// forEachG takes a lock to exclude concurrent addition of new Gs.
function for_each_g(fn: (&G_inner) -> unit) {
    lock_inner(&allglock)
    for gp in allgs {
        fn(gp)
    }
    unlock_inner(&allglock)
}

//x:linkname for_each_g_race runtime.forEachGRace
// for_each_g_race calls fn on every G from allgs.
// forEachGRace avoids locking, but does not exclude addition of new Gs during
// execution, which may be missed.
function for_each_g_race(fn: (&G_inner) -> unit) {
    let (ptr, length) = atomic_all_g()
    {
        let mutable i = 0 as uintptr
        while i < length {
            let gp = atomic_all_g_index(ptr, i)
            fn(gp)
            i += 1
        }
    }
    return
}

// Number of task ids to grab from sched.goidgen to local per-P cache at once.
// 16 seems to provide enough amortization, but other than that it's mostly arbitrary number.
const GOID_CACHE_BATCH = 16

// cpuinit sets up CPU feature flags and calls internal/cpu.Initialize. env should be the complete
// value of the GODEBUG environment variable.
function cpuinit(env: string) {
    cpu::initialize(env)
    when GOARCH is {
        "386" | "amd64" => {
            x86_has_avx_inner = cpu::x86.has_avx
            x86_has_fma = cpu::x86.has_fma
            x86_has_popcnt = cpu::x86.has_popcnt
            x86_has_sse41 = cpu::x86.has_sse41
        }
        "arm" => {
            arm_has_vf_pv4 = cpu::arm.has_vf_pv4
        }
        "arm64" => {
            arm64_has_atomics = cpu::arm64.has_atomics
        }
        "loong64" => {
            loong64_has_lamcas = cpu::loong64.has_lamcas
            loong64_has_lam_bh = cpu::loong64.has_lam_bh
            loong64_has_dbar_hints = cpu::loong64.has_dbar_hints
            loong64_has_lsx = cpu::loong64.has_lsx
        }
        "riscv64" => {
            riscv64_has_zbb = cpu::riscv64.has_zbb
        }
    }
}

//x:linkname get_godebug_early runtime.getGodebugEarly
// get_godebug_early extracts the environment variable GODEBUG from the environment on
// Unix-like operating systems and returns it. This function exists to extract GODEBUG
// early before much of the runtime is initialized.
// Returns nil, false if OS doesn't provide env vars early in the init sequence.
function get_godebug_early() -> (string, boolean) {
    const PREFIX = "GODEBUG="
    let mutable env: string = ""
    when GOOS is {
        "aix" | "darwin" | "ios" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" | "illumos" | "solaris" | "linux" => {
            let mutable n = 0 as int32
            while argv_index(argv, argc + 1 + n) != nil {
                n += 1
            }
            {
                let mutable i = 0 as int32
                while i < n {
                    let p = argv_index(argv, argc + 1 + i)
                    let s = unsafe::string(p, findnull(p))
                    if stringslite::has_prefix(s, PREFIX) {
                        env = gostringnocopy(p)[PREFIX.length()..]
                        break
                    }
                    i += 1
                }
            }
            break
        }
        _ => {
            return ("", false)
        }
    }
    return (env, true)
}

// The bootstrap sequence is:
// call osinit
// call schedinit
// make & queue new G
// call runtime·mstart
// The new G calls runtime·main.
function schedinit() {
    lock_init(&sched.lock, LOCK_RANK_SCHED)
    lock_init(&sched.sysmonlock, LOCK_RANK_SYSMON)
    lock_init(&sched.deferlock, LOCK_RANK_DEFER)
    lock_init(&sched.sudoglock, LOCK_RANK_SUDOG)
    lock_init(&deadlock, LOCK_RANK_DEADLOCK)
    lock_init(&paniclk, LOCK_RANK_PANIC)
    lock_init(&allglock, LOCK_RANK_ALLG)
    lock_init(&allp_lock, LOCK_RANK_ALLP)
    lock_init(&reflect_offs.lock, LOCK_RANK_REFLECT_OFFS)
    lock_init(&finlock, LOCK_RANK_FIN)
    lock_init(&cpuprof.lock, LOCK_RANK_CPUPROF)
    lock_init(&compute_max_procs_lock, LOCK_RANK_COMPUTE_MAX_PROCS)
    allocm_lock.init(LOCK_RANK_ALLOCM_R, LOCK_RANK_ALLOCM_R_INTERNAL, LOCK_RANK_ALLOCM_W)
    exec_lock.init(LOCK_RANK_EXEC_R, LOCK_RANK_EXEC_R_INTERNAL, LOCK_RANK_EXEC_W)
    trace_lock_init()
    lock_init(&memstats.heap_stats.no_p_lock, LOCK_RANK_LEAF_RANK)
    lock_verify_m_size()
    sched.midle.init(unsafe::offsetof(M_inner {}.idle_node))
    let mutable gp = getg_inner()
    if RACEENABLED_inner {
        (gp.racectx, raceprocctx0) = raceinit()
    }
    sched.maxmcount = 10000
    crash_fd.store(~(0 as uintptr))
    world_stopped()
    let (godebug, parsed_godebug) = get_godebug_early()
    if parsed_godebug {
        parse_runtime_debug_vars(godebug)
    }
    ticks.init()
    moduledataverify()
    stackinit()
    randinit()
    mallocinit()
    cpuinit(godebug)
    maps::alg_init()
    mcommoninit(gp.m, -1)
    modulesinit()
    typelinksinit()
    itabsinit()
    stkobjinit()
    sigsave(&gp.m.sigmask)
    init_sigmask = gp.m.sigmask
    goargs()
    goenvs()
    secure()
    checkfds()
    if not parsed_godebug {
        parse_runtime_debug_vars(gogetenv("GODEBUG"))
    }
    finish_debug_vars_setup()
    gcinit()
    gcrash.stack = stackalloc(16384)
    gcrash.stackguard0 = gcrash.stack.lo + 1000
    gcrash.stackguard1 = gcrash.stack.lo + 1000
    if disable_memory_profiling {
        mem_profile_rate = 0
    }
    m_prof_stack_init(gp.m)
    default_gomaxprocs_init()
    lock_inner(&sched.lock)
    sched.lastpoll.store(nanotime_inner())
    let mutable procs: int32 = 0
    {
        let (n, err) = strconv::parse_int(gogetenv("GOMAXPROCS"), 10, 32)
        if err == nil and n > 0 {
            procs = n as int32
            sched.custom_gomaxprocs = true
        } else {
            procs = default_gomaxprocs(num_cpu_startup)
        }
    }
    if procresize(procs) != nil {
        throw("unknown runnable goroutine during bootstrap")
    }
    unlock_inner(&sched.lock)
    world_started()
    if build_version == "" {
        build_version = "unknown"
    }
    if modinfo.length() == 1 {
        modinfo = ""
    }
}

function dumpgstatus(gp: &G_inner) {
    let thisg = getg_inner()
    print("runtime:   gp: gp=", gp, ", goid=", gp.goid, ", gp->atomicstatus=", readgstatus(gp), "\n")
    print("runtime: getg:  g=", thisg, ", goid=", thisg.goid, ",  g->atomicstatus=", readgstatus(thisg), "\n")
}

// sched.lock must be held.
function checkmcount() {
    assert_lock_held(&sched.lock)
    let count = mcount() - (extra_m_in_use.load() as int32) - (extra_m_length.load() as int32)
    if count > sched.maxmcount {
        print("runtime: program exceeds ", sched.maxmcount, "-thread limit\n")
        throw("thread exhaustion")
    }
}

//x:linkname m_reserve_id runtime.mReserveID
// m_reserve_id returns the next ID to use for a new m. This new m is immediately
// considered 'running' by checkdead.
// sched.lock must be held.
function m_reserve_id() -> int64 {
    assert_lock_held(&sched.lock)
    if sched.mnext + 1 < sched.mnext {
        throw("runtime: thread ID overflow")
    }
    let id = sched.mnext
    sched.mnext += 1
    checkmcount()
    return id
}

// Pre-allocated ID may be passed as 'id', or omitted by passing -1.
function mcommoninit(mutable mp: &M_inner, id: int64) {
    let gp = getg_inner()
    if gp != gp.m.g0 {
        callers_inner(1, mp.createstack[..])
    }
    lock_inner(&sched.lock)
    if id >= 0 {
        mp.id = id
    } else {
        mp.id = m_reserve_id()
    }
    mp.self = new_m_weak_pointer(mp)
    mrandinit(mp)
    mpreinit(mp)
    if mp.gsignal != nil {
        mp.gsignal.stackguard1 = mp.gsignal.stack.lo + STACK_GUARD
    }
    mp.alllink = allm
    atomicstorep((&allm) as unsafe::Pointer, mp as unsafe::Pointer)
    unlock_inner(&sched.lock)
    if iscgo or GOOS == "solaris" or GOOS == "illumos" or GOOS == "windows" {
        mp.cgo_callers = &CgoCallers::zero()
    }
    m_prof_stack_init(mp)
}

//x:linkname m_prof_stack_init runtime.mProfStackInit
// m_prof_stack_init is used to eagerly initialize stack trace buffers for
// profiling. Lazy allocation would have to deal with reentrancy issues in
// malloc and runtime locks for mLockProfile.
// TODO(mknyszek): Implement lazy allocation if this becomes a problem.
function m_prof_stack_init(mutable mp: &M_inner) {
    if debug.profstackdepth == 0 {
        return
    }
    mp.prof_stack = make_prof_stack_fp()
    mp.m_lock_profile.stack = make_prof_stack_fp()
}

//x:linkname make_prof_stack_fp runtime.makeProfStackFP
// make_prof_stack_fp creates a buffer large enough to hold a maximum-sized stack
// trace as well as any additional frames needed for frame pointer unwinding
// with delayed inline expansion.
function make_prof_stack_fp() -> [uintptr] {
    return ([uintptr])::with_length(1 + MAX_SKIP + debug.profstackdepth)
}

//x:linkname make_prof_stack runtime.makeProfStack
// make_prof_stack returns a buffer large enough to hold a maximum-sized stack
// trace.
function make_prof_stack() -> [uintptr] {
    return ([uintptr])::with_length(debug.profstackdepth)
}

//x:linkname pprof_make_prof_stack runtime.pprof_makeProfStack
function pprof_make_prof_stack() -> [uintptr] {
    return make_prof_stack()
}

function (mutable mp: &M_inner).become_spinning() {
    mp.spinning = true
    sched.nmspinning.add(1)
    sched.needspinning.store(0)
}

// Take a snapshot of allp, for use after dropping the P.
// Must be called with a P, but the returned slice may be used after dropping
// the P. The M holds a reference on the snapshot to keep the backing array
// alive.
//x:yeswritebarrierrec
function (mutable mp: &M_inner).snapshot_allp() -> [&P] {
    mp.allp_snapshot = allp
    return mp.allp_snapshot
}

// Clear the saved allp snapshot. Should be called as soon as the snapshot is
// no longer required.
// Must be called after reacquiring a P, as it requires a write barrier.
//x:yeswritebarrierrec
function (mutable mp: &M_inner).clear_allp_snapshot() {
    mp.allp_snapshot = nil
}

function (mp: &M_inner).has_cgo_on_stack() -> boolean {
    return mp.ncgo > 0 or mp.isextra
}

// OS_HAS_LOW_RES_TIMER indicates that the platform's internal timer system has a low resolution,
// typically on the order of 1 ms or more.
const OS_HAS_LOW_RES_TIMER = GOOS == "windows" or GOOS == "openbsd" or GOOS == "netbsd"

// OS_HAS_LOW_RES_CLOCK_INT is osHasLowResClock but in integer form, so it can be used to create
// constants conditionally.
const OS_HAS_LOW_RES_CLOCK_INT = goos::IS_WINDOWS

// OS_HAS_LOW_RES_CLOCK indicates that timestamps produced by nanotime on the platform have a
// low resolution, typically on the order of 1 ms or more.
const OS_HAS_LOW_RES_CLOCK = OS_HAS_LOW_RES_CLOCK_INT > 0

// Mark gp ready to run.
function ready(gp: &G_inner, traceskip: integer, next: boolean) {
    let status = readgstatus(gp)
    let mp = acquirem_inner()
    if status & ~(GSCAN as uint32) != GWAITING {
        dumpgstatus(gp)
        throw("bad g->status in ready")
    }
    let trace = trace_acquire()
    casgstatus(gp, GWAITING, GRUNNABLE)
    if trace.ok() {
        trace.go_unpark(gp, traceskip)
        trace_release(trace)
    }
    runqput(mp.p.ptr(), gp, next)
    wakep()
    releasem_inner(mp)
}

// FREEZE_STOP_WAIT is a large value that freezetheworld sets
// sched.stopwait to in order to request that all Gs permanently stop.
const FREEZE_STOP_WAIT = 0x7fffffff

// freezing is set to non-zero if the runtime is trying to freeze the
// world.
let mutable freezing: atomic::Bool

// Similar to stopTheWorld but best-effort and can be called several times.
// There is no reverse operation, used during crashing.
// This function must not lock any mutexes.
function freezetheworld() {
    freezing.store(true)
    if debug.dontfreezetheworld > 0 {
        usleep_inner(1000)
        return
    }
    {
        let mutable i = 0
        while i < 5 {
            sched.stopwait = FREEZE_STOP_WAIT
            sched.gcwaiting.store(true)
            if not preemptall() {
                break
            }
            usleep_inner(1000)
            i += 1
        }
    }
    usleep_inner(1000)
    preemptall()
    usleep_inner(1000)
}

// All reads and writes of g's status go through readgstatus, casgstatus
// castogscanstatus, casfrom_Gscanstatus.
//x:nosplit
function readgstatus(mutable gp: &G_inner) -> uint32 {
    return gp.atomicstatus.load()
}

//x:linkname casfrom_gscanstatus runtime.casfrom_Gscanstatus
// The Gscanstatuses are acting like locks and this releases them.
// If it proves to be a performance hit we should be able to make these
// simple atomic stores but for now we are going to throw if
// we see an inconsistent state.
function casfrom_gscanstatus(mutable gp: &G_inner, oldval: uint32, newval: uint32) {
    let mutable success = false
    when oldval is {
        GSCANRUNNABLE | GSCANWAITING | GSCANRUNNING | GSCANSYSCALL | GSCANLEAKED | GSCANPREEMPTED | GSCANDEADEXTRA => {
            if newval == oldval & ~(GSCAN as uint32) {
                success = gp.atomicstatus.compare_and_swap(oldval, newval)
            }
        }
        _ => {
            print("runtime: casfrom_Gscanstatus bad oldval gp=", gp, ", oldval=", oldval as Hex, ", newval=", newval as Hex, "\n")
            dumpgstatus(gp)
            throw("casfrom_Gscanstatus:top gp->status is not in scan state")
        }
    }
    if not success {
        print("runtime: casfrom_Gscanstatus failed gp=", gp, ", oldval=", oldval as Hex, ", newval=", newval as Hex, "\n")
        dumpgstatus(gp)
        throw("casfrom_Gscanstatus: gp->status is not in scan state")
    }
    release_lock_rank_and_m(LOCK_RANK_GSCAN)
}

// This will return false if the gp is not in the expected status and the cas fails.
// This acts like a lock acquire while the casfromgstatus acts like a lock release.
function castogscanstatus(mutable gp: &G_inner, oldval: uint32, newval: uint32) -> boolean {
    when oldval is {
        GRUNNABLE | GRUNNING | GWAITING | GLEAKED | GSYSCALL | GDEADEXTRA => {
            if newval == oldval | GSCAN {
                let r = gp.atomicstatus.compare_and_swap(oldval, newval)
                if r {
                    acquire_lock_rank_and_m(LOCK_RANK_GSCAN)
                }
                return r
            }
        }
    }
    print("runtime: castogscanstatus oldval=", oldval as Hex, " newval=", newval as Hex, "\n")
    throw("bad oldval passed to castogscanstatus")
    return false
}

//x:linkname casgstatus_always_track runtime.casgstatusAlwaysTrack
// casgstatus_always_track is a debug flag that causes casgstatus to always track
// various latencies on every transition instead of sampling them.
let casgstatus_always_track = false

// If asked to move to or from a Gscanstatus this will throw. Use the castogscanstatus
// and casfrom_Gscanstatus instead.
// casgstatus will loop if the g->atomicstatus is in a Gscan status until the routine that
// put it in the Gscan state is finished.
//x:nosplit
function casgstatus(mutable gp: &G_inner, oldval: uint32, newval: uint32) {
    if oldval & GSCAN != 0 or newval & GSCAN != 0 or oldval == newval {
        systemstack(function() {
            print("runtime: casgstatus: oldval=", oldval as Hex, " newval=", newval as Hex, "\n")
            throw("casgstatus: bad incoming values")
        })
    }
    lock_with_rank_may_acquire(nil, LOCK_RANK_GSCAN)
    // See https://golang.org/cl/21503 for justification of the yield delay.
    const YIELD_DELAY = 5 * 1000
    let mutable next_yield: int64 = 0
    {
        let mutable i = 0
        while not gp.atomicstatus.compare_and_swap(oldval, newval) {
            if oldval == GWAITING and gp.atomicstatus.load() == GRUNNABLE {
                systemstack(function() {
                    throw("casgstatus: waiting for Gwaiting but is Grunnable")
                })
            }
            if i == 0 {
                next_yield = nanotime_inner() + YIELD_DELAY
            }
            if nanotime_inner() < next_yield {
                {
                    let mutable x = 0
                    while x < 10 and gp.atomicstatus.load() != oldval {
                        procyield(1)
                        x += 1
                    }
                }
            } else {
                osyield()
                next_yield = nanotime_inner() + YIELD_DELAY / 2
            }
            i += 1
        }
    }
    if gp.bubble != nil {
        systemstack(function() {
            gp.bubble.changegstatus(gp, oldval, newval)
        })
    }
    if (oldval == GRUNNING or oldval == GSYSCALL) and (newval != GRUNNING and newval != GSYSCALL) {
        if casgstatus_always_track or gp.tracking_seq % G_TRACKING_PERIOD_inner == 0 {
            gp.tracking = true
        }
        gp.tracking_seq += 1
    }
    if not gp.tracking {
        return
    }
    when oldval is {
        GRUNNABLE => {
            let now = nanotime_inner()
            gp.runnable_time += now - gp.tracking_stamp
            gp.tracking_stamp = 0
        }
        GWAITING => {
            if not gp.waitreason.is_mutex_wait() {
                break
            }
            let now = nanotime_inner()
            sched.total_mutex_wait_time.add((now - gp.tracking_stamp) * G_TRACKING_PERIOD_inner)
            gp.tracking_stamp = 0
        }
    }
    when newval is {
        GWAITING => {
            if not gp.waitreason.is_mutex_wait() {
                break
            }
            let now = nanotime_inner()
            gp.tracking_stamp = now
        }
        GRUNNABLE => {
            let now = nanotime_inner()
            gp.tracking_stamp = now
        }
        GRUNNING => {
            gp.tracking = false
            sched.time_to_run.record_inner(gp.runnable_time)
            gp.runnable_time = 0
        }
    }
}

//x:linkname cas_g_to_waiting runtime.casGToWaiting
// cas_g_to_waiting transitions gp from old to _Gwaiting, and sets the wait reason.
// Use this over casgstatus when possible to ensure that a waitreason is set.
function cas_g_to_waiting(mutable gp: &G_inner, old: uint32, reason: WaitReason) {
    gp.waitreason = reason
    casgstatus(gp, old, GWAITING)
}

//x:linkname cas_g_to_waiting_for_suspend_g runtime.casGToWaitingForSuspendG
// cas_g_to_waiting_for_suspend_g transitions gp from old to _Gwaiting, and sets the wait reason.
// The wait reason must be a valid isWaitingForSuspendG wait reason.
// While a task is in this state, it's stack is effectively pinned.
// The garbage collector must not shrink or otherwise mutate the task's stack.
// Use this over casgstatus when possible to ensure that a waitreason is set.
function cas_g_to_waiting_for_suspend_g(gp: &G_inner, old: uint32, reason: WaitReason) {
    if not reason.is_waiting_for_suspend_g() {
        throw("casGToWaitingForSuspendG with non-isWaitingForSuspendG wait reason")
    }
    cas_g_to_waiting(gp, old, reason)
}

//x:linkname cas_g_to_preempt_scan runtime.casGToPreemptScan
// cas_g_to_preempt_scan transitions gp from _Grunning to _Gscan|_Gpreempted.
// TODO(austin): This is the only status operation that both changes
// the status and locks the _Gscan bit. Rethink this.
function cas_g_to_preempt_scan(mutable gp: &G_inner, old: uint32, new: uint32) {
    if old != GRUNNING or new != GSCAN | GPREEMPTED {
        throw("bad g transition")
    }
    acquire_lock_rank_and_m(LOCK_RANK_GSCAN)
    while not gp.atomicstatus.compare_and_swap(GRUNNING, GSCAN | GPREEMPTED) {
    }
}

//x:linkname cas_g_from_preempted runtime.casGFromPreempted
// cas_g_from_preempted attempts to transition gp from _Gpreempted to
// _Gwaiting. If successful, the caller is responsible for
// re-scheduling gp.
function cas_g_from_preempted(mutable gp: &G_inner, old: uint32, new: uint32) -> boolean {
    if old != GPREEMPTED or new != GWAITING {
        throw("bad g transition")
    }
    gp.waitreason = WAIT_REASON_PREEMPTED
    if not gp.atomicstatus.compare_and_swap(GPREEMPTED, GWAITING) {
        return false
    }
    {
        let mutable bubble = gp.bubble
        if bubble != nil {
            bubble.changegstatus(gp, GPREEMPTED, GWAITING)
        }
    }
    return true
}

// StwReason is an enumeration of reasons the world is stopping.
type StwReason = uint8

const STW_UNKNOWN: StwReason = 0

const STW_GC_MARK_TERM: StwReason = 1

const STW_GC_SWEEP_TERM: StwReason = 2

const STW_WRITE_HEAP_DUMP: StwReason = 3

const STW_GOROUTINE_PROFILE: StwReason = 4

const STW_GOROUTINE_PROFILE_CLEANUP: StwReason = 5

const STW_ALL_GOROUTINES_STACK: StwReason = 6

const STW_READ_MEM_STATS: StwReason = 7

const STW_ALL_THREADS_SYSCALL: StwReason = 8

const STW_GOMAXPROCS: StwReason = 9

const STW_START_TRACE: StwReason = 10

const STW_STOP_TRACE: StwReason = 11

const STW_FOR_TEST_COUNT_PAGES_IN_USE: StwReason = 12

const STW_FOR_TEST_READ_METRICS_SLOW: StwReason = 13

const STW_FOR_TEST_READ_MEM_STATS_SLOW: StwReason = 14

const STW_FOR_TEST_PAGE_CACHE_PAGES_LEAKED: StwReason = 15

const STW_FOR_TEST_RESET_DEBUG_LOG: StwReason = 16

export function (r: StwReason).string() -> string {
    return stw_reason_strings[r]
}

function (r: StwReason).is_gc() -> boolean {
    return r == STW_GC_MARK_TERM or r == STW_GC_SWEEP_TERM
}

//x:linkname stw_reason_strings runtime.stwReasonStrings
// If you add to this list, also add it to src/internal/trace/parser.go.
// If you change the values of any of the stw* constants, bump the trace
// version number and make a copy of this.
let stw_reason_strings = ([string; 17]) { "unknown", "GC mark termination", "GC sweep termination", "write heap dump", "goroutine profile", "goroutine profile cleanup", "all goroutines stack trace", "read mem stats", "AllThreadsSyscall", "GOMAXPROCS", "start trace", "stop trace", "CountPagesInUse (test)", "ReadMetricsSlow (test)", "ReadMemStatsSlow (test)", "PageCachePagesLeaked (test)", "ResetDebugLog (test)" }

// WorldStop provides context from the stop-the-world required by the
// start-the-world.
struct WorldStop {
    reason: StwReason,
    started_stopping: int64,
    finished_stopping: int64,
    stopping_cpu_time: int64,
}

//x:linkname stop_the_world_context runtime.stopTheWorldContext
// Temporary variable for stopTheWorld, when it can't write to the stack.
// Protected by worldsema.
let mutable stop_the_world_context: WorldStop

//x:linkname stop_the_world runtime.stopTheWorld
// stop_the_world stops all P's from executing tasks, interrupting
// all tasks at GC safe points and records reason as the reason
// for the stop. On return, only the current task's P is running.
// stopTheWorld must not be called from a system stack and the caller
// must not hold worldsema. The caller must call startTheWorld when
// other P's should resume execution.
// stopTheWorld is safe for multiple tasks to call at the
// same time. Each will execute its own stop, and the stops will
// be serialized.
// This is also used by routines that do stack dumps. If the system is
// in panic or being exited, this may not reliably stop all
// tasks.
// Returns the STW context. When starting the world, this context must be
// passed to startTheWorld.
function stop_the_world(reason: StwReason) -> WorldStop {
    semacquire_inner(&worldsema)
    let mutable gp = getg_inner()
    gp.m.preemptoff = reason.string()
    systemstack(function() {
        stop_the_world_context = stop_the_world_with_sema(reason)
    })
    return stop_the_world_context
}

//x:linkname start_the_world runtime.startTheWorld
// start_the_world undoes the effects of stopTheWorld.
// w must be the worldStop returned by stopTheWorld.
function start_the_world(w: WorldStop) {
    systemstack(function() {
        start_the_world_with_sema(0, w)
    })
    let mutable mp = acquirem_inner()
    mp.preemptoff = ""
    semrelease1_inner(&worldsema, true, 0)
    releasem_inner(mp)
}

//x:linkname stop_the_world_gc runtime.stopTheWorldGC
// stop_the_world_gc has the same effect as stopTheWorld, but blocks
// until the GC is not running. It also blocks a GC from starting
// until startTheWorldGC is called.
function stop_the_world_gc(reason: StwReason) -> WorldStop {
    semacquire_inner(&gcsema)
    return stop_the_world(reason)
}

//x:linkname start_the_world_gc runtime.startTheWorldGC
// start_the_world_gc undoes the effects of stopTheWorldGC.
// w must be the worldStop returned by stopTheWorld.
function start_the_world_gc(w: WorldStop) {
    start_the_world(w)
    semrelease(&gcsema)
}

// Holding worldsema grants an M the right to try to stop the world.
let mutable worldsema: uint32 = 1

// Holding gcsema grants the M the right to block a GC, and blocks
// until the current GC is done. In particular, it prevents gomaxprocs
// from changing concurrently.
// TODO(mknyszek): Once gomaxprocs and the execution tracer can handle
// being changed/enabled during a GC, remove this.
let mutable gcsema: uint32 = 1

//x:linkname stop_the_world_with_sema runtime.stopTheWorldWithSema
// stop_the_world_with_sema is the core implementation of stopTheWorld.
// The caller is responsible for acquiring worldsema and disabling
// preemption first and then should stopTheWorldWithSema on the system
// stack:
// semacquire(&worldsema, 0)
// m.preemptoff = "reason"
// var stw worldStop
// systemstack(func() {
// stw = stopTheWorldWithSema(reason)
// })
// When finished, the caller must either call startTheWorld or undo
// these three operations separately:
// m.preemptoff = ""
// systemstack(func() {
// now = startTheWorldWithSema(stw)
// })
// semrelease(&worldsema)
// It is allowed to acquire worldsema once and then execute multiple
// startTheWorldWithSema/stopTheWorldWithSema pairs.
// Other P's are able to execute between successive calls to
// startTheWorldWithSema and stopTheWorldWithSema.
// Holding worldsema causes any other tasks invoking
// stopTheWorld to block.
// Returns the STW context. When starting the world, this context must be
// passed to startTheWorldWithSema.
//x:systemstack
function stop_the_world_with_sema(reason: StwReason) -> WorldStop {
    cas_g_to_waiting_for_suspend_g(getg_inner().m.curg, GRUNNING, WAIT_REASON_STOPPING_THE_WORLD)
    let trace = trace_acquire()
    if trace.ok() {
        trace.stw_start(reason)
        trace_release(trace)
    }
    let gp = getg_inner()
    if gp.m.locks > 0 {
        throw("stopTheWorld: holding locks")
    }
    lock_inner(&sched.lock)
    let start = nanotime_inner()
    sched.stopwait = gomaxprocs_inner
    sched.gcwaiting.store(true)
    preemptall()
    gp.m.p.ptr().status = PGCSTOP
    gp.m.p.ptr().gc_stop_time = start
    sched.stopwait -= 1
    for pp in allp {
        {
            let (thread, ok) = set_block_on_exit_syscall(pp)
            if ok {
                thread.gcstop_p()
                thread.resume()
            }
        }
    }
    let now = nanotime_inner()
    loop {
        let (mutable pp, _) = pidleget(now)
        if pp == nil {
            break
        }
        pp.status = PGCSTOP
        pp.gc_stop_time = nanotime_inner()
        sched.stopwait -= 1
    }
    let wait = sched.stopwait > 0
    unlock_inner(&sched.lock)
    if wait {
        loop {
            if notetsleep(&sched.stopnote, 100 * 1000) {
                noteclear(&sched.stopnote)
                break
            }
            preemptall()
        }
    }
    let finish = nanotime_inner()
    let start_time = finish - start
    if reason.is_gc() {
        sched.stw_stopping_time_gc.record_inner(start_time)
    } else {
        sched.stw_stopping_time_other.record_inner(start_time)
    }
    let mutable stopping_cpu_time = 0 as int64
    let mutable bad = ""
    if sched.stopwait != 0 {
        bad = "stopTheWorld: not stopped (stopwait != 0)"
    } else {
        for pp in allp {
            if pp.status != PGCSTOP {
                bad = "stopTheWorld: not stopped (status != _Pgcstop)"
            }
            if pp.gc_stop_time == 0 and bad == "" {
                bad = "stopTheWorld: broken CPU time accounting"
            }
            stopping_cpu_time += finish - pp.gc_stop_time
            pp.gc_stop_time = 0
        }
    }
    if freezing.load() {
        lock_inner(&deadlock)
        lock_inner(&deadlock)
    }
    if bad != "" {
        throw(bad)
    }
    world_stopped()
    casgstatus(getg_inner().m.curg, GWAITING, GRUNNING)
    return WorldStop { reason: reason, started_stopping: start, finished_stopping: finish, stopping_cpu_time: stopping_cpu_time }
}

//x:linkname start_the_world_with_sema runtime.startTheWorldWithSema
// reason is the same STW reason passed to stopTheWorld. start is the start
// time returned by stopTheWorld.
// now is the current time; prefer to pass 0 to capture a fresh timestamp.
// stattTheWorldWithSema returns now.
function start_the_world_with_sema(mutable now: int64, w: WorldStop) -> int64 {
    assert_world_stopped()
    let mp = acquirem_inner()
    if netpollinited() {
        let (mutable list, delta) = netpoll_inner(0)
        injectglist(&list)
        netpoll_adjust_waiters(delta)
    }
    lock_inner(&sched.lock)
    let mutable procs = gomaxprocs_inner
    if newprocs != 0 {
        procs = newprocs
        newprocs = 0
    }
    let mutable p1 = procresize(procs)
    sched.gcwaiting.store(false)
    if sched.sysmonwait.load() {
        sched.sysmonwait.store(false)
        notewakeup(&sched.sysmonnote)
    }
    unlock_inner(&sched.lock)
    world_started()
    while p1 != nil {
        let mutable p = p1
        p1 = p1.link.ptr()
        if p.m != 0 {
            let mutable mp = p.m.ptr()
            p.m = 0
            if mp.nextp != 0 {
                throw("startTheWorld: inconsistent mp->nextp")
            }
            mp.nextp.set(p)
            notewakeup(&mp.park)
        } else {
            newm(nil, p, -1)
        }
    }
    if now == 0 {
        now = nanotime_inner()
    }
    let total_time = now - w.started_stopping
    if w.reason.is_gc() {
        sched.stw_total_time_gc.record_inner(total_time)
    } else {
        sched.stw_total_time_other.record_inner(total_time)
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.stw_done()
        trace_release(trace)
    }
    wakep()
    releasem_inner(mp)
    return now
}

//x:linkname uses_libcall runtime.usesLibcall
// uses_libcall indicates whether this runtime performs system calls
// via libcall.
function uses_libcall() -> boolean {
    when GOOS is {
        "aix" | "darwin" | "illumos" | "ios" | "openbsd" | "solaris" | "windows" => {
            return true
        }
    }
    return false
}

//x:linkname m_stack_is_system_allocated runtime.mStackIsSystemAllocated
// m_stack_is_system_allocated indicates whether this runtime starts on a
// system-allocated stack.
function m_stack_is_system_allocated() -> boolean {
    when GOOS is {
        "aix" | "darwin" | "plan9" | "illumos" | "ios" | "openbsd" | "solaris" | "windows" => {
            return true
        }
    }
    return false
}

// mstart is the entry-point for new Ms.
// It is written in assembly, uses ABI0, is marked TOPFRAME, and calls mstart0.
extern function mstart()

// mstart0 is the Go entry-point for new Ms.
// This must not split the stack because we may not even have stack
// bounds set up yet.
// May run during STW (because it doesn't have a P yet), so write
// barriers are not allowed.
//x:nosplit
//x:nowritebarrierrec
function mstart0() {
    let mutable gp = getg_inner()
    let mutable os_stack = gp.stack.lo == 0
    if os_stack {
        let mutable size = gp.stack.hi
        if size == 0 {
            size = 16384 * sys::STACK_GUARD_MULTIPLIER
        }
        gp.stack.hi = noescape((&size) as unsafe::Pointer) as uintptr
        gp.stack.lo = gp.stack.hi - size + 1024
    }
    gp.stackguard0 = gp.stack.lo + STACK_GUARD
    gp.stackguard1 = gp.stackguard0
    mstart1()
    if m_stack_is_system_allocated() {
        os_stack = true
    }
    mexit(os_stack)
}

// The go:noinline is to guarantee the sys.GetCallerPC/sys.GetCallerSP below are safe,
// so that we can set up g0.sched to return to the call of mstart1 above.
//x:noinline
function mstart1() {
    let mutable gp = getg_inner()
    if gp != gp.m.g0 {
        throw("bad runtime·mstart")
    }
    gp.sched.g = gp as unsafe::Pointer as Guintptr
    gp.sched.pc = sys::get_caller_pc()
    gp.sched.sp = sys::get_caller_sp()
    asminit()
    minit()
    if gp.m == &m0 {
        mstartm0()
    }
    if debug.dataindependenttiming == 1 {
        sys::enable_dit()
    }
    {
        let fn = gp.m.mstartfn
        if fn != nil {
            fn()
        }
    }
    if gp.m != &m0 {
        acquirep(gp.m.nextp.ptr())
        gp.m.nextp = 0
    }
    schedule()
}

// mstartm0 implements part of mstart1 that only runs on the m0.
// Write barriers are allowed here because we know the GC can't be
// running yet, so they'll be no-ops.
//x:yeswritebarrierrec
function mstartm0() {
    if (iscgo or GOOS == "windows") and not cgo_has_extra_m {
        cgo_has_extra_m = true
        newextram()
    }
    initsig(false)
}

//x:linkname m_park runtime.mPark
// m_park causes a thread to park itself, returning once woken.
//x:nosplit
function m_park() {
    let mutable gp = getg_inner()
    if goexperiment::RUNTIME_SECRET {
        erase_secrets_signal_stk()
    }
    notesleep(&gp.m.park)
    noteclear(&gp.m.park)
}

// mexit tears down and exits the current thread.
// Don't call this directly to exit the thread, since it must run at
// the top of the thread stack. Instead, use gogo(&gp.m.g0.sched) to
// unwind the stack to the point that exits the thread.
// It is entered with m.p != nil, so write barriers are allowed. It
// will release the P before exiting.
//x:yeswritebarrierrec
function mexit(os_stack: boolean) {
    let mutable mp = getg_inner().m
    if mp == &m0 {
        handoffp(releasep())
        lock_inner(&sched.lock)
        sched.nmfreed += 1
        checkdead()
        unlock_inner(&sched.lock)
        m_park()
        throw("locked m0 woke up")
    }
    sigblock(true)
    unminit()
    if mp.gsignal != nil {
        stackfree(mp.gsignal.stack)
        if VALGRINDENABLED {
            valgrind_deregister_stack(mp.gsignal.valgrind_stack_id)
            mp.gsignal.valgrind_stack_id = 0
        }
        mp.gsignal = nil
    }
    vgetrandom_destroy(mp)
    mp.self.clear()
    lock_inner(&sched.lock)
    {
        let mutable pprev = &allm
        while *pprev != nil {
            if *pprev == mp {
                *pprev = mp.alllink
                jump 'found
            }
            pprev = &(*pprev).alllink
        }
    }
    throw("m not found in allm")
    label 'found:
    mp.free_wait.store(FREE_M_WAIT)
    mp.freelink = sched.freem
    sched.freem = mp
    unlock_inner(&sched.lock)
    atomic::xadd64(&ncgocall, mp.ncgocall as int64)
    sched.total_runtime_lock_wait_time.add(mp.m_lock_profile.wait_time.load())
    handoffp(releasep())
    lock_inner(&sched.lock)
    sched.nmfreed += 1
    checkdead()
    unlock_inner(&sched.lock)
    if GOOS == "darwin" or GOOS == "ios" {
        if mp.signal_pending.load() != 0 {
            pending_preempt_signals.add(-1)
        }
    }
    mdestroy(mp)
    if os_stack {
        mp.free_wait.store(FREE_M_REF)
        return
    }
    exit_thread(&mp.free_wait)
}

//x:linkname for_each_p runtime.forEachP
// for_each_p calls fn(p) for every P p when p reaches a GC safe point.
// If a P is currently executing code, this will bring the P to a GC
// safe point and execute fn on that P. If the P is not executing code
// (it is idle or in a syscall), this will call fn(p) directly while
// preventing the P from exiting its state. This does not ensure that
// fn will run on every CPU executing Go code, but it acts as a global
// memory barrier. GC uses this as a "ragged barrier."
// The caller must hold worldsema. fn must not refer to any
// part of the current task's stack, since the GC may move it.
function for_each_p(reason: WaitReason, fn: (&P) -> unit) {
    systemstack(function() {
        let gp = getg_inner().m.curg
        cas_g_to_waiting_for_suspend_g(gp, GRUNNING, reason)
        for_each_p_internal(fn)
        casgstatus(gp, GWAITING, GRUNNING)
    })
}

//x:linkname for_each_p_internal runtime.forEachPInternal
// for_each_p_internal calls fn(p) for every P p when p reaches a GC safe point.
// It is the internal implementation of forEachP.
// The caller must hold worldsema and either must ensure that a GC is not
// running (otherwise this may deadlock with the GC trying to preempt this P)
// or it must leave its task in a preemptible state before it switches
// to the systemstack. Due to these restrictions, prefer forEachP when possible.
//x:systemstack
function for_each_p_internal(fn: (&P) -> unit) {
    let mp = acquirem_inner()
    let pp = getg_inner().m.p.ptr()
    lock_inner(&sched.lock)
    if sched.safe_point_wait != 0 {
        throw("forEachP: sched.safePointWait != 0")
    }
    sched.safe_point_wait = gomaxprocs_inner - 1
    sched.safe_point_fn = fn
    for p2 in allp {
        if p2 != pp {
            atomic::store(&p2.run_safe_point_fn, 1)
        }
    }
    preemptall()
    {
        let mutable p = sched.pidle.ptr()
        while p != nil {
            if atomic::cas(&p.run_safe_point_fn, 1, 0) {
                fn(p)
                sched.safe_point_wait -= 1
            }
            p = p.link.ptr()
        }
    }
    let wait = sched.safe_point_wait > 0
    unlock_inner(&sched.lock)
    fn(pp)
    for p2 in allp {
        if atomic::load(&p2.run_safe_point_fn) != 1 {
            continue
        }
        {
            let (thread, ok) = set_block_on_exit_syscall(p2)
            if ok {
                thread.take_p()
                thread.resume()
                handoffp(p2)
            }
        }
    }
    if wait {
        loop {
            if notetsleep(&sched.safe_point_note, 100 * 1000) {
                noteclear(&sched.safe_point_note)
                break
            }
            preemptall()
        }
    }
    if sched.safe_point_wait != 0 {
        throw("forEachP: not done")
    }
    for p2 in allp {
        if p2.run_safe_point_fn != 0 {
            throw("forEachP: P did not run fn")
        }
    }
    lock_inner(&sched.lock)
    sched.safe_point_fn = nil
    unlock_inner(&sched.lock)
    releasem_inner(mp)
}

//x:linkname run_safe_point_fn runtime.runSafePointFn
// run_safe_point_fn runs the safe point function, if any, for this P.
// This should be called like
// if getg().m.p.runSafePointFn != 0 {
// runSafePointFn()
// }
// runSafePointFn must be checked on any transition in to _Pidle or
// when entering a system call to avoid a race where forEachP sees
// that the P is running just before the P goes into _Pidle/system call
// and neither forEachP nor the P run the safe-point function.
function run_safe_point_fn() {
    let mutable p = getg_inner().m.p.ptr()
    if not atomic::cas(&p.run_safe_point_fn, 1, 0) {
        return
    }
    sched.safe_point_fn(p)
    lock_inner(&sched.lock)
    sched.safe_point_wait -= 1
    if sched.safe_point_wait == 0 {
        notewakeup(&sched.safe_point_note)
    }
    unlock_inner(&sched.lock)
}

//x:linkname cgo_thread_start_inner runtime.cgoThreadStart
// When running with cgo, we call _cgo_thread_start
// to start threads for us so that we can play nicely with
// foreign code.
let mutable cgo_thread_start_inner: unsafe::Pointer

struct Cgothreadstart {
    g: Guintptr,
    tls: &uint64,
    fn: unsafe::Pointer,
}

// Allocate a new m unassociated with any thread.
// Can use p for allocation context if needed.
// fn is recorded as the new m's m.mstartfn.
// id is optional pre-allocated m ID. Omit by passing -1.
// This function is allowed to have write barriers even if the caller
// isn't because it borrows pp.
//x:yeswritebarrierrec
function allocm(pp: &P, fn: () -> unit, id: int64) -> &M_inner {
    allocm_lock.rlock()
    acquirem_inner()
    let gp = getg_inner()
    if gp.m.p == 0 {
        acquirep(pp)
    }
    if sched.freem != nil {
        lock_inner(&sched.lock)
        let mutable new_list: &M_inner = nil
        {
            let mutable freem_iter_0 = sched.freem
            while freem_iter_0 != nil {
                let mutable freem = freem_iter_0
                let wait = freem.free_wait.load()
                if wait == FREE_M_WAIT {
                    let next = freem.freelink
                    freem.freelink = new_list
                    new_list = freem
                    freem = next
                    freem_iter_0 = freem
                    continue
                }
                if trace_enabled() or trace_shutting_down() {
                    trace_thread_destroy(freem)
                }
                if wait == FREE_M_STACK {
                    systemstack(function() {
                        stackfree(freem.g0.stack)
                        if VALGRINDENABLED {
                            valgrind_deregister_stack(freem.g0.valgrind_stack_id)
                            freem.g0.valgrind_stack_id = 0
                        }
                    })
                }
                freem = freem.freelink
                freem_iter_0 = freem
            }
        }
        sched.freem = new_list
        unlock_inner(&sched.lock)
    }
    let mutable mp = &(&MPadded {}).m
    mp.mstartfn = fn
    mcommoninit(mp, id)
    if iscgo or m_stack_is_system_allocated() {
        mp.g0 = malg(-1)
    } else {
        mp.g0 = malg(16384 * sys::STACK_GUARD_MULTIPLIER)
    }
    mp.g0.m = mp
    if pp == gp.m.p.ptr() {
        releasep()
    }
    releasem_inner(gp.m)
    allocm_lock.runlock()
    return mp
}

// needm is called when a cgo callback happens on a
// thread without an m (a thread not created by Go).
// In this case, needm is expected to find an m to use
// and return with m, g initialized correctly.
// Since m and g are not set now (likely nil, but see below)
// needm is limited in what routines it can call. In particular
// it can only call nosplit functions (textflag 7) and cannot
// do any scheduling that requires an m.
// In order to avoid needing heavy lifting here, we adopt
// the following strategy: there is a stack of available m's
// that can be stolen. Using compare-and-swap
// to pop from the stack has ABA races, so we simulate
// a lock by doing an exchange (via Casuintptr) to steal the stack
// head and replace the top pointer with MLOCKED (1).
// This serves as a simple spin lock that we can use even
// without an m. The thread that locks the stack in this way
// unlocks the stack by storing a valid stack head pointer.
// In order to make sure that there is always an m structure
// available to be stolen, we maintain the invariant that there
// is always one more than needed. At the beginning of the
// program (if cgo is in use) the list is seeded with a single m.
// If needm finds that it has taken the last m off the list, its job
// is - once it has installed its own m so that it can do things like
// allocate memory - to create a spare m and put it on the list.
// Each of these extra m's also has a g0 and a curg that are
// pressed into service as the scheduling stack and current
// task for the duration of the cgo callback.
// It calls dropm to put the m back on the list,
// 1. when the callback is done with the m in non-pthread platforms,
// 2. or when the C thread exiting on pthread platforms.
// The signal argument indicates whether we're called from a signal
// handler.
//x:nosplit
function needm(signal: boolean) {
    if (iscgo or GOOS == "windows") and not cgo_has_extra_m {
        write_err_str("fatal error: cgo callback before cgo call\n")
        exit(1)
    }
    let mutable sigmask: Sigset = Sigset::zero()
    sigsave(&sigmask)
    sigblock(false)
    let (mutable mp, last) = get_extra_m()
    mp.needextram = last
    mp.sigmask = sigmask
    os_setup_tls(mp)
    setg(mp.g0)
    let sp = sys::get_caller_sp()
    callback_update_system_stack(mp, sp, signal)
    mp.is_extra_in_c = false
    asminit()
    minit()
    let mutable trace = TraceLocker {}
    if not signal {
        trace = trace_acquire()
    }
    casgstatus(mp.curg, GDEADEXTRA, GSYSCALL)
    sched.ngsys.add(-1)
    add_g_syscall_no_p(mp)
    if not signal {
        if trace.ok() {
            trace.go_create_syscall(mp.curg)
            trace_release(trace)
        }
    }
    mp.is_extra_in_sig = signal
}

//x:linkname need_and_bind_m runtime.needAndBindM
// Acquire an extra m and bind it to the C thread when a pthread key has been created.
//x:nosplit
function need_and_bind_m() {
    needm(false)
    if cgo_pthread_key_created != nil and *(cgo_pthread_key_created as &uintptr) != 0 {
        cgo_bind_m()
    }
}

// newextram allocates m's and puts them on the extra list.
// It is called with a working local m, so that it can do things
// like call schedlock and allocate.
function newextram() {
    let c = extra_m_waiters.swap(0)
    if c > 0 {
        {
            let mutable i = 0 as uint32
            while i < c {
                one_new_extra_m()
                i += 1
            }
        }
    } else if extra_m_length.load() == 0 {
        one_new_extra_m()
    }
}

//x:linkname one_new_extra_m runtime.oneNewExtraM
// one_new_extra_m allocates an m and puts it on the extra list.
function one_new_extra_m() {
    let mutable mp = allocm(nil, nil, -1)
    let mutable gp = malg(4096)
    gp.sched.pc = abi::func_pcabi0(goexit_inner) + sys::PC_QUANTUM
    gp.sched.sp = gp.stack.hi
    gp.sched.sp -= 4 * goarch::PTR_SIZE
    gp.sched.lr = 0
    gp.sched.g = gp as unsafe::Pointer as Guintptr
    gp.syscallpc = gp.sched.pc
    gp.syscallsp = gp.sched.sp
    gp.stktopsp = gp.sched.sp
    casgstatus(gp, GIDLE, GDEADEXTRA)
    gp.m = mp
    mp.curg = gp
    mp.isextra = true
    mp.is_extra_in_c = true
    mp.locked_int += 1
    mp.lockedg.set(gp)
    gp.lockedm.set(mp)
    gp.goid = sched.goidgen.add(1)
    if RACEENABLED_inner {
        gp.racectx = racegostart(abi::func_pcabi_internal(newextram) + sys::PC_QUANTUM)
    }
    allgadd(gp)
    sched.ngsys.add(1)
    add_extra_m(mp)
}

// dropm puts the current m back onto the extra list.
// 1. On systems without pthreads, like Windows
// dropm is called when a cgo callback has called needm but is now
// done with the callback and returning back into the non-Go thread.
// The main expense here is the call to signalstack to release the
// m's signal stack, and then the call to needm on the next callback
// from this thread. It is tempting to try to save the m for next time,
// which would eliminate both these costs, but there might not be
// a next time: the current thread (which Go does not control) might exit.
// If we saved the m for that thread, there would be an m leak each time
// such a thread exited. Instead, we acquire and release an m on each
// call. These should typically not be scheduling operations, just a few
// atomics, so the cost should be small.
// 2. On systems with pthreads
// dropm is called while a non-Go thread is exiting.
// We allocate a pthread per-thread variable using pthread_key_create,
// to register a thread-exit-time destructor.
// And store the g into a thread-specific value associated with the pthread key,
// when first return back to C.
// So that the destructor would invoke dropm while the non-Go thread is exiting.
// This is much faster since it avoids expensive signal-related syscalls.
// This may run without a P, so //go:nowritebarrierrec is required.
// This may run with a different stack than was recorded in g0 (there is no
// call to callbackUpdateSystemStack prior to dropm), so this must be
// //go:nosplit to avoid the stack bounds check.
//x:nowritebarrierrec
//x:nosplit
function dropm() {
    let mutable mp = getg_inner().m
    let mutable trace = TraceLocker {}
    if not mp.is_extra_in_sig {
        trace = trace_acquire()
    }
    casgstatus(mp.curg, GSYSCALL, GDEADEXTRA)
    mp.curg.preempt_stop = false
    sched.ngsys.add(1)
    dec_g_syscall_no_p(mp)
    if not mp.is_extra_in_sig {
        if trace.ok() {
            trace.go_destroy_syscall()
            trace_release(trace)
        }
    }
    mp.syscalltick -= 1
    mp.curg.trace.reset()
    if trace_enabled() or trace_shutting_down() {
        lock_inner(&sched.lock)
        trace_thread_destroy(mp)
        unlock_inner(&sched.lock)
    }
    mp.is_extra_in_sig = false
    let sigmask = mp.sigmask
    sigblock(false)
    unminit()
    setg(nil)
    let mutable g0 = mp.g0
    g0.stack.hi = 0
    g0.stack.lo = 0
    g0.stackguard0 = 0
    g0.stackguard1 = 0
    mp.g0_stack_accurate = false
    put_extra_m(mp)
    msigrestore(sigmask)
}

//x:linkname cgo_bind_m runtime.cgoBindM
// bindm store the g0 of the current m into a thread-specific value.
// We allocate a pthread per-thread variable using pthread_key_create,
// to register a thread-exit-time destructor.
// We are here setting the thread-specific value of the pthread key, to enable the destructor.
// So that the pthread_key_destructor would dropm while the C thread is exiting.
// And the saved g will be used in pthread_key_destructor,
// since the g stored in the TLS by Go might be cleared in some platforms,
// before the destructor invoked, so, we restore g by the stored g, before dropm.
// We store g0 instead of m, to make the assembly code simpler,
// since we need to restore g0 in runtime.cgocallback.
// On systems without pthreads, like Windows, bindm shouldn't be used.
// NOTE: this always runs without a P, so, nowritebarrierrec required.
//x:nosplit
//x:nowritebarrierrec
function cgo_bind_m() {
    if GOOS == "windows" or GOOS == "plan9" {
        fatal("bindm in unexpected GOOS")
    }
    let g = getg_inner()
    if g.m.g0 != g {
        fatal("the current g is not g0")
    }
    if cgo_bindm != nil {
        asmcgocall(cgo_bindm, g as unsafe::Pointer)
    }
}

// A helper function for EnsureDropM.
// getm should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - fortio.org/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname getm runtime.getm
function getm() -> uintptr {
    return getg_inner().m as unsafe::Pointer as uintptr
}

//x:linkname extra_m runtime.extraM
// Locking linked list of extra M's, via mp.schedlink. Must be accessed
// only via lockextra/unlockextra.
// Can't be atomic.Pointer`M_inner` because we use an invalid pointer as a
// "locked" sentinel value. M's on this list remain visible to the GC
// because their mp.curg is on allgs.
let mutable extra_m: atomic::Uintptr

//x:linkname extra_m_length runtime.extraMLength
// Number of M's in the extraM list.
let mutable extra_m_length: atomic::Uint32

//x:linkname extra_m_waiters runtime.extraMWaiters
// Number of waiters in lockextra.
let mutable extra_m_waiters: atomic::Uint32

// Number of extra M's in use by threads.
let mutable extra_m_in_use: atomic::Uint32

// lockextra locks the extra list and returns the list head.
// The caller must unlock the list by storing a new list head
// to extram. If nilokay is true, then lockextra will
// return a nil list head if that's what it finds. If nilokay is false,
// lockextra will keep waiting until the list head is no longer nil.
//x:nosplit
function lockextra(nilokay: boolean) -> &M_inner {
    const LOCKED = 1
    let mutable incr = false
    loop {
        let old = extra_m.load()
        if old == LOCKED {
            osyield_no_g()
            continue
        }
        if old == 0 and not nilokay {
            if not incr {
                extra_m_waiters.add(1)
                incr = true
            }
            usleep_no_g(1)
            continue
        }
        if extra_m.compare_and_swap(old, LOCKED) {
            return old as unsafe::Pointer as &M_inner
        }
        osyield_no_g()
        continue
    }
}

//x:nosplit
function unlockextra(mp: &M_inner, delta: int32) {
    extra_m_length.add(delta)
    extra_m.store(mp as unsafe::Pointer as uintptr)
}

//x:linkname get_extra_m runtime.getExtraM
// Return an M from the extra M list. Returns last == true if the list becomes
// empty because of this call.
// Spins waiting for an extra M, so caller must ensure that the list always
// contains or will soon contain at least one M.
//x:nosplit
function get_extra_m() -> (&M_inner, boolean) {
    let mutable mp: &M_inner = nil
    mp = lockextra(false)
    extra_m_in_use.add(1)
    unlockextra(mp.schedlink.ptr(), -1)
    return (mp, mp.schedlink.ptr() == nil)
}

//x:linkname put_extra_m runtime.putExtraM
// Returns an extra M back to the list. mp must be from getExtraM. Newly
// allocated M's should use addExtraM.
//x:nosplit
function put_extra_m(mp: &M_inner) {
    extra_m_in_use.add(-1)
    add_extra_m(mp)
}

//x:linkname add_extra_m runtime.addExtraM
// Adds a newly allocated M to the extra M list.
//x:nosplit
function add_extra_m(mutable mp: &M_inner) {
    let mnext = lockextra(true)
    mp.schedlink.set(mnext)
    unlockextra(mp, 1)
}

//x:linkname allocm_lock runtime.allocmLock
// allocm_lock is locked for read when creating new Ms in allocm and their
// addition to allm. Thus acquiring this lock for write blocks the
// creation of new Ms.
let mutable allocm_lock: Rwmutex

//x:linkname exec_lock runtime.execLock
// exec_lock serializes exec and clone to avoid bugs or unspecified
// behaviour around exec'ing while creating/destroying threads. See
// issue #19546.
let mutable exec_lock: Rwmutex

const FAILTHREADCREATE = "runtime: failed to create new OS thread\n"

const FAILALLOCATESTACK = "runtime: failed to allocate stack for the new OS thread\n"

//x:linkname newm_handoff runtime.newmHandoff
// newm_handoff contains a list of m structures that need new OS threads.
// This is used by newm in situations where newm itself can't safely
// start an OS thread.
let mutable newm_handoff: struct { lock: Mutex_inner, newm: Muintptr, waiting: boolean, wake: Note, have_template_thread: uint32 }

// Create a new m. It will start off with a call to fn, or else the scheduler.
// fn needs to be static and not a heap allocated closure.
// May run with m.p==nil, so write barriers are not allowed.
// id is optional pre-allocated m ID. Omit by passing -1.
//x:nowritebarrierrec
function newm(fn: () -> unit, pp: &P, id: int64) {
    acquirem_inner()
    let mutable mp = allocm(pp, fn, id)
    mp.nextp.set(pp)
    mp.sigmask = init_sigmask
    {
        let gp = getg_inner()
        if gp != nil and gp.m != nil and (gp.m.locked_ext != 0 or gp.m.incgo) and GOOS != "plan9" {
            lock_inner(&newm_handoff.lock)
            if newm_handoff.have_template_thread == 0 {
                throw("on a locked thread with no template thread")
            }
            mp.schedlink = newm_handoff.newm
            newm_handoff.newm.set(mp)
            if newm_handoff.waiting {
                newm_handoff.waiting = false
                notewakeup(&newm_handoff.wake)
            }
            unlock_inner(&newm_handoff.lock)
            releasem_inner(getg_inner().m)
            return
        }
    }
    newm1(mp)
    releasem_inner(getg_inner().m)
}

function newm1(mutable mp: &M_inner) {
    if iscgo and cgo_thread_start != nil {
        let mutable ts = Cgothreadstart {}
        ts.g.set(mp.g0)
        ts.tls = (&mp.tls[0]) as unsafe::Pointer as &uint64
        ts.fn = abi::func_pcabi0(mstart) as unsafe::Pointer
        if MSANENABLED {
            msanwrite((&ts) as unsafe::Pointer, unsafe::sizeof(ts))
        }
        if ASANENABLED {
            asanwrite((&ts) as unsafe::Pointer, unsafe::sizeof(ts))
        }
        exec_lock.rlock()
        asmcgocall(cgo_thread_start, (&ts) as unsafe::Pointer)
        exec_lock.runlock()
        return
    }
    exec_lock.rlock()
    newosproc(mp)
    exec_lock.runlock()
}

//x:linkname start_template_thread runtime.startTemplateThread
// start_template_thread starts the template thread if it is not already
// running.
// The calling thread must itself be in a known-good state.
function start_template_thread() {
    if GOARCH == "wasm" {
        return
    }
    let mp = acquirem_inner()
    if not atomic::cas(&newm_handoff.have_template_thread, 0, 1) {
        releasem_inner(mp)
        return
    }
    newm(template_thread, nil, -1)
    releasem_inner(mp)
}

//x:linkname template_thread runtime.templateThread
// template_thread is a thread in a known-good state that exists solely
// to start new threads in known-good states when the calling thread
// may not be in a good state.
// Many programs never need this, so templateThread is started lazily
// when we first enter a state that might lead to running on a thread
// in an unknown state.
// templateThread runs on an M without a P, so it must not have write
// barriers.
//x:nowritebarrierrec
function template_thread() {
    lock_inner(&sched.lock)
    sched.nmsys += 1
    checkdead()
    unlock_inner(&sched.lock)
    loop {
        lock_inner(&newm_handoff.lock)
        while newm_handoff.newm != 0 {
            let mutable newm = newm_handoff.newm.ptr()
            newm_handoff.newm = 0
            unlock_inner(&newm_handoff.lock)
            while newm != nil {
                let next = newm.schedlink.ptr()
                newm.schedlink = 0
                newm1(newm)
                newm = next
            }
            lock_inner(&newm_handoff.lock)
        }
        newm_handoff.waiting = true
        noteclear(&newm_handoff.wake)
        unlock_inner(&newm_handoff.lock)
        notesleep(&newm_handoff.wake)
    }
}

// Stops execution of the current m until new work is available.
// Returns with acquired P.
function stopm() {
    let mutable gp = getg_inner()
    if gp.m.locks != 0 {
        throw("stopm holding locks")
    }
    if gp.m.p != 0 {
        throw("stopm holding p")
    }
    if gp.m.spinning {
        throw("stopm spinning")
    }
    lock_inner(&sched.lock)
    mput(gp.m)
    unlock_inner(&sched.lock)
    m_park()
    acquirep(gp.m.nextp.ptr())
    gp.m.nextp = 0
}

function mspinning() {
    getg_inner().m.spinning = true
}

// Schedules some M to run the p (creates an M if necessary).
// If p==nil, tries to get an idle P, if no idle P's does nothing.
// May run with m.p==nil, so write barriers are not allowed.
// If spinning is set, the caller has incremented nmspinning and must provide a
// P. startm will set m.spinning in the newly started M.
// Callers passing a non-nil P must call from a non-preemptible context. See
// comment on acquirem below.
// Argument lockheld indicates whether the caller already acquired the
// scheduler lock. Callers holding the lock when making the call must pass
// true. The lock might be temporarily dropped, but will be reacquired before
// returning.
// Must not have write barriers because this may be called without a P.
//x:nowritebarrierrec
function startm(mutable pp: &P, spinning: boolean, lockheld: boolean) {
    let mp = acquirem_inner()
    if not lockheld {
        lock_inner(&sched.lock)
    }
    if pp == nil {
        if spinning {
            throw("startm: P required for spinning=true")
        }
        (pp, _) = pidleget(0)
        if pp == nil {
            if not lockheld {
                unlock_inner(&sched.lock)
            }
            releasem_inner(mp)
            return
        }
    }
    let mutable nmp = mget()
    if nmp == nil {
        let id = m_reserve_id()
        unlock_inner(&sched.lock)
        let mutable fn: () -> unit = nil
        if spinning {
            fn = mspinning
        }
        newm(fn, pp, id)
        if lockheld {
            lock_inner(&sched.lock)
        }
        releasem_inner(mp)
        return
    }
    if not lockheld {
        unlock_inner(&sched.lock)
    }
    if nmp.spinning {
        throw("startm: m is spinning")
    }
    if nmp.nextp != 0 {
        throw("startm: m has p")
    }
    if spinning and not runqempty(pp) {
        throw("startm: p has runnable gs")
    }
    nmp.spinning = spinning
    nmp.nextp.set(pp)
    notewakeup(&nmp.park)
    releasem_inner(mp)
}

// Hands off P from syscall or locked M.
// Always runs without a P, so write barriers are not allowed.
//x:nowritebarrierrec
function handoffp(mutable pp: &P) {
    if not runqempty(pp) or not sched.runq.empty() {
        startm(pp, false, false)
        return
    }
    if (trace_enabled() or trace_shutting_down()) and trace_reader_available() != nil {
        startm(pp, false, false)
        return
    }
    if gc_blacken_enabled != 0 and gc_should_schedule_worker(pp) {
        startm(pp, false, false)
        return
    }
    if sched.nmspinning.load() + sched.npidle.load() == 0 and sched.nmspinning.compare_and_swap(0, 1) {
        sched.needspinning.store(0)
        startm(pp, true, false)
        return
    }
    lock_inner(&sched.lock)
    if sched.gcwaiting.load() {
        pp.status = PGCSTOP
        pp.gc_stop_time = nanotime_inner()
        sched.stopwait -= 1
        if sched.stopwait == 0 {
            notewakeup(&sched.stopnote)
        }
        unlock_inner(&sched.lock)
        return
    }
    if pp.run_safe_point_fn != 0 and atomic::cas(&pp.run_safe_point_fn, 1, 0) {
        sched.safe_point_fn(pp)
        sched.safe_point_wait -= 1
        if sched.safe_point_wait == 0 {
            notewakeup(&sched.safe_point_note)
        }
    }
    if not sched.runq.empty() {
        unlock_inner(&sched.lock)
        startm(pp, false, false)
        return
    }
    if sched.npidle.load() == gomaxprocs_inner - 1 and sched.lastpoll.load() != 0 {
        unlock_inner(&sched.lock)
        startm(pp, false, false)
        return
    }
    let when_val = pp.timers.wake_time()
    pidleput(pp, 0)
    unlock_inner(&sched.lock)
    if when_val != 0 {
        wake_net_poller(when_val)
    }
}

// Tries to add one more P to execute G's.
// Called when a G is made runnable (newproc, ready).
// Must be called with a P.
// wakep should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname wakep runtime.wakep
function wakep() {
    if sched.nmspinning.load() != 0 or not sched.nmspinning.compare_and_swap(0, 1) {
        return
    }
    let mp = acquirem_inner()
    let mutable pp: &P = nil
    lock_inner(&sched.lock)
    (pp, _) = pidleget_spinning(0)
    if pp == nil {
        if sched.nmspinning.add(-1) < 0 {
            throw("wakep: negative nmspinning")
        }
        unlock_inner(&sched.lock)
        releasem_inner(mp)
        return
    }
    unlock_inner(&sched.lock)
    startm(pp, true, false)
    releasem_inner(mp)
}

// Stops execution of the current m that is locked to a g until the g is runnable again.
// Returns with acquired P.
function stoplockedm() {
    let mutable gp = getg_inner()
    if gp.m.lockedg == 0 or gp.m.lockedg.ptr().lockedm.ptr() != gp.m {
        throw("stoplockedm: inconsistent locking")
    }
    if gp.m.p != 0 {
        let pp = releasep()
        handoffp(pp)
    }
    incidlelocked(1)
    m_park()
    let status = readgstatus(gp.m.lockedg.ptr())
    if status & ~(GSCAN as uint32) != GRUNNABLE {
        print("runtime:stoplockedm: lockedg (atomicstatus=", status, ") is not Grunnable or Gscanrunnable\n")
        dumpgstatus(gp.m.lockedg.ptr())
        throw("stoplockedm: not runnable")
    }
    acquirep(gp.m.nextp.ptr())
    gp.m.nextp = 0
}

// Schedules the locked m to run the locked gp.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function startlockedm(gp: &G_inner) {
    let mutable mp = gp.lockedm.ptr()
    if mp == getg_inner().m {
        throw("startlockedm: locked to me")
    }
    if mp.nextp != 0 {
        throw("startlockedm: m has p")
    }
    incidlelocked(-1)
    let pp = releasep()
    mp.nextp.set(pp)
    notewakeup(&mp.park)
    stopm()
}

// Stops the current m for stopTheWorld.
// Returns when the world is restarted.
function gcstopm() {
    let mutable gp = getg_inner()
    if not sched.gcwaiting.load() {
        throw("gcstopm: not waiting for gc")
    }
    if gp.m.spinning {
        gp.m.spinning = false
        if sched.nmspinning.add(-1) < 0 {
            throw("gcstopm: negative nmspinning")
        }
    }
    let mutable pp = releasep()
    lock_inner(&sched.lock)
    pp.status = PGCSTOP
    pp.gc_stop_time = nanotime_inner()
    sched.stopwait -= 1
    if sched.stopwait == 0 {
        notewakeup(&sched.stopnote)
    }
    unlock_inner(&sched.lock)
    stopm()
}

// Schedules gp to run on the current M.
// If inheritTime is true, gp inherits the remaining time in the
// current time slice. Otherwise, it starts a new time slice.
// Never returns.
// Write barriers are allowed because this is called immediately after
// acquiring a P in several places.
//x:yeswritebarrierrec
function execute(mutable gp: &G_inner, inherit_time: boolean) {
    let mutable mp = getg_inner().m
    if goroutine_profile_inner.active {
        try_record_goroutine_profile(gp, nil, osyield)
    }
    mp.curg = gp
    gp.m = mp
    gp.sync_safe_point = false
    casgstatus(gp, GRUNNABLE, GRUNNING)
    gp.waitsince = 0
    gp.preempt = false
    gp.stackguard0 = gp.stack.lo + STACK_GUARD
    if not inherit_time {
        mp.p.ptr().schedtick += 1
    }
    if sys::dit_supported and debug.dataindependenttiming != 1 {
        if gp.dit_wanted and not mp.dit_enabled {
            sys::enable_dit()
            mp.dit_enabled = true
        } else if not gp.dit_wanted and mp.dit_enabled {
            sys::disable_dit()
            mp.dit_enabled = false
        }
    }
    let hz = sched.profilehz
    if mp.profilehz != hz {
        set_thread_cpu_profiler(hz)
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.go_start()
        trace_release(trace)
    }
    gogo(&gp.sched)
}

//x:linkname find_runnable runtime.findRunnable
// Finds a runnable task to execute.
// Tries to steal from other P's, get g from local or global queue, poll network.
// tryWakeP indicates that the returned task is not normal (GC worker, trace
// reader) so the caller should try to wake a P.
function find_runnable() -> (&G_inner, boolean, boolean) {
    let mutable gp: &G_inner = nil
    let mutable mp = getg_inner().m
    label 'top:
    mp.clear_allp_snapshot()
    let mutable pp = mp.p.ptr()
    if sched.gcwaiting.load() {
        gcstopm()
        jump 'top
    }
    if pp.run_safe_point_fn != 0 {
        run_safe_point_fn()
    }
    let (mutable now, mutable poll_until, _) = pp.timers.check(0, nil)
    if trace_enabled() or trace_shutting_down() {
        let gp = trace_reader()
        if gp != nil {
            let trace = trace_acquire()
            casgstatus(gp, GWAITING, GRUNNABLE)
            if trace.ok() {
                trace.go_unpark(gp, 0)
                trace_release(trace)
            }
            return (gp, false, true)
        }
    }
    if gc_blacken_enabled != 0 {
        let (gp, tnow) = gc_controller.find_runnable_gc_worker(pp, now)
        if gp != nil {
            return (gp, false, true)
        }
        now = tnow
    }
    if pp.schedtick % 61 == 0 and not sched.runq.empty() {
        lock_inner(&sched.lock)
        let gp = globrunqget()
        unlock_inner(&sched.lock)
        if gp != nil {
            return (gp, false, false)
        }
    }
    if fing_status.load() & (FING_WAIT | FING_WAKE) == FING_WAIT | FING_WAKE {
        {
            let gp = wakefing()
            if gp != nil {
                ready(gp, 0, true)
            }
        }
    }
    if gc_cleanups.needs_wake() {
        gc_cleanups.wake()
    }
    if *cgo_yield_inner != nil {
        asmcgocall(*cgo_yield_inner, nil)
    }
    {
        let (gp, inherit_time) = runqget(pp)
        if gp != nil {
            return (gp, inherit_time, false)
        }
    }
    if not sched.runq.empty() {
        lock_inner(&sched.lock)
        let (gp, mutable q) = globrunqgetbatch((pp.runq.length() as int32) / 2)
        unlock_inner(&sched.lock)
        if gp != nil {
            {
                runqputbatch(pp, &q)
                if not q.empty() {
                    throw("Couldn't put Gs into empty local runq")
                }
            }
            return (gp, false, false)
        }
    }
    if netpollinited() and netpoll_any_waiters() and sched.lastpoll.load() != 0 and sched.polling_net.swap(1) == 0 {
        let (mutable list, delta) = netpoll_inner(0)
        sched.polling_net.store(0)
        if not list.empty() {
            let gp = list.pop()
            injectglist(&list)
            netpoll_adjust_waiters(delta)
            let trace = trace_acquire()
            casgstatus(gp, GWAITING, GRUNNABLE)
            if trace.ok() {
                trace.go_unpark(gp, 0)
                trace_release(trace)
            }
            return (gp, false, false)
        }
    }
    if mp.spinning or 2 * sched.nmspinning.load() < gomaxprocs_inner - sched.npidle.load() {
        if not mp.spinning {
            mp.become_spinning()
        }
        let (gp, inherit_time, tnow, w, new_work) = steal_work(now)
        if gp != nil {
            return (gp, inherit_time, false)
        }
        if new_work {
            jump 'top
        }
        now = tnow
        if w != 0 and (poll_until == 0 or w < poll_until) {
            poll_until = w
        }
    }
    if gc_blacken_enabled != 0 and gc_should_schedule_worker(pp) and gc_controller.add_idle_mark_worker() {
        let node = gc_bg_mark_worker_pool.pop() as &GcBgMarkWorkerNode
        if node != nil {
            pp.gc_mark_worker_mode = GC_MARK_WORKER_IDLE_MODE
            let gp = node.gp.ptr()
            let trace = trace_acquire()
            casgstatus(gp, GWAITING, GRUNNABLE)
            if trace.ok() {
                trace.go_unpark(gp, 0)
                trace_release(trace)
            }
            return (gp, false, false)
        }
        gc_controller.remove_idle_mark_worker()
    }
    let (_re_1_0, other_ready) = before_idle(now, poll_until)
    gp = _re_1_0
    if gp != nil {
        let trace = trace_acquire()
        casgstatus(gp, GWAITING, GRUNNABLE)
        if trace.ok() {
            trace.go_unpark(gp, 0)
            trace_release(trace)
        }
        return (gp, false, false)
    }
    if other_ready {
        jump 'top
    }
    let allp_snapshot = mp.snapshot_allp()
    let idlep_mask_snapshot = idlep_mask
    let timerp_mask_snapshot = timerp_mask
    lock_inner(&sched.lock)
    if sched.gcwaiting.load() or pp.run_safe_point_fn != 0 {
        unlock_inner(&sched.lock)
        jump 'top
    }
    if not sched.runq.empty() {
        let (gp, mutable q) = globrunqgetbatch((pp.runq.length() as int32) / 2)
        unlock_inner(&sched.lock)
        if gp == nil {
            throw("global runq empty with non-zero runqsize")
        }
        {
            runqputbatch(pp, &q)
            if not q.empty() {
                throw("Couldn't put Gs into empty local runq")
            }
        }
        return (gp, false, false)
    }
    if not mp.spinning and sched.needspinning.load() == 1 {
        mp.become_spinning()
        unlock_inner(&sched.lock)
        jump 'top
    }
    if releasep() != pp {
        throw("findRunnable: wrong p")
    }
    now = pidleput(pp, now)
    unlock_inner(&sched.lock)
    let was_spinning = mp.spinning
    if mp.spinning {
        mp.spinning = false
        if sched.nmspinning.add(-1) < 0 {
            throw("findRunnable: negative nmspinning")
        }
        lock_inner(&sched.lock)
        if not sched.runq.empty() {
            let (pp, _) = pidleget_spinning(0)
            if pp != nil {
                let (gp, mutable q) = globrunqgetbatch((pp.runq.length() as int32) / 2)
                unlock_inner(&sched.lock)
                if gp == nil {
                    throw("global runq empty with non-zero runqsize")
                }
                {
                    runqputbatch(pp, &q)
                    if not q.empty() {
                        throw("Couldn't put Gs into empty local runq")
                    }
                }
                acquirep(pp)
                mp.become_spinning()
                return (gp, false, false)
            }
        }
        unlock_inner(&sched.lock)
        let mutable pp = check_runqs_no_p(allp_snapshot, idlep_mask_snapshot)
        if pp != nil {
            acquirep(pp)
            mp.become_spinning()
            jump 'top
        }
        let (_re_2_0, gp) = check_idle_gc_no_p()
        pp = _re_2_0
        if pp != nil {
            acquirep(pp)
            mp.become_spinning()
            pp.gc_mark_worker_mode = GC_MARK_WORKER_IDLE_MODE
            let trace = trace_acquire()
            casgstatus(gp, GWAITING, GRUNNABLE)
            if trace.ok() {
                trace.go_unpark(gp, 0)
                trace_release(trace)
            }
            return (gp, false, false)
        }
        poll_until = check_timers_no_p(allp_snapshot, timerp_mask_snapshot, poll_until)
    }
    if netpollinited() and (netpoll_any_waiters() or poll_until != 0) and sched.lastpoll.swap(0) != 0 {
        sched.poll_until.store(poll_until)
        if mp.p != 0 {
            throw("findRunnable: netpoll with p")
        }
        if mp.spinning {
            throw("findRunnable: netpoll with spinning")
        }
        let mutable delay = (-1) as int64
        if poll_until != 0 {
            if now == 0 {
                now = nanotime_inner()
            }
            delay = poll_until - now
            if delay < 0 {
                delay = 0
            }
        }
        if faketime != 0 {
            delay = 0
        }
        let (mutable list, delta) = netpoll_inner(delay)
        now = nanotime_inner()
        sched.poll_until.store(0)
        sched.lastpoll.store(now)
        if faketime != 0 and list.empty() {
            stopm()
            jump 'top
        }
        lock_inner(&sched.lock)
        let (pp, _) = pidleget(now)
        unlock_inner(&sched.lock)
        if pp == nil {
            injectglist(&list)
            netpoll_adjust_waiters(delta)
        } else {
            acquirep(pp)
            if not list.empty() {
                let gp = list.pop()
                injectglist(&list)
                netpoll_adjust_waiters(delta)
                let trace = trace_acquire()
                casgstatus(gp, GWAITING, GRUNNABLE)
                if trace.ok() {
                    trace.go_unpark(gp, 0)
                    trace_release(trace)
                }
                return (gp, false, false)
            }
            if was_spinning {
                mp.become_spinning()
            }
            jump 'top
        }
    } else if poll_until != 0 and netpollinited() {
        let poller_poll_until = sched.poll_until.load()
        if poller_poll_until == 0 or poller_poll_until > poll_until {
            netpoll_break_inner()
        }
    }
    stopm()
    jump 'top
}

//x:linkname poll_work runtime.pollWork
// poll_work reports whether there is non-background work this P could
// be doing. This is a fairly lightweight check to be used for
// background work loops, like idle GC. It checks a subset of the
// conditions checked by the actual scheduler.
function poll_work() -> boolean {
    if not sched.runq.empty() {
        return true
    }
    let p = getg_inner().m.p.ptr()
    if not runqempty(p) {
        return true
    }
    if netpollinited() and netpoll_any_waiters() and sched.lastpoll.load() != 0 {
        {
            let (mutable list, delta) = netpoll_inner(0)
            if not list.empty() {
                injectglist(&list)
                netpoll_adjust_waiters(delta)
                return true
            }
        }
    }
    return false
}

//x:linkname steal_work runtime.stealWork
// steal_work attempts to steal a runnable task or timer from any P.
// If newWork is true, new work may have been readied.
// If now is not 0 it is the current time. stealWork returns the passed time or
// the current time if now was passed as 0.
function steal_work(mutable now: int64) -> (&G_inner, boolean, int64, int64, boolean) {
    let mutable poll_until: int64 = 0
    let pp = getg_inner().m.p.ptr()
    let mutable ran_timer = false
    const STEAL_TRIES = 4
    {
        let mutable i = 0
        while i < STEAL_TRIES {
            let steal_timers_or_run_next_g = i == STEAL_TRIES - 1
            {
                let mutable enum_val = steal_order.start(cheaprand_inner())
                while not enum_val.done() {
                    if sched.gcwaiting.load() {
                        return (nil, false, now, poll_until, true)
                    }
                    let mutable p2 = allp[enum_val.position()]
                    if pp == p2 {
                        enum_val.next()
                        continue
                    }
                    if steal_timers_or_run_next_g and timerp_mask.read(enum_val.position()) {
                        let (tnow, w, ran) = p2.timers.check(now, nil)
                        now = tnow
                        if w != 0 and (poll_until == 0 or w < poll_until) {
                            poll_until = w
                        }
                        if ran {
                            {
                                let (gp, inherit_time) = runqget(pp)
                                if gp != nil {
                                    return (gp, inherit_time, now, poll_until, ran_timer)
                                }
                            }
                            ran_timer = true
                        }
                    }
                    if not idlep_mask.read(enum_val.position()) {
                        {
                            let gp = runqsteal(pp, p2, steal_timers_or_run_next_g)
                            if gp != nil {
                                return (gp, false, now, poll_until, ran_timer)
                            }
                        }
                    }
                    enum_val.next()
                }
            }
            i += 1
        }
    }
    return (nil, false, now, poll_until, ran_timer)
}

//x:linkname check_runqs_no_p runtime.checkRunqsNoP
// Check all Ps for a runnable G to steal.
// On entry we have no P. If a G is available to steal and a P is available,
// the P is returned which the caller should acquire and attempt to steal the
// work to.
function check_runqs_no_p(allp_snapshot: [&P], idlep_mask_snapshot: PMask) -> &P {
    for (id, p2) in allp_snapshot {
        if not idlep_mask_snapshot.read(id as uint32) and not runqempty(p2) {
            lock_inner(&sched.lock)
            let (pp, _) = pidleget_spinning(0)
            if pp == nil {
                unlock_inner(&sched.lock)
                return nil
            }
            unlock_inner(&sched.lock)
            return pp
        }
    }
    return nil
}

//x:linkname check_timers_no_p runtime.checkTimersNoP
// Check all Ps for a timer expiring sooner than pollUntil.
// Returns updated pollUntil value.
function check_timers_no_p(allp_snapshot: [&P], timerp_mask_snapshot: PMask, mutable poll_until: int64) -> int64 {
    for (id, p2) in allp_snapshot {
        if timerp_mask_snapshot.read(id as uint32) {
            let w = p2.timers.wake_time()
            if w != 0 and (poll_until == 0 or w < poll_until) {
                poll_until = w
            }
        }
    }
    return poll_until
}

//x:linkname check_idle_gc_no_p runtime.checkIdleGCNoP
// Check for idle-priority GC, without a P on entry.
// If some GC work, a P, and a worker G are all available, the P and G will be
// returned. The returned P has not been wired yet.
function check_idle_gc_no_p() -> (&P, &G_inner) {
    if atomic::load(&gc_blacken_enabled) == 0 or not gc_controller.need_idle_mark_worker() {
        return (nil, nil)
    }
    if not gc_should_schedule_worker(nil) {
        return (nil, nil)
    }
    lock_inner(&sched.lock)
    let (pp, now) = pidleget_spinning(0)
    if pp == nil {
        unlock_inner(&sched.lock)
        return (nil, nil)
    }
    if gc_blacken_enabled == 0 or not gc_controller.add_idle_mark_worker() {
        pidleput(pp, now)
        unlock_inner(&sched.lock)
        return (nil, nil)
    }
    let node = gc_bg_mark_worker_pool.pop() as &GcBgMarkWorkerNode
    if node == nil {
        pidleput(pp, now)
        unlock_inner(&sched.lock)
        gc_controller.remove_idle_mark_worker()
        return (nil, nil)
    }
    unlock_inner(&sched.lock)
    return (pp, node.gp.ptr())
}

//x:linkname wake_net_poller runtime.wakeNetPoller
// wake_net_poller wakes up the thread sleeping in the network poller if it isn't
// going to wake up before the when argument; or it wakes an idle P to service
// timers and the network poller if there isn't one already.
function wake_net_poller(when_val: int64) {
    if sched.lastpoll.load() == 0 {
        let poller_poll_until = sched.poll_until.load()
        if poller_poll_until == 0 or poller_poll_until > when_val {
            netpoll_break_inner()
        }
    } else {
        if GOOS != "plan9" {
            wakep()
        }
    }
}

function resetspinning() {
    let mutable gp = getg_inner()
    if not gp.m.spinning {
        throw("resetspinning: not a spinning m")
    }
    gp.m.spinning = false
    let nmspinning = sched.nmspinning.add(-1)
    if nmspinning < 0 {
        throw("findRunnable: negative nmspinning")
    }
    wakep()
}

// injectglist adds each runnable G on the list to some run queue,
// and clears glist. If there is no current P, they are added to the
// global queue, and up to npidle M's are started to run them.
// Otherwise, for each idle P, this adds a G to the global queue
// and starts an M. Any remaining G's are added to the current P's
// local run queue.
// This may temporarily acquire sched.lock.
// Can run concurrently with GC.
function injectglist(mutable glist: &GList) {
    if glist.empty() {
        return
    }
    let mutable tail: &G_inner = nil
    let trace = trace_acquire()
    {
        let mutable gp = glist.head.ptr()
        while gp != nil {
            tail = gp
            casgstatus(gp, GWAITING, GRUNNABLE)
            if trace.ok() {
                trace.go_unpark(gp, 0)
            }
            gp = gp.schedlink.ptr()
        }
    }
    if trace.ok() {
        trace_release(trace)
    }
    let mutable q = GQueue { head: glist.head, tail: tail.guintptr(), size: glist.size }
    *glist = GList {}
    let start_idle = function(mutable n: int32) {
        while n > 0 {
            let mp = acquirem_inner()
            lock_inner(&sched.lock)
            let (pp, _) = pidleget_spinning(0)
            if pp == nil {
                unlock_inner(&sched.lock)
                releasem_inner(mp)
                break
            }
            startm(pp, false, true)
            unlock_inner(&sched.lock)
            releasem_inner(mp)
            n -= 1
        }
    }
    let pp = getg_inner().m.p.ptr()
    if pp == nil {
        let n = q.size
        lock_inner(&sched.lock)
        globrunqputbatch(&q)
        unlock_inner(&sched.lock)
        start_idle(n)
        return
    }
    let mutable globq = GQueue {}
    let mutable npidle = sched.npidle.load()
    while npidle > 0 and not q.empty() {
        let g = q.pop()
        globq.push_back(g)
        npidle -= 1
    }
    if not globq.empty() {
        let n = globq.size
        lock_inner(&sched.lock)
        globrunqputbatch(&globq)
        unlock_inner(&sched.lock)
        start_idle(n)
    }
    {
        runqputbatch(pp, &q)
        if not q.empty() {
            lock_inner(&sched.lock)
            globrunqputbatch(&q)
            unlock_inner(&sched.lock)
        }
    }
    wakep()
}

// One round of scheduler: find a runnable task and execute it.
// Never returns.
function schedule() {
    let mutable mp = getg_inner().m
    if mp.locks != 0 {
        throw("schedule: holding locks")
    }
    if mp.lockedg != 0 {
        stoplockedm()
        execute(mp.lockedg.ptr(), false)
    }
    if mp.incgo {
        throw("schedule: in cgo")
    }
    label 'top:
    let mutable pp = mp.p.ptr()
    pp.preempt = false
    if mp.spinning and (pp.runnext != 0 or pp.runqhead != pp.runqtail) {
        throw("schedule: spinning with local work")
    }
    let (gp, inherit_time, try_wake_p) = find_runnable()
    pp = mp.p.ptr()
    mp.clear_allp_snapshot()
    gc_controller.release_next_gc_mark_worker(pp)
    if debug.dontfreezetheworld > 0 and freezing.load() {
        lock_inner(&deadlock)
        lock_inner(&deadlock)
    }
    if mp.spinning {
        resetspinning()
    }
    if sched.disable.user and not sched_enabled(gp) {
        lock_inner(&sched.lock)
        if sched_enabled(gp) {
            unlock_inner(&sched.lock)
        } else {
            sched.disable.runnable.push_back(gp)
            unlock_inner(&sched.lock)
            jump 'top
        }
    }
    if try_wake_p {
        wakep()
    }
    if gp.lockedm != 0 {
        startlockedm(gp)
        jump 'top
    }
    execute(gp, inherit_time)
}

// dropg removes the association between m and the current task m->curg (gp for short).
// Typically a caller sets gp's status away from Grunning and then
// immediately calls dropg to finish the job. The caller is also responsible
// for arranging that gp will be restarted using ready at an
// appropriate time. After calling dropg and arranging for gp to be
// readied later, the caller can do other work but eventually should
// call schedule to restart the scheduling of tasks on this m.
function dropg() {
    let mutable gp = getg_inner()
    set_m_no_wb(&gp.m.curg.m, nil)
    set_g_no_wb(&gp.m.curg, nil)
}

function parkunlock_c(gp: &G_inner, lock: unsafe::Pointer) -> boolean {
    unlock_inner(lock as &Mutex_inner)
    return true
}

// park continuation on g0.
function park_m(gp: &G_inner) {
    let mutable mp = getg_inner().m
    let trace = trace_acquire()
    let mutable bubble = gp.bubble
    if bubble != nil {
        bubble.inc_active()
    }
    if trace.ok() {
        trace.go_park(mp.wait_trace_block_reason, mp.wait_trace_skip)
    }
    casgstatus(gp, GRUNNING, GWAITING)
    if trace.ok() {
        trace_release(trace)
    }
    dropg()
    {
        let fn = mp.waitunlockf
        if fn != nil {
            let ok = fn(gp, mp.waitlock)
            mp.waitunlockf = nil
            mp.waitlock = nil
            if not ok {
                let trace = trace_acquire()
                casgstatus(gp, GWAITING, GRUNNABLE)
                if bubble != nil {
                    bubble.dec_active()
                }
                if trace.ok() {
                    trace.go_unpark(gp, 2)
                    trace_release(trace)
                }
                execute(gp, true)
            }
        }
    }
    if bubble != nil {
        bubble.dec_active()
    }
    schedule()
}

//x:linkname gosched_impl runtime.goschedImpl
function gosched_impl(gp: &G_inner, preempted: boolean) {
    let pp = gp.m.p.ptr()
    let trace = trace_acquire()
    let status = readgstatus(gp)
    if status & ~(GSCAN as uint32) != GRUNNING {
        dumpgstatus(gp)
        throw("bad g status")
    }
    if trace.ok() {
        if preempted {
            trace.go_preempt()
        } else {
            trace.go_sched()
        }
    }
    casgstatus(gp, GRUNNING, GRUNNABLE)
    if trace.ok() {
        trace_release(trace)
    }
    dropg()
    if preempted and sched.gcwaiting.load() {
        runqput(pp, gp, true)
    } else {
        lock_inner(&sched.lock)
        globrunqput(gp)
        unlock_inner(&sched.lock)
    }
    if main_started {
        wakep()
    }
    schedule()
}

// Gosched continuation on g0.
function gosched_m(gp: &G_inner) {
    gosched_impl(gp, false)
}

// goschedguarded is a forbidden-states-avoided version of gosched_m.
function goschedguarded_m(mutable gp: &G_inner) {
    if not can_preempt_m(gp.m) {
        gogo(&gp.sched)
    }
    gosched_impl(gp, false)
}

function gopreempt_m(gp: &G_inner) {
    gosched_impl(gp, true)
}

//x:linkname preempt_park runtime.preemptPark
// preempt_park parks gp and puts it in _Gpreempted.
//x:systemstack
function preempt_park(gp: &G_inner) {
    let status = readgstatus(gp)
    if status & ~(GSCAN as uint32) != GRUNNING {
        dumpgstatus(gp)
        throw("bad g status")
    }
    if gp.async_safe_point {
        let f = findfunc(gp.sched.pc)
        if not f.valid() {
            throw("preempt at unknown pc")
        }
        if f.func_field.flag & abi::FUNC_FLAG_SP_WRITE != 0 {
            println("runtime: unexpected SPWRITE function", funcname(f), "in async preempt")
            throw("preempt SPWRITE")
        }
    }
    cas_g_to_preempt_scan(gp, GRUNNING, GSCAN | GPREEMPTED)
    let trace = trace_acquire()
    if trace.ok() {
        trace.go_park(TRACE_BLOCK_PREEMPTED, 0)
    }
    dropg()
    casfrom_gscanstatus(gp, GSCAN | GPREEMPTED, GPREEMPTED)
    if trace.ok() {
        trace_release(trace)
    }
    schedule()
}

// goyield is like Gosched, but it:
// - emits a GoPreempt trace event instead of a GoSched trace event
// - puts the current G on the runq of the current P instead of the globrunq
// goyield should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname goyield runtime.goyield
function goyield() {
    check_timeouts()
    mcall(goyield_m)
}

function goyield_m(gp: &G_inner) {
    let trace = trace_acquire()
    let pp = gp.m.p.ptr()
    if trace.ok() {
        trace.go_preempt()
    }
    casgstatus(gp, GRUNNING, GRUNNABLE)
    if trace.ok() {
        trace_release(trace)
    }
    dropg()
    runqput(pp, gp, false)
    schedule()
}

// Finishes execution of the current task.
function goexit1() {
    if RACEENABLED_inner {
        {
            let mutable gp = getg_inner()
            if gp.bubble != nil {
                racereleasemergeg(gp, gp.bubble.raceaddr())
            }
        }
        racegoend()
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.go_end()
        trace_release(trace)
    }
    mcall(goexit0)
}

// goexit continuation on g0.
function goexit0(gp: &G_inner) {
    if goexperiment::RUNTIME_SECRET and gp.secret > 0 {
        memclr_no_heap_pointers_inner(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
    }
    gdestroy(gp)
    schedule()
}

function gdestroy(mutable gp: &G_inner) {
    let mutable mp = getg_inner().m
    let pp = mp.p.ptr()
    casgstatus(gp, GRUNNING, GDEAD)
    gc_controller.add_scannable_stack(pp, -((gp.stack.hi - gp.stack.lo) as int64))
    if is_system_goroutine(gp, false) {
        sched.ngsys.add(-1)
    }
    gp.m = nil
    let locked = gp.lockedm != 0
    gp.lockedm = 0
    mp.lockedg = 0
    gp.preempt_stop = false
    gp.paniconfault = false
    gp.defer = nil
    gp.panic = nil
    gp.writebuf = nil
    gp.waitreason = WAIT_REASON_ZERO
    gp.param = nil
    gp.labels = nil
    gp.timer = nil
    gp.bubble = nil
    gp.fips_only_bypass = false
    gp.secret = 0
    if gc_blacken_enabled != 0 and gp.gc_assist_bytes > 0 {
        let assist_work_per_byte = gc_controller.assist_work_per_byte.load()
        let scan_credit = (assist_work_per_byte * (gp.gc_assist_bytes as float)) as int64
        gc_controller.bg_scan_credit.add(scan_credit)
        gp.gc_assist_bytes = 0
    }
    dropg()
    if GOARCH == "wasm" {
        gfput(pp, gp)
        return
    }
    if locked and mp.locked_int != 0 {
        print("runtime: mp.lockedInt = ", mp.locked_int, "\n")
        if mp.isextra {
            throw("runtime.Goexit called in a thread that was not created by the Go runtime")
        }
        throw("exited a goroutine internally locked to the OS thread")
    }
    gfput(pp, gp)
    if locked {
        if GOOS != "plan9" {
            gogo(&mp.g0.sched)
        } else {
            mp.locked_ext = 0
        }
    }
}

// save updates getg().sched to refer to pc and sp so that a following
// gogo will restore pc and sp.
// save must not have write barriers because invoking a write barrier
// can clobber getg().sched.
//x:nosplit
//x:nowritebarrierrec
function save(pc: uintptr, sp: uintptr, bp: uintptr) {
    let mutable gp = getg_inner()
    if gp == gp.m.g0 or gp == gp.m.gsignal {
        throw("save on system g not allowed")
    }
    gp.sched.pc = pc
    gp.sched.sp = sp
    gp.sched.lr = 0
    gp.sched.bp = bp
    if gp.sched.ctxt != nil {
        badctxt()
    }
}

// The task g is about to enter a system call.
// Record that it's not using the cpu anymore.
// This is called only from the go syscall library and cgocall,
// not from the low-level system calls used by the runtime.
// Entersyscall cannot split the stack: the save must
// make g->sched refer to the caller's stack segment, because
// entersyscall is going to return immediately after.
// Nothing entersyscall calls can split the stack either.
// We cannot safely move the stack during an active call to syscall,
// because we do not know which of the uintptr arguments are
// really pointers (back into the stack).
// In practice, this means that we make the fast path run through
// entersyscall doing no-split things, and the slow path has to use systemstack
// to run bigger things on the system stack.
// reentersyscall is the entry point used by cgo callbacks, where explicitly
// saved SP and PC are restored. This is needed when exitsyscall will be called
// from a function further up in the call stack than the parent, as g->syscallsp
// must always point to a valid stack frame. entersyscall below is the normal
// entry point for syscalls, which obtains the SP and PC from the caller.
//x:nosplit
function reentersyscall(pc: uintptr, sp: uintptr, bp: uintptr) {
    let mutable gp = getg_inner()
    gp.m.locks += 1
    if goexperiment::RUNTIME_SECRET {
        erase_secrets_signal_stk()
    }
    gp.stackguard0 = STACK_PREEMPT
    gp.throwsplit = true
    gp.m.syscalltick = gp.m.p.ptr().syscalltick
    let pp = gp.m.p.ptr()
    if pp.run_safe_point_fn != 0 {
        systemstack(run_safe_point_fn)
    }
    gp.m.oldp.set(pp)
    save(pc, sp, bp)
    gp.syscallsp = sp
    gp.syscallpc = pc
    gp.syscallbp = bp
    if gp.syscallsp < gp.stack.lo or gp.stack.hi < gp.syscallsp {
        systemstack(function() {
            print("entersyscall inconsistent sp ", gp.syscallsp as Hex, " [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, "]\n")
            throw("entersyscall")
        })
    }
    if (gp.syscallbp != 0 and gp.syscallbp < gp.stack.lo) or gp.stack.hi < gp.syscallbp {
        systemstack(function() {
            print("entersyscall inconsistent bp ", gp.syscallbp as Hex, " [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, "]\n")
            throw("entersyscall")
        })
    }
    let trace = trace_acquire()
    if trace.ok() {
        systemstack(function() {
            trace.go_sys_call()
        })
        save(pc, sp, bp)
    }
    if sched.gcwaiting.load() {
        systemstack(function() {
            entersyscall_handle_gc_wait(trace)
        })
        save(pc, sp, bp)
    }
    if gp.bubble != nil or not gp.atomicstatus.compare_and_swap(GRUNNING, GSYSCALL) {
        casgstatus(gp, GRUNNING, GSYSCALL)
    }
    if STATIC_LOCK_RANKING {
        save(pc, sp, bp)
    }
    if trace.ok() {
        trace_release(trace)
    }
    if sched.sysmonwait.load() {
        systemstack(entersyscall_wake_sysmon)
        save(pc, sp, bp)
    }
    gp.m.locks -= 1
}

// DEBUG_EXTEND_GRUNNING_NO_P is a debug mode that extends the windows in which
// we're _Grunning without a P in order to try to shake out bugs with code
// assuming this state is impossible.
const DEBUG_EXTEND_GRUNNING_NO_P = false

// Standard syscall entry used by the go syscall library and normal cgo calls.
// This is exported via linkname to assembly in the syscall package and x/sys.
// Other packages should not be accessing entersyscall directly,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:nosplit
//x:linkname entersyscall_inner runtime.entersyscall
function entersyscall_inner() {
    let fp = getcallerfp()
    reentersyscall(sys::get_caller_pc(), sys::get_caller_sp(), fp)
}

//x:linkname entersyscall_wake_sysmon runtime.entersyscallWakeSysmon
function entersyscall_wake_sysmon() {
    lock_inner(&sched.lock)
    if sched.sysmonwait.load() {
        sched.sysmonwait.store(false)
        notewakeup(&sched.sysmonnote)
    }
    unlock_inner(&sched.lock)
}

//x:linkname entersyscall_handle_gc_wait runtime.entersyscallHandleGCWait
function entersyscall_handle_gc_wait(trace: TraceLocker) {
    let mutable gp = getg_inner()
    lock_inner(&sched.lock)
    if sched.stopwait > 0 {
        let mutable pp = gp.m.p.ptr()
        pp.m = 0
        gp.m.p = 0
        atomic::store(&pp.status, PGCSTOP)
        if trace.ok() {
            trace.proc_stop(pp)
        }
        add_g_syscall_no_p(gp.m)
        pp.gc_stop_time = nanotime_inner()
        pp.syscalltick += 1
        {
            sched.stopwait -= 1
            if sched.stopwait == 0 {
                notewakeup(&sched.stopnote)
            }
        }
    }
    unlock_inner(&sched.lock)
}

// entersyscallblock should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname entersyscallblock runtime.entersyscallblock
//x:nosplit
function entersyscallblock() {
    let mutable gp = getg_inner()
    gp.m.locks += 1
    gp.throwsplit = true
    gp.stackguard0 = STACK_PREEMPT
    gp.m.syscalltick = gp.m.p.ptr().syscalltick
    gp.m.p.ptr().syscalltick += 1
    add_g_syscall_no_p(gp.m)
    let pc = sys::get_caller_pc()
    let sp = sys::get_caller_sp()
    let bp = getcallerfp()
    save(pc, sp, bp)
    gp.syscallsp = gp.sched.sp
    gp.syscallpc = gp.sched.pc
    gp.syscallbp = gp.sched.bp
    if gp.syscallsp < gp.stack.lo or gp.stack.hi < gp.syscallsp {
        let sp1 = sp
        let sp2 = gp.sched.sp
        let sp3 = gp.syscallsp
        systemstack(function() {
            print("entersyscallblock inconsistent sp ", sp1 as Hex, " ", sp2 as Hex, " ", sp3 as Hex, " [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, "]\n")
            throw("entersyscallblock")
        })
    }
    let trace = trace_acquire()
    systemstack(function() {
        if trace.ok() {
            trace.go_sys_call()
        }
        handoffp(releasep())
    })
    if DEBUG_EXTEND_GRUNNING_NO_P {
        usleep_inner(10)
    }
    casgstatus(gp, GRUNNING, GSYSCALL)
    if gp.syscallsp < gp.stack.lo or gp.stack.hi < gp.syscallsp {
        systemstack(function() {
            print("entersyscallblock inconsistent sp ", sp as Hex, " ", gp.sched.sp as Hex, " ", gp.syscallsp as Hex, " [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, "]\n")
            throw("entersyscallblock")
        })
    }
    if (gp.syscallbp != 0 and gp.syscallbp < gp.stack.lo) or gp.stack.hi < gp.syscallbp {
        systemstack(function() {
            print("entersyscallblock inconsistent bp ", bp as Hex, " ", gp.sched.bp as Hex, " ", gp.syscallbp as Hex, " [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, "]\n")
            throw("entersyscallblock")
        })
    }
    if trace.ok() {
        systemstack(function() {
            trace_release(trace)
        })
    }
    save(sys::get_caller_pc(), sys::get_caller_sp(), getcallerfp())
    gp.m.locks -= 1
}

// The task g exited its system call.
// Arrange for it to run on a cpu again.
// This is called only from the go syscall library, not
// from the low-level system calls used by the runtime.
// Write barriers are not allowed because our P may have been stolen.
// This is exported via linkname to assembly in the syscall package.
// exitsyscall should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:nosplit
//x:nowritebarrierrec
//x:linkname exitsyscall_inner runtime.exitsyscall
function exitsyscall_inner() {
    let mutable gp = getg_inner()
    gp.m.locks += 1
    if sys::get_caller_sp() > gp.syscallsp {
        throw("exitsyscall: syscall frame is no longer valid")
    }
    gp.waitsince = 0
    if sched.stopwait == FREEZE_STOP_WAIT {
        systemstack(function() {
            lock_inner(&deadlock)
            lock_inner(&deadlock)
        })
    }
    if gp.bubble != nil or not gp.atomicstatus.compare_and_swap(GSYSCALL, GRUNNING) {
        casgstatus(gp, GSYSCALL, GRUNNING)
    }
    if DEBUG_EXTEND_GRUNNING_NO_P {
        usleep_inner(10)
    }
    let oldp = gp.m.oldp.ptr()
    gp.m.oldp.set(nil)
    let mutable pp = gp.m.p.ptr()
    if pp != nil {
        {
            let trace = trace_acquire()
            if trace.ok() {
                systemstack(function() {
                    if pp.syscalltick == gp.m.syscalltick {
                        trace.go_sys_exit(false)
                    } else {
                        trace.proc_steal(pp)
                        trace.proc_start()
                        trace.go_sys_exit(true)
                        trace.go_start()
                    }
                    trace_release(trace)
                })
            }
        }
    } else {
        systemstack(function() {
            {
                let pp = exitsyscall_try_get_p(oldp)
                if pp != nil {
                    acquirep_no_trace(pp)
                    {
                        let trace = trace_acquire()
                        if trace.ok() {
                            trace.proc_start()
                            trace.go_sys_exit(true)
                            trace.go_start()
                            trace_release(trace)
                        }
                    }
                }
            }
        })
        pp = gp.m.p.ptr()
    }
    if pp != nil {
        if goroutine_profile_inner.active {
            systemstack(function() {
                try_record_goroutine_profile_wb(gp)
            })
        }
        pp.syscalltick += 1
        gp.syscallsp = 0
        gp.m.locks -= 1
        if gp.preempt {
            gp.stackguard0 = STACK_PREEMPT
        } else {
            gp.stackguard0 = gp.stack.lo + STACK_GUARD
        }
        gp.throwsplit = false
        if sched.disable.user and not sched_enabled(gp) {
            gosched()
        }
        return
    }
    gp.m.locks -= 1
    mcall(exitsyscall_no_p)
    gp.syscallsp = 0
    gp.m.p.ptr().syscalltick += 1
    gp.throwsplit = false
}

//x:linkname exitsyscall_try_get_p runtime.exitsyscallTryGetP
// exitsyscall's attempt to try to get any P, if it's missing one.
// Returns true on success.
// Must execute on the systemstack because exitsyscall is nosplit.
//x:systemstack
function exitsyscall_try_get_p(oldp: &P) -> &P {
    if oldp != nil {
        {
            let (thread, ok) = set_block_on_exit_syscall(oldp)
            if ok {
                thread.take_p()
                dec_g_syscall_no_p(getg_inner().m)
                thread.resume()
                return oldp
            }
        }
    }
    if sched.pidle != 0 {
        lock_inner(&sched.lock)
        let (pp, _) = pidleget(0)
        if pp != nil and sched.sysmonwait.load() {
            sched.sysmonwait.store(false)
            notewakeup(&sched.sysmonnote)
        }
        unlock_inner(&sched.lock)
        if pp != nil {
            dec_g_syscall_no_p(getg_inner().m)
            return pp
        }
    }
    return nil
}

//x:linkname exitsyscall_no_p runtime.exitsyscallNoP
// exitsyscall slow path on g0.
// Failed to acquire P, enqueue gp as runnable.
// Called via mcall, so gp is the calling g from this M.
//x:nowritebarrierrec
function exitsyscall_no_p(gp: &G_inner) {
    trace_exiting_syscall()
    let trace = trace_acquire()
    casgstatus(gp, GRUNNING, GRUNNABLE)
    trace_exited_syscall()
    if trace.ok() {
        trace.go_sys_exit(true)
        trace_release(trace)
    }
    dec_g_syscall_no_p(getg_inner().m)
    dropg()
    lock_inner(&sched.lock)
    let mutable pp: &P = nil
    if sched_enabled(gp) {
        (pp, _) = pidleget(0)
    }
    let mutable locked: boolean = false
    if pp == nil {
        globrunqput(gp)
        locked = gp.lockedm != 0
    } else if sched.sysmonwait.load() {
        sched.sysmonwait.store(false)
        notewakeup(&sched.sysmonnote)
    }
    unlock_inner(&sched.lock)
    if pp != nil {
        acquirep(pp)
        execute(gp, false)
    }
    if locked {
        stoplockedm()
        execute(gp, false)
    }
    stopm()
    schedule()
}

//x:linkname add_g_syscall_no_p runtime.addGSyscallNoP
// add_g_syscall_no_p must be called when a task in a syscall loses its P.
// This function updates all relevant accounting.
// nosplit because it's called on the syscall paths.
//x:nosplit
function add_g_syscall_no_p(mp: &M_inner) {
    if not mp.is_extra_in_c {
        sched.n_gsyscall_no_p.add(1)
    }
}

//x:linkname dec_g_syscall_no_p runtime.decGSyscallNoP
// decGSsyscallNoP must be called whenever a task in a syscall without
// a P exits the system call. This function updates all relevant accounting.
// nosplit because it's called from dropm.
//x:nosplit
function dec_g_syscall_no_p(mp: &M_inner) {
    if not mp.is_extra_in_c {
        sched.n_gsyscall_no_p.add(-1)
    }
}

// Called from syscall package before fork.
// syscall_runtime_BeforeFork is for package syscall,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname syscall_runtime_before_fork syscall.runtime_BeforeFork
//x:nosplit
function syscall_runtime_before_fork() {
    let mutable gp = getg_inner().m.curg
    gp.m.locks += 1
    sigsave(&gp.m.sigmask)
    sigblock(false)
    gp.stackguard0 = STACK_FORK
}

// Called from syscall package after fork in parent.
// syscall_runtime_AfterFork is for package syscall,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname syscall_runtime_after_fork syscall.runtime_AfterFork
//x:nosplit
function syscall_runtime_after_fork() {
    let mutable gp = getg_inner().m.curg
    gp.stackguard0 = gp.stack.lo + STACK_GUARD
    msigrestore(gp.m.sigmask)
    gp.m.locks -= 1
}

//x:linkname in_forked_child runtime.inForkedChild
// in_forked_child is true while manipulating signals in the child process.
// This is used to avoid calling libc functions in case we are using vfork.
let mutable in_forked_child: boolean

// Called from syscall package after fork in child.
// It resets non-sigignored signals to the default handler, and
// restores the signal mask in preparation for the exec.
// Because this might be called during a vfork, and therefore may be
// temporarily sharing address space with the parent process, this must
// not change any global variables or calling into C code that may do so.
// syscall_runtime_AfterForkInChild is for package syscall,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname syscall_runtime_after_fork_in_child syscall.runtime_AfterForkInChild
//x:nosplit
//x:nowritebarrierrec
function syscall_runtime_after_fork_in_child() {
    in_forked_child = true
    clear_signal_handlers()
    msigrestore(getg_inner().m.sigmask)
    in_forked_child = false
}

//x:linkname pending_preempt_signals runtime.pendingPreemptSignals
// pending_preempt_signals is the number of preemption signals
// that have been sent but not received. This is only used on Darwin.
// For #41702.
let mutable pending_preempt_signals: atomic::Int32

// Called from syscall package before Exec.
//x:linkname syscall_runtime_before_exec syscall.runtime_BeforeExec
function syscall_runtime_before_exec() {
    exec_lock.lock()
    if GOOS == "darwin" or GOOS == "ios" {
        while pending_preempt_signals.load() > 0 {
            osyield()
        }
    }
}

// Called from syscall package after Exec.
//x:linkname syscall_runtime_after_exec syscall.runtime_AfterExec
function syscall_runtime_after_exec() {
    exec_lock.unlock()
}

// Allocate a new g, with a stack big enough for stacksize bytes.
function malg(mutable stacksize: int32) -> &G_inner {
    let mutable newg = &G_inner {}
    if stacksize >= 0 {
        stacksize = round2(STACK_SYSTEM + stacksize)
        systemstack(function() {
            newg.stack = stackalloc(stacksize as uint32)
            if VALGRINDENABLED {
                newg.valgrind_stack_id = valgrind_register_stack(newg.stack.lo as unsafe::Pointer, newg.stack.hi as unsafe::Pointer)
            }
        })
        newg.stackguard0 = newg.stack.lo + STACK_GUARD
        newg.stackguard1 = ~(0 as uintptr)
        *(newg.stack.lo as unsafe::Pointer as &uintptr) = 0
    }
    return newg
}

// Create a new g running fn.
// Put it on the queue of g's waiting to run.
// The compiler turns a go statement into a call to this.
function newproc(fn: &Funcval) {
    let gp = getg_inner()
    let pc = sys::get_caller_pc()
    systemstack(function() {
        let newg = newproc1(fn, gp, pc, false, WAIT_REASON_ZERO)
        let pp = getg_inner().m.p.ptr()
        runqput(pp, newg, true)
        if main_started {
            wakep()
        }
    })
}

// Create a new g in state _Grunnable (or _Gwaiting if parked is true), starting at fn.
// callerpc is the address of the go statement that created this. The caller is responsible
// for adding the new g to the scheduler. If parked is true, waitreason must be non-zero.
function newproc1(fn: &Funcval, callergp: &G_inner, callerpc: uintptr, parked: boolean, waitreason: WaitReason) -> &G_inner {
    if fn == nil {
        fatal("go of nil func value")
    }
    let mp = acquirem_inner()
    let mutable pp = mp.p.ptr()
    let mutable newg = gfget(pp)
    if newg == nil {
        newg = malg(STACK_MIN)
        casgstatus(newg, GIDLE, GDEAD)
        allgadd(newg)
    }
    if newg.stack.hi == 0 {
        throw("newproc1: newg missing stack")
    }
    if readgstatus(newg) != GDEAD {
        throw("newproc1: new g is not Gdead")
    }
    let mutable total_size = (4 * goarch::PTR_SIZE + sys::MIN_FRAME_SIZE) as uintptr
    total_size = align_up_inner(total_size, sys::STACK_ALIGN)
    let sp = newg.stack.hi - total_size
    if USES_LR {
        *(sp as unsafe::Pointer as &uintptr) = 0
        prep_go_exit_frame(sp)
    }
    if GOARCH == "arm64" {
        *((sp - goarch::PTR_SIZE) as unsafe::Pointer as &uintptr) = 0
    }
    memclr_no_heap_pointers_inner((&newg.sched) as unsafe::Pointer, unsafe::sizeof(newg.sched))
    newg.sched.sp = sp
    newg.stktopsp = sp
    newg.sched.pc = abi::func_pcabi0(goexit_inner) + sys::PC_QUANTUM
    newg.sched.g = newg as unsafe::Pointer as Guintptr
    gostartcallfn(&newg.sched, fn)
    newg.parent_goid = callergp.goid
    newg.gopc = callerpc
    newg.ancestors = save_ancestors(callergp)
    newg.startpc = fn.fn
    newg.running_cleanups.store(false)
    if is_system_goroutine(newg, false) {
        sched.ngsys.add(1)
    } else {
        newg.bubble = callergp.bubble
        if mp.curg != nil {
            newg.labels = mp.curg.labels
        }
        if goroutine_profile_inner.active {
            newg.goroutine_profiled.store(GOROUTINE_PROFILE_SATISFIED)
        }
    }
    newg.tracking_seq = cheaprand_inner() as uint8
    if newg.tracking_seq % G_TRACKING_PERIOD_inner == 0 {
        newg.tracking = true
    }
    gc_controller.add_scannable_stack(pp, (newg.stack.hi - newg.stack.lo) as int64)
    let trace = trace_acquire()
    let mutable status: uint32 = GRUNNABLE
    if parked {
        status = GWAITING
        newg.waitreason = waitreason
    }
    if pp.goidcache == pp.goidcacheend {
        pp.goidcache = sched.goidgen.add(GOID_CACHE_BATCH)
        pp.goidcache -= GOID_CACHE_BATCH - 1
        pp.goidcacheend = pp.goidcache + GOID_CACHE_BATCH
    }
    newg.goid = pp.goidcache
    casgstatus(newg, GDEAD, status)
    pp.goidcache += 1
    newg.trace.reset()
    if trace.ok() {
        trace.go_create(newg, newg.startpc, parked)
        trace_release(trace)
    }
    newg.fips_only_bypass = callergp.fips_only_bypass
    newg.dit_wanted = callergp.dit_wanted
    if goexperiment::RUNTIME_SECRET and callergp.secret > 0 {
        newg.secret = 1
    }
    if RACEENABLED_inner {
        newg.racectx = racegostart(callerpc)
        newg.raceignore = 0
        if newg.labels != nil {
            racereleasemergeg(newg, (&label_sync) as unsafe::Pointer)
        }
    }
    pp.goroutines_created += 1
    releasem_inner(mp)
    return newg
}

//x:linkname save_ancestors runtime.saveAncestors
// save_ancestors copies previous ancestors of the given caller g and
// includes info for the current caller into a new set of tracebacks for
// a g being created.
function save_ancestors(callergp: &G_inner) -> &[AncestorInfo] {
    if debug.tracebackancestors <= 0 or callergp.goid == 0 {
        return nil
    }
    let mutable caller_ancestors: [AncestorInfo] = nil
    if callergp.ancestors != nil {
        caller_ancestors = *callergp.ancestors
    }
    let mutable n = (caller_ancestors.length() as int32) + 1
    if n > debug.tracebackancestors {
        n = debug.tracebackancestors
    }
    let mutable ancestors = ([AncestorInfo])::with_length(n)
    ancestors[1..].copy_from(caller_ancestors)
    let pcs: [uintptr; TRACEBACK_INNER_FRAMES_inner] = ([uintptr; 50])::zero()
    let npcs = gcallers(callergp, 0, pcs[..])
    let ipcs = ([uintptr])::with_length(npcs)
    ipcs.copy_from(pcs[..])
    ancestors[0] = AncestorInfo { pcs: ipcs, goid: callergp.goid, gopc: callergp.gopc }
    let mutable ancestorsp = &([AncestorInfo])::zero()
    *ancestorsp = ancestors
    return ancestorsp
}

// Put on gfree list.
// If local list is too long, transfer a batch to the global list.
function gfput(mutable pp: &P, mutable gp: &G_inner) {
    if readgstatus(gp) != GDEAD {
        throw("gfput: bad status (not Gdead)")
    }
    let stksize = gp.stack.hi - gp.stack.lo
    if stksize != starting_stack_size as uintptr {
        stackfree(gp.stack)
        gp.stack.lo = 0
        gp.stack.hi = 0
        gp.stackguard0 = 0
        if VALGRINDENABLED {
            valgrind_deregister_stack(gp.valgrind_stack_id)
            gp.valgrind_stack_id = 0
        }
    }
    pp.g_free.push(gp)
    if pp.g_free.size >= 64 {
        let mutable stack_q = GQueue {}
        let mutable no_stack_q = GQueue {}
        while pp.g_free.size >= 32 {
            let gp = pp.g_free.pop()
            if gp.stack.lo == 0 {
                no_stack_q.push(gp)
            } else {
                stack_q.push(gp)
            }
        }
        lock_inner(&sched.g_free.lock)
        sched.g_free.no_stack.push_all(no_stack_q)
        sched.g_free.stack.push_all(stack_q)
        unlock_inner(&sched.g_free.lock)
    }
}

// Get from gfree list.
// If local list is empty, grab a batch from global list.
function gfget(mutable pp: &P) -> &G_inner {
    label 'retry:
    if pp.g_free.empty() and (not sched.g_free.stack.empty() or not sched.g_free.no_stack.empty()) {
        lock_inner(&sched.g_free.lock)
        while pp.g_free.size < 32 {
            let mutable gp = sched.g_free.stack.pop()
            if gp == nil {
                gp = sched.g_free.no_stack.pop()
                if gp == nil {
                    break
                }
            }
            pp.g_free.push(gp)
        }
        unlock_inner(&sched.g_free.lock)
        jump 'retry
    }
    let mutable gp = pp.g_free.pop()
    if gp == nil {
        return nil
    }
    if gp.stack.lo != 0 and gp.stack.hi - gp.stack.lo != starting_stack_size as uintptr {
        systemstack(function() {
            stackfree(gp.stack)
            gp.stack.lo = 0
            gp.stack.hi = 0
            gp.stackguard0 = 0
            if VALGRINDENABLED {
                valgrind_deregister_stack(gp.valgrind_stack_id)
                gp.valgrind_stack_id = 0
            }
        })
    }
    if gp.stack.lo == 0 {
        systemstack(function() {
            gp.stack = stackalloc(starting_stack_size)
            if VALGRINDENABLED {
                gp.valgrind_stack_id = valgrind_register_stack(gp.stack.lo as unsafe::Pointer, gp.stack.hi as unsafe::Pointer)
            }
        })
        gp.stackguard0 = gp.stack.lo + STACK_GUARD
    } else {
        if RACEENABLED_inner {
            racemalloc(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
        }
        if MSANENABLED {
            msanmalloc(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
        }
        if ASANENABLED {
            asanunpoison(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
        }
    }
    return gp
}

// Purge all cached G's from gfree list to the global list.
function gfpurge(mutable pp: &P) {
    let mutable stack_q = GQueue {}
    let mutable no_stack_q = GQueue {}
    while not pp.g_free.empty() {
        let gp = pp.g_free.pop()
        if gp.stack.lo == 0 {
            no_stack_q.push(gp)
        } else {
            stack_q.push(gp)
        }
    }
    lock_inner(&sched.g_free.lock)
    sched.g_free.no_stack.push_all(no_stack_q)
    sched.g_free.stack.push_all(stack_q)
    unlock_inner(&sched.g_free.lock)
}

//x:linkname breakpoint runtime.Breakpoint
// breakpoint executes a breakpoint trap.
export function breakpoint() {
    breakpoint_inner()
}

//x:linkname dolock_os_thread runtime.dolockOSThread
// dolock_os_thread is called by LockOSThread and lockOSThread below
// after they modify m.locked. Do not allow preemption during this call,
// or else the m might be different in this function than in the caller.
//x:nosplit
function dolock_os_thread() {
    if GOARCH == "wasm" {
        return
    }
    let mutable gp = getg_inner()
    gp.m.lockedg.set(gp)
    gp.lockedm.set(gp.m)
}

//x:linkname lock_os_thread runtime.LockOSThread
// lock_os_thread wires the calling task to its current operating system thread.
// The calling task will always execute in that thread,
// and no other task will execute in it,
// until the calling task has made as many calls to
// `unlock_os_thread` as to LockOSThread.
// If the calling task exits without unlocking the thread,
// the thread will be terminated.
// All init functions are run on the startup thread. Calling LockOSThread
// from an init function will cause the main function to be invoked on
// that thread.
// A task should call LockOSThread before calling OS services or
// non-Go library functions that depend on per-thread state.
//x:nosplit
export function lock_os_thread() {
    if atomic::load(&newm_handoff.have_template_thread) == 0 and GOOS != "plan9" {
        start_template_thread()
    }
    let mutable gp = getg_inner()
    gp.m.locked_ext += 1
    if gp.m.locked_ext == 0 {
        gp.m.locked_ext -= 1
        panic("LockOSThread nesting overflow")
    }
    dolock_os_thread()
}

//x:linkname lock_os_thread_inner runtime.lockOSThread
//x:nosplit
function lock_os_thread_inner() {
    getg_inner().m.locked_int += 1
    dolock_os_thread()
}

//x:linkname dounlock_os_thread runtime.dounlockOSThread
// dounlock_os_thread is called by UnlockOSThread and unlockOSThread below
// after they update m->locked. Do not allow preemption during this call,
// or else the m might be in different in this function than in the caller.
//x:nosplit
function dounlock_os_thread() {
    if GOARCH == "wasm" {
        return
    }
    let mutable gp = getg_inner()
    if gp.m.locked_int != 0 or gp.m.locked_ext != 0 {
        return
    }
    gp.m.lockedg = 0
    gp.lockedm = 0
}

//x:linkname unlock_os_thread runtime.UnlockOSThread
// unlock_os_thread undoes an earlier call to LockOSThread.
// If this drops the number of active LockOSThread calls on the
// calling task to zero, it unwires the calling task from
// its fixed operating system thread.
// If there are no active LockOSThread calls, this is a no-op.
// Before calling UnlockOSThread, the caller must ensure that the OS
// thread is suitable for running other tasks. If the caller made
// any permanent changes to the state of the thread that would affect
// other tasks, it should not call this function and thus leave
// the task locked to the OS thread until the task (and
// hence the thread) exits.
//x:nosplit
export function unlock_os_thread() {
    let mutable gp = getg_inner()
    if gp.m.locked_ext == 0 {
        return
    }
    gp.m.locked_ext -= 1
    dounlock_os_thread()
}

//x:linkname unlock_os_thread_inner runtime.unlockOSThread
//x:nosplit
function unlock_os_thread_inner() {
    let mutable gp = getg_inner()
    if gp.m.locked_int == 0 {
        systemstack(badunlockosthread)
    }
    gp.m.locked_int -= 1
    dounlock_os_thread()
}

function badunlockosthread() {
    throw("runtime: internal error: misuse of lockOSThread/unlockOSThread")
}

function gcount(include_sys: boolean) -> int32 {
    let mutable n = (atomic::loaduintptr(&allglen) as int32) - sched.g_free.stack.size - sched.g_free.no_stack.size
    if not include_sys {
        n -= sched.ngsys.load()
    }
    for pp in allp {
        n -= pp.g_free.size
    }
    if n < 1 {
        n = 1
    }
    return n
}

// goroutineleakcount returns the number of leaked tasks last reported by
// the runtime.
//x:linkname goroutineleakcount runtime/pprof.runtime_goroutineleakcount
function goroutineleakcount() -> integer {
    return work.goroutine_leak.count
}

function mcount() -> int32 {
    return (sched.mnext - sched.nmfreed) as int32
}

let mutable prof: struct { signal_lock: atomic::Uint32, hz: atomic::Int32 }

//x:linkname system runtime._System
function system() {
    system()
}

//x:linkname external_code runtime._ExternalCode
function external_code() {
    external_code()
}

//x:linkname lost_external_code runtime._LostExternalCode
function lost_external_code() {
    lost_external_code()
}

//x:linkname gc_inner runtime._GC
function gc_inner() {
    gc_inner()
}

//x:linkname lost_sigprof_during_atomic64 runtime._LostSIGPROFDuringAtomic64
function lost_sigprof_during_atomic64() {
    lost_sigprof_during_atomic64()
}

//x:linkname lost_contended_runtime_lock runtime._LostContendedRuntimeLock
function lost_contended_runtime_lock() {
    lost_contended_runtime_lock()
}

//x:linkname vdso runtime._VDSO
function vdso() {
    vdso()
}

// Called if we receive a SIGPROF signal.
// Called by the signal handler, may run during STW.
//x:nowritebarrierrec
function sigprof(mutable pc: uintptr, sp: uintptr, lr: uintptr, mutable gp: &G_inner, mutable mp: &M_inner) {
    if prof.hz.load() == 0 {
        return
    }
    if mp != nil and mp.profilehz == 0 {
        return
    }
    if GOARCH == "mips" or GOARCH == "mipsle" or GOARCH == "arm" {
        {
            let f = findfunc(pc)
            if f.valid() {
                if stringslite::has_prefix(funcname(f), "internal/runtime/atomic") {
                    cpuprof.lost_atomic += 1
                    return
                }
            }
        }
        if GOARCH == "arm" and goarm < 7 and GOOS == "linux" and pc & 0xffff0000 == 0xffff0000 {
            cpuprof.lost_atomic += 1
            return
        }
    }
    getg_inner().m.mallocing += 1
    let mutable u = Unwinder {}
    let mutable stk: [uintptr; MAX_CPU_PROF_STACK] = ([uintptr; 64])::zero()
    let mutable n = 0
    if mp.ncgo > 0 and mp.curg != nil and mp.curg.syscallpc != 0 and mp.curg.syscallsp != 0 {
        let mutable cgo_off = 0
        if mp.cgo_callers_use.load() == 0 and mp.cgo_callers != nil and mp.cgo_callers[0] != 0 {
            while cgo_off < mp.cgo_callers.length() and mp.cgo_callers[cgo_off] != 0 {
                cgo_off += 1
            }
            n += stk[..].copy_from(mp.cgo_callers[..<cgo_off])
            mp.cgo_callers[0] = 0
        }
        u.init_at(mp.curg.syscallpc, mp.curg.syscallsp, 0, mp.curg, UNWIND_SILENT_ERRORS)
    } else if uses_libcall() and mp.libcallg != 0 and mp.libcallpc != 0 and mp.libcallsp != 0 {
        u.init_at(mp.libcallpc, mp.libcallsp, 0, mp.libcallg.ptr(), UNWIND_SILENT_ERRORS)
    } else if mp != nil and mp.vdso_sp != 0 {
        u.init_at(mp.vdso_pc, mp.vdso_sp, 0, gp, UNWIND_SILENT_ERRORS | UNWIND_JUMP_STACK)
    } else {
        u.init_at(pc, sp, lr, gp, UNWIND_SILENT_ERRORS | UNWIND_TRAP | UNWIND_JUMP_STACK)
    }
    n += traceback_p_cs(&u, 0, stk[n..])
    if n <= 0 {
        n = 2
        if in_vdso_page(pc) {
            pc = abi::func_pcabi_internal(vdso) + sys::PC_QUANTUM
        } else if pc > firstmoduledata.etext {
            pc = abi::func_pcabi_internal(external_code) + sys::PC_QUANTUM
        }
        stk[0] = pc
        if mp.preemptoff != "" {
            stk[1] = abi::func_pcabi_internal(gc_inner) + sys::PC_QUANTUM
        } else {
            stk[1] = abi::func_pcabi_internal(system) + sys::PC_QUANTUM
        }
    }
    if prof.hz.load() != 0 {
        let mutable tag_ptr: &unsafe::Pointer = nil
        if gp != nil and gp.m != nil and gp.m.curg != nil {
            tag_ptr = &gp.m.curg.labels
        }
        cpuprof.add(tag_ptr, stk[..<n])
        let mutable gprof = gp
        let mutable mp: &M_inner = nil
        let mutable pp: &P = nil
        if gp != nil and gp.m != nil {
            if gp.m.curg != nil {
                gprof = gp.m.curg
            }
            mp = gp.m
            pp = gp.m.p.ptr()
        }
        trace_cpu_sample(gprof, mp, pp, stk[..<n])
    }
    getg_inner().m.mallocing -= 1
}

// setcpuprofilerate sets the CPU profiling rate to hz times per second.
// If hz <= 0, setcpuprofilerate turns off CPU profiling.
function setcpuprofilerate(mutable hz: int32) {
    if hz < 0 {
        hz = 0
    }
    let mutable gp = getg_inner()
    gp.m.locks += 1
    set_thread_cpu_profiler(0)
    while not prof.signal_lock.compare_and_swap(0, 1) {
        osyield()
    }
    if prof.hz.load() != hz {
        set_process_cpu_profiler(hz)
        prof.hz.store(hz)
    }
    prof.signal_lock.store(0)
    lock_inner(&sched.lock)
    sched.profilehz = hz
    unlock_inner(&sched.lock)
    if hz != 0 {
        set_thread_cpu_profiler(hz)
    }
    gp.m.locks -= 1
}

// P.init initializes pp, which may be a freshly allocated p or a
// previously destroyed p, and transitions it to status _Pgcstop.
function (mutable pp: &P).init(id: int32) {
    pp.id = id
    pp.gcw.id = id
    pp.status = PGCSTOP
    pp.sudogcache = pp.sudogbuf[..<0]
    pp.deferpool = pp.deferpoolbuf[..<0]
    pp.wb_buf.reset()
    if pp.mcache == nil {
        if id == 0 {
            if mcache0 == nil {
                throw("missing mcache?")
            }
            pp.mcache = mcache0
        } else {
            pp.mcache = allocmcache()
        }
    }
    if RACEENABLED_inner and pp.raceprocctx == 0 {
        if id == 0 {
            pp.raceprocctx = raceprocctx0
            raceprocctx0 = 0
        } else {
            pp.raceprocctx = raceproccreate()
        }
    }
    lock_init(&pp.timers.mu, LOCK_RANK_TIMERS)
    timerp_mask.set(id)
    idlep_mask.clear(id)
}

// P.destroy releases all of the resources associated with pp and
// transitions it to status _Pdead.
// sched.lock must be held and the world must be stopped.
function (mutable pp: &P).destroy() {
    assert_lock_held(&sched.lock)
    assert_world_stopped()
    while pp.runqhead != pp.runqtail {
        pp.runqtail -= 1
        let gp = pp.runq[pp.runqtail % (pp.runq.length() as uint32)].ptr()
        globrunqputhead(gp)
    }
    if pp.runnext != 0 {
        globrunqputhead(pp.runnext.ptr())
        pp.runnext = 0
    }
    getg_inner().m.p.ptr().timers.take(&pp.timers)
    {
        let phase = gcphase
        if phase != G_COFF {
            println("runtime: p id", pp.id, "destroyed during GC phase", phase)
            throw("P destroyed while GC is running")
        }
    }
    pp.gcw.spanq.destroy()
    pp.sudogbuf[..].clear()
    pp.sudogcache = pp.sudogbuf[..<0]
    pp.pinner_cache = nil
    pp.deferpoolbuf[..].clear()
    pp.deferpool = pp.deferpoolbuf[..<0]
    systemstack(function() {
        {
            let mutable i = 0
            while i < pp.mspancache.len {
                mheap_.spanalloc.free(pp.mspancache.buf[i] as unsafe::Pointer)
                i += 1
            }
        }
        pp.mspancache.len = 0
        lock_inner(&mheap_.lock)
        pp.pcache.flush_inner(&mheap_.pages)
        unlock_inner(&mheap_.lock)
    })
    freemcache(pp.mcache)
    pp.mcache = nil
    gfpurge(pp)
    if RACEENABLED_inner {
        if pp.timers.race_ctx != 0 {
            let mutable mp = getg_inner().m
            let phold = mp.p.ptr()
            mp.p.set(pp)
            racectxend(pp.timers.race_ctx)
            pp.timers.race_ctx = 0
            mp.p.set(phold)
        }
        raceprocdestroy(pp.raceprocctx)
        pp.raceprocctx = 0
    }
    pp.gc_assist_time = 0
    gc_cleanups.queued += pp.cleanups_queued
    pp.cleanups_queued = 0
    sched.goroutines_created.add(pp.goroutines_created as int64)
    pp.goroutines_created = 0
    pp.x_regs.free()
    pp.status = PDEAD
}

// Change number of processors.
// sched.lock must be held, and the world must be stopped.
// gcworkbufs must not be being modified by either the GC or the write barrier
// code, so the GC must not be running if the number of Ps actually changes.
// Returns list of Ps with local work, they need to be scheduled by the caller.
function procresize(nprocs: int32) -> &P {
    assert_lock_held(&sched.lock)
    assert_world_stopped()
    let old = gomaxprocs_inner
    if old < 0 or nprocs <= 0 {
        throw("procresize: invalid arg")
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.gomaxprocs(nprocs)
        trace_release(trace)
    }
    let now = nanotime_inner()
    if sched.procresizetime != 0 {
        sched.totaltime += (old as int64) * (now - sched.procresizetime)
    }
    sched.procresizetime = now
    if nprocs > allp.length() as int32 {
        lock_inner(&allp_lock)
        if nprocs <= allp.capacity() as int32 {
            allp = allp[..<nprocs]
        } else {
            let nallp = ([&P])::with_length(nprocs)
            nallp.copy_from(allp[..<allp.capacity()])
            allp = nallp
        }
        idlep_mask = idlep_mask.resize(nprocs)
        timerp_mask = timerp_mask.resize(nprocs)
        work.spanq_mask = work.spanq_mask.resize(nprocs)
        unlock_inner(&allp_lock)
    }
    {
        let mutable i = old
        while i < nprocs {
            let mutable pp = allp[i]
            if pp == nil {
                pp = &P {}
            }
            pp.init(i)
            atomicstorep((&allp[i]) as unsafe::Pointer, pp as unsafe::Pointer)
            i += 1
        }
    }
    let mutable gp = getg_inner()
    if gp.m.p != 0 and gp.m.p.ptr().id < nprocs {
        gp.m.p.ptr().status = PRUNNING
        gp.m.p.ptr().mcache.prepare_for_sweep()
    } else {
        if gp.m.p != 0 {
            let trace = trace_acquire()
            if trace.ok() {
                trace.go_sched()
                trace.proc_stop(gp.m.p.ptr())
                trace_release(trace)
            }
            gp.m.p.ptr().m = 0
        }
        gp.m.p = 0
        let mutable pp = allp[0]
        pp.m = 0
        pp.status = PIDLE
        acquirep(pp)
        let trace = trace_acquire()
        if trace.ok() {
            trace.go_start()
            trace_release(trace)
        }
    }
    mcache0 = nil
    {
        let mutable i = nprocs
        while i < old {
            let mutable pp = allp[i]
            pp.destroy()
            i += 1
        }
    }
    if allp.length() as int32 != nprocs {
        lock_inner(&allp_lock)
        allp = allp[..<nprocs]
        idlep_mask = idlep_mask.resize(nprocs)
        timerp_mask = timerp_mask.resize(nprocs)
        work.spanq_mask = work.spanq_mask.resize(nprocs)
        unlock_inner(&allp_lock)
    }
    let mutable runnable_ps: &P = nil
    let mutable runnable_ps_need_m: &P = nil
    let mutable idle_ps: &P = nil
    {
        let mutable i = nprocs - 1
        while i >= 0 {
            let mutable pp = allp[i]
            if gp.m.p.ptr() == pp {
                i -= 1
                continue
            }
            pp.status = PIDLE
            if runqempty(pp) {
                pp.link.set(idle_ps)
                idle_ps = pp
                i -= 1
                continue
            }
            let mutable mp: &M_inner = nil
            {
                let oldm = pp.oldm.get()
                if oldm != nil {
                    mp = mget_specific(oldm)
                }
            }
            if mp == nil {
                pp.link.set(runnable_ps_need_m)
                runnable_ps_need_m = pp
                i -= 1
                continue
            }
            pp.m.set(mp)
            pp.link.set(runnable_ps)
            runnable_ps = pp
            i -= 1
        }
    }
    while runnable_ps_need_m != nil {
        let mutable pp = runnable_ps_need_m
        runnable_ps_need_m = pp.link.ptr()
        let mp = mget()
        pp.m.set(mp)
        pp.link.set(runnable_ps)
        runnable_ps = pp
    }
    if gc_blacken_enabled != 0 {
        while idle_ps != nil {
            let mutable pp = idle_ps
            let (ok, _) = gc_controller.assign_waiting_gc_worker(pp, now)
            if not ok {
                break
            }
            idle_ps = pp.link.ptr()
            let mp = mget()
            pp.m.set(mp)
            pp.link.set(runnable_ps)
            runnable_ps = pp
        }
    }
    while idle_ps != nil {
        let pp = idle_ps
        idle_ps = pp.link.ptr()
        pidleput(pp, now)
    }
    steal_order.reset(nprocs as uint32)
    let int32p: &int32 = &gomaxprocs_inner
    atomic::store(int32p as unsafe::Pointer as &uint32, nprocs as uint32)
    if old != nprocs {
        gc_cpu_limiter.reset_capacity(now, nprocs)
    }
    return runnable_ps
}

// Associate p and the current m.
// This function is allowed to have write barriers even if the caller
// isn't because it immediately acquires pp.
//x:yeswritebarrierrec
function acquirep(pp: &P) {
    acquirep_no_trace(pp)
    let trace = trace_acquire()
    if trace.ok() {
        trace.proc_start()
        trace_release(trace)
    }
}

//x:linkname acquirep_no_trace runtime.acquirepNoTrace
// Internals of acquirep, just skipping the trace events.
//x:yeswritebarrierrec
function acquirep_no_trace(mutable pp: &P) {
    wirep(pp)
    pp.oldm = pp.m.ptr().self
    pp.mcache.prepare_for_sweep()
}

// wirep is the first step of acquirep, which actually associates the
// current M to pp. This is broken out so we can disallow write
// barriers for this part, since we don't yet have a P.
//x:nowritebarrierrec
//x:nosplit
function wirep(mutable pp: &P) {
    let mutable gp = getg_inner()
    if gp.m.p != 0 {
        systemstack(function() {
            throw("wirep: already in go")
        })
    }
    if pp.m != 0 or pp.status != PIDLE {
        systemstack(function() {
            let mutable id = 0 as int64
            if pp.m != 0 {
                id = pp.m.ptr().id
            }
            print("wirep: p->m=", pp.m, "(", id, ") p->status=", pp.status, "\n")
            throw("wirep: invalid p state")
        })
    }
    gp.m.p.set(pp)
    pp.m.set(gp.m)
    pp.status = PRUNNING
}

// Disassociate p and the current m.
function releasep() -> &P {
    let trace = trace_acquire()
    if trace.ok() {
        trace.proc_stop(getg_inner().m.p.ptr())
        trace_release(trace)
    }
    return releasep_no_trace()
}

//x:linkname releasep_no_trace runtime.releasepNoTrace
// Disassociate p and the current m without tracing an event.
function releasep_no_trace() -> &P {
    let mutable gp = getg_inner()
    if gp.m.p == 0 {
        throw("releasep: invalid arg")
    }
    let mutable pp = gp.m.p.ptr()
    if pp.m.ptr() != gp.m or pp.status != PRUNNING {
        print("releasep: m=", gp.m, " m->p=", gp.m.p.ptr(), " p->m=", pp.m as Hex, " p->status=", pp.status, "\n")
        throw("releasep: invalid p state")
    }
    gc_controller.release_next_gc_mark_worker(pp)
    gp.m.p = 0
    pp.m = 0
    pp.status = PIDLE
    return pp
}

function incidlelocked(v: int32) {
    lock_inner(&sched.lock)
    sched.nmidlelocked += v
    if v > 0 {
        checkdead()
    }
    unlock_inner(&sched.lock)
}

// Check for deadlock situation.
// The check is based on number of running M's, if 0 -> deadlock.
// sched.lock must be held.
function checkdead() {
    assert_lock_held(&sched.lock)
    if (islibrary or isarchive) and GOARCH != "wasm" {
        return
    }
    if panicking.load() > 0 {
        return
    }
    let mutable run0: int32 = 0
    if not iscgo and cgo_has_extra_m and extra_m_length.load() > 0 {
        run0 = 1
    }
    let run = mcount() - sched.nmidle - sched.nmidlelocked - sched.nmsys
    if run > run0 {
        return
    }
    if run < 0 {
        print("runtime: checkdead: nmidle=", sched.nmidle, " nmidlelocked=", sched.nmidlelocked, " mcount=", mcount(), " nmsys=", sched.nmsys, "\n")
        unlock_inner(&sched.lock)
        throw("checkdead: inconsistent counts")
    }
    let mutable grunning = 0
    for_each_g(function(gp: &G_inner) {
        if is_system_goroutine(gp, false) {
            return
        }
        let s = readgstatus(gp)
        when s & ~(GSCAN as uint32) is {
            GWAITING | GPREEMPTED => {
                grunning += 1
            }
            GRUNNABLE | GRUNNING | GSYSCALL => {
                print("runtime: checkdead: find g ", gp.goid, " in status ", s, "\n")
                unlock_inner(&sched.lock)
                throw("checkdead: runnable g")
            }
        }
    })
    if grunning == 0 {
        unlock_inner(&sched.lock)
        fatal("no goroutines (main called runtime.Goexit) - deadlock!")
    }
    if faketime != 0 {
        {
            let when_val = time_sleep_until()
            if when_val < MAX_WHEN {
                faketime = when_val
                let (pp, _) = pidleget(faketime)
                if pp == nil {
                    unlock_inner(&sched.lock)
                    throw("checkdead: no p for timer")
                }
                let mutable mp = mget()
                if mp == nil {
                    unlock_inner(&sched.lock)
                    throw("checkdead: no m for timer")
                }
                sched.nmspinning.add(1)
                mp.spinning = true
                mp.nextp.set(pp)
                notewakeup(&mp.park)
                return
            }
        }
    }
    for pp in allp {
        if pp.timers.heap.length() > 0 {
            return
        }
    }
    unlock_inner(&sched.lock)
    fatal("all goroutines are asleep - deadlock!")
}

// forcegcperiod is the maximum time in nanoseconds between garbage
// collections. If we go this long without a garbage collection, one
// is forced to run.
// This is a variable for testing purposes. It normally doesn't change.
let forcegcperiod: int64 = 2 * 60 * 1e9

// HAVE_SYSMON indicates whether there is sysmon thread support.
// No threads on wasm yet, so no sysmon.
const HAVE_SYSMON = GOARCH != "wasm"

// Always runs without a P, so write barriers are not allowed.
//x:nowritebarrierrec
function sysmon() {
    lock_inner(&sched.lock)
    sched.nmsys += 1
    checkdead()
    unlock_inner(&sched.lock)
    let mutable lastgomaxprocs = 0 as int64
    let mutable lasttrace = 0 as int64
    let mutable idle = 0
    let mutable delay = 0 as uint32
    loop {
        if idle == 0 {
            delay = 20
        } else if idle > 50 {
            delay *= 2
        }
        if delay > 10 * 1000 {
            delay = 10 * 1000
        }
        usleep_inner(delay)
        let mutable now = nanotime_inner()
        if debug.schedtrace <= 0 and (sched.gcwaiting.load() or sched.npidle.load() == gomaxprocs_inner) {
            lock_inner(&sched.lock)
            if sched.gcwaiting.load() or sched.npidle.load() == gomaxprocs_inner {
                let mutable syscall_wake = false
                let next = time_sleep_until()
                if next > now {
                    sched.sysmonwait.store(true)
                    unlock_inner(&sched.lock)
                    let mutable sleep = forcegcperiod / 2
                    if next - now < sleep {
                        sleep = next - now
                    }
                    let should_relax = sleep >= OS_RELAX_MIN_NS
                    if should_relax {
                        os_relax(true)
                    }
                    syscall_wake = notetsleep(&sched.sysmonnote, sleep)
                    if should_relax {
                        os_relax(false)
                    }
                    lock_inner(&sched.lock)
                    sched.sysmonwait.store(false)
                    noteclear(&sched.sysmonnote)
                }
                if syscall_wake {
                    idle = 0
                    delay = 20
                }
            }
            unlock_inner(&sched.lock)
        }
        lock_inner(&sched.sysmonlock)
        now = nanotime_inner()
        if *cgo_yield_inner != nil {
            asmcgocall(*cgo_yield_inner, nil)
        }
        let lastpoll = sched.lastpoll.load()
        if netpollinited() and lastpoll != 0 and lastpoll + 10 * 1000 * 1000 < now {
            sched.lastpoll.compare_and_swap(lastpoll, now)
            let (mutable list, delta) = netpoll_inner(0)
            if not list.empty() {
                incidlelocked(-1)
                injectglist(&list)
                incidlelocked(1)
                netpoll_adjust_waiters(delta)
            }
        }
        if debug.updatemaxprocs != 0 and lastgomaxprocs + 1e9 <= now {
            sysmon_update_gomaxprocs()
            lastgomaxprocs = now
        }
        if scavenger.sysmon_wake.load() != 0 {
            scavenger.wake()
        }
        if retake(now) != 0 {
            idle = 0
        } else {
            idle += 1
        }
        {
            let t = GcTrigger { kind: GC_TRIGGER_TIME, now: now }
            if t.test() and forcegc.idle.load() {
                lock_inner(&forcegc.lock)
                forcegc.idle.store(false)
                let mutable list = GList {}
                list.push(forcegc.g)
                injectglist(&list)
                unlock_inner(&forcegc.lock)
            }
        }
        if debug.schedtrace > 0 and lasttrace + (debug.schedtrace as int64) * 1000000 <= now {
            lasttrace = now
            schedtrace(debug.scheddetail > 0)
        }
        unlock_inner(&sched.sysmonlock)
    }
}

struct Sysmontick {
    schedtick: uint32,
    syscalltick: uint32,
    schedwhen: int64,
    syscallwhen: int64,
}

// FORCE_PREEMPT_NS is the time slice given to a G before it is
// preempted.
const FORCE_PREEMPT_NS = 10 * 1000 * 1000

function retake(now: int64) -> uint32 {
    let mutable n = 0
    lock_inner(&allp_lock)
    {
        let mutable i = 0
        while i < allp.length() {
            let mutable pp = allp[i]
            if pp == nil or atomic::load(&pp.status) != PRUNNING {
                i += 1
                continue
            }
            let mutable pd = &pp.sysmontick
            let mutable sysretake = false
            let schedt = pp.schedtick as int64
            if pd.schedtick as int64 != schedt {
                pd.schedtick = schedt as uint32
                pd.schedwhen = now
            } else if pd.schedwhen + FORCE_PREEMPT_NS <= now {
                preemptone(pp)
                sysretake = true
            }
            unlock_inner(&allp_lock)
            incidlelocked(-1)
            let (thread, ok) = set_block_on_exit_syscall(pp)
            if not ok {
                jump 'done
            }
            {
                let syst = pp.syscalltick as int64
                if not sysretake and pd.syscalltick as int64 != syst {
                    pd.syscalltick = syst as uint32
                    pd.syscallwhen = now
                    thread.resume()
                    jump 'done
                }
            }
            if runqempty(pp) and sched.nmspinning.load() + sched.npidle.load() > 0 and pd.syscallwhen + 10 * 1000 * 1000 > now {
                thread.resume()
                jump 'done
            }
            thread.take_p()
            thread.resume()
            n += 1
            handoffp(pp)
            label 'done:
            incidlelocked(1)
            lock_inner(&allp_lock)
            i += 1
        }
    }
    unlock_inner(&allp_lock)
    return n as uint32
}

// SyscallingThread represents a thread in a system call that temporarily
// cannot advance out of the system call.
struct SyscallingThread {
    gp: &G_inner,
    mp: &M_inner,
    pp: &P,
    status: uint32,
}

//x:linkname set_block_on_exit_syscall runtime.setBlockOnExitSyscall
// set_block_on_exit_syscall prevents pp's thread from advancing out of
// exitsyscall. On success, returns the g/m/p state of the thread
// and true. At that point, the caller owns the g/m/p links referenced,
// the task is in _Gsyscall, and prevented from transitioning out
// of it. On failure, it returns false, and none of these guarantees are
// made.
// Callers must call resume on the resulting thread state once
// they're done with thread, otherwise it will remain blocked forever.
// This function races with state changes on pp, and thus may fail
// if pp is not in a system call, or exits a system call concurrently
// with this function. However, this function is safe to call without
// any additional synchronization.
function set_block_on_exit_syscall(pp: &P) -> (SyscallingThread, boolean) {
    if pp.status != PRUNNING {
        return (SyscallingThread {}, false)
    }
    let mp = pp.m.ptr()
    if mp == nil {
        return (SyscallingThread {}, false)
    }
    let gp = mp.curg
    if gp == nil {
        return (SyscallingThread {}, false)
    }
    let status = readgstatus(gp) & ~(GSCAN as uint32)
    if status != GSYSCALL and status != GDEADEXTRA {
        return (SyscallingThread {}, false)
    }
    if not castogscanstatus(gp, status, status | GSCAN) {
        return (SyscallingThread {}, false)
    }
    if gp.m != mp or gp.m.p.ptr() != pp {
        casfrom_gscanstatus(gp, status | GSCAN, status)
        return (SyscallingThread {}, false)
    }
    return (SyscallingThread { gp: gp, mp: mp, pp: pp, status: status }, true)
}

// SyscallingThread.gcstop_p unwires the P attached to the syscalling thread
// and moves it into the _Pgcstop state.
// The caller must be stopping the world.
function (mutable s: SyscallingThread).gcstop_p() {
    assert_lock_held(&sched.lock)
    s.release_p(PGCSTOP)
    s.pp.gc_stop_time = nanotime_inner()
    sched.stopwait -= 1
}

// SyscallingThread.take_p unwires the P attached to the syscalling thread
// and moves it into the _Pidle state.
function (s: SyscallingThread).take_p() {
    s.release_p(PIDLE)
}

// SyscallingThread.release_p unwires the P from the syscalling thread, moving
// it to the provided state. Callers should prefer to use
// takeP and gcstopP.
function (mutable s: SyscallingThread).release_p(state: uint32) {
    if state != PIDLE and state != PGCSTOP {
        throw("attempted to release P into a bad state")
    }
    let trace = trace_acquire()
    s.pp.m = 0
    s.mp.p = 0
    atomic::store(&s.pp.status, state)
    if trace.ok() {
        trace.proc_steal(s.pp)
        trace_release(trace)
    }
    add_g_syscall_no_p(s.mp)
    s.pp.syscalltick += 1
}

// SyscallingThread.resume allows a syscalling thread to advance beyond exitsyscall.
function (s: SyscallingThread).resume() {
    casfrom_gscanstatus(s.gp, s.status | GSCAN, s.status)
}

// Tell all tasks that they have been preempted and they should stop.
// This function is purely best-effort. It can fail to inform a task if a
// processor just started running it.
// No locks need to be held.
// Returns true if preemption request was issued to at least one task.
function preemptall() -> boolean {
    let mutable res = false
    for pp in allp {
        if pp.status != PRUNNING {
            continue
        }
        if preemptone(pp) {
            res = true
        }
    }
    return res
}

// Tell the task running on processor P to stop.
// This function is purely best-effort. It can incorrectly fail to inform the
// task. It can inform the wrong task. Even if it informs the
// correct task, that task might ignore the request if it is
// simultaneously executing newstack.
// No lock needs to be held.
// Returns true if preemption request was issued.
// The actual preemption will happen at some point in the future
// and will be indicated by the gp->status no longer being
// Grunning
function preemptone(mutable pp: &P) -> boolean {
    let mp = pp.m.ptr()
    if mp == nil or mp == getg_inner().m {
        return false
    }
    let mutable gp = mp.curg
    if gp == nil or gp == mp.g0 {
        return false
    }
    if readgstatus(gp) & ~(GSCAN as uint32) == GSYSCALL {
        return false
    }
    gp.preempt = true
    gp.stackguard0 = STACK_PREEMPT
    if PREEMPT_M_SUPPORTED_inner and debug.asyncpreemptoff == 0 {
        pp.preempt = true
        preempt_m(mp)
    }
    return true
}

let mutable starttime: int64

function schedtrace(detailed: boolean) {
    let now = nanotime_inner()
    if starttime == 0 {
        starttime = now
    }
    lock_inner(&sched.lock)
    print("SCHED ", (now - starttime) / 1e6, "ms: gomaxprocs=", gomaxprocs_inner, " idleprocs=", sched.npidle.load(), " threads=", mcount(), " spinningthreads=", sched.nmspinning.load(), " needspinning=", sched.needspinning.load(), " idlethreads=", sched.nmidle, " runqueue=", sched.runq.size)
    if detailed {
        print(" gcwaiting=", sched.gcwaiting.load(), " nmidlelocked=", sched.nmidlelocked, " stopwait=", sched.stopwait, " sysmonwait=", sched.sysmonwait.load(), "\n")
    }
    for (i, pp) in allp {
        let h = atomic::load(&pp.runqhead)
        let t = atomic::load(&pp.runqtail)
        if detailed {
            print("  P", i, ": status=", pp.status, " schedtick=", pp.schedtick, " syscalltick=", pp.syscalltick, " m=")
            let mp = pp.m.ptr()
            if mp != nil {
                print(mp.id)
            } else {
                print("nil")
            }
            print(" runqsize=", t - h, " gfreecnt=", pp.g_free.size, " timerslen=", pp.timers.heap.length(), "\n")
        } else {
            print(" ")
            if i == 0 {
                print("[ ")
            }
            print(t - h)
            if i == allp.length() - 1 {
                print(" ]")
            }
        }
    }
    if not detailed {
        print(" schedticks=[ ")
        for pp in allp {
            print(pp.schedtick)
            print(" ")
        }
        print("]\n")
    }
    if not detailed {
        unlock_inner(&sched.lock)
        return
    }
    {
        let mutable mp = allm
        while mp != nil {
            let pp = mp.p.ptr()
            print("  M", mp.id, ": p=")
            if pp != nil {
                print(pp.id)
            } else {
                print("nil")
            }
            print(" curg=")
            if mp.curg != nil {
                print(mp.curg.goid)
            } else {
                print("nil")
            }
            print(" mallocing=", mp.mallocing, " throwing=", mp.throwing, " preemptoff=", mp.preemptoff, " locks=", mp.locks, " dying=", mp.dying, " spinning=", mp.spinning, " blocked=", mp.blocked, " lockedg=")
            {
                let lockedg = mp.lockedg.ptr()
                if lockedg != nil {
                    print(lockedg.goid)
                } else {
                    print("nil")
                }
            }
            print("\n")
            mp = mp.alllink
        }
    }
    for_each_g(function(gp: &G_inner) {
        print("  G", gp.goid, ": status=", readgstatus(gp), "(", gp.waitreason.string(), ") m=")
        if gp.m != nil {
            print(gp.m.id)
        } else {
            print("nil")
        }
        print(" lockedm=")
        {
            let lockedm = gp.lockedm.ptr()
            if lockedm != nil {
                print(lockedm.id)
            } else {
                print("nil")
            }
        }
        print("\n")
    })
    unlock_inner(&sched.lock)
}

struct UpdateMaxProcsGState {
    lock: Mutex_inner,
    g: &G_inner,
    idle: atomic::Bool,
    procs: int32,
}

// GOMAXPROCS update godebug metric. Incremented if automatic
// GOMAXPROCS updates actually change the value of GOMAXPROCS.
let mutable updatemaxprocs = &GodebugInc { name: "updatemaxprocs" }

//x:linkname update_max_procs_g runtime.updateMaxProcsG
// Synchronization and state between updateMaxProcsGoroutine and
// sysmon.
let mutable update_max_procs_g: UpdateMaxProcsGState

//x:linkname compute_max_procs_lock runtime.computeMaxProcsLock
// Synchronization between GOMAXPROCS and sysmon.
// Setting GOMAXPROCS via a call to GOMAXPROCS disables automatic
// GOMAXPROCS updates.
// We want to make two guarantees to callers of GOMAXPROCS. After
// GOMAXPROCS returns:
// 1. The runtime will not make any automatic changes to GOMAXPROCS.
// 2. The runtime will not perform any of the system calls used to
// determine the appropriate value of GOMAXPROCS (i.e., it won't
// call defaultGOMAXPROCS).
// (1) is the baseline guarantee that everyone needs. The GOMAXPROCS
// API isn't useful to anyone if automatic updates may occur after it
// returns. This is easily achieved by double-checking the state under
// STW before committing an automatic GOMAXPROCS update.
// (2) doesn't matter to most users, as it is isn't observable as long
// as (1) holds. However, it can be important to users sandboxing Go.
// They want disable these system calls and need some way to know when
// they are guaranteed the calls will stop.
// This would be simple to achieve if we simply called
// defaultGOMAXPROCS under STW in updateMaxProcsGoroutine below.
// However, we would like to avoid scheduling this task every
// second when it will almost never do anything. Instead, sysmon calls
// defaultGOMAXPROCS to decide whether to schedule
// updateMaxProcsGoroutine. Thus we need to synchronize between sysmon
// and GOMAXPROCS calls.
// GOMAXPROCS can't hold a runtime mutex across STW. It could hold a
// semaphore, but sysmon cannot take semaphores. Instead, we have a
// more complex scheme:
// * sysmon holds computeMaxProcsLock while calling defaultGOMAXPROCS.
// * sysmon skips the current update if sched.customGOMAXPROCS is
// set.
// * GOMAXPROCS sets sched.customGOMAXPROCS once it is committed to
// changing GOMAXPROCS.
// * GOMAXPROCS takes computeMaxProcsLock to wait for outstanding
// defaultGOMAXPROCS calls to complete.
// N.B. computeMaxProcsLock could simply be sched.lock, but we want to
// avoid holding that lock during the potentially slow
// defaultGOMAXPROCS.
let mutable compute_max_procs_lock: Mutex_inner

//x:linkname default_gomaxprocs_update_enable runtime.defaultGOMAXPROCSUpdateEnable
// Start GOMAXPROCS update helper task.
// This is based on forcegchelper.
function default_gomaxprocs_update_enable() {
    if debug.updatemaxprocs == 0 {
        updatemaxprocs.inc_non_default()
        return
    }
    concurrently { update_max_procs_goroutine() }
}

//x:linkname update_max_procs_goroutine runtime.updateMaxProcsGoroutine
function update_max_procs_goroutine() {
    update_max_procs_g.g = getg_inner()
    lock_init(&update_max_procs_g.lock, LOCK_RANK_UPDATE_MAX_PROCS_G)
    loop {
        lock_inner(&update_max_procs_g.lock)
        if update_max_procs_g.idle.load() {
            throw("updateMaxProcsGoroutine: phase error")
        }
        update_max_procs_g.idle.store(true)
        goparkunlock(&update_max_procs_g.lock, WAIT_REASON_UPDATE_GOMAXPROCS_IDLE, TRACE_BLOCK_SYSTEM_GOROUTINE, 1)
        let stw = stop_the_world_gc(STW_GOMAXPROCS)
        lock_inner(&sched.lock)
        let custom = sched.custom_gomaxprocs
        unlock_inner(&sched.lock)
        if custom {
            start_the_world_gc(stw)
            return
        }
        newprocs = update_max_procs_g.procs
        lock_inner(&sched.lock)
        sched.custom_gomaxprocs = false
        unlock_inner(&sched.lock)
        start_the_world_gc(stw)
    }
}

//x:linkname sysmon_update_gomaxprocs runtime.sysmonUpdateGOMAXPROCS
function sysmon_update_gomaxprocs() {
    lock_inner(&compute_max_procs_lock)
    lock_inner(&sched.lock)
    let custom = sched.custom_gomaxprocs
    let curr = gomaxprocs_inner
    unlock_inner(&sched.lock)
    if custom {
        unlock_inner(&compute_max_procs_lock)
        return
    }
    let procs = default_gomaxprocs(0)
    unlock_inner(&compute_max_procs_lock)
    if procs == curr {
        return
    }
    if update_max_procs_g.idle.load() {
        lock_inner(&update_max_procs_g.lock)
        update_max_procs_g.procs = procs
        update_max_procs_g.idle.store(false)
        let mutable list = GList {}
        list.push(update_max_procs_g.g)
        injectglist(&list)
        unlock_inner(&update_max_procs_g.lock)
    }
}

//x:linkname sched_enable_user runtime.schedEnableUser
// sched_enable_user enables or disables the scheduling of user
// tasks.
// This does not stop already running user tasks, so the caller
// should first stop the world when disabling user tasks.
function sched_enable_user(enable: boolean) {
    lock_inner(&sched.lock)
    if sched.disable.user == not enable {
        unlock_inner(&sched.lock)
        return
    }
    sched.disable.user = not enable
    if enable {
        let mutable n = sched.disable.runnable.size
        globrunqputbatch(&sched.disable.runnable)
        unlock_inner(&sched.lock)
        while n != 0 and sched.npidle.load() != 0 {
            startm(nil, false, false)
            n -= 1
        }
    } else {
        unlock_inner(&sched.lock)
    }
}

//x:linkname sched_enabled runtime.schedEnabled
// sched_enabled reports whether gp should be scheduled. It returns
// false is scheduling of gp is disabled.
// sched.lock must be held.
function sched_enabled(gp: &G_inner) -> boolean {
    assert_lock_held(&sched.lock)
    if sched.disable.user {
        return is_system_goroutine(gp, true)
    }
    return true
}

// Put mp on midle list.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function mput(mp: &M_inner) {
    assert_lock_held(&sched.lock)
    sched.midle.push(mp as unsafe::Pointer)
    sched.nmidle += 1
    checkdead()
}

// Try to get an m from midle list.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function mget() -> &M_inner {
    assert_lock_held(&sched.lock)
    let mp = sched.midle.pop() as &M_inner
    if mp != nil {
        sched.nmidle -= 1
    }
    return mp
}

//x:linkname mget_specific runtime.mgetSpecific
// Try to get a specific m from midle list. Returns nil if it isn't on the
// midle list.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function mget_specific(mp: &M_inner) -> &M_inner {
    assert_lock_held(&sched.lock)
    if mp.idle_node.prev == 0 and mp.idle_node.next == 0 {
        return nil
    }
    sched.midle.remove(mp as unsafe::Pointer)
    sched.nmidle -= 1
    return mp
}

// Put gp on the global runnable queue.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function globrunqput(gp: &G_inner) {
    assert_lock_held(&sched.lock)
    sched.runq.push_back(gp)
}

// Put gp at the head of the global runnable queue.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function globrunqputhead(gp: &G_inner) {
    assert_lock_held(&sched.lock)
    sched.runq.push(gp)
}

// Put a batch of runnable tasks on the global runnable queue.
// This clears *batch.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function globrunqputbatch(mutable batch: &GQueue) {
    assert_lock_held(&sched.lock)
    sched.runq.push_back_all(*batch)
    *batch = GQueue {}
}

// Try get a single G from the global runnable queue.
// sched.lock must be held.
function globrunqget() -> &G_inner {
    assert_lock_held(&sched.lock)
    if sched.runq.size == 0 {
        return nil
    }
    return sched.runq.pop()
}

// Try get a batch of G's from the global runnable queue.
// sched.lock must be held.
function globrunqgetbatch(mutable n: int32) -> (&G_inner, GQueue) {
    let mutable gp: &G_inner = nil
    let mutable q = GQueue {}
    assert_lock_held(&sched.lock)
    if sched.runq.size == 0 {
        return (gp, q)
    }
    n = min(n, sched.runq.size, sched.runq.size / gomaxprocs_inner + 1)
    gp = sched.runq.pop()
    n -= 1
    while n > 0 {
        let gp1 = sched.runq.pop()
        q.push_back(gp1)
        n -= 1
    }
    return (gp, q)
}

// PMask is an atomic bitstring with one bit per P.
type PMask = [uint32]

// PMask.read returns true if P id's bit is set.
function (mutable p: PMask).read(id: uint32) -> boolean {
    let word = id / 32
    let mask = (1 as uint32) << (id % 32)
    return atomic::load(&p[word]) & mask != 0
}

// PMask.set sets P id's bit.
function (mutable p: PMask).set(id: int32) {
    let word = id / 32
    let mask = (1 as uint32) << (id % 32)
    atomic::or_else(&p[word], mask)
}

// PMask.clear clears P id's bit.
function (mutable p: PMask).clear(id: int32) {
    let word = id / 32
    let mask = (1 as uint32) << (id % 32)
    atomic::and_also(&p[word], ~mask)
}

// PMask.any returns true if any bit in p is set.
function (mutable p: PMask).any() -> boolean {
    for i in 0..<p.length() {
        if atomic::load(&p[i]) != 0 {
            return true
        }
    }
    return false
}

// PMask.resize resizes the pMask and returns a new one.
// The result may alias p, so callers are encouraged to
// discard p. Not safe for concurrent use.
function (p: PMask).resize(nprocs: int32) -> PMask {
    let mask_words = (nprocs + 31) / 32
    if mask_words <= p.capacity() as int32 {
        return p[..<mask_words]
    }
    let new_mask = ([uint32])::with_length(mask_words)
    new_mask.copy_from(p)
    return new_mask
}

// pidleput puts p on the _Pidle list. now must be a relatively recent call
// to nanotime or zero. Returns now or the current time if now was zero.
// This releases ownership of p. Once sched.lock is released it is no longer
// safe to use p.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function pidleput(mutable pp: &P, mutable now: int64) -> int64 {
    assert_lock_held(&sched.lock)
    if not runqempty(pp) {
        throw("pidleput: P has non-empty run queue")
    }
    if now == 0 {
        now = nanotime_inner()
    }
    if pp.timers.len.load() == 0 {
        timerp_mask.clear(pp.id)
    }
    idlep_mask.set(pp.id)
    pp.link = sched.pidle
    sched.pidle.set(pp)
    sched.npidle.add(1)
    if not pp.limiter_event.start(LIMITER_EVENT_IDLE, now) {
        throw("must be able to track idle limiter event")
    }
    return now
}

// pidleget tries to get a p from the _Pidle list, acquiring ownership.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function pidleget(mutable now: int64) -> (&P, int64) {
    assert_lock_held(&sched.lock)
    let mutable pp = sched.pidle.ptr()
    if pp != nil {
        if now == 0 {
            now = nanotime_inner()
        }
        timerp_mask.set(pp.id)
        idlep_mask.clear(pp.id)
        sched.pidle = pp.link
        sched.npidle.add(-1)
        pp.limiter_event.stop(LIMITER_EVENT_IDLE, now)
    }
    return (pp, now)
}

//x:linkname pidleget_spinning runtime.pidlegetSpinning
// pidleget_spinning tries to get a p from the _Pidle list, acquiring ownership.
// This is called by spinning Ms (or callers than need a spinning M) that have
// found work. If no P is available, this must synchronized with non-spinning
// Ms that may be preparing to drop their P without discovering this work.
// sched.lock must be held.
// May run during STW, so write barriers are not allowed.
//x:nowritebarrierrec
function pidleget_spinning(mutable now: int64) -> (&P, int64) {
    assert_lock_held(&sched.lock)
    let (pp, _re_3_1) = pidleget(now)
    now = _re_3_1
    if pp == nil {
        sched.needspinning.store(1)
        return (nil, now)
    }
    return (pp, now)
}

// runqempty reports whether pp has no Gs on its local run queue.
// It never returns true spuriously.
function runqempty(mutable pp: &P) -> boolean {
    loop {
        let head = atomic::load(&pp.runqhead)
        let tail = atomic::load(&pp.runqtail)
        let runnext = atomic::loaduintptr((&pp.runnext) as unsafe::Pointer as &uintptr)
        if tail == atomic::load(&pp.runqtail) {
            return head == tail and runnext == 0
        }
    }
}

// To shake out latent assumptions about scheduling order,
// we introduce some randomness into scheduling decisions
// when running with the race detector.
// The need for this was made obvious by changing the
// (deterministic) scheduling order in Go 1.5 and breaking
// many poorly-written tests.
// With the randomness here, as long as the tests pass
// consistently with -race, they shouldn't have latent scheduling
// assumptions.
const RANDOMIZE_SCHEDULER = RACEENABLED_inner

// runqput tries to put g on the local runnable queue.
// If next is false, runqput adds g to the tail of the runnable queue.
// If next is true, runqput puts g in the pp.runnext slot.
// If the run queue is full, runnext puts g on the global queue.
// Executed only by the owner P.
function runqput(mutable pp: &P, mutable gp: &G_inner, mutable next: boolean) {
    if not HAVE_SYSMON and next {
        next = false
    }
    if RANDOMIZE_SCHEDULER and next and randn(2) == 0 {
        next = false
    }
    if next {
        label 'retry_next:
        let oldnext = pp.runnext
        if not pp.runnext.cas(oldnext, gp as unsafe::Pointer as Guintptr) {
            jump 'retry_next
        }
        if oldnext == 0 {
            return
        }
        gp = oldnext.ptr()
    }
    label 'retry:
    let h = atomic::load_acq(&pp.runqhead)
    let t = pp.runqtail
    if t - h < pp.runq.length() as uint32 {
        pp.runq[t % (pp.runq.length() as uint32)].set(gp)
        atomic::store_rel(&pp.runqtail, t + 1)
        return
    }
    if runqputslow(pp, gp, h, t) {
        return
    }
    jump 'retry
}

// Put g and a batch of work from local runnable queue on global queue.
// Executed only by the owner P.
function runqputslow(mutable pp: &P, gp: &G_inner, h: uint32, t: uint32) -> boolean {
    let mutable batch: [&G_inner; pp.runq.length() / 2 + 1] = ([&G_inner; 129])::zero()
    let mutable n = t - h
    n = n / 2
    if n != (pp.runq.length() / 2) as uint32 {
        throw("runqputslow: queue is not full")
    }
    {
        let mutable i = 0 as uint32
        while i < n {
            batch[i] = pp.runq[(h + i) % (pp.runq.length() as uint32)].ptr()
            i += 1
        }
    }
    if not atomic::cas_rel(&pp.runqhead, h, h + n) {
        return false
    }
    batch[n] = gp
    if RANDOMIZE_SCHEDULER {
        {
            let mutable i = 1 as uint32
            while i <= n {
                let j = cheaprandn(i + 1)
                (batch[i], batch[j]) = (batch[j], batch[i])
                i += 1
            }
        }
    }
    {
        let mutable i = 0 as uint32
        while i < n {
            batch[i].schedlink.set(batch[i + 1])
            i += 1
        }
    }
    let mutable q = GQueue { head: batch[0].guintptr(), tail: batch[n].guintptr(), size: (n + 1) as int32 }
    lock_inner(&sched.lock)
    globrunqputbatch(&q)
    unlock_inner(&sched.lock)
    return true
}

// runqputbatch tries to put all the G's on q on the local runnable queue.
// If the local runq is full the input queue still contains unqueued Gs.
// Executed only by the owner P.
function runqputbatch(mutable pp: &P, mutable q: &GQueue) {
    if q.empty() {
        return
    }
    let h = atomic::load_acq(&pp.runqhead)
    let mutable t = pp.runqtail
    let mutable n = 0 as uint32
    while not q.empty() and t - h < pp.runq.length() as uint32 {
        let gp = q.pop()
        pp.runq[t % (pp.runq.length() as uint32)].set(gp)
        t += 1
        n += 1
    }
    if RANDOMIZE_SCHEDULER {
        let off = function(o: uint32) -> uint32 {
            return (pp.runqtail + o) % (pp.runq.length() as uint32)
        }
        {
            let mutable i = 1 as uint32
            while i < n {
                let j = cheaprandn(i + 1)
                (pp.runq[off(i)], pp.runq[off(j)]) = (pp.runq[off(j)], pp.runq[off(i)])
                i += 1
            }
        }
    }
    atomic::store_rel(&pp.runqtail, t)
    return
}

// Get g from local runnable queue.
// If inheritTime is true, gp should inherit the remaining time in the
// current time slice. Otherwise, it should start a new time slice.
// Executed only by the owner P.
function runqget(mutable pp: &P) -> (&G_inner, boolean) {
    let next = pp.runnext
    if next != 0 and pp.runnext.cas(next, 0) {
        return (next.ptr(), true)
    }
    loop {
        let h = atomic::load_acq(&pp.runqhead)
        let t = pp.runqtail
        if t == h {
            return (nil, false)
        }
        let gp = pp.runq[h % (pp.runq.length() as uint32)].ptr()
        if atomic::cas_rel(&pp.runqhead, h, h + 1) {
            return (gp, false)
        }
    }
}

// runqdrain drains the local runnable queue of pp and returns all tasks in it.
// Executed only by the owner P.
function runqdrain(mutable pp: &P) -> GQueue {
    let mutable drain_q = GQueue {}
    let old_next = pp.runnext
    if old_next != 0 and pp.runnext.cas(old_next, 0) {
        drain_q.push_back(old_next.ptr())
    }
    label 'retry:
    let h = atomic::load_acq(&pp.runqhead)
    let t = pp.runqtail
    let qn = t - h
    if qn == 0 {
        return drain_q
    }
    if qn > pp.runq.length() as uint32 {
        jump 'retry
    }
    if not atomic::cas_rel(&pp.runqhead, h, h + qn) {
        jump 'retry
    }
    {
        let mutable i = 0 as uint32
        while i < qn {
            let gp = pp.runq[(h + i) % (pp.runq.length() as uint32)].ptr()
            drain_q.push_back(gp)
            i += 1
        }
    }
    return drain_q
}

// Grabs a batch of tasks from pp's runnable queue into batch.
// Batch is a ring buffer starting at batchHead.
// Returns number of grabbed tasks.
// Can be executed by any P.
function runqgrab(mutable pp: &P, mutable batch: &[Guintptr; 256], batch_head: uint32, steal_run_next_g: boolean) -> uint32 {
    loop {
        let h = atomic::load_acq(&pp.runqhead)
        let t = atomic::load_acq(&pp.runqtail)
        let mutable n = t - h
        n = n - n / 2
        if n == 0 {
            if steal_run_next_g {
                {
                    let next = pp.runnext
                    if next != 0 {
                        if pp.status == PRUNNING {
                            {
                                let mp = pp.m.ptr()
                                if mp != nil {
                                    {
                                        let gp = mp.curg
                                        if gp == nil or readgstatus(gp) & ~(GSCAN as uint32) != GSYSCALL {
                                            if not OS_HAS_LOW_RES_TIMER {
                                                usleep_inner(3)
                                            } else {
                                                osyield()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        if not pp.runnext.cas(next, 0) {
                            continue
                        }
                        batch[batch_head % (batch.length() as uint32)] = next
                        return 1
                    }
                }
            }
            return 0
        }
        if n > (pp.runq.length() / 2) as uint32 {
            continue
        }
        {
            let mutable i = 0 as uint32
            while i < n {
                let g = pp.runq[(h + i) % (pp.runq.length() as uint32)]
                batch[(batch_head + i) % (batch.length() as uint32)] = g
                i += 1
            }
        }
        if atomic::cas_rel(&pp.runqhead, h, h + n) {
            return n
        }
    }
}

// Steal half of elements from local runnable queue of p2
// and put onto local runnable queue of p.
// Returns one of the stolen elements (or nil if failed).
function runqsteal(mutable pp: &P, p2: &P, steal_run_next_g: boolean) -> &G_inner {
    let t = pp.runqtail
    let mutable n = runqgrab(p2, &pp.runq, t, steal_run_next_g)
    if n == 0 {
        return nil
    }
    n -= 1
    let gp = pp.runq[(t + n) % (pp.runq.length() as uint32)].ptr()
    if n == 0 {
        return gp
    }
    let h = atomic::load_acq(&pp.runqhead)
    if t - h + n >= pp.runq.length() as uint32 {
        throw("runqsteal: runq overflow")
    }
    atomic::store_rel(&pp.runqtail, t + n)
    return gp
}

// A gQueue is a dequeue of Gs linked through g.schedlink. A G can only
// be on one gQueue or gList at a time.
struct GQueue {
    head: Guintptr,
    tail: Guintptr,
    size: int32,
}

// GQueue.empty reports whether q is empty.
function (q: &GQueue).empty() -> boolean {
    return q.head == 0
}

// GQueue.push adds gp to the head of q.
function (mutable q: &GQueue).push(mutable gp: &G_inner) {
    gp.schedlink = q.head
    q.head.set(gp)
    if q.tail == 0 {
        q.tail.set(gp)
    }
    q.size += 1
}

// GQueue.push_back adds gp to the tail of q.
function (mutable q: &GQueue).push_back(mutable gp: &G_inner) {
    gp.schedlink = 0
    if q.tail != 0 {
        q.tail.ptr().schedlink.set(gp)
    } else {
        q.head.set(gp)
    }
    q.tail.set(gp)
    q.size += 1
}

// GQueue.push_back_all adds all Gs in q2 to the tail of q. After this q2 must
// not be used.
function (mutable q: &GQueue).push_back_all(q2: GQueue) {
    if q2.tail == 0 {
        return
    }
    q2.tail.ptr().schedlink = 0
    if q.tail != 0 {
        q.tail.ptr().schedlink = q2.head
    } else {
        q.head = q2.head
    }
    q.tail = q2.tail
    q.size += q2.size
}

// GQueue.pop removes and returns the head of queue q. It returns nil if
// q is empty.
function (mutable q: &GQueue).pop() -> &G_inner {
    let gp = q.head.ptr()
    if gp != nil {
        q.head = gp.schedlink
        if q.head == 0 {
            q.tail = 0
        }
        q.size -= 1
    }
    return gp
}

// GQueue.pop_list takes all Gs in q and returns them as a gList.
function (mutable q: &GQueue).pop_list() -> GList {
    let stack = GList { head: q.head, size: q.size }
    *q = GQueue {}
    return stack
}

// A gList is a list of Gs linked through g.schedlink. A G can only be
// on one gQueue or gList at a time.
struct GList {
    head: Guintptr,
    size: int32,
}

// GList.empty reports whether l is empty.
function (l: &GList).empty() -> boolean {
    return l.head == 0
}

// GList.push adds gp to the head of l.
function (mutable l: &GList).push(mutable gp: &G_inner) {
    gp.schedlink = l.head
    l.head.set(gp)
    l.size += 1
}

// GList.push_all prepends all Gs in q to l. After this q must not be used.
function (mutable l: &GList).push_all(mutable q: GQueue) {
    if not q.empty() {
        q.tail.ptr().schedlink = l.head
        l.head = q.head
        l.size += q.size
    }
}

// GList.pop removes and returns the head of l. If l is empty, it returns nil.
function (mutable l: &GList).pop() -> &G_inner {
    let gp = l.head.ptr()
    if gp != nil {
        l.head = gp.schedlink
        l.size -= 1
    }
    return gp
}

//x:linkname set_max_threads runtime/debug.setMaxThreads
function set_max_threads(in: integer) -> integer {
    let mutable out: integer = 0
    lock_inner(&sched.lock)
    out = sched.maxmcount as integer
    if in > 0x7fffffff {
        sched.maxmcount = 0x7fffffff
    } else {
        sched.maxmcount = in as int32
    }
    checkmcount()
    unlock_inner(&sched.lock)
    return out
}

// proc_pin should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/choleraehyq/pid
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname proc_pin runtime.procPin
//x:nosplit
function proc_pin() -> integer {
    let gp = getg_inner()
    let mutable mp = gp.m
    mp.locks += 1
    return mp.p.ptr().id as integer
}

// proc_unpin should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/choleraehyq/pid
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname proc_unpin runtime.procUnpin
//x:nosplit
function proc_unpin() {
    let mutable gp = getg_inner()
    gp.m.locks -= 1
}

//x:linkname sync_runtime_proc_pin sync.runtime_procPin
//x:nosplit
function sync_runtime_proc_pin() -> integer {
    return proc_pin()
}

//x:linkname sync_runtime_proc_unpin sync.runtime_procUnpin
//x:nosplit
function sync_runtime_proc_unpin() {
    proc_unpin()
}

//x:linkname sync_atomic_runtime_proc_pin sync/atomic.runtime_procPin
//x:nosplit
function sync_atomic_runtime_proc_pin() -> integer {
    return proc_pin()
}

//x:linkname sync_atomic_runtime_proc_unpin sync/atomic.runtime_procUnpin
//x:nosplit
function sync_atomic_runtime_proc_unpin() {
    proc_unpin()
}

// Active spinning for sync.Mutex.
//x:linkname internal_sync_runtime_can_spin internal/sync.runtime_canSpin
//x:nosplit
function internal_sync_runtime_can_spin(i: integer) -> boolean {
    if i >= ACTIVE_SPIN or num_cpu_startup <= 1 or gomaxprocs_inner <= sched.npidle.load() + sched.nmspinning.load() + 1 {
        return false
    }
    {
        let p = getg_inner().m.p.ptr()
        if not runqempty(p) {
            return false
        }
    }
    return true
}

//x:linkname internal_sync_runtime_do_spin internal/sync.runtime_doSpin
//x:nosplit
function internal_sync_runtime_do_spin() {
    procyield(ACTIVE_SPIN_CNT)
}

// Active spinning for sync.Mutex.
// sync_runtime_canSpin should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/livekit/protocol
// - github.com/sagernet/gvisor
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sync_runtime_can_spin sync.runtime_canSpin
//x:nosplit
function sync_runtime_can_spin(i: integer) -> boolean {
    return internal_sync_runtime_can_spin(i)
}

// sync_runtime_do_spin should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/livekit/protocol
// - github.com/sagernet/gvisor
// - gvisor.dev/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sync_runtime_do_spin sync.runtime_doSpin
//x:nosplit
function sync_runtime_do_spin() {
    internal_sync_runtime_do_spin()
}

//x:linkname steal_order runtime.stealOrder
let mutable steal_order: RandomOrder

// randomOrder/randomEnum are helper types for randomized work stealing.
// They allow to enumerate all Ps in different pseudo-random orders without repetitions.
// The algorithm is based on the fact that if we have X such that X and GOMAXPROCS
// are coprime, then a sequences of (i + X) % GOMAXPROCS gives the required enumeration.
struct RandomOrder {
    count: uint32,
    coprimes: [uint32],
}

struct RandomEnum {
    i: uint32,
    count: uint32,
    pos: uint32,
    inc: uint32,
}

function (mutable ord: &RandomOrder).reset(count: uint32) {
    ord.count = count
    ord.coprimes = ord.coprimes[..<0]
    {
        let mutable i = 1 as uint32
        while i <= count {
            if gcd(i, count) == 1 {
                ord.coprimes = ord.coprimes.appending(i)
            }
            i += 1
        }
    }
}

function (ord: &RandomOrder).start(i: uint32) -> RandomEnum {
    return RandomEnum { count: ord.count, pos: i % ord.count, inc: ord.coprimes[i / ord.count % (ord.coprimes.length() as uint32)] }
}

function (enum_val: &RandomEnum).done() -> boolean {
    return enum_val.i == enum_val.count
}

function (mutable enum_val: &RandomEnum).next() {
    enum_val.i += 1
    enum_val.pos = (enum_val.pos + enum_val.inc) % enum_val.count
}

function (enum_val: &RandomEnum).position() -> uint32 {
    return enum_val.pos
}

function gcd(mutable a: uint32, mutable b: uint32) -> uint32 {
    while b != 0 {
        (a, b) = (b, a % b)
    }
    return a
}

// An initTask represents the set of initializations that need to be done for a package.
// Keep in sync with ../../test/noinit.go:initTask
struct InitTask {
    state: uint32,
    nfns: uint32,
}

// inittrace stores statistics for init functions which are
// updated by malloc and newproc when active is true.
let mutable inittrace: Tracestat

struct Tracestat {
    active: boolean,
    id: uint64,
    allocs: uint64,
    bytes: uint64,
}

function do_init(ts: [&InitTask]) {
    for t in ts {
        do_init1(t)
    }
}

//x:linkname do_init1 runtime.doInit1
function do_init1(mutable t: &InitTask) {
    when t.state is {
        2 => {
            return
        }
        1 => {
            throw("recursive call during initialization - linker skew")
        }
        _ => {
            t.state = 1
            let mutable start: int64 = 0
            let mutable before = Tracestat {}
            if inittrace.active {
                start = nanotime_inner()
                before = inittrace
            }
            if t.nfns == 0 {
                throw("inittask with no functions")
            }
            let mutable first_func = add(t as unsafe::Pointer, 8)
            {
                let mutable i = 0 as uint32
                while i < t.nfns {
                    let mutable p = add(first_func, (i as uintptr) * goarch::PTR_SIZE)
                    let f = *((&p) as unsafe::Pointer as &() -> unit)
                    f()
                    i += 1
                }
            }
            if inittrace.active {
                let end = nanotime_inner()
                let after = inittrace
                let f = *((&first_func) as unsafe::Pointer as &() -> unit)
                let pkg = funcpkgpath(findfunc(abi::func_pcabi_internal(f)))
                let sbuf: [byte; 24] = ([byte; 24])::zero()
                print("init ", pkg, " @")
                print(fmt_ns_as_ms(sbuf[..], (start - runtime_init_time) as uint64) as string, " ms, ")
                print(fmt_ns_as_ms(sbuf[..], (end - start) as uint64) as string, " ms clock, ")
                print(itoa(sbuf[..], after.bytes - before.bytes) as string, " bytes, ")
                print(itoa(sbuf[..], after.allocs - before.allocs) as string, " allocs")
                print("\n")
            }
            t.state = 2
        }
    }
}
