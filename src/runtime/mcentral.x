// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Central free lists.
//
// See malloc.go for an overview.
//
// The mcentral doesn't actually contain the list of free objects; the mspan does.
// Each mcentral is two lists of mspans: those with free objects (c->nonempty)
// and those that are completely allocated (c->empty).

// Translated from go1.27.5 src/runtime/mcentral.go
module runtime

import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys

// Central list of free objects of a given size.
struct Mcentral {
    _not_in_heap: sys::NotInHeap,
    spanclass: SpanClass,
    partial: [SpanSet; 2],
    full: [SpanSet; 2],
}

// Initialize a single central free list.
function (mutable c: &Mcentral).init(spc: SpanClass) {
    c.spanclass = spc
    lock_init(&c.partial[0].spine_lock, LOCK_RANK_SPAN_SET_SPINE)
    lock_init(&c.partial[1].spine_lock, LOCK_RANK_SPAN_SET_SPINE)
    lock_init(&c.full[0].spine_lock, LOCK_RANK_SPAN_SET_SPINE)
    lock_init(&c.full[1].spine_lock, LOCK_RANK_SPAN_SET_SPINE)
}

// Mcentral.partial_unswept returns the spanSet which holds partially-filled
// unswept spans for this sweepgen.
function (mutable c: &Mcentral).partial_unswept(sweepgen: uint32) -> &SpanSet {
    return &c.partial[1 - sweepgen / 2 % 2]
}

// Mcentral.partial_swept returns the spanSet which holds partially-filled
// swept spans for this sweepgen.
function (mutable c: &Mcentral).partial_swept(sweepgen: uint32) -> &SpanSet {
    return &c.partial[sweepgen / 2 % 2]
}

// Mcentral.full_unswept returns the spanSet which holds unswept spans without any
// free slots for this sweepgen.
function (mutable c: &Mcentral).full_unswept(sweepgen: uint32) -> &SpanSet {
    return &c.full[1 - sweepgen / 2 % 2]
}

// Mcentral.full_swept returns the spanSet which holds swept spans without any
// free slots for this sweepgen.
function (mutable c: &Mcentral).full_swept(sweepgen: uint32) -> &SpanSet {
    return &c.full[sweepgen / 2 % 2]
}

// Allocate a span to use in an mcache.
function (mutable c: &Mcentral).cache_span() -> &Mspan {
    let span_bytes = (gc_pkg::size_class_to_n_pages[c.spanclass.sizeclass()] as uintptr) * PAGE_SIZE_inner
    deduct_sweep_credit(span_bytes, 0)
    let mutable trace_done = false
    let mutable trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_start()
        trace_release(trace)
    }
    let mutable span_budget = 100
    let mutable s: &Mspan = nil
    let mutable sl = SweepLocker {}
    let sg = mheap_.sweepgen
    {
        s = c.partial_swept(sg).pop()
        if s != nil {
            jump 'havespan
        }
    }
    sl = sweep.active.begin()
    if sl.valid {
        while span_budget >= 0 {
            s = c.partial_unswept(sg).pop()
            if s == nil {
                break
            }
            {
                let (mutable s, ok) = sl.try_acquire(s)
                if ok {
                    s.sweep(true)
                    sweep.active.end(sl)
                    jump 'havespan
                }
            }
            span_budget -= 1
        }
        while span_budget >= 0 {
            s = c.full_unswept(sg).pop()
            if s == nil {
                break
            }
            {
                let (mutable s, ok) = sl.try_acquire(s)
                if ok {
                    s.sweep(true)
                    let free_index = s.mspan.next_free_index()
                    if free_index != s.mspan.nelems {
                        s.mspan.freeindex = free_index
                        sweep.active.end(sl)
                        jump 'havespan
                    }
                    c.full_swept(sg).push(s.mspan)
                }
            }
            span_budget -= 1
        }
        sweep.active.end(sl)
    }
    trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_done()
        trace_done = true
        trace_release(trace)
    }
    s = c.grow()
    if s == nil {
        return nil
    }
    label 'havespan:
    if not trace_done {
        let trace = trace_acquire()
        if trace.ok() {
            trace.gc_sweep_done()
            trace_release(trace)
        }
    }
    let n = (s.nelems as integer) - (s.alloc_count as integer)
    if n == 0 or s.freeindex == s.nelems or s.alloc_count == s.nelems {
        throw("span has no free objects")
    }
    let free_byte_base = s.freeindex & ~((64 - 1) as uint16)
    let which_byte = free_byte_base / 8
    s.refill_alloc_cache(which_byte)
    s.alloc_cache >>= s.freeindex % 64
    return s
}

// Return span from an mcache.
// s must have a span class corresponding to this
// mcentral and it must not be empty.
function (mutable c: &Mcentral).uncache_span(mutable s: &Mspan) {
    if s.alloc_count == 0 {
        throw("uncaching span but s.allocCount == 0")
    }
    let sg = mheap_.sweepgen
    let stale = s.sweepgen == sg + 1
    if stale {
        atomic::store(&s.sweepgen, sg - 1)
    } else {
        atomic::store(&s.sweepgen, sg)
    }
    if stale {
        let mutable ss = SweepLocked { mspan: s }
        ss.sweep(false)
    } else {
        if (s.nelems as integer) - (s.alloc_count as integer) > 0 {
            c.partial_swept(sg).push(s)
        } else {
            c.full_swept(sg).push(s)
        }
    }
}

// Mcentral.grow allocates a new empty span from the heap and initializes it for c's size class.
function (c: &Mcentral).grow() -> &Mspan {
    let npages = gc_pkg::size_class_to_n_pages[c.spanclass.sizeclass()] as uintptr
    let mutable s = mheap_.alloc(npages, c.spanclass)
    if s == nil {
        return nil
    }
    s.init_heap_bits()
    return s
}
