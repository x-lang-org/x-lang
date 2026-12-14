// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Runtime -> tracer API for memory events.

// Translated from go1.27.5 src/runtime/traceallocfree.go
module runtime

import internal.abi
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import internal.trace.tracev2
import unsafe as _

const TRACE_ALLOC_FREE_TYPES_BATCH = 0

const TRACE_ALLOC_FREE_INFO_BATCH = 1

//go:linkname trace_snapshot_memory runtime.traceSnapshotMemory
// trace_snapshot_memory takes a snapshot of all runtime memory that there are events for
// (heap spans, heap objects, task stacks, etc.) and writes out events for them.
// The world must be stopped and tracing must be enabled when this function is called.
function trace_snapshot_memory(gen: uintptr) {
    assert_world_stopped()
    let mutable flushed: boolean = false
    let mutable w = unsafe_trace_exp_writer(gen, nil, tracev2::ALLOC_FREE)
    (w, flushed) = w.ensure(1 + 4 * TRACE_BYTES_PER_NUMBER)
    if flushed {
        w.trace_buf.byte(TRACE_ALLOC_FREE_INFO_BATCH as byte)
    }
    w.trace_buf.varint(trace.min_page_heap_addr)
    w.trace_buf.varint(PAGE_SIZE_inner as uint64)
    w.trace_buf.varint(gc_pkg::MIN_HEAP_ALIGN as uint64)
    w.trace_buf.varint(FIXED_STACK as uint64)
    w.flush().end()
    let trace_1 = trace_acquire()
    if not trace_1.ok() {
        throw("traceSnapshotMemory: tracing is not enabled")
    }
    for s in mheap_.allspans {
        if s.state.get() == M_SPAN_DEAD {
            continue
        }
        trace_1.span_exists(s)
        if s.state.get() != M_SPAN_IN_USE {
            continue
        }
        let mutable abits = s.alloc_bits_for_index(0)
        {
            let mutable i = 0 as uintptr
            while i < s.nelems as uintptr {
                if abits.index < s.freeindex as uintptr or abits.is_marked() {
                    let x = s.base() + i * s.elemsize
                    trace_1.heap_object_exists(x, s.type_pointers_of_unchecked(x).typ)
                }
                abits.advance()
                i += 1
            }
        }
    }
    for_each_g_race(function(gp: &G) {
        trace_1.goroutine_stack_exists(gp.stack.lo, gp.stack.hi - gp.stack.lo)
    })
    trace_release(trace_1)
}

//go:linkname trace_span_type_and_class runtime.traceSpanTypeAndClass
function trace_span_type_and_class(mutable s: &Mspan) -> TraceArg {
    if s.state.get() == M_SPAN_IN_USE {
        return (s.spanclass as TraceArg) << 1
    }
    return 1 as TraceArg
}

// TraceLocker.span_exists records an event indicating that the span exists.
export function (tl: TraceLocker).span_exists(s: &Mspan) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_SPAN, trace_span_id(s), s.npages as TraceArg, trace_span_type_and_class(s))
}

// TraceLocker.span_alloc records an event indicating that the span has just been allocated.
export function (tl: TraceLocker).span_alloc(s: &Mspan) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_SPAN_ALLOC, trace_span_id(s), s.npages as TraceArg, trace_span_type_and_class(s))
}

// TraceLocker.span_free records an event indicating that the span is about to be freed.
export function (tl: TraceLocker).span_free(s: &Mspan) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_SPAN_FREE, trace_span_id(s))
}

//go:linkname trace_span_id runtime.traceSpanID
// trace_span_id creates a trace ID for the span s for the trace.
function trace_span_id(mutable s: &Mspan) -> TraceArg {
    return (((s.base() as uint64) - trace.min_page_heap_addr) as TraceArg) / PAGE_SIZE_inner
}

// TraceLocker.heap_object_exists records that an object already exists at addr with the provided type.
// The type is optional, and the size of the slot occupied the object is inferred from the
// span containing it.
export function (tl: TraceLocker).heap_object_exists(addr: uintptr, typ: &abi::Type) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_HEAP_OBJECT, trace_heap_object_id(addr), tl.rtype(typ))
}

// TraceLocker.heap_object_alloc records that an object was newly allocated at addr with the provided type.
// The type is optional, and the size of the slot occupied the object is inferred from the
// span containing it.
export function (tl: TraceLocker).heap_object_alloc(addr: uintptr, typ: &abi::Type) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_HEAP_OBJECT_ALLOC, trace_heap_object_id(addr), tl.rtype(typ))
}

// TraceLocker.heap_object_free records that an object at addr is about to be freed.
export function (tl: TraceLocker).heap_object_free(addr: uintptr) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_HEAP_OBJECT_FREE, trace_heap_object_id(addr))
}

//go:linkname trace_heap_object_id runtime.traceHeapObjectID
// trace_heap_object_id creates a trace ID for a heap object at address addr.
function trace_heap_object_id(addr: uintptr) -> TraceArg {
    return (((addr as uint64) - trace.min_page_heap_addr) as TraceArg) / gc_pkg::MIN_HEAP_ALIGN
}

// TraceLocker.goroutine_stack_exists records that a task stack already exists at address base with the provided size.
export function (tl: TraceLocker).goroutine_stack_exists(base: uintptr, size: uintptr) {
    let order = trace_compress_stack_size(size)
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GOROUTINE_STACK, trace_goroutine_stack_id(base), order)
}

// TraceLocker.goroutine_stack_alloc records that a task stack was newly allocated at address base with the provided size..
export function (tl: TraceLocker).goroutine_stack_alloc(base: uintptr, size: uintptr) {
    let order = trace_compress_stack_size(size)
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GOROUTINE_STACK_ALLOC, trace_goroutine_stack_id(base), order)
}

// TraceLocker.goroutine_stack_free records that a task stack at address base is about to be freed.
export function (tl: TraceLocker).goroutine_stack_free(base: uintptr) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GOROUTINE_STACK_FREE, trace_goroutine_stack_id(base))
}

//go:linkname trace_goroutine_stack_id runtime.traceGoroutineStackID
// trace_goroutine_stack_id creates a trace ID for the task stack from its base address.
function trace_goroutine_stack_id(base: uintptr) -> TraceArg {
    return (((base as uint64) - trace.min_page_heap_addr) as TraceArg) / FIXED_STACK
}

//go:linkname trace_compress_stack_size runtime.traceCompressStackSize
// trace_compress_stack_size assumes size is a power of 2 and returns log2(size).
function trace_compress_stack_size(size: uintptr) -> TraceArg {
    if size & (size - 1) != 0 {
        throw("goroutine stack size is not a power of 2")
    }
    return sys::len64(size as uint64) as TraceArg
}
