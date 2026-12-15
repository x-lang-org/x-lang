// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/mgcwork.x
module runtime

import internal.goarch
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import unsafe

const WORKBUF_SIZE = 2048

// WORKBUF_ALLOC is the number of bytes to allocate at a time
// for new workbufs. This must be a multiple of pageSize and
// should be a multiple of _WorkbufSize.
// Larger values reduce workbuf allocation overhead. Smaller
// values reduce heap fragmentation.
const WORKBUF_ALLOC = 32 << 10

function init() {
    if WORKBUF_ALLOC % PAGE_SIZE_inner_2 != 0 or WORKBUF_ALLOC % WORKBUF_SIZE != 0 {
        throw("bad workbufAlloc")
    }
}

// A gcWork provides the interface to produce and consume work for the
// garbage collector.
// A gcWork can be used on the stack as follows:
// (preemption must be disabled)
// gcw := &getg().m.p.ptr().gcw
// .. call gcw.put() to produce and gcw.tryGet() to consume ..
// It's important that any use of gcWork during the mark phase prevent
// the garbage collector from transitioning to mark termination since
// gcWork may locally hold GC work buffers. This can be done by
// disabling preemption (systemstack or acquirem).
struct GcWork {
    id: int32,
    wbuf1: &Workbuf,
    wbuf2: &Workbuf,
    spanq: SpanQueue,
    ptr_buf: &[uintptr; PAGE_SIZE_inner_2 / goarch::PTR_SIZE],
    bytes_marked: uint64,
    heap_scan_work: int64,
    flushed_work: boolean,
    may_need_worker: boolean,
    stats: [SizeClassScanStats; gc_pkg::NUM_SIZE_CLASSES],
}

function (mutable w: &GcWork).init() {
    w.wbuf1 = getempty()
    let mutable wbuf2 = trygetfull()
    if wbuf2 == nil {
        wbuf2 = getempty()
    }
    w.wbuf2 = wbuf2
}

// GcWork.put_obj enqueues a pointer for the garbage collector to trace.
// obj must point to the beginning of a heap object or an oblet.
//x:nowritebarrierrec
function (mutable w: &GcWork).put_obj(obj: uintptr) {
    let mutable flushed = false
    let mutable wbuf = w.wbuf1
    lock_with_rank_may_acquire(&work.wbuf_spans.lock, LOCK_RANK_WBUF_SPANS)
    lock_with_rank_may_acquire(&mheap_.lock, LOCK_RANK_MHEAP)
    if wbuf == nil {
        w.init()
        wbuf = w.wbuf1
    } else if wbuf.workbufhdr.nobj == wbuf.obj.length() {
        (w.wbuf1, w.wbuf2) = (w.wbuf2, w.wbuf1)
        wbuf = w.wbuf1
        if wbuf.workbufhdr.nobj == wbuf.obj.length() {
            putfull(wbuf)
            w.flushed_work = true
            wbuf = getempty()
            w.wbuf1 = wbuf
            flushed = true
        }
    }
    wbuf.obj[wbuf.workbufhdr.nobj] = obj
    wbuf.workbufhdr.nobj += 1
    if flushed and gcphase == G_CMARK {
        if goexperiment::GREEN_TEA_GC {
            w.may_need_worker = true
        } else {
            gc_controller.enlist_worker()
        }
    }
}

// GcWork.put_obj_fast does a put and reports whether it can be done quickly
// otherwise it returns false and the caller needs to call put.
//x:nowritebarrierrec
function (w: &GcWork).put_obj_fast(obj: uintptr) -> boolean {
    let mutable wbuf = w.wbuf1
    if wbuf == nil or wbuf.workbufhdr.nobj == wbuf.obj.length() {
        return false
    }
    wbuf.obj[wbuf.workbufhdr.nobj] = obj
    wbuf.workbufhdr.nobj += 1
    return true
}

// GcWork.put_obj_batch performs a put on every pointer in obj. See put for
// constraints on these pointers.
//x:nowritebarrierrec
function (mutable w: &GcWork).put_obj_batch(mutable obj: [uintptr]) {
    if obj.length() == 0 {
        return
    }
    let mutable flushed = false
    let mutable wbuf = w.wbuf1
    if wbuf == nil {
        w.init()
        wbuf = w.wbuf1
    }
    while obj.length() > 0 {
        while wbuf.workbufhdr.nobj == wbuf.obj.length() {
            putfull(wbuf)
            w.flushed_work = true
            (w.wbuf1, w.wbuf2) = (w.wbuf2, getempty())
            wbuf = w.wbuf1
            flushed = true
        }
        let n = wbuf.obj[wbuf.workbufhdr.nobj..].copy_from(obj)
        wbuf.workbufhdr.nobj += n
        obj = obj[n..]
    }
    if flushed and gcphase == G_CMARK {
        if goexperiment::GREEN_TEA_GC {
            w.may_need_worker = true
        } else {
            gc_controller.enlist_worker()
        }
    }
}

// GcWork.try_get_obj dequeues a pointer for the garbage collector to trace.
// If there are no pointers remaining in this gcWork or in the global
// queue, tryGet returns 0.  Note that there may still be pointers in
// other gcWork instances or other caches.
//x:nowritebarrierrec
function (mutable w: &GcWork).try_get_obj() -> uintptr {
    let mutable wbuf = w.wbuf1
    if wbuf == nil {
        w.init()
        wbuf = w.wbuf1
    }
    if wbuf.workbufhdr.nobj == 0 {
        (w.wbuf1, w.wbuf2) = (w.wbuf2, w.wbuf1)
        wbuf = w.wbuf1
        if wbuf.workbufhdr.nobj == 0 {
            let owbuf = wbuf
            wbuf = trygetfull()
            if wbuf == nil {
                return 0
            }
            putempty(owbuf)
            w.wbuf1 = wbuf
        }
    }
    wbuf.workbufhdr.nobj -= 1
    return wbuf.obj[wbuf.workbufhdr.nobj]
}

// GcWork.try_get_obj_fast dequeues a pointer for the garbage collector to trace
// if one is readily available. Otherwise it returns 0 and
// the caller is expected to call tryGet().
//x:nowritebarrierrec
function (w: &GcWork).try_get_obj_fast() -> uintptr {
    let mutable wbuf = w.wbuf1
    if wbuf == nil or wbuf.workbufhdr.nobj == 0 {
        return 0
    }
    wbuf.workbufhdr.nobj -= 1
    return wbuf.obj[wbuf.workbufhdr.nobj]
}

// GcWork.dispose returns any cached pointers to the global queue.
// The buffers are being put on the full queue so that the
// write barriers will not simply reacquire them before the
// GC can inspect them. This helps reduce the mutator's
// ability to hide pointers during the concurrent mark phase.
//x:nowritebarrierrec
function (mutable w: &GcWork).dispose() {
    {
        let mutable wbuf = w.wbuf1
        if wbuf != nil {
            if wbuf.workbufhdr.nobj == 0 {
                putempty(wbuf)
            } else {
                putfull(wbuf)
                w.flushed_work = true
            }
            w.wbuf1 = nil
            wbuf = w.wbuf2
            if wbuf.workbufhdr.nobj == 0 {
                putempty(wbuf)
            } else {
                putfull(wbuf)
                w.flushed_work = true
            }
            w.wbuf2 = nil
        }
    }
    if not w.spanq.empty() {
        w.spanq.flush()
        work.spanq_mask.set(w.id)
        w.flushed_work = true
    }
    if w.bytes_marked != 0 {
        atomic::xadd64(&work.bytes_marked, w.bytes_marked as int64)
        w.bytes_marked = 0
    }
    if w.heap_scan_work != 0 {
        gc_controller.heap_scan_work.add(w.heap_scan_work)
        w.heap_scan_work = 0
    }
}

// GcWork.balance moves some work that's cached in this gcWork back on the
// global queue.
//x:nowritebarrierrec
function (mutable w: &GcWork).balance() {
    if w.wbuf1 == nil {
        return
    }
    {
        let wbuf = w.wbuf2
        if wbuf.workbufhdr.nobj != 0 {
            putfull(wbuf)
            w.flushed_work = true
            w.wbuf2 = getempty()
        } else {
            {
                let wbuf = w.wbuf1
                if wbuf.workbufhdr.nobj > 4 {
                    w.wbuf1 = handoff(wbuf)
                    w.flushed_work = true
                } else {
                    return
                }
            }
        }
    }
    if gcphase == G_CMARK {
        if goexperiment::GREEN_TEA_GC {
            w.may_need_worker = true
        } else {
            gc_controller.enlist_worker()
        }
    }
}

// GcWork.empty reports whether w has no mark work available.
//x:nowritebarrierrec
function (mutable w: &GcWork).empty() -> boolean {
    return (w.wbuf1 == nil or (w.wbuf1.workbufhdr.nobj == 0 and w.wbuf2.workbufhdr.nobj == 0)) and w.spanq.empty()
}

struct Workbufhdr {
    node: Lfnode,
    nobj: integer,
}

struct Workbuf {
    _: sys::NotInHeap,
    workbufhdr: Workbufhdr,
    obj: [uintptr; (WORKBUF_SIZE - unsafe::sizeof(Workbufhdr {})) / goarch::PTR_SIZE],
}

function (b: &Workbuf).checknonempty() {
    if b.workbufhdr.nobj == 0 {
        throw("workbuf is empty")
    }
}

function (b: &Workbuf).checkempty() {
    if b.workbufhdr.nobj != 0 {
        throw("workbuf is not empty")
    }
}

// getempty pops an empty work buffer off the work.empty list,
// allocating new buffers if none are available.
//x:nowritebarrier
function getempty() -> &Workbuf {
    let mutable b: &Workbuf = nil
    if work.empty != 0 {
        b = work.empty.pop() as &Workbuf
        if b != nil {
            b.checkempty()
        }
    }
    lock_with_rank_may_acquire(&work.wbuf_spans.lock, LOCK_RANK_WBUF_SPANS)
    lock_with_rank_may_acquire(&mheap_.lock, LOCK_RANK_MHEAP)
    if b == nil {
        let mutable s: &Mspan = nil
        if work.wbuf_spans.free.first != nil {
            lock_inner(&work.wbuf_spans.lock)
            s = work.wbuf_spans.free.first
            if s != nil {
                work.wbuf_spans.free.remove(s)
                work.wbuf_spans.busy.insert(s)
            }
            unlock_inner(&work.wbuf_spans.lock)
        }
        if s == nil {
            systemstack(function() {
                s = mheap_.alloc_manual(WORKBUF_ALLOC / PAGE_SIZE_inner_2, SPAN_ALLOC_WORK_BUF)
            })
            if s == nil {
                throw("out of memory")
            }
            lock_inner(&work.wbuf_spans.lock)
            work.wbuf_spans.busy.insert(s)
            unlock_inner(&work.wbuf_spans.lock)
        }
        {
            let mutable i = 0 as uintptr
            while i + WORKBUF_SIZE <= WORKBUF_ALLOC {
                let mutable newb = (s.base() + i) as unsafe::Pointer as &Workbuf
                newb.workbufhdr.nobj = 0
                lfnode_validate(&newb.workbufhdr.node)
                if i == 0 {
                    b = newb
                } else {
                    putempty(newb)
                }
                i += WORKBUF_SIZE
            }
        }
    }
    return b
}

// putempty puts a workbuf onto the work.empty list.
// Upon entry this task owns b. The lfstack.push relinquishes ownership.
//x:nowritebarrier
function putempty(mutable b: &Workbuf) {
    b.checkempty()
    work.empty.push(&b.workbufhdr.node)
}

// putfull puts the workbuf on the work.full list for the GC.
// putfull accepts partially full buffers so the GC can avoid competing
// with the mutators for ownership of partially full buffers.
//x:nowritebarrier
function putfull(mutable b: &Workbuf) {
    b.checknonempty()
    work.full.push(&b.workbufhdr.node)
}

// trygetfull tries to get a full or partially empty workbuffer.
// If one is not immediately available return nil.
//x:nowritebarrier
function trygetfull() -> &Workbuf {
    let mutable b = work.full.pop() as &Workbuf
    if b != nil {
        b.checknonempty()
        return b
    }
    return b
}

//x:nowritebarrier
function handoff(mutable b: &Workbuf) -> &Workbuf {
    let mutable b1 = getempty()
    let n = b.workbufhdr.nobj / 2
    b.workbufhdr.nobj -= n
    b1.workbufhdr.nobj = n
    memmove_inner((&b1.obj[0]) as unsafe::Pointer, (&b.obj[b.workbufhdr.nobj]) as unsafe::Pointer, (n as uintptr) * unsafe::sizeof(b1.obj[0]))
    putfull(b)
    return b1
}

//x:linkname prepare_free_workbufs runtime.prepareFreeWorkbufs
// prepare_free_workbufs moves busy workbuf spans to free list so they
// can be freed to the heap. This must only be called when all
// workbufs are on the empty list.
function prepare_free_workbufs() {
    lock_inner(&work.wbuf_spans.lock)
    if work.full != 0 {
        throw("cannot free workbufs when work.full != 0")
    }
    work.empty = 0
    work.wbuf_spans.free.take_all(&work.wbuf_spans.busy)
    unlock_inner(&work.wbuf_spans.lock)
}

//x:linkname free_some_wbufs runtime.freeSomeWbufs
// free_some_wbufs frees some workbufs back to the heap and returns
// true if it should be called again to free more.
function free_some_wbufs(preemptible: boolean) -> boolean {
    const BATCH_SIZE = 64
    lock_inner(&work.wbuf_spans.lock)
    if gcphase != G_COFF or work.wbuf_spans.free.is_empty() {
        unlock_inner(&work.wbuf_spans.lock)
        return false
    }
    systemstack(function() {
        let gp = getg_inner().m.curg
        {
            let mutable i = 0
            while i < BATCH_SIZE and not (preemptible and gp.preempt) {
                let span = work.wbuf_spans.free.first
                if span == nil {
                    break
                }
                work.wbuf_spans.free.remove(span)
                mheap_.free_manual(span, SPAN_ALLOC_WORK_BUF)
                i += 1
            }
        }
    })
    let more = not work.wbuf_spans.free.is_empty()
    unlock_inner(&work.wbuf_spans.lock)
    return more
}
