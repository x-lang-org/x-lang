// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/mcleanup.x
module runtime

import internal.abi
import internal.cpu
import internal.goarch
import internal.runtime.atomic
import internal.runtime.math
import internal.runtime.sys
import unsafe

// add_cleanup attaches a cleanup function to ptr. Some time after ptr is no longer
// reachable, the runtime will call cleanup(arg) in a separate task.
// A typical use is that ptr is an object wrapping an underlying resource (e.g.,
// a File object wrapping an OS file descriptor), arg is the underlying resource
// (e.g., the OS file descriptor), and the cleanup function releases the underlying
// resource (e.g., by calling the close system call).
// There are few constraints on ptr. In particular, multiple cleanups may be
// attached to the same pointer, or to different pointers within the same
// allocation.
// If ptr is reachable from cleanup or arg, ptr will never be collected
// and the cleanup will never run. As a protection against simple cases of this,
// AddCleanup panics if arg is equal to ptr.
// There is no specified order in which cleanups will run.
// In particular, if several objects point to each other and all become
// unreachable at the same time, their cleanups all become eligible to run
// and can run in any order. This is true even if the objects form a cycle.
// Cleanups run concurrently with any user-created tasks.
// Cleanups may also run concurrently with one another (unlike finalizers).
// If a cleanup function must run for a long time, it should create a new task
// to avoid blocking the execution of other cleanups.
// If ptr has both a cleanup and a finalizer, the cleanup will only run once
// it has been finalized and becomes unreachable without an associated finalizer.
// The cleanup(arg) call is not always guaranteed to run; in particular it is not
// guaranteed to run before program exit.
// Cleanups are not guaranteed to run if the size of T is zero bytes, because
// it may share same address with other zero-size objects in memory. See
// https://go.dev/ref/spec#Size_and_alignment_guarantees.
// It is not guaranteed that a cleanup will run for objects allocated
// in initializers for package-level variables. Such objects may be
// linker-allocated, not heap-allocated.
// Note that because cleanups may execute arbitrarily far into the future
// after an object is no longer referenced, the runtime is allowed to perform
// a space-saving optimization that batches objects together in a single
// allocation slot. The cleanup for an unreferenced object in such an
// allocation may never run if it always exists in the same batch as a
// referenced object. Typically, this batching only happens for tiny
// (on the order of 16 bytes or less) and pointer-free objects.
// A cleanup may run as soon as an object becomes unreachable.
// In order to use cleanups correctly, the program must ensure that
// the object is reachable until it is safe to run its cleanup.
// Objects stored in global variables, or that can be found by tracing
// pointers from a global variable, are reachable. A function argument or
// receiver may become unreachable at the last point where the function
// mentions it. To ensure a cleanup does not get called prematurely,
// pass the object to the `keep_alive` function after the last point
// where the object must remain reachable.
//x:nocheckptr
export function add_cleanup<T, S>(mutable ptr: &T, mutable cleanup: (S) -> unit, mutable arg: S) -> Cleanup {
    ptr = abi::escape(ptr)
    cleanup = abi::escape(cleanup)
    if ptr == nil {
        panic("runtime.AddCleanup: ptr is nil")
    }
    let usptr = ptr as unsafe::Pointer as uintptr
    let mutable arg_type = abi::type_of(arg)
    let kind = arg_type.kind()
    if kind == abi::POINTER or kind == abi::UNSAFE_POINTER {
        if ptr as unsafe::Pointer == *((&arg) as unsafe::Pointer as &unsafe::Pointer) {
            panic("runtime.AddCleanup: ptr is equal to arg, cleanup will never run")
        }
    }
    if in_user_arena_chunk(usptr) {
        panic("runtime.AddCleanup: ptr is arena-allocated")
    }
    if debug.sbrk != 0 {
        return Cleanup {}
    }
    let mutable argv: &S = nil
    {
        let size = unsafe::sizeof(arg)
        if size < MAX_TINY_SIZE and arg_type.ptr_bytes == 0 {
            let box = &([uintptr; MAX_TINY_SIZE / goarch::PTR_SIZE])::zero()
            argv = box as unsafe::Pointer as &S
        } else {
            argv = &S::zero()
        }
    }
    *argv = arg
    let (base, span, _) = find_object(usptr, 0, 0)
    if base == 0 {
        if is_go_pointer_without_span(ptr as unsafe::Pointer) {
            return Cleanup {}
        }
        panic("runtime.AddCleanup: ptr not in allocated block")
    }
    if kind == abi::POINTER or kind == abi::UNSAFE_POINTER {
        let arg_ptr = (*((&arg) as unsafe::Pointer as &unsafe::Pointer)) as uintptr
        if arg_ptr >= base and arg_ptr < base + span.elemsize {
            if span.spanclass != TINY_SPAN_CLASS {
                panic("runtime.AddCleanup: ptr is within arg, cleanup will never run")
            }
        }
    }
    let cleanup_fv = (*((&cleanup) as unsafe::Pointer as &&Funcval)) as unsafe::Pointer
    let (c_base, mutable c_span, _) = find_object(cleanup_fv as uintptr, 0, 0)
    if c_base != 0 {
        let mutable tp = c_span.type_pointers_of_unchecked(c_base)
        loop {
            let mutable addr: uintptr = 0
            {
                (tp, addr) = tp.next(c_base + c_span.elemsize)
                if addr == 0 {
                    break
                }
            }
            let ptr = *(addr as unsafe::Pointer as &uintptr)
            if ptr >= base and ptr < base + span.elemsize {
                panic("runtime.AddCleanup: cleanup function closes over ptr, cleanup will never run")
            }
        }
    }
    if gc_cleanups.need_g() {
        gc_cleanups.create_gs()
    }
    let id = add_cleanup_inner(ptr as unsafe::Pointer, CleanupFn { call: call_cleanup<S>, fn: *((&cleanup) as unsafe::Pointer as &&Funcval), arg: argv as unsafe::Pointer })
    if debug.checkfinalizers != 0 {
        let cleanup_fn = *((&cleanup) as unsafe::Pointer as &&Funcval)
        set_cleanup_context(ptr as unsafe::Pointer, abi::type_for<T>(), sys::get_caller_pc(), cleanup_fn.fn, id)
    }
    return Cleanup { id: id, ptr: usptr }
}

// call_cleanup is a helper for calling cleanups in a polymorphic way.
// In practice, all it does is call fn(*arg). arg must be a *T.
//x:noinline
function call_cleanup<T>(mutable fn: &Funcval, arg: unsafe::Pointer) {
    let cleanup = *((&fn) as unsafe::Pointer as &(T) -> unit)
    cleanup(*(arg as &T))
}

// Cleanup is a handle to a cleanup call for a specific object.
export struct Cleanup {
    id: uint64,
    ptr: uintptr,
}

// Cleanup.stop cancels the cleanup call. Stop will have no effect if the cleanup call
// has already been queued for execution (because ptr became unreachable).
// To guarantee that Stop removes the cleanup function, the caller must ensure
// that the pointer that was passed to AddCleanup is reachable across the call to Stop.
export function (c: Cleanup).stop() {
    if c.id == 0 {
        return
    }
    let mutable span = span_of_heap(c.ptr)
    if span == nil {
        return
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = c.ptr - span.base()
    let mutable found: &Special = nil
    lock_inner(&span.speciallock)
    let (mutable iter, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_CLEANUP)
    if exists {
        loop {
            let mutable s = *iter
            if s == nil {
                break
            }
            if offset == s.offset and KIND_SPECIAL_CLEANUP == s.kind and (s as unsafe::Pointer as &SpecialCleanup).id == c.id {
                *iter = s.next
                found = s
                break
            }
            if offset < s.offset or (offset == s.offset and KIND_SPECIAL_CLEANUP < s.kind) {
                break
            }
            iter = &s.next
        }
    }
    if span.specials == nil {
        span_has_no_specials(span)
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    if found == nil {
        return
    }
    lock_inner(&mheap_.speciallock)
    mheap_.special_cleanup_alloc.free(found as unsafe::Pointer)
    unlock_inner(&mheap_.speciallock)
    if debug.checkfinalizers != 0 {
        clear_cleanup_context(c.ptr, c.id)
    }
}

const CLEANUP_BLOCK_SIZE = 512

// CleanupBlock is an block of cleanups to be executed.
// cleanupBlock is allocated from non-GC'd memory, so any heap pointers
// must be specially handled. The GC and cleanup queue currently assume
// that the cleanup queue does not grow during marking (but it can shrink).
struct CleanupBlock {
    cleanup_block_header: CleanupBlockHeader,
    cleanups: [CleanupFn; (CLEANUP_BLOCK_SIZE - unsafe::sizeof(CleanupBlockHeader {})) / unsafe::sizeof(CleanupFn {})],
}

//x:linkname cleanup_fn_ptr_mask runtime.cleanupFnPtrMask
let mutable cleanup_fn_ptr_mask = ([byte; 1]) { 0b111 }

// CleanupFn represents a cleanup function with it's argument, yet to be called.
struct CleanupFn {
    call: (&Funcval, unsafe::Pointer) -> unit,
    fn: &Funcval,
    arg: unsafe::Pointer,
}

//x:linkname cleanup_block_ptr_mask runtime.cleanupBlockPtrMask
let mutable cleanup_block_ptr_mask: [byte; CLEANUP_BLOCK_SIZE / goarch::PTR_SIZE / 8]

struct CleanupBlockHeader {
    _: sys::NotInHeap,
    lfnode: Lfnode,
    alllink: &CleanupBlock,
    n: uint32,
}

// CleanupBlock.enqueue pushes a single cleanup function into the block.
// Returns if this enqueue call filled the block. This is odd,
// but we want to flush full blocks eagerly to get cleanups
// running as soon as possible.
// Must only be called if the GC is in the sweep phase (gcphase == _GCoff),
// because it does not synchronize with the garbage collector.
function (mutable b: &CleanupBlock).enqueue(c: CleanupFn) -> boolean {
    b.cleanups[b.cleanup_block_header.n] = c
    b.cleanup_block_header.n += 1
    return b.full()
}

// CleanupBlock.full returns true if the cleanup block is full.
function (b: &CleanupBlock).full() -> boolean {
    return b.cleanup_block_header.n == b.cleanups.length() as uint32
}

// CleanupBlock.empty returns true if the cleanup block is empty.
function (b: &CleanupBlock).empty() -> boolean {
    return b.cleanup_block_header.n == 0
}

// CleanupBlock.take moves as many cleanups as possible from b into a.
function (mutable a: &CleanupBlock).take(mutable b: &CleanupBlock) {
    let dst = a.cleanups[a.cleanup_block_header.n..]
    if dst.length() as uint32 >= b.cleanup_block_header.n {
        dst.copy_from(b.cleanups[..])
        a.cleanup_block_header.n += b.cleanup_block_header.n
        b.cleanup_block_header.n = 0
    } else {
        dst.copy_from(b.cleanups[b.cleanup_block_header.n - (dst.length() as uint32)..<b.cleanup_block_header.n])
        a.cleanup_block_header.n = a.cleanups.length() as uint32
        b.cleanup_block_header.n -= dst.length() as uint32
    }
}

// CleanupQueue is a queue of ready-to-run cleanup functions.
struct CleanupQueue {
    full: Lfstack,
    work_units: atomic::Uint64,
    _: [byte; cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(0 as Lfstack) - unsafe::sizeof(atomic::Uint64 {})],
    free: Lfstack,
    flushed: atomic::Bool,
    _: [byte; cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(0 as Lfstack) - 1],
    all: atomic::UnsafePointer,
    _: [byte; cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(atomic::UnsafePointer {})],
    lock: Mutex_inner,
    sleeping: GList,
    asleep: atomic::Uint32,
    running: atomic::Uint32,
    ng: atomic::Uint32,
    needg: atomic::Uint32,
    queued: uint64,
    executed: atomic::Uint64,
}

// CleanupQueue.add_work indicates that n units of parallelizable work have been added to the queue.
function (mutable q: &CleanupQueue).add_work(n: integer) {
    q.work_units.add(n as int64)
}

// CleanupQueue.try_take_work is an attempt to dequeue some work by a cleanup task.
// This might fail if there's no work to do.
function (mutable q: &CleanupQueue).try_take_work() -> boolean {
    loop {
        let wu = q.work_units.load()
        if wu == 0 {
            return false
        }
        if q.work_units.compare_and_swap(wu, wu - 1) {
            return true
        }
    }
}

// CleanupQueue.enqueue queues a single cleanup for execution.
// Called by the sweeper, and only the sweeper.
function (mutable q: &CleanupQueue).enqueue(c: CleanupFn) {
    let mp = acquirem_inner()
    let mutable pp = mp.p.ptr()
    let mutable b = pp.cleanups
    if b == nil {
        if q.flushed.load() {
            q.flushed.store(false)
        }
        b = q.free.pop() as &CleanupBlock
        if b == nil {
            b = persistentalloc(CLEANUP_BLOCK_SIZE, TAG_ALIGN_inner, &memstats.gc_misc_sys) as &CleanupBlock
            loop {
                let next = q.all.load() as &CleanupBlock
                b.cleanup_block_header.alllink = next
                if q.all.compare_and_swap(next as unsafe::Pointer, b as unsafe::Pointer) {
                    break
                }
            }
        }
        pp.cleanups = b
    }
    {
        let full = b.enqueue(c)
        if full {
            q.full.push(&b.cleanup_block_header.lfnode)
            pp.cleanups = nil
            q.add_work(1)
        }
    }
    pp.cleanups_queued += 1
    releasem_inner(mp)
}

// CleanupQueue.dequeue pops a block of cleanups from the queue. Blocks until one is available
// and never returns nil.
function (mutable q: &CleanupQueue).dequeue() -> &CleanupBlock {
    loop {
        if q.try_take_work() {
            return q.full.pop() as &CleanupBlock
        }
        lock_inner(&q.lock)
        q.asleep.add(1)
        if q.work_units.load() > 0 {
            q.asleep.add(-1)
            unlock_inner(&q.lock)
            continue
        }
        q.sleeping.push(getg_inner())
        goparkunlock(&q.lock, WAIT_REASON_CLEANUP_WAIT, TRACE_BLOCK_SYSTEM_GOROUTINE, 1)
    }
}

// CleanupQueue.flush pushes all active cleanup blocks to the full list and wakes up cleanup
// tasks to handle them.
// Must only be called at a point when we can guarantee that no more cleanups
// are being queued, such as after the final sweeper for the cycle is done
// but before the next mark phase.
function (mutable q: &CleanupQueue).flush() {
    let mp = acquirem_inner()
    let mutable flushed = 0
    let mutable emptied = 0
    let mutable missing = 0
    let mutable cb: &CleanupBlock = nil
    for pp in allp {
        if pp == nil {
            missing += 1
            continue
        }
        let mutable b = pp.cleanups
        if b == nil {
            missing += 1
            continue
        }
        pp.cleanups = nil
        if cb == nil {
            cb = b
            continue
        }
        cb.take(b)
        if cb.full() {
            q.full.push(&cb.cleanup_block_header.lfnode)
            flushed += 1
            cb = b
            b = nil
        }
        if b != nil and b.empty() {
            q.free.push(&b.cleanup_block_header.lfnode)
            emptied += 1
        }
    }
    if cb != nil {
        q.full.push(&cb.cleanup_block_header.lfnode)
        flushed += 1
    }
    if flushed != 0 {
        q.add_work(flushed)
    }
    if flushed + emptied + missing != allp.length() {
        throw("failed to correctly flush all P-owned cleanup blocks")
    }
    q.flushed.store(true)
    releasem_inner(mp)
}

// CleanupQueue.needs_wake returns true if cleanup tasks may need to be awoken or created to handle cleanup load.
function (mutable q: &CleanupQueue).needs_wake() -> boolean {
    return q.work_units.load() > 0 and (q.asleep.load() > 0 or q.ng.load() < max_cleanup_gs())
}

// CleanupQueue.wake wakes up one or more tasks to process the cleanup queue. If there aren't
// enough sleeping tasks to handle the demand, wake will arrange for new tasks
// to be created.
function (mutable q: &CleanupQueue).wake() {
    lock_inner(&q.lock)
    let mutable wake: uint32 = 0
    let mutable extra: uint32 = 0
    let work = q.work_units.load()
    let asleep = q.asleep.load() as uint64
    if work > asleep {
        wake = asleep as uint32
        if work > math::MAX_UINT32 as uint64 {
            extra = math::MAX_UINT32
        } else {
            extra = (work - asleep) as uint32
        }
    } else {
        wake = work as uint32
        extra = 0
    }
    if extra != 0 {
        let newg = min(extra, max_cleanup_gs() - q.ng.load())
        if newg > 0 {
            q.needg.add(newg as int32)
        }
    }
    if wake == 0 {
        unlock_inner(&q.lock)
        return
    }
    q.asleep.add(-(wake as int32))
    let mutable list = GList {}
    for _ in 0..<wake {
        list.push(q.sleeping.pop())
    }
    unlock_inner(&q.lock)
    injectglist(&list)
    return
}

function (mutable q: &CleanupQueue).need_g() -> boolean {
    let have = q.ng.load()
    if have >= max_cleanup_gs() {
        return false
    }
    if have == 0 {
        return true
    }
    return q.needg.load() > 0
}

function (mutable q: &CleanupQueue).create_gs() {
    lock_inner(&q.lock)
    let have = q.ng.load()
    let mutable need = min(q.needg.swap(0), max_cleanup_gs() - have)
    if have == 0 and need == 0 {
        need = 1
    }
    if need > 0 {
        q.ng.add(need as int32)
    }
    unlock_inner(&q.lock)
    for _ in 0..<need {
        concurrently { run_cleanups() }
    }
}

function (mutable q: &CleanupQueue).begin_running_cleanups() {
    let mp = acquirem_inner()
    getg_inner().running_cleanups.store(true)
    q.running.add(1)
    releasem_inner(mp)
}

function (mutable q: &CleanupQueue).end_running_cleanups() {
    let mp = acquirem_inner()
    getg_inner().running_cleanups.store(false)
    q.running.add(-1)
    releasem_inner(mp)
}

function (mutable q: &CleanupQueue).read_queue_stats() -> (uint64, uint64) {
    let mutable queued: uint64 = 0
    let mutable executed: uint64 = 0
    executed = q.executed.load()
    queued = q.queued
    for pp in allp {
        queued += pp.cleanups_queued
    }
    return (queued, executed)
}

//x:linkname max_cleanup_gs runtime.maxCleanupGs
function max_cleanup_gs() -> uint32 {
    return max(gomaxprocs_inner / 4, 1) as uint32
}

//x:linkname gc_cleanups runtime.gcCleanups
// gc_cleanups is the global cleanup queue.
let mutable gc_cleanups: CleanupQueue

//x:linkname run_cleanups runtime.runCleanups
// run_cleanups is the entrypoint for all cleanup-running tasks.
function run_cleanups() {
    loop {
        let mutable b = gc_cleanups.dequeue()
        if RACEENABLED_inner {
            racefingo()
        }
        gc_cleanups.begin_running_cleanups()
        {
            let mutable i = 0
            while i < b.cleanup_block_header.n as integer {
                let c = b.cleanups[i]
                b.cleanups[i] = CleanupFn {}
                let mutable racectx: uintptr = 0
                if RACEENABLED_inner {
                    racerelease(c.arg as unsafe::Pointer)
                    racectx = race_enter_new_ctx()
                    raceacquire(c.arg as unsafe::Pointer)
                }
                c.call(c.fn, c.arg)
                if RACEENABLED_inner {
                    race_restore_ctx(racectx)
                }
                i += 1
            }
        }
        gc_cleanups.end_running_cleanups()
        gc_cleanups.executed.add(b.cleanup_block_header.n as int64)
        atomic::store(&b.cleanup_block_header.n, 0)
        gc_cleanups.free.push(&b.cleanup_block_header.lfnode)
    }
}

// CleanupQueue.block_until_empty blocks until either the cleanup queue is emptied
// and the cleanups have been executed, or the timeout is reached.
// Returns true if the cleanup queue was emptied.
// This is used by the sync and unique tests.
function (mutable q: &CleanupQueue).block_until_empty(timeout: int64) -> boolean {
    let start = nanotime_inner()
    while nanotime_inner() - start < timeout {
        lock_inner(&q.lock)
        if q.flushed.load() and q.full.empty() and q.sleeping.size as uint32 == q.ng.load() {
            unlock_inner(&q.lock)
            return true
        }
        unlock_inner(&q.lock)
        gosched()
    }
    return false
}

//x:linkname unique_runtime_block_until_empty_cleanup_queue unique.runtime_blockUntilEmptyCleanupQueue
function unique_runtime_block_until_empty_cleanup_queue(timeout: int64) -> boolean {
    return gc_cleanups.block_until_empty(timeout)
}

//x:linkname sync_test_runtime_block_until_empty_cleanup_queue sync_test.runtime_blockUntilEmptyCleanupQueue
function sync_test_runtime_block_until_empty_cleanup_queue(timeout: int64) -> boolean {
    return gc_cleanups.block_until_empty(timeout)
}

//x:linkname race_enter_new_ctx runtime.raceEnterNewCtx
// race_enter_new_ctx creates a new racectx and switches the current
// task to it. Returns the old racectx.
// Must be running on a user task. nosplit to match other race
// instrumentation.
//x:nosplit
function race_enter_new_ctx() -> uintptr {
    let mp = acquirem_inner()
    let gp = getg_inner()
    let ctx = getg_inner().racectx
    racefree(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
    getg_inner().racectx = racectxstart(gp.gopc, ctx)
    racemalloc(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
    releasem_inner(mp)
    return ctx
}

//x:linkname race_restore_ctx runtime.raceRestoreCtx
// race_restore_ctx restores ctx on the task. It is the inverse of
// raceenternewctx and must be called with its result.
// Must be running on a user task. nosplit to match other race
// instrumentation.
//x:nosplit
function race_restore_ctx(ctx: uintptr) {
    let mp = acquirem_inner()
    let gp = getg_inner()
    racefree(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
    racectxend(getg_inner().racectx)
    racemalloc(gp.stack.lo as unsafe::Pointer, gp.stack.hi - gp.stack.lo)
    getg_inner().racectx = ctx
    releasem_inner(mp)
}
