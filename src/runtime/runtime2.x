// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/runtime2.x
module runtime

import internal.abi
import internal.chacha8rand
import internal.goarch
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// GIDLE means this task was just allocated and has not
// yet been initialized.
const GIDLE = 0

// GRUNNABLE means this task is on a run queue. It is
// not currently executing user code. The stack is not owned.
const GRUNNABLE = 1

// GRUNNING means this task may execute user code. The
// stack is owned by this task. It is not on a run queue.
// It is assigned an M (g.m is valid) and it usually has a P
// (g.m.p is valid), but there are small windows of time where
// it might not, namely upon entering and exiting _Gsyscall.
const GRUNNING = 2

// GSYSCALL means this task is executing a system call.
// It is not executing user code. The stack is owned by this
// task. It is not on a run queue. It is assigned an M.
// It may have a P attached, but it does not own it. Code
// executing in this state must not touch g.m.p.
const GSYSCALL = 3

// GWAITING means this task is blocked in the runtime.
// It is not executing user code. It is not on a run queue,
// but should be recorded somewhere (e.g., a channel wait
// queue) so it can be ready()d when necessary. The stack is
// not owned *except* that a channel operation may read or
// write parts of the stack under the appropriate channel
// lock. Otherwise, it is not safe to access the stack after a
// task enters _Gwaiting (e.g., it may get moved).
const GWAITING = 4

// GMORIBUND_UNUSED is currently unused, but hardcoded in gdb
// scripts.
const GMORIBUND_UNUSED = 5

// GDEAD means this task is currently unused. It may be
// just exited, on a free list, or just being initialized. It
// is not executing user code. It may or may not have a stack
// allocated. The G and its stack (if any) are owned by the M
// that is exiting the G or that obtained the G from the free
// list.
const GDEAD = 6

// GENQUEUE_UNUSED is currently unused.
const GENQUEUE_UNUSED = 7

// GCOPYSTACK means this task's stack is being moved. It
// is not executing user code and is not on a run queue. The
// stack is owned by the task that put it in _Gcopystack.
const GCOPYSTACK = 8

// GPREEMPTED means this task stopped itself for a
// suspendG preemption. It is like _Gwaiting, but nothing is
// yet responsible for ready()ing it. Some suspendG must CAS
// the status to _Gwaiting to take responsibility for
// ready()ing this G.
const GPREEMPTED = 9

// GLEAKED represents a leaked task caught by the GC.
const GLEAKED = 10

// GDEADEXTRA is a _Gdead task that's attached to an extra M
// used for cgo callbacks.
const GDEADEXTRA = 11

// GSCAN combined with one of the above states other than
// _Grunning indicates that GC is scanning the stack. The
// task is not executing user code and the stack is owned
// by the task that set the _Gscan bit.
// _Gscanrunning is different: it is used to briefly block
// state transitions while GC signals the G to scan its own
// stack. This is otherwise like _Grunning.
// atomicstatus&~Gscan gives the state the task will
// return to when the scan completes.
const GSCAN = 0x1000

const GSCANRUNNABLE = GSCAN + GRUNNABLE

const GSCANRUNNING = GSCAN + GRUNNING

const GSCANSYSCALL = GSCAN + GSYSCALL

const GSCANWAITING = GSCAN + GWAITING

const GSCANPREEMPTED = GSCAN + GPREEMPTED

const GSCANLEAKED = GSCAN + GLEAKED

const GSCANDEADEXTRA = GSCAN + GDEADEXTRA

// PIDLE means a P is not being used to run user code or the
// scheduler. Typically, it's on the idle P list and available
// to the scheduler, but it may just be transitioning between
// other states.
// The P is owned by the idle list or by whatever is
// transitioning its state. Its run queue is empty.
const PIDLE = 0

// PRUNNING means a P is owned by an M and is being used to
// run user code or the scheduler. Only the M that owns this P
// is allowed to change the P's status from _Prunning. The M
// may transition the P to _Pidle (if it has no more work to
// do), or _Pgcstop (to halt for the GC). The M may also hand
// ownership of the P off directly to another M (for example,
// to schedule a locked G).
const PRUNNING = 1

// PSYSCALL_UNUSED is a now-defunct state for a P. A P is
// identified as "in a system call" by looking at the task's
// state.
const PSYSCALL_UNUSED = 2

// PGCSTOP means a P is halted for STW and owned by the M
// that stopped the world. The M that stopped the world
// continues to use its P, even in _Pgcstop. Transitioning
// from _Prunning to _Pgcstop causes an M to release its P and
// park.
// The P retains its run queue and startTheWorld will restart
// the scheduler on Ps with non-empty run queues.
const PGCSTOP = 3

// PDEAD means a P is no longer used (GOMAXPROCS shrank). We
// reuse Ps if GOMAXPROCS increases. A dead P is mostly
// stripped of its resources, though a few things remain
// (e.g., trace buffers).
const PDEAD = 4

// Mutual exclusion locks.  In the uncontended case,
// as fast as spin locks (just a few user-level instructions),
// but on the contention path they sleep in the kernel.
// A zeroed Mutex is unlocked (no need to initialize each lock).
// Initialization is helpful for static lock ranking, but not required.
struct Mutex_inner {
    lock_rank_struct: LockRankStruct,
    key: uintptr,
}

struct Funcval {
    fn: uintptr,
}

struct Iface {
    tab: &Itab,
    data: unsafe::Pointer,
}

struct Eface {
    type: &Type,
    data: unsafe::Pointer,
}

//x:linkname eface_of runtime.efaceOf
function eface_of(ep: &any) -> &Eface {
    return ep as unsafe::Pointer as &Eface
}

// A guintptr holds a task pointer, but typed as a uintptr
// to bypass write barriers. It is used in the Gobuf task state
// and in scheduling lists that are manipulated without a P.
// The Gobuf.g task pointer is almost always updated by assembly code.
// In one of the few places it is updated by Go code - func save - it must be
// treated as a uintptr to avoid a write barrier being emitted at a bad time.
// Instead of figuring out how to emit the write barriers missing in the
// assembly manipulation, we change the type of the field to uintptr,
// so that it does not require write barriers at all.
// Goroutine structs are published in the allg list and never freed.
// That will keep the task structs from being collected.
// There is never a time that Gobuf.g's contain the only references
// to a task: the publishing of the task in allg comes first.
// Goroutine pointers are also kept in non-GC-visible places like TLS,
// so I can't see them ever moving. If we did want to start moving data
// in the GC, we'd need to allocate the task structs from an
// alternate arena. Using guintptr doesn't make that problem any worse.
// Note that pollDesc.rg, pollDesc.wg also store g in uintptr form,
// so they would need to be updated too if g's start moving.
type Guintptr = uintptr

//x:nosplit
function (gp: Guintptr).ptr() -> &G_inner {
    return gp as unsafe::Pointer as &G_inner
}

//x:nosplit
function (mutable gp: &Guintptr).set(g: &G_inner) {
    *gp = g as unsafe::Pointer as Guintptr
}

//x:nosplit
function (gp: &Guintptr).cas(old: Guintptr, new: Guintptr) -> boolean {
    return atomic::casuintptr(gp as unsafe::Pointer as &uintptr, old as uintptr, new as uintptr)
}

//x:nosplit
function (gp: &G_inner).guintptr() -> Guintptr {
    return gp as unsafe::Pointer as Guintptr
}

//x:linkname set_g_no_wb runtime.setGNoWB
// set_g_no_wb performs *gp = new without a write barrier.
// For times when it's impractical to use a guintptr.
//x:nosplit
//x:nowritebarrier
function set_g_no_wb(gp: &&G_inner, new: &G_inner) {
    (gp as unsafe::Pointer as &Guintptr).set(new)
}

type Puintptr = uintptr

//x:nosplit
function (pp: Puintptr).ptr() -> &P {
    return pp as unsafe::Pointer as &P
}

//x:nosplit
function (mutable pp: &Puintptr).set(p: &P) {
    *pp = p as unsafe::Pointer as Puintptr
}

// Muintptr is a *m that is not tracked by the garbage collector.
// Because we do free Ms, there are some additional constrains on
// muintptrs:
// 1. Never hold an muintptr locally across a safe point.
// 2. Any muintptr in the heap must be owned by the M itself so it can
// ensure it is not in use when the last true *m is released.
type Muintptr = uintptr

//x:nosplit
function (mp: Muintptr).ptr() -> &M_inner {
    return mp as unsafe::Pointer as &M_inner
}

//x:nosplit
function (mutable mp: &Muintptr).set(m: &M_inner) {
    *mp = m as unsafe::Pointer as Muintptr
}

//x:linkname set_m_no_wb runtime.setMNoWB
// set_m_no_wb performs *mp = new without a write barrier.
// For times when it's impractical to use an muintptr.
//x:nosplit
//x:nowritebarrier
function set_m_no_wb(mp: &&M_inner, new: &M_inner) {
    (mp as unsafe::Pointer as &Muintptr).set(new)
}

struct Gobuf {
    sp: uintptr,
    pc: uintptr,
    g: Guintptr,
    ctxt: unsafe::Pointer,
    lr: uintptr,
    bp: uintptr,
}

// MaybeTraceablePtr is a special pointer that is conditionally trackable
// by the GC. It consists of an address as a uintptr (vu) and a pointer
// to a data element (vp).
// maybeTraceablePtr values can be in one of three states:
// 1. Unset: vu == 0 && vp == nil
// 2. Untracked: vu != 0 && vp == nil
// 3. Tracked: vu != 0 && vp != nil
// Do not set fields manually. Use methods instead.
// Extend this type with additional methods if needed.
struct MaybeTraceablePtr {
    vp: unsafe::Pointer,
    vu: uintptr,
}

// untrack unsets the pointer but preserves the address.
// This is used to hide the pointer from the GC.
//x:nosplit
function (mutable p: &MaybeTraceablePtr).set_untraceable() {
    p.vp = nil
}

// MaybeTraceablePtr.set_traceable resets the pointer to the stored address.
// This is used to make the pointer visible to the GC.
//x:nosplit
function (mutable p: &MaybeTraceablePtr).set_traceable() {
    p.vp = p.vu as unsafe::Pointer
}

// MaybeTraceablePtr.set sets the pointer to the data element and updates the address.
//x:nosplit
function (mutable p: &MaybeTraceablePtr).set(v: unsafe::Pointer) {
    p.vp = v
    p.vu = v as uintptr
}

// MaybeTraceablePtr.get retrieves the pointer to the data element.
//x:nosplit
function (p: &MaybeTraceablePtr).get() -> unsafe::Pointer {
    return p.vu as unsafe::Pointer
}

// MaybeTraceablePtr.uintptr returns the uintptr address of the pointer.
//x:nosplit
function (p: &MaybeTraceablePtr).uintptr() -> uintptr {
    return p.vu
}

// MaybeTraceableChan extends conditionally trackable pointers (maybeTraceablePtr)
// to track hchan pointers.
// Do not set fields manually. Use methods instead.
struct MaybeTraceableChan {
    maybe_traceable_ptr: MaybeTraceablePtr,
}

function (self_recv: &MaybeTraceableChan).set_traceable() {
    self_recv.maybe_traceable_ptr.set_traceable()
}

function (self_recv: &MaybeTraceableChan).set_untraceable() {
    self_recv.maybe_traceable_ptr.set_untraceable()
}

function (self_recv: &MaybeTraceableChan).uintptr() -> uintptr {
    return self_recv.maybe_traceable_ptr.uintptr()
}

//x:nosplit
function (mutable p: &MaybeTraceableChan).set(c: &Hchan) {
    p.maybe_traceable_ptr.set(c as unsafe::Pointer)
}

//x:nosplit
function (mutable p: &MaybeTraceableChan).get() -> &Hchan {
    return p.maybe_traceable_ptr.get() as &Hchan
}

// Sudog (pseudo-g) represents a g in a wait list, such as for sending/receiving
// on a channel.
// sudog is necessary because the g ↔ synchronization object relation
// is many-to-many. A g can be on many wait lists, so there may be
// many sudogs for one g; and many gs may be waiting on the same
// synchronization object, so there may be many sudogs for one object.
// sudogs are allocated from a special pool. Use acquireSudog and
// releaseSudog to allocate and free them.
struct Sudog {
    g: &G_inner,
    next: &Sudog,
    prev: &Sudog,
    elem: MaybeTraceablePtr,
    acquiretime: int64,
    releasetime: int64,
    ticket: uint32,
    is_select: boolean,
    success: boolean,
    waiters: uint16,
    parent: &Sudog,
    waitlink: &Sudog,
    waittail: &Sudog,
    c: MaybeTraceableChan,
}

struct Libcall {
    fn: uintptr,
    n: uintptr,
    args: uintptr,
    r1: uintptr,
    r2: uintptr,
    err: uintptr,
}

// Stack describes a Go execution stack.
// The bounds of the stack are exactly [lo, hi),
// with no implicit data structures on either side.
struct Stack {
    lo: uintptr,
    hi: uintptr,
}

// HeldLockInfo gives info on a held lock and the rank of that lock
struct HeldLockInfo {
    lock_addr: uintptr,
    rank: LockRank_inner,
}

struct G_inner {
    stack: Stack,
    stackguard0: uintptr,
    stackguard1: uintptr,
    panic: &Panic,
    defer: &Defer,
    m: &M_inner,
    sched: Gobuf,
    syscallsp: uintptr,
    syscallpc: uintptr,
    syscallbp: uintptr,
    stktopsp: uintptr,
    param: unsafe::Pointer,
    atomicstatus: atomic::Uint32,
    stack_lock: uint32,
    goid: uint64,
    schedlink: Guintptr,
    waitsince: int64,
    waitreason: WaitReason,
    preempt: boolean,
    preempt_stop: boolean,
    preempt_shrink: boolean,
    async_safe_point: boolean,
    paniconfault: boolean,
    gcscandone: boolean,
    throwsplit: boolean,
    active_stack_chans: boolean,
    parking_on_chan: atomic::Bool,
    in_mark_assist: boolean,
    coroexit: boolean,
    raceignore: int8,
    nocgocallback: boolean,
    tracking: boolean,
    tracking_seq: uint8,
    tracking_stamp: int64,
    runnable_time: int64,
    lockedm: Muintptr,
    fips_indicator: uint8,
    fips_only_bypass: boolean,
    dit_wanted: boolean,
    sync_safe_point: boolean,
    running_cleanups: atomic::Bool,
    sig: uint32,
    secret: int32,
    writebuf: [byte],
    sigcode0: uintptr,
    sigcode1: uintptr,
    sigpc: uintptr,
    parent_goid: uint64,
    gopc: uintptr,
    ancestors: &[AncestorInfo],
    startpc: uintptr,
    racectx: uintptr,
    waiting: &Sudog,
    cgo_ctxt: [uintptr],
    labels: unsafe::Pointer,
    timer: &Timer,
    sleep_when: int64,
    select_done: atomic::Uint32,
    goroutine_profiled: GoroutineProfileStateHolder,
    coroarg: &Coro,
    bubble: &SynctestBubble,
    x_regs: XRegPerG_inner,
    trace: GTraceState,
    gc_assist_bytes: int64,
    valgrind_stack_id: uintptr,
}

// G_TRACKING_PERIOD_inner is the number of transitions out of _Grunning between
// latency tracking runs.
const G_TRACKING_PERIOD_inner = 8

// TLS_SLOTS is the number of pointer-sized slots reserved for TLS on some platforms,
// like Windows.
const TLS_SLOTS = 6

const TLS_SIZE = TLS_SLOTS * goarch::PTR_SIZE

const FREE_M_STACK = 0

const FREE_M_REF = 1

const FREE_M_WAIT = 2

struct M_inner {
    g0: &G_inner,
    morebuf: Gobuf,
    divmod: uint32,
    procid: uint64,
    gsignal: &G_inner,
    go_sig_stack: GsignalStack,
    sigmask: Sigset,
    tls: [uintptr; TLS_SLOTS],
    mstartfn: () -> unit,
    curg: &G_inner,
    caughtsig: Guintptr,
    signal_secret: boolean,
    p: Puintptr,
    nextp: Puintptr,
    oldp: Puintptr,
    id: int64,
    mallocing: int32,
    throwing: ThrowType,
    preemptoff: string,
    locks: int32,
    dying: int32,
    profilehz: int32,
    spinning: boolean,
    blocked: boolean,
    new_sigstack: boolean,
    printlock: int8,
    incgo: boolean,
    isextra: boolean,
    is_extra_in_c: boolean,
    is_extra_in_sig: boolean,
    free_wait: atomic::Uint32,
    needextram: boolean,
    g0_stack_accurate: boolean,
    traceback: uint8,
    allp_snapshot: [&P],
    ncgocall: uint64,
    ncgo: int32,
    cgo_callers_use: atomic::Uint32,
    cgo_callers: &CgoCallers,
    park: Note,
    alllink: &M_inner,
    schedlink: Muintptr,
    idle_node: ListNodeManual_inner,
    lockedg: Guintptr,
    createstack: [uintptr; 32],
    locked_ext: uint32,
    locked_int: uint32,
    m_wait_list: MWaitList,
    dit_enabled: boolean,
    m_lock_profile: MLockProfile,
    prof_stack: [uintptr],
    waitunlockf: (&G_inner, unsafe::Pointer) -> boolean,
    waitlock: unsafe::Pointer,
    wait_trace_skip: integer,
    wait_trace_block_reason: TraceBlockReason,
    syscalltick: uint32,
    freelink: &M_inner,
    trace: MTraceState,
    libcallpc: uintptr,
    libcallsp: uintptr,
    libcallg: Guintptr,
    winsyscall: Winlibcall,
    vdso_sp: uintptr,
    vdso_pc: uintptr,
    preempt_gen: atomic::Uint32,
    signal_pending: atomic::Uint32,
    pcvalue_cache: PcvalueCache,
    dlog_per_m: DlogPerM,
    m_os: MOS,
    chacha8: chacha8rand::State,
    cheaprand: uint32,
    cheaprand64: uint64,
    locks_held_len: integer,
    locks_held: [HeldLockInfo; 10],
    self: MWeakPointer,
}

const M_RED_ZONE_SIZE = (16 << 3) * ASANENABLED_BIT

struct MPadded {
    m: M_inner,
    _: [byte; (1 - goarch::IS_WASM) * (2048 - MALLOC_HEADER_SIZE - M_RED_ZONE_SIZE - unsafe::sizeof(M_inner {}))],
}

function (self_recv: &MPadded).become_spinning() {
    self_recv.m.become_spinning()
}

function (self_recv: &MPadded).clear_allp_snapshot() {
    self_recv.m.clear_allp_snapshot()
}

function (self_recv: &MPadded).has_cgo_on_stack() -> boolean {
    return self_recv.m.has_cgo_on_stack()
}

function (self_recv: &MPadded).snapshot_allp() -> [&P] {
    return self_recv.m.snapshot_allp()
}

// MWeakPointer is a "weak" pointer to an M. A weak pointer for each M is
// available as m.self. Users may copy mWeakPointer arbitrarily, and get will
// return the M if it is still live, or nil after mexit.
// The zero value is treated as a nil pointer.
// Note that get may race with M exit. A successful get will keep the m object
// alive, but the M itself may be exited and thus not actually usable.
struct MWeakPointer {
    m: &atomic::Pointer<M_inner>,
}

//x:linkname new_m_weak_pointer runtime.newMWeakPointer
function new_m_weak_pointer(mp: &M_inner) -> MWeakPointer {
    let mutable w = MWeakPointer { m: &atomic::Pointer<M_inner> {} }
    w.m.store(mp)
    return w
}

function (mutable w: MWeakPointer).get() -> &M_inner {
    if w.m == nil {
        return nil
    }
    return w.m.load()
}

// MWeakPointer.clear sets the weak pointer to nil. It cannot be used on zero value
// mWeakPointers.
function (mutable w: MWeakPointer).clear() {
    w.m.store(nil)
}

struct P {
    id: int32,
    status: uint32,
    link: Puintptr,
    schedtick: uint32,
    syscalltick: uint32,
    sysmontick: Sysmontick,
    m: Muintptr,
    mcache: &Mcache,
    pcache: PageCache_inner,
    raceprocctx: uintptr,
    oldm: MWeakPointer,
    deferpool: [&Defer],
    deferpoolbuf: [&Defer; 32],
    goidcache: uint64,
    goidcacheend: uint64,
    runqhead: uint32,
    runqtail: uint32,
    runq: [Guintptr; 256],
    runnext: Guintptr,
    g_free: GList,
    sudogcache: [&Sudog],
    sudogbuf: [&Sudog; 128],
    mspancache: struct { len: integer, buf: [&Mspan; 128] },
    pinner_cache: &Pinner_inner,
    trace: PTraceState,
    palloc: PersistentAlloc,
    gc_assist_time: int64,
    gc_fractional_mark_time: atomic::Int64,
    limiter_event: LimiterEvent,
    gc_mark_worker_mode: GcMarkWorkerMode,
    gc_mark_worker_start_time: int64,
    next_gc_mark_worker: &GcBgMarkWorkerNode,
    gcw: GcWork,
    wb_buf: WbBuf,
    run_safe_point_fn: uint32,
    stats_seq: atomic::Uint32,
    timers: Timers,
    cleanups: &CleanupBlock,
    cleanups_queued: uint64,
    max_stack_scan_delta: int64,
    scanned_stack_size: uint64,
    scanned_stacks: uint64,
    preempt: boolean,
    gc_stop_time: int64,
    goroutines_created: uint64,
    x_regs: XRegPerP,
}

struct Schedt {
    goidgen: atomic::Uint64,
    lastpoll: atomic::Int64,
    poll_until: atomic::Int64,
    polling_net: atomic::Int32,
    lock: Mutex_inner,
    midle: ListHeadManual_inner,
    nmidle: int32,
    nmidlelocked: int32,
    mnext: int64,
    maxmcount: int32,
    nmsys: int32,
    nmfreed: int64,
    ngsys: atomic::Int32,
    n_gsyscall_no_p: atomic::Int32,
    pidle: Puintptr,
    npidle: atomic::Int32,
    nmspinning: atomic::Int32,
    needspinning: atomic::Uint32,
    runq: GQueue,
    disable: struct { user: boolean, runnable: GQueue },
    g_free: struct { lock: Mutex_inner, stack: GList, no_stack: GList },
    sudoglock: Mutex_inner,
    sudogcache: &Sudog,
    deferlock: Mutex_inner,
    deferpool: &Defer,
    freem: &M_inner,
    gcwaiting: atomic::Bool,
    stopwait: int32,
    stopnote: Note,
    sysmonwait: atomic::Bool,
    sysmonnote: Note,
    safe_point_fn: (&P) -> unit,
    safe_point_wait: int32,
    safe_point_note: Note,
    profilehz: int32,
    procresizetime: int64,
    totaltime: int64,
    custom_gomaxprocs: boolean,
    sysmonlock: Mutex_inner,
    time_to_run: TimeHistogram_inner,
    idle_time: atomic::Int64,
    total_mutex_wait_time: atomic::Int64,
    stw_stopping_time_gc: TimeHistogram_inner,
    stw_stopping_time_other: TimeHistogram_inner,
    stw_total_time_gc: TimeHistogram_inner,
    stw_total_time_other: TimeHistogram_inner,
    total_runtime_lock_wait_time: atomic::Int64,
    goroutines_created: atomic::Uint64,
}

const SIG_NOTIFY = 1

const SIG_KILL = 2

const SIG_THROW = 4

const SIG_PANIC = 8

const SIG_DEFAULT = 16

const SIG_GO_EXIT = 32

const SIG_SET_STACK = 64

const SIG_UNBLOCK_inner = 128

const SIG_IGN_inner = 256

// Layout of in-memory per-function information prepared by linker
// See https://golang.org/s/go12symtab.
// Keep in sync with linker (../cmd/link/internal/ld/pcln.go:/pclntab)
// and with package debug/gosym and with symtab.go in package runtime.
struct Func_inner {
    export not_in_heap: sys::NotInHeap,
    entry_off: uint32,
    name_off: int32,
    args: int32,
    deferreturn: uint32,
    pcsp: uint32,
    pcfile: uint32,
    pcln: uint32,
    npcdata: uint32,
    cu_offset: uint32,
    start_line: int32,
    func_id: abi::FuncID,
    flag: abi::FuncFlag,
    _: [byte; 1],
    nfuncdata: uint8,
}

// Pseudo-Func that is returned for PCs that occur in inlined code.
// A *Func can be either a *_func or a *funcinl, and they are distinguished
// by the first uintptr.
// TODO(austin): Can we merge this with inlinedCall?
struct Funcinl {
    ones: uint32,
    entry: uintptr,
    name: string,
    file: string,
    line: int32,
    start_line: int32,
}

alias Itab = abi::ITab

// Lock-free stack node.
// Also known to export_test.go.
struct Lfnode {
    next: uint64,
    pushcnt: uintptr,
}

struct Forcegcstate {
    lock: Mutex_inner,
    g: &G_inner,
    idle: atomic::Bool,
}

// A _defer holds an entry on the list of deferred calls.
// If you add a field here, add code to clear it in deferProcStack.
// This struct must match the code in cmd/compile/internal/ssagen/ssa.go:deferstruct
// and cmd/compile/internal/ssagen/ssa.go:(*state).call.
// Some defers will be allocated on the stack and some on the heap.
// All defers are logically part of the stack, so write barriers to
// initialize them are not required. All defers must be manually scanned,
// and for heap defers, marked.
struct Defer {
    heap: boolean,
    rangefunc: boolean,
    sp: uintptr,
    pc: uintptr,
    fn: () -> unit,
    link: &Defer,
    head: &atomic::Pointer<Defer>,
}

// A _panic holds information about an active panic.
// A _panic value must only ever live on the stack.
// The gopanicFP and link fields are stack pointers, but don't need special
// handling during stack growth: because they are pointer-typed and
// _panic values only live on the stack, regular stack pointer
// adjustment takes care of them.
struct Panic {
    arg: any,
    link: &Panic,
    start_pc: uintptr,
    start_sp: unsafe::Pointer,
    pc: uintptr,
    sp: unsafe::Pointer,
    fp: unsafe::Pointer,
    retpc: uintptr,
    defer_bits_ptr: &uint8,
    slots_ptr: unsafe::Pointer,
    recovered: boolean,
    repanicked: boolean,
    goexit: boolean,
    deferreturn: boolean,
}

// SavedOpenDeferState tracks the extra state from _panic that's
// necessary for deferreturn to pick up where gopanic left off,
// without needing to unwind the stack.
struct SavedOpenDeferState {
    retpc: uintptr,
    defer_bits_offset: uintptr,
    slots_offset: uintptr,
}

// AncestorInfo records details of where a task was started.
struct AncestorInfo {
    pcs: [uintptr],
    goid: uint64,
    gopc: uintptr,
}

// A waitReason explains why a task has been stopped.
// See gopark. Do not re-use waitReasons, add new ones.
type WaitReason = uint8

const WAIT_REASON_ZERO: WaitReason = 0

const WAIT_REASON_GC_ASSIST_MARKING: WaitReason = 1

const WAIT_REASON_IO_WAIT: WaitReason = 2

const WAIT_REASON_DUMPING_HEAP: WaitReason = 3

const WAIT_REASON_GARBAGE_COLLECTION: WaitReason = 4

const WAIT_REASON_GARBAGE_COLLECTION_SCAN: WaitReason = 5

const WAIT_REASON_PANIC_WAIT: WaitReason = 6

const WAIT_REASON_GC_ASSIST_WAIT: WaitReason = 7

const WAIT_REASON_GC_SWEEP_WAIT: WaitReason = 8

const WAIT_REASON_GC_SCAVENGE_WAIT: WaitReason = 9

const WAIT_REASON_FINALIZER_WAIT: WaitReason = 10

const WAIT_REASON_FORCE_GC_IDLE: WaitReason = 11

const WAIT_REASON_UPDATE_GOMAXPROCS_IDLE: WaitReason = 12

const WAIT_REASON_SEMACQUIRE: WaitReason = 13

const WAIT_REASON_SLEEP: WaitReason = 14

const WAIT_REASON_CHAN_RECEIVE_NIL_CHAN: WaitReason = 15

const WAIT_REASON_CHAN_SEND_NIL_CHAN: WaitReason = 16

const WAIT_REASON_SELECT_NO_CASES: WaitReason = 17

const WAIT_REASON_SELECT: WaitReason = 18

const WAIT_REASON_CHAN_RECEIVE: WaitReason = 19

const WAIT_REASON_CHAN_SEND: WaitReason = 20

const WAIT_REASON_SYNC_COND_WAIT: WaitReason = 21

const WAIT_REASON_SYNC_MUTEX_LOCK: WaitReason = 22

const WAIT_REASON_SYNC_RW_MUTEX_R_LOCK: WaitReason = 23

const WAIT_REASON_SYNC_RW_MUTEX_LOCK: WaitReason = 24

const WAIT_REASON_SYNC_WAIT_GROUP_WAIT: WaitReason = 25

const WAIT_REASON_TRACE_READER_BLOCKED: WaitReason = 26

const WAIT_REASON_WAIT_FOR_GC_CYCLE: WaitReason = 27

const WAIT_REASON_GC_WORKER_IDLE: WaitReason = 28

const WAIT_REASON_GC_WORKER_ACTIVE: WaitReason = 29

const WAIT_REASON_PREEMPTED: WaitReason = 30

const WAIT_REASON_DEBUG_CALL: WaitReason = 31

const WAIT_REASON_GC_MARK_TERMINATION: WaitReason = 32

const WAIT_REASON_STOPPING_THE_WORLD: WaitReason = 33

const WAIT_REASON_FLUSH_PROC_CACHES: WaitReason = 34

const WAIT_REASON_TRACE_GOROUTINE_STATUS: WaitReason = 35

const WAIT_REASON_TRACE_PROC_STATUS: WaitReason = 36

const WAIT_REASON_PAGE_TRACE_FLUSH: WaitReason = 37

const WAIT_REASON_COROUTINE: WaitReason = 38

const WAIT_REASON_GC_WEAK_TO_STRONG_WAIT: WaitReason = 39

const WAIT_REASON_SYNCTEST_RUN: WaitReason = 40

const WAIT_REASON_SYNCTEST_WAIT: WaitReason = 41

const WAIT_REASON_SYNCTEST_CHAN_RECEIVE: WaitReason = 42

const WAIT_REASON_SYNCTEST_CHAN_SEND: WaitReason = 43

const WAIT_REASON_SYNCTEST_SELECT: WaitReason = 44

const WAIT_REASON_SYNCTEST_WAIT_GROUP_WAIT: WaitReason = 45

const WAIT_REASON_CLEANUP_WAIT: WaitReason = 46

//x:linkname wait_reason_strings runtime.waitReasonStrings
let wait_reason_strings = ([string; 47]) { "", "GC assist marking", "IO wait", "dumping heap", "garbage collection", "garbage collection scan", "panicwait", "GC assist wait", "GC sweep wait", "GC scavenge wait", "finalizer wait", "force gc (idle)", "GOMAXPROCS updater (idle)", "semacquire", "sleep", "chan receive (nil chan)", "chan send (nil chan)", "select (no cases)", "select", "chan receive", "chan send", "sync.Cond.Wait", "sync.Mutex.Lock", "sync.RWMutex.RLock", "sync.RWMutex.Lock", "sync.WaitGroup.Wait", "trace reader (blocked)", "wait for GC cycle", "GC worker (idle)", "GC worker (active)", "preempted", "debug call", "GC mark termination", "stopping the world", "flushing proc caches", "trace goroutine status", "trace proc status", "page trace flush", "coroutine", "GC weak to strong wait", "synctest.Run", "synctest.Wait", "chan receive (durable)", "chan send (durable)", "select (durable)", "sync.WaitGroup.Wait (durable)", "cleanup wait" }

export function (w: WaitReason).string() -> string {
    if w < 0 or w >= wait_reason_strings.length() as WaitReason {
        return "unknown wait reason"
    }
    return wait_reason_strings[w]
}

// WaitReason.is_mutex_wait returns true if the task is blocked because of
// sync.Mutex.Lock or sync.RWMutex.[R]Lock.
//x:nosplit
function (w: WaitReason).is_mutex_wait() -> boolean {
    return w == WAIT_REASON_SYNC_MUTEX_LOCK or w == WAIT_REASON_SYNC_RW_MUTEX_R_LOCK or w == WAIT_REASON_SYNC_RW_MUTEX_LOCK
}

// WaitReason.is_sync_wait returns true if the task is blocked because of
// sync library primitive operations.
//x:nosplit
function (w: WaitReason).is_sync_wait() -> boolean {
    return WAIT_REASON_SYNC_COND_WAIT <= w and w <= WAIT_REASON_SYNC_WAIT_GROUP_WAIT
}

// WaitReason.is_chan_wait is true if the task is blocked because of non-nil
// channel operations or a select statement with at least one case.
//x:nosplit
function (w: WaitReason).is_chan_wait() -> boolean {
    return w == WAIT_REASON_SELECT or w == WAIT_REASON_CHAN_RECEIVE or w == WAIT_REASON_CHAN_SEND
}

function (w: WaitReason).is_waiting_for_suspend_g() -> boolean {
    return is_waiting_for_suspend_g[w]
}

//x:linkname is_waiting_for_suspend_g runtime.isWaitingForSuspendG
// is_waiting_for_suspend_g indicates that a task is only entering _Gwaiting and
// setting a waitReason because it needs to be able to let the suspendG
// (used by the GC and the execution tracer) take ownership of its stack.
// The G is always actually executing on the system stack in these cases.
// TODO(mknyszek): Consider replacing this with a new dedicated G status.
let is_waiting_for_suspend_g = ([boolean; wait_reason_strings.length()]) { false, true, false, false, true, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true, false, false, true, true, true, true, true, true, false, false, false, false, false, false, false, false, false }

function (w: WaitReason).is_idle_in_synctest() -> boolean {
    return is_idle_in_synctest[w]
}

//x:linkname is_idle_in_synctest runtime.isIdleInSynctest
// is_idle_in_synctest indicates that a task is considered idle by synctest.Wait.
let is_idle_in_synctest = ([boolean; wait_reason_strings.length()]) { false, false, false, false, false, false, false, false, false, false, false, false, false, false, true, true, true, true, false, false, false, true, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, false, true, false, true, true, true, true, true, true, false }

// Linked-list of all Ms. Written under sched.lock, read atomically.
let mutable allm: &M_inner

//x:linkname gomaxprocs_inner runtime.gomaxprocs
let mutable gomaxprocs_inner: int32

//x:linkname num_cpu_startup runtime.numCPUStartup
let mutable num_cpu_startup: int32

let mutable forcegc: Forcegcstate

let mutable sched: Schedt

let mutable newprocs: int32

//x:linkname allp_lock runtime.allpLock
// allp_lock protects P-less reads and size changes of allp, idlepMask,
// and timerpMask, and all writes to allp.
let mutable allp_lock: Mutex_inner

// allp.length() == gomaxprocs; may change at safe points, otherwise
// immutable.
let mutable allp: [&P]

//x:linkname idlep_mask runtime.idlepMask
// Bitmask of Ps in _Pidle list, one bit per P. Reads and writes must
// be atomic. Length may change at safe points.
// Each P must update only its own bit. In order to maintain
// consistency, a P going idle must set the idle mask simultaneously with
// updates to the idle P list under the sched.lock, otherwise a racing
// pidleget may clear the mask before pidleput sets the mask,
// corrupting the bitmap.
// N.B., procresize takes ownership of all Ps in stopTheWorldWithSema.
let mutable idlep_mask: PMask

//x:linkname timerp_mask runtime.timerpMask
// Bitmask of Ps that may have a timer, one bit per P. Reads and writes
// must be atomic. Length may change at safe points.
// Ideally, the timer mask would be kept immediately consistent on any timer
// operations. Unfortunately, updating a shared global data structure in the
// timer hot path adds too much overhead in applications frequently switching
// between no timers and some timers.
// As a compromise, the timer mask is updated only on pidleget / pidleput. A
// running P (returned by pidleget) may add a timer at any time, so its mask
// must be set. An idle P (passed to pidleput) cannot add new timers while
// idle, so if it has no timers at that time, its mask may be cleared.
// Thus, we get the following effects on timer-stealing in findRunnable:
// - Idle Ps with no timers when they go idle are never checked in findRunnable
// (for work- or timer-stealing; this is the ideal case).
// - Running Ps must always be checked.
// - Idle Ps whose timers are stolen must continue to be checked until they run
// again, even after timer expiration.
// When the P starts running again, the mask should be set, as a timer may be
// added at any time.
// TODO(prattmic): Additional targeted updates may improve the above cases.
// e.g., updating the mask when stealing a timer.
let mutable timerp_mask: PMask

//x:linkname gc_bg_mark_worker_pool runtime.gcBgMarkWorkerPool
// Pool of GC parked background workers. Entries are type
// *gcBgMarkWorkerNode.
let mutable gc_bg_mark_worker_pool: Lfstack

//x:linkname gc_bg_mark_worker_count runtime.gcBgMarkWorkerCount
// Total number of gcBgMarkWorker tasks. Protected by worldsema.
let mutable gc_bg_mark_worker_count: int32

//x:linkname processor_version_info runtime.processorVersionInfo
// Information about what cpu features are available.
// Packages outside the runtime should not use these
// as they are not an external api.
// Set on startup in asm_{386,amd64}.s
let mutable processor_version_info: uint32

//x:linkname is_intel runtime.isIntel
let mutable is_intel: boolean

let mutable goarm: uint8

let mutable goarmsoftfp: uint8

let mutable islibrary: boolean

let mutable isarchive: boolean

// Must agree with internal/buildcfg.FramePointerEnabled.
const FRAMEPOINTER_ENABLED = GOARCH == "amd64" or GOARCH == "arm64"

// getcallerfp returns the frame pointer of the caller of the caller
// of this function.
//x:nosplit
//x:noinline
function getcallerfp() -> uintptr {
    let mutable fp = getfp()
    if fp != 0 {
        fp = *(fp as unsafe::Pointer as &uintptr)
        fp = *(fp as unsafe::Pointer as &uintptr)
    }
    return fp
}

//x:linkname goarmsoftfp runtime.goarmsoftfp
