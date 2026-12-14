// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.

// Translated from go1.27.5 src/runtime/export_test.go
module runtime

import internal.abi
import internal.goarch
import internal.goos
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.maps
import internal.runtime.sys
import unsafe

//go:linkname fadd64 runtime.Fadd64
export let fadd64 = fadd64_inner

//go:linkname fsub64 runtime.Fsub64
export let fsub64 = fsub64_inner

//go:linkname fmul64 runtime.Fmul64
export let fmul64 = fmul64_inner

//go:linkname fdiv64 runtime.Fdiv64
export let fdiv64 = fdiv64_inner

//go:linkname f64to32 runtime.F64to32
export let f64to32 = f64to32_inner

//go:linkname f32to64 runtime.F32to64
export let f32to64 = f32to64_inner

//go:linkname fcmp64 runtime.Fcmp64
export let fcmp64 = fcmp64_inner

//go:linkname fintto64 runtime.Fintto64
export let fintto64 = fintto64_inner

//go:linkname f64toint runtime.F64toint
export let f64toint = f64toint_inner

//go:linkname entersyscall runtime.Entersyscall
export let entersyscall = entersyscall_inner

//go:linkname exitsyscall runtime.Exitsyscall
export let exitsyscall = exitsyscall_inner

//go:linkname locked_os_thread runtime.LockedOSThread
export let locked_os_thread = locked_os_thread_inner

//go:linkname xadduintptr runtime.Xadduintptr
export let xadduintptr = atomic::xadduintptr

//go:linkname read_random_failed runtime.ReadRandomFailed
export let read_random_failed = &read_random_failed_inner

//go:linkname fastlog2 runtime.Fastlog2
export let fastlog2 = fastlog2_inner

//go:linkname parse_byte_count runtime.ParseByteCount
export let parse_byte_count = parse_byte_count_inner

//go:linkname nanotime runtime.Nanotime
export let nanotime = nanotime_inner

//go:linkname cputicks runtime.Cputicks
export let cputicks = cputicks_inner

//go:linkname cycles_per_second runtime.CyclesPerSecond
export let cycles_per_second = pprof_cycles_per_second

//go:linkname netpoll_break runtime.NetpollBreak
export let netpoll_break = netpoll_break_inner

//go:linkname usleep runtime.Usleep
export let usleep = usleep_inner

//go:linkname phys_page_size runtime.PhysPageSize
export let phys_page_size = phys_page_size_inner

//go:linkname phys_huge_page_size runtime.PhysHugePageSize
export let phys_huge_page_size = phys_huge_page_size_inner

//go:linkname netpoll_generic_init runtime.NetpollGenericInit
export let netpoll_generic_init = netpoll_generic_init_inner

//go:linkname memmove runtime.Memmove
export let memmove = memmove_inner

//go:linkname memclr_no_heap_pointers runtime.MemclrNoHeapPointers
export let memclr_no_heap_pointers = memclr_no_heap_pointers_inner

//go:linkname cgo_check_pointer runtime.CgoCheckPointer
export let cgo_check_pointer = cgo_check_pointer_inner

export const CRASH_STACK_IMPLEMENTED = CRASH_STACK_IMPLEMENTED_inner

export const TRACEBACK_INNER_FRAMES = TRACEBACK_INNER_FRAMES_inner

export const TRACEBACK_OUTER_FRAMES = TRACEBACK_OUTER_FRAMES_inner

//go:linkname lock_partial_order runtime.LockPartialOrder
export let lock_partial_order = lock_partial_order_inner

export alias TimeTimer = TimeTimer_inner

export type LockRank = LockRank_inner

export function (l: LockRank).string() -> string {
    return (l as LockRank_inner).string()
}

export const PREEMPT_M_SUPPORTED = PREEMPT_M_SUPPORTED_inner

export struct LFNode {
    export next: uint64,
    export pushcnt: uintptr,
}

//go:linkname lf_stack_push runtime.LFStackPush
export function lf_stack_push(head: &uint64, node: &LFNode) {
    (head as &Lfstack).push(node as unsafe::Pointer as &Lfnode)
}

//go:linkname lf_stack_pop runtime.LFStackPop
export function lf_stack_pop(head: &uint64) -> &LFNode {
    return (head as &Lfstack).pop() as &LFNode
}

//go:linkname lf_node_validate runtime.LFNodeValidate
export function lf_node_validate(node: &LFNode) {
    lfnode_validate(node as unsafe::Pointer as &Lfnode)
}

//go:linkname netpoll runtime.Netpoll
export function netpoll(delta: int64) {
    systemstack(function() {
        netpoll_inner(delta)
    })
}

//go:linkname pointer_mask runtime.PointerMask
export function pointer_mask(x: any) -> [byte] {
    let mutable ret: [byte] = nil
    systemstack(function() {
        ret = pointer_mask_inner(x)
    })
    return ret
}

//go:linkname run_sched_local_queue_test runtime.RunSchedLocalQueueTest
export function run_sched_local_queue_test() {
    let pp = &P {}
    let mutable gs = ([G_inner])::with_length(pp.runq.length())
    escape(gs)
    {
        let mutable i = 0
        while i < pp.runq.length() {
            {
                let (g, _) = runqget(pp)
                if g != nil {
                    throw("runq is not empty initially")
                }
            }
            {
                let mutable j = 0
                while j < i {
                    runqput(pp, &gs[i], false)
                    j += 1
                }
            }
            {
                let mutable j = 0
                while j < i {
                    {
                        let (g, _) = runqget(pp)
                        if g != &gs[i] {
                            print("bad element at iter ", i, "/", j, "\n")
                            throw("bad element")
                        }
                    }
                    j += 1
                }
            }
            {
                let (g, _) = runqget(pp)
                if g != nil {
                    throw("runq is not empty afterwards")
                }
            }
            i += 1
        }
    }
}

//go:linkname run_sched_local_queue_steal_test runtime.RunSchedLocalQueueStealTest
export function run_sched_local_queue_steal_test() {
    let p1 = &P {}
    let p2 = &P {}
    let mutable gs = ([G_inner])::with_length(p1.runq.length())
    escape(gs)
    {
        let mutable i = 0
        while i < p1.runq.length() {
            {
                let mutable j = 0
                while j < i {
                    gs[j].sig = 0
                    runqput(p1, &gs[j], false)
                    j += 1
                }
            }
            let mutable gp = runqsteal(p2, p1, true)
            let mutable s = 0
            if gp != nil {
                s += 1
                gp.sig += 1
            }
            loop {
                (gp, _) = runqget(p2)
                if gp == nil {
                    break
                }
                s += 1
                gp.sig += 1
            }
            loop {
                (gp, _) = runqget(p1)
                if gp == nil {
                    break
                }
                gp.sig += 1
            }
            {
                let mutable j = 0
                while j < i {
                    if gs[j].sig != 1 {
                        print("bad element ", j, "(", gs[j].sig, ") at iter ", i, "\n")
                        throw("bad element")
                    }
                    j += 1
                }
            }
            if s != i / 2 and s != i / 2 + 1 {
                print("bad steal ", s, ", want ", i / 2, " or ", i / 2 + 1, ", iter ", i, "\n")
                throw("bad steal")
            }
            i += 1
        }
    }
}

//go:linkname run_sched_local_queue_empty_test runtime.RunSchedLocalQueueEmptyTest
export function run_sched_local_queue_empty_test(iters: integer) {
    let done = Channel<boolean>::new(1)
    let p = &P {}
    let mutable gs = ([G_inner])::with_length(2)
    escape(gs)
    let mutable ready = &uint32::zero()
    {
        let mutable i = 0
        while i < iters {
            *ready = 0
            let next0 = i & 1 == 0
            let next1 = i & 2 == 0
            runqput(p, &gs[0], next0)
            concurrently { function() {
                {
                    atomic::xadd(ready, 1)
                    while atomic::load(ready) != 2 {
                    }
                }
                if runqempty(p) {
                    println("next:", next0, next1)
                    throw("queue is empty")
                }
                done.send(true)
            }() }
            {
                atomic::xadd(ready, 1)
                while atomic::load(ready) != 2 {
                }
            }
            runqput(p, &gs[1], next1)
            runqget(p)
            done.receive()
            runqget(p)
            i += 1
        }
    }
}

//go:linkname string_hash runtime.StringHash
export let string_hash = string_hash_inner

//go:linkname bytes_hash runtime.BytesHash
export let bytes_hash = bytes_hash_inner

//go:linkname int32_hash runtime.Int32Hash
export let int32_hash = int32_hash_inner

//go:linkname int64_hash runtime.Int64Hash
export let int64_hash = int64_hash_inner

//go:linkname mem_hash runtime.MemHash
export let mem_hash = memhash

//go:linkname mem_hash32 runtime.MemHash32
export let mem_hash32 = memhash32

//go:linkname mem_hash64 runtime.MemHash64
export let mem_hash64 = memhash64

//go:linkname eface_hash runtime.EfaceHash
export let eface_hash = eface_hash_inner

//go:linkname iface_hash runtime.IfaceHash
export let iface_hash = iface_hash_inner

//go:linkname use_aeshash runtime.UseAeshash
export let use_aeshash = &maps::use_aeshash

//go:linkname memclr_bytes runtime.MemclrBytes
export function memclr_bytes(mutable b: [byte]) {
    let s = (&b) as unsafe::Pointer as &Slice
    memclr_no_heap_pointers_inner(s.array, s.len as uintptr)
}

export const HASH_LOAD = HASH_LOAD_inner

//go:linkname gostring_w runtime.GostringW
// entry point for testing
export function gostring_w(mutable w: [uint16]) -> string {
    let mutable s: string = ""
    systemstack(function() {
        s = gostringw(&w[0])
    })
    return s
}

//go:linkname open runtime.Open
export let open = open_inner

//go:linkname close runtime.Close
export let close = closefd

//go:linkname read runtime.Read
export let read = read_inner

//go:linkname write runtime.Write
export let write = write_inner

//go:linkname envs runtime.Envs
export function envs() -> [string] {
    return envs_inner
}

//go:linkname set_envs runtime.SetEnvs
export function set_envs(e: [string]) {
    envs_inner = e
}

export const PTR_SIZE = goarch::PTR_SIZE

export const CLOBBERDEAD_PTR = CLOBBERDEAD_PTR_inner

//go:linkname clobberfree runtime.Clobberfree
export function clobberfree() -> boolean {
    return debug.clobberfree != 0
}

//go:linkname force_gc_period runtime.ForceGCPeriod
export let force_gc_period = &forcegcperiod

//go:linkname set_traceback_env runtime.SetTracebackEnv
// set_traceback_env is like runtime/debug.SetTraceback, but it raises
// the "environment" traceback level, so later calls to
// debug.SetTraceback (e.g., from testing timeouts) can't lower it.
export function set_traceback_env(level: string) {
    set_traceback(level)
    traceback_env = traceback_cache
}

//go:linkname read_unaligned64 runtime.ReadUnaligned64
export let read_unaligned64 = read_unaligned64_inner

//go:linkname count_pages_in_use runtime.CountPagesInUse
export function count_pages_in_use() -> (uintptr, uintptr) {
    let mutable pages_in_use: uintptr = 0
    let mutable counted: uintptr = 0
    let stw = stop_the_world(STW_FOR_TEST_COUNT_PAGES_IN_USE)
    pages_in_use = mheap_.pages_in_use.load()
    for s in mheap_.allspans {
        if s.state.get() == M_SPAN_IN_USE {
            counted += s.npages
        }
    }
    start_the_world(stw)
    return (pages_in_use, counted)
}

//go:linkname blocksampled runtime.Blocksampled
export function blocksampled(cycles: int64, rate: int64) -> boolean {
    return blocksampled_inner(cycles, rate)
}

//go:linkname cheaprand runtime.Cheaprand
export function cheaprand() -> uint32 {
    return cheaprand_inner()
}

//go:linkname cheaprand64 runtime.Cheaprand64
export function cheaprand64() -> int64 {
    return cheaprand64_inner()
}

//go:linkname fastrand runtime.Fastrand
export function fastrand() -> uint32 {
    return rand() as uint32
}

//go:linkname fastrand64 runtime.Fastrand64
export function fastrand64() -> uint64 {
    return rand()
}

//go:linkname fastrandn runtime.Fastrandn
export function fastrandn(n: uint32) -> uint32 {
    return randn(n)
}

export type ProfBuf = ProfBuf_inner

//go:linkname new_prof_buf runtime.NewProfBuf
export function new_prof_buf(hdrsize: integer, bufwords: integer, tags: integer) -> &ProfBuf {
    return new_prof_buf_inner(hdrsize, bufwords, tags) as &ProfBuf
}

export function (p: &ProfBuf).write(tag: &unsafe::Pointer, now: int64, hdr: [uint64], stk: [uintptr]) {
    (p as &ProfBuf_inner).write(tag, now, hdr, stk)
}

export const PROF_BUF_BLOCKING = PROF_BUF_BLOCKING_inner

export const PROF_BUF_NON_BLOCKING = PROF_BUF_NON_BLOCKING_inner

export function (p: &ProfBuf).read(mode: ProfBufReadMode) -> ([uint64], [unsafe::Pointer], boolean) {
    return (p as &ProfBuf_inner).read(mode)
}

export function (p: &ProfBuf).close() {
    (p as &ProfBuf_inner).close()
}

export alias CPUStats = CpuStats

//go:linkname read_cpu_stats runtime.ReadCPUStats
export function read_cpu_stats() -> CPUStats {
    return work.cpu_stats
}

//go:linkname read_metrics_slow runtime.ReadMetricsSlow
export function read_metrics_slow(mem_stats: &MemStats, samplesp: unsafe::Pointer, len: integer, cap: integer) {
    let stw = stop_the_world(STW_FOR_TEST_READ_METRICS_SLOW)
    metrics_lock()
    init_metrics()
    systemstack(function() {
        getg_inner().racectx = getg_inner().m.curg.racectx
        read_metrics_locked(samplesp, len, cap)
        readmemstats_m(mem_stats)
        read_metrics_locked(samplesp, len, cap)
        getg_inner().racectx = 0
    })
    metrics_unlock()
    start_the_world(stw)
}

//go:linkname double_check_read_mem_stats runtime.DoubleCheckReadMemStats
export let double_check_read_mem_stats = &double_check_read_mem_stats_inner

//go:linkname read_mem_stats_slow runtime.ReadMemStatsSlow
// read_mem_stats_slow returns both the runtime-computed MemStats and
// MemStats accumulated by scanning the heap.
export function read_mem_stats_slow() -> (MemStats, MemStats) {
    let mutable base = MemStats {}
    let mutable slow = MemStats {}
    let stw = stop_the_world(STW_FOR_TEST_READ_MEM_STATS_SLOW)
    systemstack(function() {
        getg_inner().m.mallocing += 1
        readmemstats_m(&base)
        slow = base
        slow.alloc = 0
        slow.total_alloc = 0
        slow.mallocs = 0
        slow.frees = 0
        slow.heap_released = 0
        let mutable by_size: [struct { export mallocs: uint64, export frees: uint64 }; gc_pkg::NUM_SIZE_CLASSES] = ([struct { export mallocs: uint64, export frees: uint64 }; 68])::zero()
        for s in mheap_.allspans {
            if s.state.get() != M_SPAN_IN_USE {
                continue
            }
            if s.is_unused_user_arena_chunk() {
                continue
            }
            {
                let sizeclass = s.spanclass.sizeclass()
                if sizeclass == 0 {
                    slow.mallocs += 1
                    slow.alloc += s.elemsize as uint64
                } else {
                    slow.mallocs += s.alloc_count as uint64
                    slow.alloc += (s.alloc_count as uint64) * (s.elemsize as uint64)
                    by_size[sizeclass].mallocs += s.alloc_count as uint64
                }
            }
        }
        let mutable m = HeapStatsDelta {}
        memstats.heap_stats.unsafe_read(&m)
        let mutable small_free: uint64 = 0
        {
            let mutable i = 0
            while i < gc_pkg::NUM_SIZE_CLASSES {
                slow.frees += m.small_free_count[i]
                by_size[i].frees += m.small_free_count[i]
                by_size[i].mallocs += m.small_free_count[i]
                small_free += m.small_free_count[i] * (gc_pkg::size_class_to_size[i] as uint64)
                i += 1
            }
        }
        slow.frees += m.tiny_alloc_count + m.large_free_count
        slow.mallocs += slow.frees
        slow.total_alloc = slow.alloc + m.large_free + small_free
        for i in 0..<slow.by_size.length() {
            slow.by_size[i].mallocs = by_size[i].mallocs
            slow.by_size[i].frees = by_size[i].frees
        }
        {
            let mutable i = mheap_.pages.start
            while i < mheap_.pages.end {
                let mutable chunk = mheap_.pages.try_chunk_of(i)
                if chunk == nil {
                    i += 1
                    continue
                }
                let pg = chunk.scavenged_field.popcnt_range(0, PALLOC_CHUNK_PAGES_inner)
                slow.heap_released += (pg as uint64) * PAGE_SIZE_inner_2
                i += 1
            }
        }
        for p in allp {
            let pg = sys::ones_count64(p.pcache.cache_field & p.pcache.scav_field)
            slow.heap_released += (pg as uint64) * PAGE_SIZE_inner_2
        }
        getg_inner().m.mallocing -= 1
    })
    start_the_world(stw)
    return (base, slow)
}

//go:linkname shrink_stack_and_verify_frame_pointers runtime.ShrinkStackAndVerifyFramePointers
// shrink_stack_and_verify_frame_pointers attempts to shrink the stack of the current task
// and verifies that unwinding the new stack doesn't crash, even if the old
// stack has been freed or reused (simulated via poisoning).
export function shrink_stack_and_verify_frame_pointers() {
    let before = stack_poison_copy_inner
    defer function() {
        stack_poison_copy_inner = before
    }()
    stack_poison_copy_inner = 1
    let gp = getg_inner()
    systemstack(function() {
        shrinkstack(gp)
    })
    fp_callers(([uintptr])::with_length(1024))
}

export type StackPoisonCopyRestore = integer

export function (s: StackPoisonCopyRestore).restore() {
    stack_poison_copy_inner = s as integer
}

//go:linkname stack_poison_copy runtime.StackPoisonCopy
export function stack_poison_copy() -> StackPoisonCopyRestore {
    let before = stack_poison_copy_inner
    stack_poison_copy_inner = 1
    return before as StackPoisonCopyRestore
}

//go:linkname block_on_system_stack runtime.BlockOnSystemStack
// block_on_system_stack switches to the system stack, prints "x\n" to
// stderr, and blocks in a stack containing
// "runtime.blockOnSystemStackInternal".
export function block_on_system_stack() {
    systemstack(block_on_system_stack_internal)
}

//go:linkname block_on_system_stack_internal runtime.blockOnSystemStackInternal
function block_on_system_stack_internal() {
    print("x\n")
    lock_inner(&deadlock)
    lock_inner(&deadlock)
}

export struct RWMutex {
    rw: Rwmutex,
}

export function (mutable rw: &RWMutex).init() {
    rw.rw.init(LOCK_RANK_TEST_R, LOCK_RANK_TEST_R_INTERNAL, LOCK_RANK_TEST_W)
}

export function (mutable rw: &RWMutex).r_lock() {
    rw.rw.rlock()
}

export function (mutable rw: &RWMutex).r_unlock() {
    rw.rw.runlock()
}

export function (mutable rw: &RWMutex).lock() {
    rw.rw.lock()
}

export function (mutable rw: &RWMutex).unlock() {
    rw.rw.unlock()
}

//go:linkname lock_os_counts runtime.LockOSCounts
export function lock_os_counts() -> (uint32, uint32) {
    let gp = getg_inner()
    if gp.m.locked_ext + gp.m.locked_int == 0 {
        if gp.lockedm != 0 {
            panic("lockedm on non-locked goroutine")
        }
    } else {
        if gp.lockedm == 0 {
            panic("nil lockedm on locked goroutine")
        }
    }
    return (gp.m.locked_ext, gp.m.locked_int)
}

//go:linkname traceback_systemstack runtime.TracebackSystemstack
//go:noinline
export function traceback_systemstack(stk: [uintptr], i: integer) -> integer {
    if i == 0 {
        let pc = sys::get_caller_pc()
        let sp = sys::get_caller_sp()
        let mutable u = Unwinder {}
        u.init_at(pc, sp, 0, getg_inner(), UNWIND_JUMP_STACK)
        return traceback_p_cs(&u, 0, stk)
    }
    let mutable n = 0
    systemstack(function() {
        n = traceback_systemstack(stk, i - 1)
    })
    return n
}

//go:linkname keep_n_arena_hints runtime.KeepNArenaHints
export function keep_n_arena_hints(n: integer) {
    let mutable hint = mheap_.arena_hints
    {
        let mutable i = 1
        while i < n {
            hint = hint.next
            if hint == nil {
                return
            }
            i += 1
        }
    }
    hint.next = nil
}

//go:linkname map_next_arena_hint runtime.MapNextArenaHint
// map_next_arena_hint reserves a page at the next arena growth hint,
// preventing the arena from growing there, and returns the range of
// addresses that are no longer viable.
// This may fail to reserve memory. If it fails, it still returns the
// address range it attempted to reserve.
export function map_next_arena_hint() -> (uintptr, uintptr, boolean) {
    let mutable start: uintptr = 0
    let mutable end: uintptr = 0
    let mutable ok: boolean = false
    let hint = mheap_.arena_hints
    let mutable addr = hint.addr
    if hint.down {
        (start, end) = (addr - HEAP_ARENA_BYTES, addr)
        addr -= phys_page_size_inner
    } else {
        (start, end) = (addr, addr + HEAP_ARENA_BYTES)
    }
    let got = sys_reserve(addr as unsafe::Pointer, phys_page_size_inner, "")
    ok = addr == got as uintptr
    if not ok {
        sys_unreserve(got, phys_page_size_inner)
    }
    return (start, end, ok)
}

//go:linkname next_arena_hint runtime.NextArenaHint
export function next_arena_hint() -> (uintptr, boolean) {
    if mheap_.arena_hints == nil {
        return (0, false)
    }
    return (mheap_.arena_hints.addr, true)
}

export alias G = G_inner

export alias Sudog = Sudog_inner

export alias XRegPerG = XRegPerG_inner

//go:linkname getg runtime.Getg
export function getg() -> &G {
    return getg_inner()
}

//go:linkname goid runtime.Goid
export function goid() -> uint64 {
    return getg_inner().goid
}

//go:linkname g_is_waiting_on_mutex runtime.GIsWaitingOnMutex
export function g_is_waiting_on_mutex(gp: &G) -> boolean {
    return readgstatus(gp) == GWAITING and gp.waitreason.is_mutex_wait()
}

//go:linkname cas_g_status_always_track runtime.CasGStatusAlwaysTrack
export let cas_g_status_always_track = &casgstatus_always_track

//go:linkname panic_for_testing runtime.PanicForTesting
//go:noinline
export function panic_for_testing(b: [byte], i: integer) -> byte {
    return unexported_panic_for_testing(b, i)
}

//go:linkname unexported_panic_for_testing runtime.unexportedPanicForTesting
//go:noinline
function unexported_panic_for_testing(b: [byte], i: integer) -> byte {
    return b[i]
}

//go:linkname g0_stack_overflow runtime.G0StackOverflow
export function g0_stack_overflow() {
    systemstack(function() {
        let mutable g0 = getg_inner()
        let sp = sys::get_caller_sp()
        g0.stack.lo = sp - 4096 - STACK_SYSTEM
        g0.stackguard0 = g0.stack.lo + STACK_GUARD
        g0.stackguard1 = g0.stackguard0
        stack_overflow(nil)
    })
}

//go:linkname stack_overflow runtime.stackOverflow
function stack_overflow(x: &byte) {
    let mutable buf: [byte; 256] = ([byte; 256])::zero()
    stack_overflow(&buf[0])
}

//go:linkname run_getg_thread_switch_test runtime.RunGetgThreadSwitchTest
export function run_getg_thread_switch_test() {
    let ch = Channel<integer>::new()
    concurrently { function(ch: Channel<integer>) {
        ch.send(5)
        lock_os_thread()
    }(ch) }
    let g1 = getg_inner()
    ch.receive()
    let g2 = getg_inner()
    if g1 != g2 {
        panic("g1 != g2")
    }
    let g3 = getg_inner()
    if g1 != g3 {
        panic("g1 != g3")
    }
}

//go:linkname freegc runtime.Freegc
// Expose freegc for testing.
export function freegc(p: unsafe::Pointer, size: uintptr, noscan: boolean) {
    freegc_inner(p, size, noscan)
}

//go:linkname assist_credit runtime.AssistCredit
// Expose gcAssistBytes for the current g for testing.
export function assist_credit() -> int64 {
    let mutable assist_g = getg_inner()
    if assist_g.m.curg != nil {
        assist_g = assist_g.m.curg
    }
    return assist_g.gc_assist_bytes
}

//go:linkname gc_blacken_enable runtime.GcBlackenEnable
// Expose gcBlackenEnabled for testing.
export function gc_blacken_enable() -> boolean {
    return gc_blacken_enabled != 0
}

export const SIZE_SPECIALIZED_MALLOC_ENABLED = SIZE_SPECIALIZED_MALLOC_ENABLED_inner

export const RUNTIME_FREEGC_ENABLED = RUNTIME_FREEGC_ENABLED_inner

export const PAGE_SIZE = PAGE_SIZE_inner_2

export const PALLOC_CHUNK_PAGES = PALLOC_CHUNK_PAGES_inner

export const PAGE_ALLOC64_BIT = PAGE_ALLOC64_BIT_inner

export const PALLOC_SUM_BYTES = PALLOC_SUM_BYTES_inner

// Expose pallocSum for testing.
export type PallocSum = PallocSum_inner

//go:linkname pack_palloc_sum runtime.PackPallocSum
export function pack_palloc_sum(start: uint, max: uint, end: uint) -> PallocSum {
    return pack_palloc_sum_inner(start, max, end) as PallocSum
}

export function (m: PallocSum).start() -> uint {
    return (m as PallocSum_inner).start()
}

export function (m: PallocSum).max() -> uint {
    return (m as PallocSum_inner).max()
}

export function (m: PallocSum).end() -> uint {
    return (m as PallocSum_inner).end()
}

// Expose pallocBits for testing.
export type PallocBits = PallocBits_inner

export function (b: &PallocBits).find(npages: uintptr, search_idx: uint) -> (uint, uint) {
    return (b as &PallocBits_inner).find(npages, search_idx)
}

export function (b: &PallocBits).alloc_range(i: uint, n: uint) {
    (b as &PallocBits_inner).alloc_range(i, n)
}

export function (b: &PallocBits).free(i: uint, n: uint) {
    (b as &PallocBits_inner).free(i, n)
}

export function (b: &PallocBits).summarize() -> PallocSum {
    return (b as &PallocBits_inner).summarize() as PallocSum
}

export function (b: &PallocBits).popcnt_range(i: uint, n: uint) -> uint {
    return (b as &PageBits).popcnt_range(i, n)
}

//go:linkname summarize_slow runtime.SummarizeSlow
// summarize_slow is a slow but more obviously correct implementation
// of (*pallocBits).summarize. Used for testing.
export function summarize_slow(b: &PallocBits) -> PallocSum {
    let mutable start: uint = 0
    let mutable most: uint = 0
    let mutable end: uint = 0
    const N = (b.length() as uint) * 64
    while start < N and (b as &PageBits).get(start) == 0 {
        start += 1
    }
    while end < N and (b as &PageBits).get(N - end - 1) == 0 {
        end += 1
    }
    let mutable run = 0 as uint
    {
        let mutable i = 0 as uint
        while i < N {
            if (b as &PageBits).get(i) == 0 {
                run += 1
            } else {
                run = 0
            }
            most = max(most, run)
            i += 1
        }
    }
    return pack_palloc_sum(start, most, end)
}

//go:linkname find_bit_range64 runtime.FindBitRange64
// Expose non-trivial helpers for testing.
export function find_bit_range64(c: uint64, n: uint) -> uint {
    return find_bit_range64_inner(c, n)
}

//go:linkname diff_palloc_bits runtime.DiffPallocBits
// Given two PallocBits, returns a set of bit ranges where
// they differ.
export function diff_palloc_bits(a: &PallocBits, b: &PallocBits) -> [BitRange] {
    let mutable ba = a as &PageBits
    let mutable bb = b as &PageBits
    let mutable d: [BitRange] = nil
    let mutable base = 0 as uint
    let mutable size = 0 as uint
    {
        let mutable i = 0 as uint
        while i < (ba.length() as uint) * 64 {
            if ba.get(i) != bb.get(i) {
                if size == 0 {
                    base = i
                }
                size += 1
            } else {
                if size != 0 {
                    d = d.appending(BitRange { i: base, n: size })
                }
                size = 0
            }
            i += 1
        }
    }
    if size != 0 {
        d = d.appending(BitRange { i: base, n: size })
    }
    return d
}

//go:linkname stringify_palloc_bits runtime.StringifyPallocBits
// stringify_palloc_bits gets the bits in the bit range r from b,
// and returns a string containing the bits as ASCII 0 and 1
// characters.
export function stringify_palloc_bits(b: &PallocBits, r: BitRange) -> string {
    let mutable str = ""
    {
        let mutable j = r.i
        while j < r.i + r.n {
            if (b as &PageBits).get(j) != 0 {
                str += "1"
            } else {
                str += "0"
            }
            j += 1
        }
    }
    return str
}

// Expose pallocData for testing.
export type PallocData = PallocData_inner

export function (d: &PallocData).find_scavenge_candidate(search_idx: uint, min: uintptr, max: uintptr) -> (uint, uint) {
    return (d as &PallocData_inner).find_scavenge_candidate(search_idx, min, max)
}

export function (d: &PallocData).alloc_range(i: uint, n: uint) {
    (d as &PallocData_inner).alloc_range(i, n)
}

export function (d: &PallocData).scavenged_set_range(i: uint, n: uint) {
    (d as &PallocData_inner).scavenged_field.set_range(i, n)
}

export function (d: &PallocData).palloc_bits() -> &PallocBits {
    return (&(d as &PallocData_inner).palloc_bits_field) as &PallocBits
}

export function (d: &PallocData).scavenged() -> &PallocBits {
    return (&(d as &PallocData_inner).scavenged_field) as &PallocBits
}

//go:linkname fill_aligned runtime.FillAligned
// Expose fillAligned for testing.
export function fill_aligned(x: uint64, m: uint) -> uint64 {
    return fill_aligned_inner(x, m)
}

// Expose pageCache for testing.
export type PageCache = PageCache_inner

export const PAGE_CACHE_PAGES = PAGE_CACHE_PAGES_inner

//go:linkname new_page_cache runtime.NewPageCache
export function new_page_cache(base: uintptr, cache: uint64, scav: uint64) -> PageCache {
    return PageCache_inner { base_field: base, cache_field: cache, scav_field: scav } as PageCache
}

export function (c: &PageCache).empty() -> boolean {
    return (c as &PageCache_inner).empty()
}

export function (c: &PageCache).base() -> uintptr {
    return (c as &PageCache_inner).base_field
}

export function (c: &PageCache).cache() -> uint64 {
    return (c as &PageCache_inner).cache_field
}

export function (c: &PageCache).scav() -> uint64 {
    return (c as &PageCache_inner).scav_field
}

export function (c: &PageCache).alloc(npages: uintptr) -> (uintptr, uintptr) {
    return (c as &PageCache_inner).alloc(npages)
}

export function (c: &PageCache).flush(s: &PageAlloc) {
    let mutable cp = c as &PageCache_inner
    let sp = s as &PageAlloc_inner
    systemstack(function() {
        lock_inner(sp.mheap_lock)
        cp.flush(sp)
        unlock_inner(sp.mheap_lock)
    })
}

// Expose chunk index type.
export type ChunkIdx = ChunkIdx_inner

// Expose pageAlloc for testing. Note that because pageAlloc is
// not in the heap, so is PageAlloc.
export type PageAlloc = PageAlloc_inner

export function (p: &PageAlloc).alloc(npages: uintptr) -> (uintptr, uintptr) {
    let mutable pp = p as &PageAlloc_inner
    let mutable addr: uintptr = 0
    let mutable scav: uintptr = 0
    systemstack(function() {
        lock_inner(pp.mheap_lock)
        (addr, scav) = pp.alloc(npages)
        unlock_inner(pp.mheap_lock)
    })
    return (addr, scav)
}

export function (p: &PageAlloc).alloc_to_cache() -> PageCache {
    let mutable pp = p as &PageAlloc_inner
    let mutable c = PageCache {}
    systemstack(function() {
        lock_inner(pp.mheap_lock)
        c = pp.alloc_to_cache() as PageCache
        unlock_inner(pp.mheap_lock)
    })
    return c
}

export function (p: &PageAlloc).free(base: uintptr, npages: uintptr) {
    let mutable pp = p as &PageAlloc_inner
    systemstack(function() {
        lock_inner(pp.mheap_lock)
        pp.free(base, npages)
        unlock_inner(pp.mheap_lock)
    })
}

export function (p: &PageAlloc).bounds() -> (ChunkIdx, ChunkIdx) {
    return ((p as &PageAlloc_inner).start as ChunkIdx, (p as &PageAlloc_inner).end as ChunkIdx)
}

export function (p: &PageAlloc).scavenge(nbytes: uintptr) -> uintptr {
    let mutable r: uintptr = 0
    let mutable pp = p as &PageAlloc_inner
    systemstack(function() {
        r = pp.scavenge(nbytes, nil, true)
    })
    return r
}

export function (p: &PageAlloc).in_use() -> [AddrRange] {
    let mutable ranges = ([AddrRange])::with_capacity(p.in_use_field.ranges.length())
    for r in p.in_use_field.ranges {
        ranges = ranges.appending(AddrRange { addr_range: r })
    }
    return ranges
}

// Returns nil if the PallocData's L2 is missing.
export function (p: &PageAlloc).palloc_data(i: ChunkIdx) -> &PallocData {
    let ci = i as ChunkIdx_inner
    return (p as &PageAlloc_inner).try_chunk_of(ci) as &PallocData
}

// AddrRange is a wrapper around addrRange for testing.
export struct AddrRange {
    addr_range: AddrRange_inner,
}

function (self_recv: AddrRange).contains(addr: uintptr) -> boolean {
    return self_recv.addr_range.contains(addr)
}

function (self_recv: AddrRange).remove_greater_equal(addr: uintptr) -> AddrRange_inner {
    return self_recv.addr_range.remove_greater_equal(addr)
}

function (self_recv: AddrRange).subtract(b: AddrRange_inner) -> AddrRange_inner {
    return self_recv.addr_range.subtract(b)
}

function (self_recv: &AddrRange).take_from_back(len: uintptr, align: byte) -> (uintptr, boolean) {
    return self_recv.addr_range.take_from_back(len, align)
}

function (self_recv: &AddrRange).take_from_front(len: uintptr, align: byte) -> (uintptr, boolean) {
    return self_recv.addr_range.take_from_front(len, align)
}

//go:linkname make_addr_range runtime.MakeAddrRange
// make_addr_range creates a new address range.
export function make_addr_range(base: uintptr, limit: uintptr) -> AddrRange {
    return AddrRange { addr_range: make_addr_range_inner(base, limit) }
}

// AddrRange.base returns the virtual base address of the address range.
export function (a: AddrRange).base() -> uintptr {
    return a.addr_range.base.addr()
}

// Base returns the virtual address of the limit of the address range.
export function (a: AddrRange).limit() -> uintptr {
    return a.addr_range.limit.addr()
}

// AddrRange.equals returns true if the two address ranges are exactly equal.
export function (a: AddrRange).equals(b: AddrRange) -> boolean {
    return a == b
}

// AddrRange.size returns the size in bytes of the address range.
export function (a: AddrRange).size() -> uintptr {
    return a.addr_range.size()
}

//go:linkname test_sys_stat runtime.testSysStat
// test_sys_stat is the sysStat passed to test versions of various
// runtime structures. We do actually have to keep track of this
// because otherwise memstats.mappedReady won't actually line up
// with other stats in the runtime during tests.
let mutable test_sys_stat = &memstats.other_sys

// AddrRanges is a wrapper around addrRanges for testing.
export struct AddrRanges {
    addr_ranges: AddrRanges_inner,
    mutable: boolean,
}

function (self_recv: &AddrRanges).clone_into(b: &AddrRanges_inner) {
    self_recv.addr_ranges.clone_into(b)
}

function (self_recv: &AddrRanges).contains(addr: uintptr) -> boolean {
    return self_recv.addr_ranges.contains(addr)
}

function (self_recv: &AddrRanges).find_addr_greater_equal(addr: uintptr) -> (uintptr, boolean) {
    return self_recv.addr_ranges.find_addr_greater_equal(addr)
}

function (self_recv: &AddrRanges).init(sys_stat: &SysMemStat) {
    self_recv.addr_ranges.init(sys_stat)
}

function (self_recv: &AddrRanges).remove_greater_equal(addr: uintptr) {
    self_recv.addr_ranges.remove_greater_equal(addr)
}

function (self_recv: &AddrRanges).remove_last(n_bytes: uintptr) -> AddrRange_inner {
    return self_recv.addr_ranges.remove_last(n_bytes)
}

//go:linkname new_addr_ranges runtime.NewAddrRanges
// new_addr_ranges creates a new empty addrRanges.
// Note that this initializes addrRanges just like in the
// runtime, so its memory is persistentalloc'd. Call this
// function sparingly since the memory it allocates is
// leaked.
// This AddrRanges is mutable, so we can test methods like
// Add.
export function new_addr_ranges() -> AddrRanges {
    let mutable r = AddrRanges_inner {}
    r.init(test_sys_stat)
    return AddrRanges { addr_ranges: r, mutable: true }
}

//go:linkname make_addr_ranges runtime.MakeAddrRanges
// make_addr_ranges creates a new addrRanges populated with
// the ranges in a.
// The returned AddrRanges is immutable, so methods like
// Add will fail.
export function make_addr_ranges(a: [AddrRange]...) -> AddrRanges {
    let mutable ranges = ([AddrRange_inner])::with_capacity(a.length())
    let mutable total = 0 as uintptr
    for r in a {
        ranges = ranges.appending(r.addr_range)
        total += r.size()
    }
    return AddrRanges { addr_ranges: AddrRanges_inner { ranges: ranges, total_bytes: total, sys_stat: test_sys_stat }, mutable: false }
}

// AddrRanges.ranges returns a copy of the ranges described by the
// addrRanges.
export function (a: &AddrRanges).ranges() -> [AddrRange] {
    let mutable result = ([AddrRange])::with_capacity(a.addr_ranges.ranges.length())
    for r in a.addr_ranges.ranges {
        result = result.appending(AddrRange { addr_range: r })
    }
    return result
}

// AddrRanges.find_succ returns the successor to base. See addrRanges.findSucc
// for more details.
export function (mutable a: &AddrRanges).find_succ(base: uintptr) -> integer {
    return a.addr_ranges.find_succ(base)
}

// AddrRanges.add adds a new AddrRange to the AddrRanges.
// The AddrRange must be mutable (i.e. created by NewAddrRanges),
// otherwise this method will throw.
export function (mutable a: &AddrRanges).add(r: AddrRange) {
    if not a.mutable {
        throw("attempt to mutate immutable AddrRanges")
    }
    a.addr_ranges.add(r.addr_range)
}

// AddrRanges.total_bytes returns the totalBytes field of the addrRanges.
export function (a: &AddrRanges).total_bytes() -> uintptr {
    return a.addr_ranges.total_bytes
}

// BitRange represents a range over a bitmap.
export struct BitRange {
    export i: uint,
    export n: uint,
}

//go:linkname new_page_alloc runtime.NewPageAlloc
// new_page_alloc creates a new page allocator for testing and
// initializes it with the scav and chunks maps. Each key in these maps
// represents a chunk index and each value is a series of bit ranges to
// set within each bitmap's chunk.
// The initialization of the pageAlloc preserves the invariant that if a
// scavenged bit is set the alloc bit is necessarily unset, so some
// of the bits described by scav may be cleared in the final bitmap if
// ranges in chunks overlap with them.
// scav is optional, and if nil, the scavenged bitmap will be cleared
// (as opposed to all 1s, which it usually is). Furthermore, every
// chunk index in scav must appear in chunks; ones that do not are
// ignored.
export function new_page_alloc(chunks: {ChunkIdx: [BitRange]}, scav: {ChunkIdx: [BitRange]}) -> &PageAlloc {
    let mutable p = &PageAlloc_inner {}
    p.init(&Mutex_inner {}, test_sys_stat, true)
    lock_init(p.mheap_lock, LOCK_RANK_MHEAP)
    for (i, init) in chunks {
        let addr = chunk_base(i as ChunkIdx_inner)
        systemstack(function() {
            lock_inner(p.mheap_lock)
            p.grow(addr, PALLOC_CHUNK_BYTES)
            unlock_inner(p.mheap_lock)
        })
        let ci = chunk_index(addr)
        let mutable chunk = p.chunk_of(ci)
        chunk.scavenged_field.clear_range(0, PALLOC_CHUNK_PAGES_inner)
        p.scav.index.alloc(ci, PALLOC_CHUNK_PAGES_inner)
        p.scav.index.free(ci, 0, PALLOC_CHUNK_PAGES_inner)
        if scav != nil {
            {
                let (scvg, ok) = scav[i]
                if ok {
                    for s in scvg {
                        if s.n != 0 {
                            chunk.scavenged_field.set_range(s.i, s.n)
                        }
                    }
                }
            }
        }
        for s in init {
            if s.n != 0 {
                chunk.alloc_range(s.i, s.n)
                p.scav.index.alloc(ci, s.n)
            }
        }
        systemstack(function() {
            lock_inner(p.mheap_lock)
            p.update(addr, PALLOC_CHUNK_PAGES_inner, false, false)
            unlock_inner(p.mheap_lock)
        })
    }
    return p as &PageAlloc
}

//go:linkname free_page_alloc runtime.FreePageAlloc
// free_page_alloc releases hard OS resources owned by the pageAlloc. Once this
// is called the pageAlloc may no longer be used. The object itself will be
// collected by the garbage collector once it is no longer live.
export function free_page_alloc(pp: &PageAlloc) {
    let mutable p = pp as &PageAlloc_inner
    if PAGE_ALLOC64_BIT_inner != 0 {
        {
            let mutable l = 0
            while l < SUMMARY_LEVELS {
                sys_unreserve((&p.summary[l][0]) as unsafe::Pointer, (p.summary[l].capacity() as uintptr) * PALLOC_SUM_BYTES_inner)
                l += 1
            }
        }
    } else {
        let mutable res_size = 0 as uintptr
        for s in p.summary {
            res_size += (s.capacity() as uintptr) * PALLOC_SUM_BYTES_inner
        }
        sys_unreserve((&p.summary[0][0]) as unsafe::Pointer, align_up_inner(res_size, phys_page_size_inner))
    }
    gc_controller.mapped_ready.add(-(p.summary_mapped_ready as int64))
    test_sys_stat.add(-(p.summary_mapped_ready as int64))
    sys_unreserve((&p.scav.index.chunks[0]) as unsafe::Pointer, (p.scav.index.chunks.capacity() as uintptr) * unsafe::sizeof(AtomicScavChunkData {}))
    for i in 0..<p.chunks.length() {
        {
            let x = p.chunks[i]
            if x != nil {
                p.chunks[i] = nil
                sys_free(x as unsafe::Pointer, unsafe::sizeof(*p.chunks[0]), test_sys_stat)
            }
        }
    }
}

//go:linkname base_chunk_idx runtime.BaseChunkIdx
// base_chunk_idx is a convenient chunkIdx value which works on both
// 64 bit and 32 bit platforms, allowing the tests to share code
// between the two.
// This should not be higher than 0x100*pallocChunkBytes to support
// mips and mipsle, which only have 31-bit address spaces.
export let base_chunk_idx = function() -> ChunkIdx {
    let mutable prefix: uintptr = 0
    if PAGE_ALLOC64_BIT_inner != 0 {
        prefix = 0xc000
    } else {
        prefix = 0x100
    }
    let mutable base_addr = prefix * PALLOC_CHUNK_BYTES
    if goos::IS_AIX != 0 {
        base_addr += ARENA_BASE_OFFSET
    }
    return chunk_index(base_addr) as ChunkIdx
}()

//go:linkname page_base runtime.PageBase
// page_base returns an address given a chunk index and a page index
// relative to that chunk.
export function page_base(c: ChunkIdx, page_idx: uint) -> uintptr {
    return chunk_base(c as ChunkIdx_inner) + (page_idx as uintptr) * PAGE_SIZE_inner_2
}

export struct BitsMismatch {
    export base: uintptr,
    export got: uint64,
    export want: uint64,
}

//go:linkname check_scavenged_bits_cleared runtime.CheckScavengedBitsCleared
export function check_scavenged_bits_cleared(mutable mismatches: [BitsMismatch]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    ok = true
    systemstack(function() {
        getg_inner().m.mallocing += 1
        lock_inner(&mheap_.lock)
        label 'chunk_loop:
        let mutable i = mheap_.pages.start
        while i < mheap_.pages.end {
            let chunk = mheap_.pages.try_chunk_of(i)
            if chunk == nil {
                i += 1
                continue
            }
            let cb = chunk_base(i)
            {
                let mutable j = 0
                while j < PALLOC_CHUNK_PAGES_inner / 64 {
                    let want = chunk.scavenged_field[j] & ~chunk.palloc_bits_field[j]
                    let got = chunk.scavenged_field[j]
                    if want != got {
                        ok = false
                        if n >= mismatches.length() {
                            break 'chunk_loop
                        }
                        mismatches[n] = BitsMismatch { base: cb + (j as uintptr) * 64 * PAGE_SIZE_inner_2, got: got, want: want }
                        n += 1
                    }
                    j += 1
                }
            }
            i += 1
        }
        unlock_inner(&mheap_.lock)
        getg_inner().m.mallocing -= 1
    })
    if RANDOMIZE_HEAP_BASE and mismatches.length() > 0 {
        let mutable affected_arenas = ({ArenaIdx: boolean})::new()
        for mismatch in mismatches {
            if mismatch.base > 0 {
                affected_arenas[arena_index(mismatch.base)] = true
            }
        }
        if affected_arenas.length() == 1 {
            ok = true
            for i in 0..<n {
                mismatches[i] = BitsMismatch {}
            }
        }
    }
    return (n, ok)
}

//go:linkname page_cache_pages_leaked runtime.PageCachePagesLeaked
export function page_cache_pages_leaked() -> uintptr {
    let mutable leaked: uintptr = 0
    let stw = stop_the_world(STW_FOR_TEST_PAGE_CACHE_PAGES_LEAKED)
    let deadp = allp[allp.length()..<allp.capacity()]
    for p in deadp {
        if p != nil {
            leaked += sys::ones_count64(p.pcache.cache_field) as uintptr
        }
    }
    start_the_world(stw)
    return leaked
}

//go:linkname proc_yield runtime.ProcYield
export let proc_yield = procyield

//go:linkname os_yield runtime.OSYield
export let os_yield = osyield

export alias Mutex = Mutex_inner

//go:linkname lock runtime.Lock
export let lock = lock_inner

//go:linkname unlock runtime.Unlock
export let unlock = unlock_inner

//go:linkname mutex_contended runtime.MutexContended
export let mutex_contended = mutex_contended_inner

//go:linkname sem_root_lock runtime.SemRootLock
export function sem_root_lock(addr: &uint32) -> &Mutex_inner {
    let mutable root = semtable.root_for(addr)
    return &root.lock
}

//go:linkname semacquire runtime.Semacquire
export let semacquire = semacquire_inner

//go:linkname semrelease1 runtime.Semrelease1
export let semrelease1 = semrelease1_inner

//go:linkname sem_nwait runtime.SemNwait
export function sem_nwait(addr: &uint32) -> uint32 {
    let mutable root = semtable.root_for(addr)
    return root.nwait.load()
}

export const SEM_TABLE_SIZE = SEM_TAB_SIZE

// SemTable is a wrapper around semTable exported for testing.
export struct SemTable {
    sem_table: SemTable_inner,
}

function (self_recv: &SemTable).root_for(addr: &uint32) -> &SemaRoot {
    return self_recv.sem_table.root_for(addr)
}

// SemTable.enqueue simulates enqueuing a waiter for a semaphore (or lock) at addr.
export function (mutable t: &SemTable).enqueue(addr: &uint32) {
    let mutable s = acquire_sudog()
    s.releasetime = 0
    s.acquiretime = 0
    s.ticket = 0
    t.sem_table.root_for(addr).queue(addr, s, false)
}

// SemTable.dequeue simulates dequeuing a waiter for a semaphore (or lock) at addr.
// Returns true if there actually was a waiter to be dequeued.
export function (mutable t: &SemTable).dequeue(addr: &uint32) -> boolean {
    let (s, _, _) = t.sem_table.root_for(addr).dequeue(addr)
    if s != nil {
        release_sudog(s)
        return true
    }
    return false
}

// mspan wrapper for testing.
export type MSpan = Mspan

//go:linkname alloc_m_span runtime.AllocMSpan
// Allocate an mspan for testing.
export function alloc_m_span() -> &MSpan {
    let mutable s: &Mspan = nil
    systemstack(function() {
        lock_inner(&mheap_.lock)
        s = mheap_.spanalloc.alloc() as &Mspan
        s.init(0, 0)
        unlock_inner(&mheap_.lock)
    })
    return s as &MSpan
}

//go:linkname free_m_span runtime.FreeMSpan
// Free an allocated mspan.
export function free_m_span(s: &MSpan) {
    systemstack(function() {
        lock_inner(&mheap_.lock)
        mheap_.spanalloc.free(s as unsafe::Pointer)
        unlock_inner(&mheap_.lock)
    })
}

//go:linkname m_span_count_alloc runtime.MSpanCountAlloc
export function m_span_count_alloc(ms: &MSpan, mutable bits: [byte]) -> integer {
    let mutable s = ms as &Mspan
    s.nelems = (bits.length() * 8) as uint16
    s.gcmark_bits = (&bits[0]) as unsafe::Pointer as &GcBits
    let result = s.count_alloc()
    s.gcmark_bits = nil
    return result
}

export const TIME_HIST_SUB_BUCKET_BITS = TIME_HIST_SUB_BUCKET_BITS_inner

export const TIME_HIST_NUM_SUB_BUCKETS = TIME_HIST_NUM_SUB_BUCKETS_inner

export const TIME_HIST_NUM_BUCKETS = TIME_HIST_NUM_BUCKETS_inner

export const TIME_HIST_MIN_BUCKET_BITS = TIME_HIST_MIN_BUCKET_BITS_inner

export const TIME_HIST_MAX_BUCKET_BITS = TIME_HIST_MAX_BUCKET_BITS_inner

export type TimeHistogram = TimeHistogram_inner

// TimeHistogram.count returns the counts for the given bucket, subBucket indices.
// Returns true if the bucket was valid, otherwise returns the counts
// for the overflow bucket if bucket > 0 or the underflow bucket if
// bucket < 0, and false.
export function (th: &TimeHistogram).count(bucket: integer, sub_bucket: integer) -> (uint64, boolean) {
    let mutable t = th as &TimeHistogram_inner
    if bucket < 0 {
        return (t.underflow.load(), false)
    }
    let i = bucket * TIME_HIST_NUM_SUB_BUCKETS + sub_bucket
    if i >= t.counts.length() {
        return (t.overflow.load(), false)
    }
    return (t.counts[i].load(), true)
}

export function (th: &TimeHistogram).record(duration: int64) {
    (th as &TimeHistogram_inner).record(duration)
}

//go:linkname time_histogram_metrics_buckets runtime.TimeHistogramMetricsBuckets
export let time_histogram_metrics_buckets = time_histogram_metrics_buckets_inner

//go:linkname set_int_arg_regs runtime.SetIntArgRegs
export function set_int_arg_regs(a: integer) -> integer {
    lock_inner(&finlock)
    let old = int_arg_regs
    if a >= 0 {
        int_arg_regs = a
    }
    unlock_inner(&finlock)
    return old
}

//go:linkname finalizer_g_asleep runtime.FinalizerGAsleep
export function finalizer_g_asleep() -> boolean {
    return fing_status.load() & FING_WAIT != 0
}

//go:linkname gc_test_move_stack_on_next_call runtime.GCTestMoveStackOnNextCall
// For GCTestMoveStackOnNextCall, it's important not to introduce an
// extra layer of call, since then there's a return before the "real"
// next call.
export let gc_test_move_stack_on_next_call = gc_test_move_stack_on_next_call_inner

//go:linkname gc_test_is_reachable runtime.GCTestIsReachable
// For GCTestIsReachable, it's important that we do this as a call so
// escape analysis can see through it.
export function gc_test_is_reachable(ptrs: [unsafe::Pointer]...) -> uint64 {
    return gc_test_is_reachable_inner(ptrs...)
}

//go:linkname gc_test_pointer_class runtime.GCTestPointerClass
// For GCTestPointerClass, it's important that we do this as a call so
// escape analysis can see through it.
// This is nosplit because gcTestPointerClass is.
//go:nosplit
export function gc_test_pointer_class(p: unsafe::Pointer) -> string {
    return gc_test_pointer_class_inner(p)
}

export const RACEENABLED = RACEENABLED_inner

export const GC_BACKGROUND_UTILIZATION = GC_BACKGROUND_UTILIZATION_inner

export const GC_GOAL_UTILIZATION = GC_GOAL_UTILIZATION_inner

export const DEFAULT_HEAP_MINIMUM = DEFAULT_HEAP_MINIMUM_inner

export const MEMORY_LIMIT_HEAP_GOAL_HEADROOM_PERCENT = MEMORY_LIMIT_HEAP_GOAL_HEADROOM_PERCENT_inner

export const MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM = MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM_inner

export struct GCController {
    gc_controller_state: GcControllerState,
}

function (self_recv: &GCController).add_globals(amount: int64) {
    self_recv.gc_controller_state.add_globals(amount)
}

function (self_recv: &GCController).add_scannable_stack(pp: &P, amount: int64) {
    self_recv.gc_controller_state.add_scannable_stack(pp, amount)
}

function (self_recv: &GCController).assign_waiting_gc_worker(pp: &P, now: int64) -> (boolean, int64) {
    return self_recv.gc_controller_state.assign_waiting_gc_worker(pp, now)
}

function (self_recv: &GCController).commit(is_sweep_done: boolean) {
    self_recv.gc_controller_state.commit(is_sweep_done)
}

function (self_recv: &GCController).enlist_worker() {
    self_recv.gc_controller_state.enlist_worker()
}

function (self_recv: &GCController).find_runnable_gc_worker(pp: &P, now: int64) -> (&G_inner, int64) {
    return self_recv.gc_controller_state.find_runnable_gc_worker(pp, now)
}

function (self_recv: &GCController).heap_goal_internal() -> (uint64, uint64) {
    return self_recv.gc_controller_state.heap_goal_internal()
}

function (self_recv: &GCController).init(gc_percent: int32, memory_limit: int64) {
    self_recv.gc_controller_state.init(gc_percent, memory_limit)
}

function (self_recv: &GCController).mark_worker_stop(mode: GcMarkWorkerMode, duration: int64) {
    self_recv.gc_controller_state.mark_worker_stop(mode, duration)
}

function (self_recv: &GCController).memory_limit_heap_goal() -> uint64 {
    return self_recv.gc_controller_state.memory_limit_heap_goal()
}

function (self_recv: &GCController).release_next_gc_mark_worker(pp: &P) {
    self_recv.gc_controller_state.release_next_gc_mark_worker(pp)
}

function (self_recv: &GCController).reset_live(bytes_marked: uint64) {
    self_recv.gc_controller_state.reset_live(bytes_marked)
}

function (self_recv: &GCController).set_gc_percent(in: int32) -> int32 {
    return self_recv.gc_controller_state.set_gc_percent(in)
}

function (self_recv: &GCController).set_memory_limit(in: int64) -> int64 {
    return self_recv.gc_controller_state.set_memory_limit(in)
}

function (self_recv: &GCController).trigger() -> (uint64, uint64) {
    return self_recv.gc_controller_state.trigger()
}

function (self_recv: &GCController).update(d_heap_live: int64, d_heap_scan: int64) {
    self_recv.gc_controller_state.update(d_heap_live, d_heap_scan)
}

//go:linkname new_gc_controller runtime.NewGCController
export function new_gc_controller(gc_percent: integer, memory_limit: int64) -> &GCController {
    let mutable g = escape(&GCController {})
    g.gc_controller_state.test = true
    g.gc_controller_state.init(gc_percent as int32, memory_limit)
    return g
}

export function (mutable c: &GCController).start_cycle(stack_size: uint64, globals_size: uint64, scannable_frac: float, gomaxprocs: integer) {
    let (mutable trigger, _) = c.gc_controller_state.trigger()
    if c.gc_controller_state.heap_marked > trigger {
        trigger = c.gc_controller_state.heap_marked
    }
    c.gc_controller_state.max_stack_scan.store(stack_size)
    c.gc_controller_state.globals_scan.store(globals_size)
    c.gc_controller_state.heap_live.store(trigger)
    c.gc_controller_state.heap_scan.add((((trigger - c.gc_controller_state.heap_marked) as float) * scannable_frac) as int64)
    c.gc_controller_state.start_cycle(0, gomaxprocs, GcTrigger { kind: GC_TRIGGER_HEAP })
}

export function (mutable c: &GCController).assist_work_per_byte() -> float {
    return c.gc_controller_state.assist_work_per_byte.load()
}

export function (mutable c: &GCController).heap_goal() -> uint64 {
    return c.gc_controller_state.heap_goal()
}

export function (mutable c: &GCController).heap_live() -> uint64 {
    return c.gc_controller_state.heap_live.load()
}

export function (c: &GCController).heap_marked() -> uint64 {
    return c.gc_controller_state.heap_marked
}

export function (c: &GCController).triggered() -> uint64 {
    return c.gc_controller_state.triggered
}

export struct GCControllerReviseDelta {
    export heap_live: int64,
    export heap_scan: int64,
    export heap_scan_work: int64,
    export stack_scan_work: int64,
    export globals_scan_work: int64,
}

export function (mutable c: &GCController).revise(d: GCControllerReviseDelta) {
    c.gc_controller_state.heap_live.add(d.heap_live)
    c.gc_controller_state.heap_scan.add(d.heap_scan)
    c.gc_controller_state.heap_scan_work.add(d.heap_scan_work)
    c.gc_controller_state.stack_scan_work.add(d.stack_scan_work)
    c.gc_controller_state.globals_scan_work.add(d.globals_scan_work)
    c.gc_controller_state.revise()
}

export function (mutable c: &GCController).end_cycle(bytes_marked: uint64, assist_time: int64, elapsed: int64, gomaxprocs: integer) {
    c.gc_controller_state.assist_time.store(assist_time)
    c.gc_controller_state.end_cycle(elapsed, gomaxprocs)
    c.gc_controller_state.reset_live(bytes_marked)
    c.gc_controller_state.commit(false)
}

export function (mutable c: &GCController).add_idle_mark_worker() -> boolean {
    return c.gc_controller_state.add_idle_mark_worker()
}

export function (mutable c: &GCController).need_idle_mark_worker() -> boolean {
    return c.gc_controller_state.need_idle_mark_worker()
}

export function (mutable c: &GCController).remove_idle_mark_worker() {
    c.gc_controller_state.remove_idle_mark_worker()
}

export function (mutable c: &GCController).set_max_idle_mark_workers(max: int32) {
    c.gc_controller_state.set_max_idle_mark_workers(max)
}

//go:linkname always_false runtime.alwaysFalse
let mutable always_false: boolean

//go:linkname escape_sink runtime.escapeSink
let mutable escape_sink: any

export function escape<T>(x: T) -> T {
    if always_false {
        escape_sink = x
    }
    return x
}

//go:linkname acquirem runtime.Acquirem
// acquirem blocks preemption.
export function acquirem() {
    acquirem_inner()
}

//go:linkname releasem runtime.Releasem
export function releasem() {
    releasem_inner(getg_inner().m)
}

//go:linkname gosched_if_busy runtime.GoschedIfBusy
// gosched_if_busy is an explicit preemption check to call back
// into the scheduler. This is useful for tests that run code
// which spend most of their time as non-preemptible, as it
// can be placed right after becoming preemptible again to ensure
// that the scheduler gets a chance to preempt the task.
export function gosched_if_busy() {
    gosched_if_busy_inner()
}

export struct PIController {
    pi_controller: PiController,
}

function (self_recv: &PIController).reset() {
    self_recv.pi_controller.reset()
}

//go:linkname new_pi_controller runtime.NewPIController
export function new_pi_controller(kp: float, ti: float, tt: float, min: float, max: float) -> &PIController {
    return &PIController { pi_controller: PiController { kp: kp, ti: ti, tt: tt, min: min, max: max } }
}

export function (mutable c: &PIController).next(input: float, setpoint: float, period: float) -> (float, boolean) {
    return c.pi_controller.next(input, setpoint, period)
}

export const CAPACITY_PER_PROC = CAPACITY_PER_PROC_inner

export const GCCPU_LIMITER_UPDATE_PERIOD = GC_CPU_LIMITER_UPDATE_PERIOD

export struct GCCPULimiter {
    limiter: GcCPULimiterState,
}

//go:linkname new_gccpu_limiter runtime.NewGCCPULimiter
export function new_gccpu_limiter(now: int64, gomaxprocs: int32) -> &GCCPULimiter {
    let mutable l = escape(&GCCPULimiter {})
    l.limiter.test = true
    l.limiter.reset_capacity(now, gomaxprocs)
    return l
}

export function (l: &GCCPULimiter).fill() -> uint64 {
    return l.limiter.bucket.fill
}

export function (l: &GCCPULimiter).capacity() -> uint64 {
    return l.limiter.bucket.capacity
}

export function (l: &GCCPULimiter).overflow() -> uint64 {
    return l.limiter.overflow
}

export function (mutable l: &GCCPULimiter).limiting() -> boolean {
    return l.limiter.limiting()
}

export function (mutable l: &GCCPULimiter).need_update(now: int64) -> boolean {
    return l.limiter.need_update(now)
}

export function (mutable l: &GCCPULimiter).start_gc_transition(enable_gc: boolean, now: int64) {
    l.limiter.start_gc_transition(enable_gc, now)
}

export function (mutable l: &GCCPULimiter).finish_gc_transition(now: int64) {
    l.limiter.finish_gc_transition(now)
}

export function (mutable l: &GCCPULimiter).update(now: int64) {
    l.limiter.update(now)
}

export function (mutable l: &GCCPULimiter).add_assist_time(t: int64) {
    l.limiter.add_assist_time(t)
}

export function (mutable l: &GCCPULimiter).reset_capacity(now: int64, nprocs: int32) {
    l.limiter.reset_capacity(now, nprocs)
}

export const SCAVENGE_PERCENT = SCAVENGE_PERCENT_inner

export struct Scavenger {
    export sleep: (int64) -> int64,
    export scavenge: (uintptr) -> (uintptr, int64),
    export should_stop: () -> boolean,
    export go_max_procs: () -> int32,
    released_field: atomic::Uintptr,
    scavenger: ScavengerState,
    stop_field: Channel<struct {}>,
    done: Channel<struct {}>,
}

export function (mutable s: &Scavenger).start() {
    if s.sleep == nil or s.scavenge == nil or s.should_stop == nil or s.go_max_procs == nil {
        panic("must populate all stubs")
    }
    s.scavenger.sleep_stub = s.sleep
    s.scavenger.scavenge = s.scavenge
    s.scavenger.should_stop = s.should_stop
    s.scavenger.gomaxprocs = s.go_max_procs
    let stop = Channel<struct {}>::new()
    s.stop_field = stop
    let done = Channel<struct {}>::new()
    s.done = done
    concurrently { function() {
        s.scavenger.init()
        s.scavenger.park()
        loop {
            wait race {
                stop.receive() => {
                    done.close()
                    return
                }
                _ => {
                }
            }
            let (released, work_time) = s.scavenger.run()
            if released == 0 {
                s.scavenger.park()
                continue
            }
            s.released_field.add(released)
            s.scavenger.sleep(work_time)
        }
    }() }
    if not s.block_until_parked(1e9) {
        panic("timed out waiting for scavenger to get ready")
    }
}

// Scavenger.block_until_parked blocks until the scavenger parks, or until
// timeout is exceeded. Returns true if the scavenger parked.
// Note that in testing, parked means something slightly different.
// In anger, the scavenger parks to sleep, too, but in testing,
// it only parks when it actually has no work to do.
export function (mutable s: &Scavenger).block_until_parked(timeout: int64) -> boolean {
    let start = nanotime_inner()
    while nanotime_inner() - start < timeout {
        lock_inner(&s.scavenger.lock)
        let parked = s.scavenger.parked
        unlock_inner(&s.scavenger.lock)
        if parked {
            return true
        }
        gosched()
    }
    return false
}

// Scavenger.released returns how many bytes the scavenger released.
export function (mutable s: &Scavenger).released() -> uintptr {
    return s.released_field.load()
}

// Scavenger.wake wakes up a parked scavenger to keep running.
export function (mutable s: &Scavenger).wake() {
    s.scavenger.wake()
}

// Scavenger.stop cleans up the scavenger's resources. The scavenger
// must be parked for this to work.
export function (mutable s: &Scavenger).stop() {
    lock_inner(&s.scavenger.lock)
    let parked = s.scavenger.parked
    unlock_inner(&s.scavenger.lock)
    if not parked {
        panic("tried to clean up scavenger that is not parked")
    }
    s.stop_field.close()
    s.wake()
    s.done.receive()
}

export struct ScavengeIndex {
    i: ScavengeIndex_inner,
}

//go:linkname new_scavenge_index runtime.NewScavengeIndex
export function new_scavenge_index(min: ChunkIdx, max: ChunkIdx) -> &ScavengeIndex {
    let mutable s = &ScavengeIndex {}
    s.i.chunks = ([AtomicScavChunkData])::with_length(max)
    s.i.min.store(min as uintptr)
    s.i.max.store(max as uintptr)
    s.i.min_heap_idx.store(min as uintptr)
    s.i.test = true
    return s
}

export function (mutable s: &ScavengeIndex).find(force: boolean) -> (ChunkIdx, uint) {
    let (ci, off) = s.i.find(force)
    return (ci as ChunkIdx, off)
}

export function (mutable s: &ScavengeIndex).alloc_range(base: uintptr, limit: uintptr) {
    let sc = chunk_index(base)
    let ec = chunk_index(limit - 1)
    let si = chunk_page_index(base)
    let ei = chunk_page_index(limit - 1)
    if sc == ec {
        s.i.alloc(sc, ei + 1 - si)
    } else {
        s.i.alloc(sc, PALLOC_CHUNK_PAGES_inner - si)
        {
            let mutable c = sc + 1
            while c < ec {
                s.i.alloc(c, PALLOC_CHUNK_PAGES_inner)
                c += 1
            }
        }
        s.i.alloc(ec, ei + 1)
    }
}

export function (mutable s: &ScavengeIndex).free_range(base: uintptr, limit: uintptr) {
    let sc = chunk_index(base)
    let ec = chunk_index(limit - 1)
    let si = chunk_page_index(base)
    let ei = chunk_page_index(limit - 1)
    if sc == ec {
        s.i.free(sc, si, ei + 1 - si)
    } else {
        s.i.free(sc, si, PALLOC_CHUNK_PAGES_inner - si)
        {
            let mutable c = sc + 1
            while c < ec {
                s.i.free(c, 0, PALLOC_CHUNK_PAGES_inner)
                c += 1
            }
        }
        s.i.free(ec, 0, ei + 1)
    }
}

export function (mutable s: &ScavengeIndex).reset_search_addrs() {
    for a in [&s.i.search_addr_bg, &s.i.search_addr_force] {
        let (addr, marked) = a.load()
        if marked {
            a.store_unmark(addr, addr)
        }
        a.clear()
    }
    s.i.free_hwm = min_off_addr
}

export function (mutable s: &ScavengeIndex).next_gen() {
    s.i.next_gen()
}

export function (mutable s: &ScavengeIndex).set_empty(ci: ChunkIdx) {
    s.i.set_empty(ci as ChunkIdx_inner)
}

//go:linkname check_pack_scav_chunk_data runtime.CheckPackScavChunkData
export function check_pack_scav_chunk_data(gen: uint32, in_use: uint16, last_in_use: uint16, flags: uint8) -> boolean {
    let sc0 = ScavChunkData { gen: gen, in_use: in_use, last_in_use: last_in_use, scav_chunk_flags: flags as ScavChunkFlags }
    let scp = sc0.pack()
    let sc1 = unpack_scav_chunk_data(scp)
    return sc0 == sc1
}

export const G_TRACKING_PERIOD = G_TRACKING_PERIOD_inner

//go:linkname zero_base runtime.ZeroBase
export let zero_base = (&zerobase) as unsafe::Pointer

export const USER_ARENA_CHUNK_BYTES = USER_ARENA_CHUNK_BYTES_inner

export struct UserArena {
    arena: &UserArena_inner,
}

//go:linkname new_user_arena runtime.NewUserArena
export function new_user_arena() -> &UserArena {
    return &UserArena { arena: new_user_arena_inner() }
}

export function (mutable a: &UserArena).new(out: &any) {
    let mutable i = eface_of(out)
    let mutable typ = i.type
    if typ.kind() != abi::POINTER {
        panic("new result of non-ptr type")
    }
    typ = (typ as unsafe::Pointer as &Ptrtype).elem
    i.data = a.arena.new(typ)
}

export function (mutable a: &UserArena).slice(sl: any, cap: integer) {
    a.arena.slice(sl, cap)
}

export function (mutable a: &UserArena).free() {
    a.arena.free()
}

//go:linkname global_waiting_arena_chunks runtime.GlobalWaitingArenaChunks
export function global_waiting_arena_chunks() -> integer {
    let mutable n = 0
    systemstack(function() {
        lock_inner(&mheap_.lock)
        {
            let mutable s = mheap_.user_arena.quarantine_list.first
            while s != nil {
                n += 1
                s = s.next
            }
        }
        unlock_inner(&mheap_.lock)
    })
    return n
}

export function user_arena_clone<T>(s: T) -> T {
    return assert_as<T>(arena_heapify(s))
}

//go:linkname align_up runtime.AlignUp
export let align_up = align_up_inner

//go:linkname block_until_empty_finalizer_queue runtime.BlockUntilEmptyFinalizerQueue
export function block_until_empty_finalizer_queue(timeout: int64) -> boolean {
    return block_until_empty_finalizer_queue_inner(timeout)
}

//go:linkname block_until_empty_cleanup_queue runtime.BlockUntilEmptyCleanupQueue
export function block_until_empty_cleanup_queue(timeout: int64) -> boolean {
    return gc_cleanups.block_until_empty(timeout)
}

//go:linkname frame_start_line runtime.FrameStartLine
export function frame_start_line(f: &Frame) -> integer {
    return f.start_line
}

//go:linkname persistent_alloc runtime.PersistentAlloc
// persistent_alloc allocates some memory that lives outside the Go heap.
// This memory will never be freed; use sparingly.
export function persistent_alloc(n: uintptr, align: uintptr) -> unsafe::Pointer {
    return persistentalloc(n, align, &memstats.other_sys)
}

export const TAG_ALIGN = TAG_ALIGN_inner

//go:linkname fp_callers runtime.FPCallers
// fp_callers works like Callers and uses frame pointer unwinding to populate
// pcBuf with the return addresses of the physical frames on the stack.
export function fp_callers(pc_buf: [uintptr]) -> integer {
    return fp_traceback_p_cs(getfp() as unsafe::Pointer, pc_buf)
}

export const FRAME_POINTER_ENABLED = FRAMEPOINTER_ENABLED

//go:linkname is_pinned runtime.IsPinned
export let is_pinned = is_pinned_inner

//go:linkname get_pin_counter runtime.GetPinCounter
export let get_pin_counter = pinner_get_pin_counter

//go:linkname set_pinner_leak_panic runtime.SetPinnerLeakPanic
export function set_pinner_leak_panic(f: () -> unit) {
    pinner_leak_panic = f
}

//go:linkname get_pinner_leak_panic runtime.GetPinnerLeakPanic
export function get_pinner_leak_panic() -> () -> unit {
    return pinner_leak_panic
}

//go:linkname test_uintptr runtime.testUintptr
let mutable test_uintptr: uintptr

export function my_generic_func<T>() {
    systemstack(function() {
        test_uintptr = 4
    })
}

//go:linkname unsafe_point runtime.UnsafePoint
export function unsafe_point(pc: uintptr) -> boolean {
    let fi = findfunc(pc)
    let v = pcdatavalue(fi, abi::PCDATA_UNSAFE_POINT, pc)
    when v is {
        abi::UNSAFE_POINT_UNSAFE => {
            return true
        }
        abi::UNSAFE_POINT_SAFE => {
            return false
        }
        abi::UNSAFE_POINT_RESTART1 | abi::UNSAFE_POINT_RESTART2 | abi::UNSAFE_POINT_RESTART_AT_ENTRY => {
            return false
        }
        _ => {
            let buf: [byte; 20] = ([byte; 20])::zero()
            panic("invalid unsafe point code " + (itoa(buf[..], v as uint64) as string))
        }
    }
}

export struct TraceMap {
    trace_map: TraceMap_inner,
}

function (self_recv: &TraceMap).new_trace_map_node(data: unsafe::Pointer, size: uintptr, hash: uintptr, id: uint64) -> &TraceMapNode {
    return self_recv.trace_map.new_trace_map_node(data, size, hash, id)
}

function (self_recv: &TraceMap).put(data: unsafe::Pointer, size: uintptr) -> (uint64, boolean) {
    return self_recv.trace_map.put(data, size)
}

function (self_recv: &TraceMap).steal_id() -> uint64 {
    return self_recv.trace_map.steal_id()
}

export function (mutable m: &TraceMap).put_string(s: string) -> (uint64, boolean) {
    return m.trace_map.put(unsafe::string_data(s) as unsafe::Pointer, s.length() as uintptr)
}

export function (mutable m: &TraceMap).reset() {
    m.trace_map.reset()
}

//go:linkname set_spin_in_gc_mark_done runtime.SetSpinInGCMarkDone
export function set_spin_in_gc_mark_done(spin: boolean) {
    gc_debug_mark_done.spin_after_ragged_barrier.store(spin)
}

//go:linkname gc_mark_done_restarted runtime.GCMarkDoneRestarted
export function gc_mark_done_restarted() -> boolean {
    let mp = acquirem_inner()
    if gcphase != G_COFF {
        releasem_inner(mp)
        return false
    }
    let restarted = gc_debug_mark_done.restarted_due_to27993
    releasem_inner(mp)
    return restarted
}

//go:linkname gc_mark_done_reset_restart_flag runtime.GCMarkDoneResetRestartFlag
export function gc_mark_done_reset_restart_flag() {
    let mutable mp = acquirem_inner()
    while gcphase != G_COFF {
        releasem_inner(mp)
        gosched()
        mp = acquirem_inner()
    }
    gc_debug_mark_done.restarted_due_to27993 = false
    releasem_inner(mp)
}

export struct BitCursor {
    b: BitCursor_inner,
}

//go:linkname new_bit_cursor runtime.NewBitCursor
export function new_bit_cursor(buf: &byte) -> BitCursor {
    return BitCursor { b: BitCursor_inner { ptr: buf, n: 0 } }
}

export function (b: BitCursor).write(data: &byte, cnt: uintptr) {
    b.b.write(data, cnt)
}

export function (b: BitCursor).offset(cnt: uintptr) -> BitCursor {
    return BitCursor { b: b.b.offset(cnt) }
}

export const BUBBLE_ASSOC_UNBUBBLED = BUBBLE_ASSOC_UNBUBBLED_inner

export const BUBBLE_ASSOC_CURRENT_BUBBLE = BUBBLE_ASSOC_CURRENT_BUBBLE_inner

export const BUBBLE_ASSOC_OTHER_BUBBLE = BUBBLE_ASSOC_OTHER_BUBBLE_inner

export type TraceStackTable = TraceStackTable_inner

export function (mutable t: &TraceStackTable).reset() {
    t.tab.reset()
}

//go:linkname trace_stack runtime.TraceStack
export function trace_stack(gp: &G, tab: &TraceStackTable) {
    trace_stack_inner(0, gp, tab as &TraceStackTable_inner)
}

//go:linkname x86_has_avx runtime.X86HasAVX
export let x86_has_avx = &x86_has_avx_inner

//go:linkname debug_decorate_mappings runtime.DebugDecorateMappings
export let debug_decorate_mappings = &debug.decoratemappings

//go:linkname set_vma_name_supported runtime.SetVMANameSupported
export function set_vma_name_supported() -> boolean {
    return set_vma_name_supported_inner()
}

export struct ListHead {
    l: ListHead_inner,
}

export function (mutable head: &ListHead).init(off: uintptr) {
    head.l.init(off)
}

export struct ListNode {
    l: ListNode_inner,
}

export function (mutable head: &ListHead).push(p: unsafe::Pointer) {
    head.l.push(p)
}

export function (mutable head: &ListHead).pop() -> unsafe::Pointer {
    return head.l.pop()
}

export function (mutable head: &ListHead).remove(p: unsafe::Pointer) {
    head.l.remove(p)
}

export struct ListHeadManual {
    l: ListHeadManual_inner,
}

export function (mutable head: &ListHeadManual).init(off: uintptr) {
    head.l.init(off)
}

export struct ListNodeManual {
    l: ListNodeManual_inner,
}

export function (mutable head: &ListHeadManual).push(p: unsafe::Pointer) {
    head.l.push(p)
}

export function (mutable head: &ListHeadManual).pop() -> unsafe::Pointer {
    return head.l.pop()
}

export function (mutable head: &ListHeadManual).remove(p: unsafe::Pointer) {
    head.l.remove(p)
}

//go:linkname hexdumper runtime.Hexdumper
export function hexdumper(base: uintptr, word_bytes: integer, mark: (uintptr, () -> unit) -> unit, data: [[byte]]...) -> string {
    let buf = ([byte])::with_capacity(2048)
    getg_inner().writebuf = buf
    let mutable h = Hexdumper { addr: base, addr_bytes: 4, word_bytes: word_bytes as uint8 }
    if mark != nil {
        h.mark = function(addr: uintptr, m: HexdumpMarker) {
            mark(addr, m.start)
        }
    }
    for d in data {
        h.write(d)
    }
    h.close()
    let n = getg_inner().writebuf.length()
    getg_inner().writebuf = nil
    if n == buf.capacity() {
        panic("Hexdumper buf too small")
    }
    return buf[..<n] as string
}

//go:linkname hexdump_words runtime.HexdumpWords
export function hexdump_words(p: uintptr, bytes: uintptr) -> string {
    let buf = ([byte])::with_capacity(2048)
    getg_inner().writebuf = buf
    hexdump_words_inner(p, bytes, nil)
    let n = getg_inner().writebuf.length()
    getg_inner().writebuf = nil
    if n == buf.capacity() {
        panic("HexdumpWords buf too small")
    }
    return buf[..<n] as string
}

//go:linkname dump_print_quoted runtime.DumpPrintQuoted
// dump_print_quoted provides access to print(quoted()) for the tests in
// runtime/print_quoted_test.go, allowing us to test that implementation.
export function dump_print_quoted(s: string) -> string {
    let mutable gp = getg_inner()
    gp.writebuf = ([byte])::with_capacity(1 << 20)
    print(s as Quoted)
    let buf = gp.writebuf
    gp.writebuf = nil
    return buf as string
}

// dump_print returns the output of print(v).
export function dump_print<T>(v: T) -> string {
    let mutable gp = getg_inner()
    gp.writebuf = ([byte])::with_capacity(2048)
    print(v)
    let buf = gp.writebuf
    gp.writebuf = nil
    return buf as string
}

//go:linkname float64_bytes runtime.Float64Bytes
export let float64_bytes = FLOAT64_BYTES

//go:linkname float32_bytes runtime.Float32Bytes
export let float32_bytes = FLOAT32_BYTES

//go:linkname complex128_bytes runtime.Complex128Bytes
export let complex128_bytes = COMPLEX128_BYTES

//go:linkname complex64_bytes runtime.Complex64Bytes
export let complex64_bytes = COMPLEX64_BYTES

//go:linkname get_scan_alloc runtime.GetScanAlloc
export function get_scan_alloc() -> uintptr {
    let c = get_m_cache(getg_inner().m)
    return c.scan_alloc
}

//go:linkname malloc_gc runtime.MallocGC
export function malloc_gc(size: uintptr, typ: &abi::Type, needzero: boolean) -> unsafe::Pointer {
    return mallocgc(size, typ, needzero)
}

//go:linkname func_name_pieces_for_print runtime.FuncNamePiecesForPrint
export function func_name_pieces_for_print(name: string) -> (string, string, string, string, string) {
    return func_name_pieces_for_print_inner(name)
}
