// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Malloc profiling.
// Patterned after tcmalloc's algorithms; shorter code.

// X 0.0.1 — src/runtime/mprof.x
module runtime

import internal.abi
import internal.goarch
import internal.profilerecord
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

//x:linkname prof_insert_lock runtime.profInsertLock
// prof_insert_lock protects changes to the start of all *bucket linked lists
let mutable prof_insert_lock: Mutex_inner

//x:linkname prof_block_lock runtime.profBlockLock
// prof_block_lock protects the contents of every blockRecord struct
let mutable prof_block_lock: Mutex_inner

//x:linkname prof_mem_active_lock runtime.profMemActiveLock
// prof_mem_active_lock protects the active field of every memRecord struct
let mutable prof_mem_active_lock: Mutex_inner

//x:linkname prof_mem_future_lock runtime.profMemFutureLock
// prof_mem_future_lock is a set of locks that protect the respective elements
// of the future array of every memRecord struct
let mutable prof_mem_future_lock: [Mutex_inner; MemRecord {}.future.length()]

// profile types
const MEM_PROFILE: BucketType = 1

const BLOCK_PROFILE: BucketType = 2

const MUTEX_PROFILE: BucketType = 3

// size of bucket hash table
const BUCK_HASH_SIZE = 179999

// MAX_SKIP is to account for deferred inline expansion
// when using frame pointer unwinding. We record the stack
// with "physical" frame pointers but handle skipping "logical"
// frames at some point after collecting the stack. So
// we need extra space in order to avoid getting fewer than the
// desired maximum number of frames after expansion.
// This should be at least as large as the largest skip value
// used for profiling; otherwise stacks may be truncated inconsistently
const MAX_SKIP = 6

// MAX_PROF_STACK_DEPTH is the highest valid value for debug.profstackdepth.
// It's used for the bucket.stk func.
// TODO(fg): can we get rid of this?
const MAX_PROF_STACK_DEPTH = 1024

type BucketType = integer

// A bucket holds per-call-stack profiling information.
// The representation is a bit sleazy, inherited from C.
// This struct defines the bucket header. It is followed in
// memory by the stack words and then the actual record
// data, either a memRecord or a blockRecord.
// Per-call-stack profiling information.
// Lookup by hashing call stack into a linked-list hash table.
// None of the fields in this bucket header are modified after
// creation, including its next and allnext links.
// No heap pointers.
struct Bucket {
    _: sys::NotInHeap,
    next: &Bucket,
    allnext: &Bucket,
    typ: BucketType,
    hash: uintptr,
    size: uintptr,
    nstk: uintptr,
}

// A memRecord is the bucket data for a bucket of type memProfile,
// part of the memory profile.
struct MemRecord {
    active: MemRecordCycle,
    future: [MemRecordCycle; 3],
}

// MemRecordCycle
struct MemRecordCycle {
    allocs: uintptr,
    frees: uintptr,
}

// MemRecordCycle.add accumulates b into a. It does not zero b.
function (mutable a: &MemRecordCycle).add(b: &MemRecordCycle) {
    a.allocs += b.allocs
    a.frees += b.frees
}

// A blockRecord is the bucket data for a bucket of type blockProfile,
// which is used in blocking and mutex profiles.
struct BlockRecord {
    count: float,
    cycles: int64,
}

let mutable mbuckets: atomic::UnsafePointer

let mutable bbuckets: atomic::UnsafePointer

let mutable xbuckets: atomic::UnsafePointer

let mutable buckhash: atomic::UnsafePointer

//x:linkname m_prof_cycle runtime.mProfCycle
let mutable m_prof_cycle: MProfCycleHolder

type BuckhashArray = [atomic::UnsafePointer; BUCK_HASH_SIZE]

const M_PROF_CYCLE_WRAP = (MemRecord {}.future.length() as uint32) * (2 << 24)

// MProfCycleHolder holds the global heap profile cycle number (wrapped at
// mProfCycleWrap, stored starting at bit 1), and a flag (stored at bit 0) to
// indicate whether future[cycle] in all buckets has been queued to flush into
// the active profile.
struct MProfCycleHolder {
    value: atomic::Uint32,
}

// MProfCycleHolder.read returns the current cycle count.
function (mutable c: &MProfCycleHolder).read() -> uint32 {
    let mutable cycle: uint32 = 0
    let v = c.value.load()
    cycle = v >> 1
    return cycle
}

// MProfCycleHolder.set_flushed sets the flushed flag. It returns the current cycle count and the
// previous value of the flushed flag.
function (mutable c: &MProfCycleHolder).set_flushed() -> (uint32, boolean) {
    let mutable cycle: uint32 = 0
    let mutable already_flushed: boolean = false
    loop {
        let prev = c.value.load()
        cycle = prev >> 1
        already_flushed = prev & 0x1 != 0
        let next = prev | 0x1
        if c.value.compare_and_swap(prev, next) {
            return (cycle, already_flushed)
        }
    }
}

// MProfCycleHolder.increment increases the cycle count by one, wrapping the value at
// mProfCycleWrap. It clears the flushed flag.
function (mutable c: &MProfCycleHolder).increment() {
    loop {
        let prev = c.value.load()
        let mutable cycle = prev >> 1
        cycle = (cycle + 1) % M_PROF_CYCLE_WRAP
        let next = cycle << 1
        if c.value.compare_and_swap(prev, next) {
            break
        }
    }
}

//x:linkname new_bucket runtime.newBucket
// new_bucket allocates a bucket with the given type and number of stack entries.
function new_bucket(typ: BucketType, nstk: integer) -> &Bucket {
    let mutable size = unsafe::sizeof(Bucket {}) + (nstk as uintptr) * unsafe::sizeof(0 as uintptr)
    when typ is {
        MEM_PROFILE => {
            size += unsafe::sizeof(MemRecord {})
        }
        BLOCK_PROFILE | MUTEX_PROFILE => {
            size += unsafe::sizeof(BlockRecord {})
        }
        _ => {
            throw("invalid profile bucket type")
        }
    }
    let mutable b = persistentalloc(size, 0, &memstats.buckhash_sys) as &Bucket
    b.typ = typ
    b.nstk = nstk as uintptr
    return b
}

// Bucket.stk returns the slice in b holding the stack. The caller can assume that the
// backing array is immutable.
function (b: &Bucket).stk() -> [uintptr] {
    let stk = add(b as unsafe::Pointer, unsafe::sizeof(*b)) as &[uintptr; MAX_PROF_STACK_DEPTH]
    if b.nstk > MAX_PROF_STACK_DEPTH {
        throw("bad profile stack count")
    }
    return stk[..<b.nstk].clip()
}

// Bucket.mp returns the memRecord associated with the memProfile bucket b.
function (b: &Bucket).mp() -> &MemRecord {
    if b.typ != MEM_PROFILE {
        throw("bad use of bucket.mp")
    }
    let data = add(b as unsafe::Pointer, unsafe::sizeof(*b) + b.nstk * unsafe::sizeof(0 as uintptr))
    return data as &MemRecord
}

// Bucket.bp returns the blockRecord associated with the blockProfile bucket b.
function (b: &Bucket).bp() -> &BlockRecord {
    if b.typ != BLOCK_PROFILE and b.typ != MUTEX_PROFILE {
        throw("bad use of bucket.bp")
    }
    let data = add(b as unsafe::Pointer, unsafe::sizeof(*b) + b.nstk * unsafe::sizeof(0 as uintptr))
    return data as &BlockRecord
}

// Return the bucket for stk[0:nstk], allocating new bucket if needed.
function stkbucket(typ: BucketType, size: uintptr, stk: [uintptr], alloc: boolean) -> &Bucket {
    let mutable bh = buckhash.load() as &BuckhashArray
    if bh == nil {
        lock_inner(&prof_insert_lock)
        bh = buckhash.load() as &BuckhashArray
        if bh == nil {
            bh = sys_alloc(unsafe::sizeof(BuckhashArray::zero()), &memstats.buckhash_sys, "profiler hash buckets") as &BuckhashArray
            if bh == nil {
                throw("runtime: cannot allocate memory")
            }
            buckhash.store_no_wb(bh as unsafe::Pointer)
        }
        unlock_inner(&prof_insert_lock)
    }
    let mutable h: uintptr = 0
    for pc in stk {
        h += pc
        h += h << 10
        h ^= h >> 6
    }
    h += size
    h += h << 10
    h ^= h >> 6
    h += h << 3
    h ^= h >> 11
    let i = (h % BUCK_HASH_SIZE) as integer
    {
        let mutable b = bh[i].load() as &Bucket
        while b != nil {
            if b.typ == typ and b.hash == h and b.size == size and eqslice(b.stk(), stk) {
                return b
            }
            b = b.next
        }
    }
    if not alloc {
        return nil
    }
    lock_inner(&prof_insert_lock)
    {
        let mutable b = bh[i].load() as &Bucket
        while b != nil {
            if b.typ == typ and b.hash == h and b.size == size and eqslice(b.stk(), stk) {
                unlock_inner(&prof_insert_lock)
                return b
            }
            b = b.next
        }
    }
    let mutable b = new_bucket(typ, stk.length())
    b.stk().copy_from(stk)
    b.hash = h
    b.size = size
    let mutable allnext: &atomic::UnsafePointer = nil
    if typ == MEM_PROFILE {
        allnext = &mbuckets
    } else if typ == MUTEX_PROFILE {
        allnext = &xbuckets
    } else {
        allnext = &bbuckets
    }
    b.next = bh[i].load() as &Bucket
    b.allnext = allnext.load() as &Bucket
    bh[i].store_no_wb(b as unsafe::Pointer)
    allnext.store_no_wb(b as unsafe::Pointer)
    unlock_inner(&prof_insert_lock)
    return b
}

function eqslice(x: [uintptr], y: [uintptr]) -> boolean {
    if x.length() != y.length() {
        return false
    }
    for (i, xi) in x {
        if xi != y[i] {
            return false
        }
    }
    return true
}

//x:linkname m_prof_next_cycle runtime.mProf_NextCycle
// m_prof_next_cycle publishes the next heap profile cycle and creates a
// fresh heap profile cycle. This operation is fast and can be done
// during STW. The caller must call mProf_Flush before calling
// mProf_NextCycle again.
// This is called by mark termination during STW so allocations and
// frees after the world is started again count towards a new heap
// profiling cycle.
function m_prof_next_cycle() {
    m_prof_cycle.increment()
}

//x:linkname m_prof_flush runtime.mProf_Flush
// m_prof_flush flushes the events from the current heap profiling
// cycle into the active profile. After this it is safe to start a new
// heap profiling cycle with mProf_NextCycle.
// This is called by GC after mark termination starts the world. In
// contrast with mProf_NextCycle, this is somewhat expensive, but safe
// to do concurrently.
function m_prof_flush() {
    let (cycle, already_flushed) = m_prof_cycle.set_flushed()
    if already_flushed {
        return
    }
    let index = cycle % (MemRecord {}.future.length() as uint32)
    lock_inner(&prof_mem_active_lock)
    lock_inner(&prof_mem_future_lock[index])
    m_prof_flush_locked(index)
    unlock_inner(&prof_mem_future_lock[index])
    unlock_inner(&prof_mem_active_lock)
}

//x:linkname m_prof_flush_locked runtime.mProf_FlushLocked
// m_prof_flush_locked flushes the events from the heap profiling cycle at index
// into the active profile. The caller must hold the lock for the active profile
// (profMemActiveLock) and for the profiling cycle at index
// (profMemFutureLock[index]).
function m_prof_flush_locked(index: uint32) {
    assert_lock_held(&prof_mem_active_lock)
    assert_lock_held(&prof_mem_future_lock[index])
    let head = mbuckets.load() as &Bucket
    {
        let mutable b = head
        while b != nil {
            let mutable mp = b.mp()
            let mutable mpc = &mp.future[index]
            mp.active.add(mpc)
            *mpc = MemRecordCycle {}
            b = b.allnext
        }
    }
}

//x:linkname m_prof_post_sweep runtime.mProf_PostSweep
// m_prof_post_sweep records that all sweep frees for this GC cycle have
// completed. This has the effect of publishing the heap profile
// snapshot as of the last mark termination without advancing the heap
// profile cycle.
function m_prof_post_sweep() {
    let cycle = m_prof_cycle.read() + 1
    let index = cycle % (MemRecord {}.future.length() as uint32)
    lock_inner(&prof_mem_active_lock)
    lock_inner(&prof_mem_future_lock[index])
    m_prof_flush_locked(index)
    unlock_inner(&prof_mem_future_lock[index])
    unlock_inner(&prof_mem_active_lock)
}

//x:linkname m_prof_malloc runtime.mProf_Malloc
// Called by malloc to record a profiled block.
function m_prof_malloc(mp: &M_inner, p: unsafe::Pointer, size: uintptr) {
    if mp.prof_stack == nil {
        return
    }
    let nstk = callers_inner(3, mp.prof_stack[..<debug.profstackdepth + 2])
    let index = (m_prof_cycle.read() + 2) % (MemRecord {}.future.length() as uint32)
    let mutable b = stkbucket(MEM_PROFILE, size, mp.prof_stack[..<nstk], true)
    let mutable mr = b.mp()
    let mutable mpc = &mr.future[index]
    lock_inner(&prof_mem_future_lock[index])
    mpc.allocs += 1
    unlock_inner(&prof_mem_future_lock[index])
    systemstack(function() {
        setprofilebucket(p, b)
    })
}

//x:linkname m_prof_free runtime.mProf_Free
// Called when freeing a profiled block.
function m_prof_free(mutable b: &Bucket) {
    let index = (m_prof_cycle.read() + 1) % (MemRecord {}.future.length() as uint32)
    let mutable mp = b.mp()
    let mutable mpc = &mp.future[index]
    lock_inner(&prof_mem_future_lock[index])
    mpc.frees += 1
    unlock_inner(&prof_mem_future_lock[index])
}

let mutable blockprofilerate: uint64

//x:linkname set_block_profile_rate runtime.SetBlockProfileRate
// set_block_profile_rate controls the fraction of task blocking events
// that are reported in the blocking profile. The profiler aims to sample
// an average of one blocking event per rate nanoseconds spent blocked.
// To include every blocking event in the profile, pass rate = 1.
// To turn off profiling entirely, pass rate <= 0.
export function set_block_profile_rate(rate: integer) {
    let mutable r: int64 = 0
    if rate <= 0 {
        r = 0
    } else if rate == 1 {
        r = 1
    } else {
        r = ((rate as float) * (ticks_per_second() as float) / (1000 * 1000 * 1000)) as int64
        if r == 0 {
            r = 1
        }
    }
    atomic::store64(&blockprofilerate, r as uint64)
}

function blockevent(mutable cycles: int64, skip: integer) {
    if cycles <= 0 {
        cycles = 1
    }
    let rate = atomic::load64(&blockprofilerate) as int64
    if blocksampled_inner(cycles, rate) {
        saveblockevent(cycles, rate, skip + 1, BLOCK_PROFILE)
    }
}

//x:linkname blocksampled_inner runtime.blocksampled
// blocksampled_inner returns true for all events where cycles >= rate. Shorter
// events have a cycles/rate random chance of returning true.
function blocksampled_inner(cycles: int64, rate: int64) -> boolean {
    if rate <= 0 or (rate > cycles and cheaprand64_inner() % rate > cycles) {
        return false
    }
    return true
}

// saveblockevent records a profile event of the type specified by which.
// cycles is the quantity associated with this event and rate is the sampling rate,
// used to adjust the cycles value in the manner determined by the profile type.
// skip is the number of frames to omit from the traceback associated with the event.
// The traceback will be recorded from the stack of the task associated with the current m.
// skip should be positive if this event is recorded from the current stack
// (e.g. when this is not called from a system stack)
function saveblockevent(cycles: int64, rate: int64, mutable skip: integer, which: BucketType) {
    if debug.profstackdepth == 0 {
        return
    }
    if skip > MAX_SKIP {
        print("requested skip=", skip)
        throw("invalid skip value")
    }
    let mutable gp = getg_inner()
    let mutable mp = acquirem_inner()
    let mutable nstk: integer = 0
    if tracefpunwindoff() or gp.m.has_cgo_on_stack() {
        if gp.m.curg == nil or gp.m.curg == gp {
            nstk = callers_inner(skip, mp.prof_stack)
        } else {
            nstk = gcallers(gp.m.curg, skip, mp.prof_stack)
        }
    } else {
        if gp.m.curg == nil or gp.m.curg == gp {
            if skip > 0 {
                skip -= 1
            }
            nstk = fp_traceback_partial_expand(skip, getfp() as unsafe::Pointer, mp.prof_stack)
        } else {
            mp.prof_stack[0] = gp.m.curg.sched.pc
            nstk = 1 + fp_traceback_partial_expand(skip, gp.m.curg.sched.bp as unsafe::Pointer, mp.prof_stack[1..])
        }
    }
    save_block_event_stack(cycles, rate, mp.prof_stack[..<nstk], which)
    releasem_inner(mp)
}

//x:linkname fp_traceback_partial_expand runtime.fpTracebackPartialExpand
// fp_traceback_partial_expand records a call stack obtained starting from fp.
// This function will skip the given number of frames, properly accounting for
// inlining, and save remaining frames as "physical" return addresses. The
// consumer should later use CallersFrames or similar to expand inline frames.
function fp_traceback_partial_expand(mutable skip: integer, mutable fp: unsafe::Pointer, mutable pc_buf: [uintptr]) -> integer {
    let mutable n: integer = 0
    let mutable last_func_id = abi::FUNC_ID_NORMAL
    let skip_or_add = function(ret_pc: uintptr) -> boolean {
        if skip > 0 {
            skip -= 1
        } else if n < pc_buf.length() {
            pc_buf[n] = ret_pc
            n += 1
        }
        return n < pc_buf.length()
    }
    while n < pc_buf.length() and fp != nil {
        let pc = *(((fp as uintptr) + goarch::PTR_SIZE) as unsafe::Pointer as &uintptr)
        if skip > 0 {
            let call_pc = pc - 1
            let fi = findfunc(call_pc)
            let (mutable u, mutable uf) = new_inline_unwinder(fi, call_pc)
            while uf.valid() {
                let sf = u.src_func(uf)
                if sf.func_id == abi::FUNC_ID_WRAPPER and elide_wrapper_calling(last_func_id) {
                } else {
                    {
                        let more = skip_or_add(uf.pc + 1)
                        if not more {
                            return n
                        }
                    }
                }
                last_func_id = sf.func_id
                uf = u.next(uf)
            }
        } else {
            pc_buf[n] = pc
            n += 1
        }
        fp = (*(fp as &uintptr)) as unsafe::Pointer
    }
    return n
}

// MLockProfile holds information about the runtime-internal lock contention
// experienced and caused by this M, to report in metrics and profiles.
// These measurements are subject to some notable constraints: First, the fast
// path for lock and unlock must remain very fast, with a minimal critical
// section. Second, the critical section during contention has to remain small
// too, so low levels of contention are less likely to snowball into large ones.
// The reporting code cannot acquire new locks until the M has released all
// other locks, which means no memory allocations and encourages use of
// (temporary) M-local storage.
// The M has space for storing one call stack that caused contention, and the
// magnitude of that contention. It also has space to store the magnitude of
// additional contention the M caused, since it might encounter several
// contention events before it releases all of its locks and is thus able to
// transfer the locally buffered call stack and magnitude into the profile.
// The M collects the call stack when it unlocks the contended lock. The
// traceback takes place outside of the lock's critical section.
// The profile for contention on sync.Mutex blames the caller of Unlock for the
// amount of contention experienced by the callers of Lock which had to wait.
// When there are several critical sections, this allows identifying which of
// them is responsible. We must match that reporting behavior for contention on
// runtime-internal locks.
// When the M unlocks its last mutex, it transfers the locally buffered call
// stack and magnitude into the profile. As part of that step, it also transfers
// any "additional contention" time to the profile. Any lock contention that it
// experiences while adding samples to the profile will be recorded later as
// "additional contention" and not include a call stack, to avoid an echo.
struct MLockProfile {
    wait_time: atomic::Int64,
    stack: [uintptr],
    cycles: int64,
    cycles_lost: int64,
    have_stack: boolean,
    disabled: boolean,
}

function (prof: &MLockProfile).start() -> int64 {
    if cheaprandn(G_TRACKING_PERIOD_inner) == 0 {
        return nanotime_inner()
    }
    return 0
}

function (mutable prof: &MLockProfile).end(start: int64) {
    if start != 0 {
        prof.wait_time.add((nanotime_inner() - start) * G_TRACKING_PERIOD_inner)
    }
}

// MLockProfile.record_unlock prepares data for later addition to the mutex contention
// profile. The M may hold arbitrary locks during this call.
// From unlock2, we might not be holding a p in this code.
//x:nowritebarrierrec
function (mutable prof: &MLockProfile).record_unlock(mutable cycles: int64) {
    if cycles < 0 {
        cycles = 0
    }
    if prof.disabled {
        prof.cycles_lost += cycles
        return
    }
    {
        let prev = prof.cycles
        if prev > 0 {
            if cycles == 0 {
                return
            }
            let prev_score = cheaprandu64() % (prev as uint64)
            let this_score = cheaprandu64() % (cycles as uint64)
            if prev_score > this_score {
                prof.cycles_lost += cycles
                return
            } else {
                prof.cycles_lost += prev
            }
        }
    }
    prof.capture_stack()
    prof.cycles = cycles
}

function (mutable prof: &MLockProfile).capture_stack() {
    if debug.profstackdepth == 0 {
        return
    }
    let mutable skip = 4
    if STATIC_LOCK_RANKING {
        skip += 1
    }
    prof.have_stack = true
    let mutable nstk: integer = 0
    let gp = getg_inner()
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    systemstack(function() {
        let mutable u = Unwinder {}
        u.init_at(pc, sp, 0, gp, UNWIND_SILENT_ERRORS | UNWIND_JUMP_STACK)
        nstk = traceback_p_cs(&u, skip, prof.stack)
    })
    if nstk < prof.stack.length() {
        prof.stack[nstk] = 0
    }
}

// MLockProfile.store adds the M's local record to the mutex contention profile.
// From unlock2, we might not be holding a p in this code.
//x:nowritebarrierrec
function (mutable prof: &MLockProfile).store() {
    {
        let gp = getg_inner()
        if gp.m.locks / MUTEX_M_LOCKS_DELTA == 1 and gp.m.m_lock_profile.have_stack {
            prof.store_slow()
        }
    }
}

function (mutable prof: &MLockProfile).store_slow() {
    let mp = acquirem_inner()
    prof.disabled = true
    let mutable nstk = debug.profstackdepth as integer
    {
        let mutable i = 0
        while i < nstk {
            {
                let pc = prof.stack[i]
                if pc == 0 {
                    nstk = i
                    break
                }
            }
            i += 1
        }
    }
    let cycles = prof.cycles
    let lost = prof.cycles_lost
    (prof.cycles, prof.cycles_lost) = (0, 0)
    prof.have_stack = false
    let rate = atomic::load64(&mutexprofilerate) as int64
    save_block_event_stack(cycles, rate, prof.stack[..<nstk], MUTEX_PROFILE)
    if lost > 0 {
        let lost_stk = ([uintptr; 1]) { abi::func_pcabi_internal(lost_contended_runtime_lock) + sys::PC_QUANTUM }
        save_block_event_stack(lost, rate, lost_stk[..], MUTEX_PROFILE)
    }
    prof.disabled = false
    releasem_inner(mp)
}

//x:linkname save_block_event_stack runtime.saveBlockEventStack
function save_block_event_stack(cycles: int64, rate: int64, stk: [uintptr], which: BucketType) {
    let mutable b = stkbucket(which, 0, stk, true)
    let mutable bp = b.bp()
    lock_inner(&prof_block_lock)
    if which == BLOCK_PROFILE and cycles < rate {
        bp.count += (rate as float) / (cycles as float)
        bp.cycles += rate
    } else if which == MUTEX_PROFILE {
        bp.count += rate as float
        bp.cycles += rate * cycles
    } else {
        bp.count += 1
        bp.cycles += cycles
    }
    unlock_inner(&prof_block_lock)
}

let mutable mutexprofilerate: uint64

//x:linkname set_mutex_profile_fraction runtime.SetMutexProfileFraction
// set_mutex_profile_fraction controls the fraction of mutex contention events
// that are reported in the mutex profile. On average 1/rate events are
// reported. The previous rate is returned.
// To turn off profiling entirely, pass rate 0.
// To just read the current rate, pass rate < 0.
// (For n>1 the details of sampling may change.)
export function set_mutex_profile_fraction(rate: integer) -> integer {
    if rate < 0 {
        return mutexprofilerate as integer
    }
    let old = mutexprofilerate
    atomic::store64(&mutexprofilerate, rate as uint64)
    return old as integer
}

function mutexevent(mutable cycles: int64, skip: integer) {
    if cycles < 0 {
        cycles = 0
    }
    let rate = atomic::load64(&mutexprofilerate) as int64
    if rate > 0 and cheaprand64_inner() % rate == 0 {
        saveblockevent(cycles, rate, skip + 1, MUTEX_PROFILE)
    }
}

// A StackRecord describes a single execution stack.
export struct StackRecord {
    export stack0: [uintptr; 32],
}

// StackRecord.stack returns the stack trace associated with the record,
// a prefix of r.Stack0.
export function (r: &StackRecord).stack() -> [uintptr] {
    for (i, v) in r.stack0 {
        if v == 0 {
            return r.stack0[0..<i]
        }
    }
    return r.stack0[0..]
}

//x:linkname mem_profile_rate runtime.MemProfileRate
// mem_profile_rate controls the fraction of memory allocations
// that are recorded and reported in the memory profile.
// The profiler aims to sample an average of
// one allocation per MemProfileRate bytes allocated.
// To include every allocated block in the profile, set MemProfileRate to 1.
// To turn off profiling entirely, set MemProfileRate to 0.
// The tools that process the memory profiles assume that the
// profile rate is constant across the lifetime of the program
// and equal to the current value. Programs that change the
// memory profiling rate should do so just once, as early as
// possible in the execution of the program (for example,
// at the beginning of main).
export let mutable mem_profile_rate: integer = 512 * 1024

//x:linkname disable_memory_profiling runtime.disableMemoryProfiling
// disable_memory_profiling is set by the linker if memory profiling
// is not used and the link type guarantees nobody else could use it
// elsewhere.
// We check if the runtime.memProfileInternal symbol is present.
let mutable disable_memory_profiling: boolean

// A MemProfileRecord describes the live objects allocated
// by a particular call sequence (stack trace).
export struct MemProfileRecord {
    export alloc_bytes: int64,
    export free_bytes: int64,
    export alloc_objects: int64,
    export free_objects: int64,
    export stack0: [uintptr; 32],
}

// MemProfileRecord.in_use_bytes returns the number of bytes in use (AllocBytes - FreeBytes).
export function (r: &MemProfileRecord).in_use_bytes() -> int64 {
    return r.alloc_bytes - r.free_bytes
}

// MemProfileRecord.in_use_objects returns the number of objects in use (AllocObjects - FreeObjects).
export function (r: &MemProfileRecord).in_use_objects() -> int64 {
    return r.alloc_objects - r.free_objects
}

// MemProfileRecord.stack returns the stack trace associated with the record,
// a prefix of r.Stack0.
export function (r: &MemProfileRecord).stack() -> [uintptr] {
    for (i, v) in r.stack0 {
        if v == 0 {
            return r.stack0[0..<i]
        }
    }
    return r.stack0[0..]
}

//x:linkname mem_profile runtime.MemProfile
// mem_profile returns a profile of memory allocated and freed per allocation
// site.
// MemProfile returns n, the number of records in the current memory profile.
// If p.length() >= n, MemProfile copies the profile into p and returns n, true.
// If p.length() < n, MemProfile does not change p and returns n, false.
// If inuseZero is true, the profile includes allocation records
// where r.AllocBytes > 0 but r.AllocBytes == r.FreeBytes.
// These are sites where memory was allocated, but it has all
// been released back to the runtime.
// The returned profile may be up to two garbage collection cycles old.
// This is to avoid skewing the profile toward allocations; because
// allocations happen in real time but frees are delayed until the garbage
// collector performs sweeping, the profile only accounts for allocations
// that have had a chance to be freed by the garbage collector.
// Most clients should use the runtime/pprof package or
// the testing package's -test.memprofile flag instead
// of calling MemProfile directly.
export function mem_profile(mutable p: [MemProfileRecord], inuse_zero: boolean) -> (integer, boolean) {
    return mem_profile_internal(p.length(), inuse_zero, function(r: profilerecord::MemProfileRecord) {
        copy_mem_profile_record(&p[0], r)
        p = p[1..]
    })
}

//x:linkname mem_profile_internal runtime.memProfileInternal
// mem_profile_internal returns the number of records n in the profile. If there
// are less than size records, copyFn is invoked for each record, and ok returns
// true.
// The linker set disableMemoryProfiling to true to disable memory profiling
// if this function is not reachable. Mark it noinline to ensure the symbol exists.
// (This function is big and normally not inlined anyway.)
// See also disableMemoryProfiling above and cmd/link/internal/ld/lib.go:linksetup.
//x:noinline
function mem_profile_internal(size: integer, inuse_zero: boolean, copy_fn: (profilerecord::MemProfileRecord) -> unit) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let cycle = m_prof_cycle.read()
    let index = cycle % (MemRecord {}.future.length() as uint32)
    lock_inner(&prof_mem_active_lock)
    lock_inner(&prof_mem_future_lock[index])
    m_prof_flush_locked(index)
    unlock_inner(&prof_mem_future_lock[index])
    let mutable clear = true
    let head = mbuckets.load() as &Bucket
    {
        let mutable b = head
        while b != nil {
            let mp = b.mp()
            if inuse_zero or mp.active.allocs != mp.active.frees {
                n += 1
            }
            if mp.active.allocs != 0 or mp.active.frees != 0 {
                clear = false
            }
            b = b.allnext
        }
    }
    if clear {
        n = 0
        {
            let mutable b = head
            while b != nil {
                let mutable mp = b.mp()
                for c in 0..<mp.future.length() {
                    lock_inner(&prof_mem_future_lock[c])
                    mp.active.add(&mp.future[c])
                    mp.future[c] = MemRecordCycle {}
                    unlock_inner(&prof_mem_future_lock[c])
                }
                if inuse_zero or mp.active.allocs != mp.active.frees {
                    n += 1
                }
                b = b.allnext
            }
        }
    }
    if n <= size {
        ok = true
        {
            let mutable b = head
            while b != nil {
                let mp = b.mp()
                if inuse_zero or mp.active.allocs != mp.active.frees {
                    let r = profilerecord::MemProfileRecord {
                        object_size: b.size as int64,
                        alloc_objects: mp.active.allocs as int64,
                        free_objects: mp.active.frees as int64,
                        stack: b.stk(),
                    }
                    copy_fn(r)
                }
                b = b.allnext
            }
        }
    }
    unlock_inner(&prof_mem_active_lock)
    return (n, ok)
}

//x:linkname copy_mem_profile_record runtime.copyMemProfileRecord
function copy_mem_profile_record(mutable dst: &MemProfileRecord, src: profilerecord::MemProfileRecord) {
    dst.alloc_bytes = src.alloc_objects * src.object_size
    dst.free_bytes = src.free_objects * src.object_size
    dst.alloc_objects = src.alloc_objects
    dst.free_objects = src.free_objects
    if RACEENABLED_inner {
        racewriterangepc((&dst.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack0), sys::get_caller_pc(), abi::func_pcabi_internal(mem_profile))
    }
    if MSANENABLED {
        msanwrite((&dst.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack0))
    }
    if ASANENABLED {
        asanwrite((&dst.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack0))
    }
    let i = dst.stack0[..].copy_from(src.stack)
    dst.stack0[i..].clear()
}

//x:linkname pprof_mem_profile_internal runtime.pprof_memProfileInternal
function pprof_mem_profile_internal(mutable p: [profilerecord::MemProfileRecord], inuse_zero: boolean) -> (integer, boolean) {
    return mem_profile_internal(p.length(), inuse_zero, function(r: profilerecord::MemProfileRecord) {
        p[0] = r
        p = p[1..]
    })
}

function iterate_memprof(fn: (&Bucket, uintptr, &uintptr, uintptr, uintptr, uintptr) -> unit) {
    lock_inner(&prof_mem_active_lock)
    let head = mbuckets.load() as &Bucket
    {
        let mutable b = head
        while b != nil {
            let mp = b.mp()
            fn(b, b.nstk, &b.stk()[0], b.size, mp.active.allocs, mp.active.frees)
            b = b.allnext
        }
    }
    unlock_inner(&prof_mem_active_lock)
}

// BlockProfileRecord describes blocking events originated
// at a particular call sequence (stack trace).
export struct BlockProfileRecord {
    export count: int64,
    export cycles: int64,
    export stack_record: StackRecord,
}

export function (self_recv: &BlockProfileRecord).stack() -> [uintptr] {
    return self_recv.stack_record.stack()
}

//x:linkname block_profile runtime.BlockProfile
// block_profile returns n, the number of records in the current blocking profile.
// If p.length() >= n, BlockProfile copies the profile into p and returns n, true.
// If p.length() < n, BlockProfile does not change p and returns n, false.
// Most clients should use the [runtime/pprof] package or
// the [testing] package's -test.blockprofile flag instead
// of calling BlockProfile directly.
export function block_profile(mutable p: [BlockProfileRecord]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let mutable m: integer = 0
    (n, ok) = block_profile_internal(p.length(), function(r: profilerecord::BlockProfileRecord) {
        copy_block_profile_record(&p[m], r)
        m += 1
    })
    if ok {
        expand_frames(p[..<n])
    }
    return (n, ok)
}

//x:linkname expand_frames runtime.expandFrames
function expand_frames(mutable p: [BlockProfileRecord]) {
    let mutable expanded_stack = make_prof_stack()
    for i in 0..<p.length() {
        let mutable cf = callers_frames(p[i].stack_record.stack())
        let mutable j = 0
        while j < expanded_stack.length() {
            let (f, more) = cf.next()
            expanded_stack[j] = f.pc + 1
            j += 1
            if not more {
                break
            }
        }
        let k = p[i].stack_record.stack0[..].copy_from(expanded_stack[..<j])
        p[i].stack_record.stack0[k..].clear()
    }
}

//x:linkname block_profile_internal runtime.blockProfileInternal
// block_profile_internal returns the number of records n in the profile. If there
// are less than size records, copyFn is invoked for each record, and ok returns
// true.
function block_profile_internal(size: integer, copy_fn: (profilerecord::BlockProfileRecord) -> unit) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    lock_inner(&prof_block_lock)
    let head = bbuckets.load() as &Bucket
    {
        let mutable b = head
        while b != nil {
            n += 1
            b = b.allnext
        }
    }
    if n <= size {
        ok = true
        {
            let mutable b = head
            while b != nil {
                let bp = b.bp()
                let mutable r = profilerecord::BlockProfileRecord { count: bp.count as int64, cycles: bp.cycles, stack: b.stk() }
                if r.count == 0 {
                    r.count = 1
                }
                copy_fn(r)
                b = b.allnext
            }
        }
    }
    unlock_inner(&prof_block_lock)
    return (n, ok)
}

//x:linkname copy_block_profile_record runtime.copyBlockProfileRecord
// copy_block_profile_record copies the sample values and call stack from src to dst.
// The call stack is copied as-is. The caller is responsible for handling inline
// expansion, needed when the call stack was collected with frame pointer unwinding.
function copy_block_profile_record(mutable dst: &BlockProfileRecord, src: profilerecord::BlockProfileRecord) {
    dst.count = src.count
    dst.cycles = src.cycles
    if RACEENABLED_inner {
        racewriterangepc((&dst.stack_record.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack_record.stack0), sys::get_caller_pc(), abi::func_pcabi_internal(block_profile))
    }
    if MSANENABLED {
        msanwrite((&dst.stack_record.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack_record.stack0))
    }
    if ASANENABLED {
        asanwrite((&dst.stack_record.stack0[0]) as unsafe::Pointer, unsafe::sizeof(dst.stack_record.stack0))
    }
    let i = dst.stack_record.stack0[..].copy_from(src.stack)
    dst.stack_record.stack0[i..].clear()
}

//x:linkname pprof_block_profile_internal runtime.pprof_blockProfileInternal
function pprof_block_profile_internal(mutable p: [profilerecord::BlockProfileRecord]) -> (integer, boolean) {
    return block_profile_internal(p.length(), function(r: profilerecord::BlockProfileRecord) {
        p[0] = r
        p = p[1..]
    })
}

//x:linkname mutex_profile runtime.MutexProfile
// mutex_profile returns n, the number of records in the current mutex profile.
// If p.length() >= n, MutexProfile copies the profile into p and returns n, true.
// Otherwise, MutexProfile does not change p, and returns n, false.
// Most clients should use the [runtime/pprof] package
// instead of calling MutexProfile directly.
export function mutex_profile(mutable p: [BlockProfileRecord]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let mutable m: integer = 0
    (n, ok) = mutex_profile_internal(p.length(), function(r: profilerecord::BlockProfileRecord) {
        copy_block_profile_record(&p[m], r)
        m += 1
    })
    if ok {
        expand_frames(p[..<n])
    }
    return (n, ok)
}

//x:linkname mutex_profile_internal runtime.mutexProfileInternal
// mutex_profile_internal returns the number of records n in the profile. If there
// are less than size records, copyFn is invoked for each record, and ok returns
// true.
function mutex_profile_internal(size: integer, copy_fn: (profilerecord::BlockProfileRecord) -> unit) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    lock_inner(&prof_block_lock)
    let head = xbuckets.load() as &Bucket
    {
        let mutable b = head
        while b != nil {
            n += 1
            b = b.allnext
        }
    }
    if n <= size {
        ok = true
        {
            let mutable b = head
            while b != nil {
                let bp = b.bp()
                let r = profilerecord::BlockProfileRecord { count: bp.count as int64, cycles: bp.cycles, stack: b.stk() }
                copy_fn(r)
                b = b.allnext
            }
        }
    }
    unlock_inner(&prof_block_lock)
    return (n, ok)
}

//x:linkname pprof_mutex_profile_internal runtime.pprof_mutexProfileInternal
function pprof_mutex_profile_internal(mutable p: [profilerecord::BlockProfileRecord]) -> (integer, boolean) {
    return mutex_profile_internal(p.length(), function(r: profilerecord::BlockProfileRecord) {
        p[0] = r
        p = p[1..]
    })
}

//x:linkname thread_create_profile runtime.ThreadCreateProfile
// thread_create_profile returns n, the number of records in the thread creation profile.
// If p.length() >= n, ThreadCreateProfile copies the profile into p and returns n, true.
// If p.length() < n, ThreadCreateProfile does not change p and returns n, false.
// Most clients should use the runtime/pprof package instead
// of calling ThreadCreateProfile directly.
export function thread_create_profile(mutable p: [StackRecord]) -> (integer, boolean) {
    return thread_create_profile_internal(p.length(), function(r: profilerecord::StackRecord) {
        let i = p[0].stack0[..].copy_from(r.stack)
        p[0].stack0[i..].clear()
        p = p[1..]
    })
}

//x:linkname thread_create_profile_internal runtime.threadCreateProfileInternal
// thread_create_profile_internal returns the number of records n in the profile.
// If there are less than size records, copyFn is invoked for each record, and
// ok returns true.
function thread_create_profile_internal(size: integer, copy_fn: (profilerecord::StackRecord) -> unit) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let first = atomic::loadp((&allm) as unsafe::Pointer) as &M_inner
    {
        let mutable mp = first
        while mp != nil {
            n += 1
            mp = mp.alllink
        }
    }
    if n <= size {
        ok = true
        {
            let mutable mp = first
            while mp != nil {
                let r = profilerecord::StackRecord { stack: mp.createstack[..] }
                copy_fn(r)
                mp = mp.alllink
            }
        }
    }
    return (n, ok)
}

//x:linkname pprof_thread_create_internal runtime.pprof_threadCreateInternal
function pprof_thread_create_internal(mutable p: [profilerecord::StackRecord]) -> (integer, boolean) {
    return thread_create_profile_internal(p.length(), function(r: profilerecord::StackRecord) {
        p[0] = r
        p = p[1..]
    })
}

//x:linkname pprof_goroutine_profile_with_labels runtime.pprof_goroutineProfileWithLabels
function pprof_goroutine_profile_with_labels(p: [profilerecord::StackRecord], labels: [unsafe::Pointer]) -> (integer, boolean) {
    return goroutine_profile_with_labels(p, labels)
}

//x:linkname goroutine_profile_with_labels runtime.goroutineProfileWithLabels
// labels may be nil. If labels is non-nil, it must have the same length as p.
function goroutine_profile_with_labels(p: [profilerecord::StackRecord], mutable labels: [unsafe::Pointer]) -> (integer, boolean) {
    if labels != nil and labels.length() != p.length() {
        labels = nil
    }
    return goroutine_profile_with_labels_concurrent(p, labels)
}

//x:linkname pprof_goroutine_leak_profile_with_labels runtime.pprof_goroutineLeakProfileWithLabels
function pprof_goroutine_leak_profile_with_labels(p: [profilerecord::StackRecord], labels: [unsafe::Pointer]) -> (integer, boolean) {
    return goroutine_leak_profile_with_labels(p, labels)
}

//x:linkname goroutine_leak_profile_with_labels runtime.goroutineLeakProfileWithLabels
// labels may be nil. If labels is non-nil, it must have the same length as p.
function goroutine_leak_profile_with_labels(p: [profilerecord::StackRecord], mutable labels: [unsafe::Pointer]) -> (integer, boolean) {
    if labels != nil and labels.length() != p.length() {
        labels = nil
    }
    return goroutine_leak_profile_with_labels_concurrent(p, labels)
}

//x:linkname goroutine_profile_inner runtime.goroutineProfile
let mutable goroutine_profile_inner = struct { sema: uint32, active: boolean, offset: atomic::Int64, records: [profilerecord::StackRecord], labels: [unsafe::Pointer] } { sema: 1 }

// GoroutineProfileState indicates the status of a task's stack for the
// current in-progress task profile. Goroutines' stacks are initially
// "Absent" from the profile, and end up "Satisfied" by the time the profile is
// complete. While a task's stack is being captured, its
// goroutineProfileState will be "InProgress" and it will not be able to run
// until the capture completes and the state moves to "Satisfied".
// Some tasks (the finalizer task, which at various times can be
// either a "system" or a "user" task, and the task that is
// coordinating the profile, any tasks created during the profile) move
// directly to the "Satisfied" state.
type GoroutineProfileState = uint32

const GOROUTINE_PROFILE_ABSENT: GoroutineProfileState = 0

const GOROUTINE_PROFILE_IN_PROGRESS: GoroutineProfileState = 1

const GOROUTINE_PROFILE_SATISFIED: GoroutineProfileState = 2

type GoroutineProfileStateHolder = atomic::Uint32

export function (p: &GoroutineProfileStateHolder).load() -> GoroutineProfileState {
    return (p as &atomic::Uint32).load() as GoroutineProfileState
}

export function (p: &GoroutineProfileStateHolder).store(value: GoroutineProfileState) {
    (p as &atomic::Uint32).store(value as uint32)
}

export function (p: &GoroutineProfileStateHolder).compare_and_swap(old: GoroutineProfileState, new: GoroutineProfileState) -> boolean {
    return (p as &atomic::Uint32).compare_and_swap(old as uint32, new as uint32)
}

//x:linkname goroutine_leak_profile_with_labels_concurrent runtime.goroutineLeakProfileWithLabelsConcurrent
function goroutine_leak_profile_with_labels_concurrent(mutable p: [profilerecord::StackRecord], mutable labels: [unsafe::Pointer]) -> (integer, boolean) {
    let mutable n: integer = 0
    if p.length() == 0 {
        return (work.goroutine_leak.count, false)
    }
    let pcbuf = make_prof_stack()
    n = work.goroutine_leak.count
    if n > p.length() {
        return (n, false)
    }
    let mutable offset: integer = 0
    for_each_g_race(function(gp1: &G_inner) {
        if readgstatus(gp1) & ~(GSCAN as uint32) == GLEAKED {
            systemstack(function() {
                saveg(~(0 as uintptr), ~(0 as uintptr), gp1, &p[offset], pcbuf)
            })
            if labels != nil {
                labels[offset] = gp1.labels
            }
            offset += 1
        }
    })
    if RACEENABLED_inner {
        raceacquire((&label_sync) as unsafe::Pointer)
    }
    return (n, true)
}

//x:linkname goroutine_profile_with_labels_concurrent runtime.goroutineProfileWithLabelsConcurrent
function goroutine_profile_with_labels_concurrent(mutable p: [profilerecord::StackRecord], mutable labels: [unsafe::Pointer]) -> (integer, boolean) {
    let mutable n: integer = 0
    if p.length() == 0 {
        return (gcount(false) as integer, false)
    }
    semacquire_inner(&goroutine_profile_inner.sema)
    let mutable ourg = getg_inner()
    let pcbuf = make_prof_stack()
    let mutable stw = stop_the_world(STW_GOROUTINE_PROFILE)
    n = gcount(false) as integer
    if fing_status.load() & FING_RUNNING_FINALIZER != 0 {
        n += 1
    }
    n += gc_cleanups.running.load() as integer
    if n > p.length() {
        start_the_world(stw)
        semrelease(&goroutine_profile_inner.sema)
        return (n, false)
    }
    let sp = sys::get_caller_sp()
    let pc = sys::get_caller_pc()
    systemstack(function() {
        saveg(pc, sp, ourg, &p[0], pcbuf)
    })
    if labels != nil {
        labels[0] = ourg.labels
    }
    ourg.goroutine_profiled.store(GOROUTINE_PROFILE_SATISFIED)
    goroutine_profile_inner.offset.store(1)
    goroutine_profile_inner.active = true
    goroutine_profile_inner.records = p
    goroutine_profile_inner.labels = labels
    start_the_world(stw)
    for_each_g_race(function(gp1: &G_inner) {
        try_record_goroutine_profile(gp1, pcbuf, gosched)
    })
    stw = stop_the_world(STW_GOROUTINE_PROFILE_CLEANUP)
    let end_offset = goroutine_profile_inner.offset.swap(0)
    goroutine_profile_inner.active = false
    goroutine_profile_inner.records = nil
    goroutine_profile_inner.labels = nil
    start_the_world(stw)
    for_each_g_race(function(mutable gp1: &G_inner) {
        gp1.goroutine_profiled.store(GOROUTINE_PROFILE_ABSENT)
    })
    if RACEENABLED_inner {
        raceacquire((&label_sync) as unsafe::Pointer)
    }
    if n != end_offset as integer {
    }
    semrelease(&goroutine_profile_inner.sema)
    return (n, true)
}

//x:linkname try_record_goroutine_profile_wb runtime.tryRecordGoroutineProfileWB
// try_record_goroutine_profile_wb asserts that write barriers are allowed and calls
// tryRecordGoroutineProfile.
//x:yeswritebarrierrec
function try_record_goroutine_profile_wb(gp1: &G_inner) {
    if getg_inner().m.p.ptr() == nil {
        throw("no P available, write barriers are forbidden")
    }
    try_record_goroutine_profile(gp1, nil, osyield)
}

//x:linkname try_record_goroutine_profile runtime.tryRecordGoroutineProfile
// try_record_goroutine_profile ensures that gp1 has the appropriate representation
// in the current task profile: either that it should not be profiled, or
// that a snapshot of its call stack and labels are now in the profile.
function try_record_goroutine_profile(mutable gp1: &G_inner, pcbuf: [uintptr], yield: () -> unit) {
    {
        let status = readgstatus(gp1)
        if status == GDEAD or status == GDEADEXTRA {
            return
        }
    }
    loop {
        let prev = gp1.goroutine_profiled.load()
        if prev == GOROUTINE_PROFILE_SATISFIED {
            break
        }
        if prev == GOROUTINE_PROFILE_IN_PROGRESS {
            yield()
            continue
        }
        let mp = acquirem_inner()
        if gp1.goroutine_profiled.compare_and_swap(GOROUTINE_PROFILE_ABSENT, GOROUTINE_PROFILE_IN_PROGRESS) {
            do_record_goroutine_profile(gp1, pcbuf)
            gp1.goroutine_profiled.store(GOROUTINE_PROFILE_SATISFIED)
        }
        releasem_inner(mp)
    }
}

//x:linkname do_record_goroutine_profile runtime.doRecordGoroutineProfile
// do_record_goroutine_profile writes gp1's call stack and labels to an in-progress
// task profile. Preemption is disabled.
// This may be called via tryRecordGoroutineProfile in two ways: by the
// task that is coordinating the task profile (running on its own
// stack), or from the scheduler in preparation to execute gp1 (running on the
// system stack).
function do_record_goroutine_profile(gp1: &G_inner, pcbuf: [uintptr]) {
    if is_system_goroutine(gp1, false) {
        return
    }
    if readgstatus(gp1) == GRUNNING and gp1.syscallsp == 0 {
        print("doRecordGoroutineProfile gp1=", gp1.goid, "\n")
        throw("cannot read stack of running goroutine")
    }
    let offset = (goroutine_profile_inner.offset.add(1) as integer) - 1
    if offset >= goroutine_profile_inner.records.length() {
        return
    }
    systemstack(function() {
        saveg(~(0 as uintptr), ~(0 as uintptr), gp1, &goroutine_profile_inner.records[offset], pcbuf)
    })
    if goroutine_profile_inner.labels != nil {
        goroutine_profile_inner.labels[offset] = gp1.labels
    }
}

//x:linkname goroutine_profile_with_labels_sync runtime.goroutineProfileWithLabelsSync
function goroutine_profile_with_labels_sync(p: [profilerecord::StackRecord], labels: [unsafe::Pointer]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let gp = getg_inner()
    let is_ok = function(gp1: &G_inner) -> boolean {
        if gp1 == gp {
            return false
        }
        {
            let status = readgstatus(gp1)
            if status == GDEAD or status == GDEADEXTRA {
                return false
            }
        }
        if is_system_goroutine(gp1, false) {
            return false
        }
        return true
    }
    let pcbuf = make_prof_stack()
    let stw = stop_the_world(STW_GOROUTINE_PROFILE)
    n = 1
    for_each_g_race(function(gp1: &G_inner) {
        if is_ok(gp1) {
            n += 1
        }
    })
    if n <= p.length() {
        ok = true
        let mutable r = p
        let mutable lbl = labels
        let sp = sys::get_caller_sp()
        let pc = sys::get_caller_pc()
        systemstack(function() {
            saveg(pc, sp, gp, &r[0], pcbuf)
        })
        r = r[1..]
        if labels != nil {
            lbl[0] = gp.labels
            lbl = lbl[1..]
        }
        for_each_g_race(function(gp1: &G_inner) {
            if not is_ok(gp1) {
                return
            }
            if r.length() == 0 {
                return
            }
            systemstack(function() {
                saveg(~(0 as uintptr), ~(0 as uintptr), gp1, &r[0], pcbuf)
            })
            if labels != nil {
                lbl[0] = gp1.labels
                lbl = lbl[1..]
            }
            r = r[1..]
        })
    }
    if RACEENABLED_inner {
        raceacquire((&label_sync) as unsafe::Pointer)
    }
    start_the_world(stw)
    return (n, ok)
}

//x:linkname goroutine_profile runtime.GoroutineProfile
// goroutine_profile returns n, the number of records in the active task stack profile.
// If p.length() >= n, GoroutineProfile copies the profile into p and returns n, true.
// If p.length() < n, GoroutineProfile does not change p and returns n, false.
// Most clients should use the [runtime/pprof] package instead
// of calling GoroutineProfile directly.
export function goroutine_profile(p: [StackRecord]) -> (integer, boolean) {
    let mutable n: integer = 0
    let mutable ok: boolean = false
    let records = ([profilerecord::StackRecord])::with_length(p.length())
    (n, ok) = goroutine_profile_internal(records)
    if not ok {
        return (n, ok)
    }
    for (i, mr) in records[0..<n] {
        let l = p[i].stack0[..].copy_from(mr.stack)
        p[i].stack0[l..].clear()
    }
    return (n, ok)
}

//x:linkname goroutine_profile_internal runtime.goroutineProfileInternal
function goroutine_profile_internal(p: [profilerecord::StackRecord]) -> (integer, boolean) {
    return goroutine_profile_with_labels(p, nil)
}

function saveg(pc: uintptr, sp: uintptr, gp: &G_inner, mutable r: &profilerecord::StackRecord, mutable pcbuf: [uintptr]) {
    if pcbuf == nil {
        pcbuf = make_prof_stack()
    }
    let mutable u = Unwinder {}
    u.init_at(pc, sp, 0, gp, UNWIND_SILENT_ERRORS)
    let n = traceback_p_cs(&u, 0, pcbuf)
    r.stack = ([uintptr])::with_length(n)
    r.stack.copy_from(pcbuf)
}

//x:linkname stack runtime.Stack
// stack formats a stack trace of the calling task into buf
// and returns the number of bytes written to buf.
// If all is true, Stack formats stack traces of all other tasks
// into buf after the trace for the current task.
export function stack(buf: [byte], all: boolean) -> integer {
    let mutable stw = WorldStop {}
    if all {
        stw = stop_the_world(STW_ALL_GOROUTINES_STACK)
    }
    let mutable n = 0
    if buf.length() > 0 {
        let gp = getg_inner()
        let sp = sys::get_caller_sp()
        let pc = sys::get_caller_pc()
        systemstack(function() {
            let mutable g0 = getg_inner()
            g0.m.traceback = 1
            g0.writebuf = buf[0..<0].with_max_capacity(buf.length())
            goroutineheader(gp)
            traceback(pc, sp, 0, gp)
            if all {
                tracebackothers(gp)
            }
            g0.m.traceback = 0
            n = g0.writebuf.length()
            g0.writebuf = nil
        })
    }
    if all {
        start_the_world(stw)
    }
    return n
}
