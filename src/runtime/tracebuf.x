// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace buffer management.

// X 0.0.1 — src/runtime/tracebuf.x
module runtime

import internal.runtime.sys
import internal.trace.tracev2
import unsafe
import internal.abi

// Maximum number of bytes required to encode uint64 in base-128.
const TRACE_BYTES_PER_NUMBER = 10

// TraceWriter is the interface for writing all trace data.
// This type is passed around as a value, and all of its methods return
// a new traceWriter. This allows for chaining together calls in a fluent-style
// API. This is partly stylistic, and very slightly for performance, since
// the compiler can destructure this value and pass it between calls as
// just regular arguments. However, this style is not load-bearing, and
// we can change it if it's deemed too error-prone.
struct TraceWriter {
    trace_locker: TraceLocker,
    exp: tracev2::Experiment,
    trace_buf: &TraceBuf,
}

export function (self_recv: TraceWriter).gc_active() {
    self_recv.trace_locker.gc_active()
}

export function (self_recv: TraceWriter).gc_done() {
    self_recv.trace_locker.gc_done()
}

export function (self_recv: TraceWriter).gc_mark_assist_done() {
    self_recv.trace_locker.gc_mark_assist_done()
}

export function (self_recv: TraceWriter).gc_mark_assist_start() {
    self_recv.trace_locker.gc_mark_assist_start()
}

export function (self_recv: TraceWriter).gc_start() {
    self_recv.trace_locker.gc_start()
}

export function (self_recv: TraceWriter).gc_sweep_done() {
    self_recv.trace_locker.gc_sweep_done()
}

export function (self_recv: TraceWriter).gc_sweep_span(bytes_swept: uintptr) {
    self_recv.trace_locker.gc_sweep_span(bytes_swept)
}

export function (self_recv: TraceWriter).gc_sweep_start() {
    self_recv.trace_locker.gc_sweep_start()
}

export function (self_recv: TraceWriter).go_create(newg: &G_inner, pc: uintptr, blocked: boolean) {
    self_recv.trace_locker.go_create(newg, pc, blocked)
}

export function (self_recv: TraceWriter).go_create_syscall(gp: &G_inner) {
    self_recv.trace_locker.go_create_syscall(gp)
}

export function (self_recv: TraceWriter).go_destroy_syscall() {
    self_recv.trace_locker.go_destroy_syscall()
}

export function (self_recv: TraceWriter).go_end() {
    self_recv.trace_locker.go_end()
}

export function (self_recv: TraceWriter).go_park(reason: TraceBlockReason, skip: integer) {
    self_recv.trace_locker.go_park(reason, skip)
}

export function (self_recv: TraceWriter).go_preempt() {
    self_recv.trace_locker.go_preempt()
}

export function (self_recv: TraceWriter).go_sched() {
    self_recv.trace_locker.go_sched()
}

export function (self_recv: TraceWriter).go_start() {
    self_recv.trace_locker.go_start()
}

export function (self_recv: TraceWriter).go_stop(reason: TraceGoStopReason) {
    self_recv.trace_locker.go_stop(reason)
}

export function (self_recv: TraceWriter).go_switch(nextg: &G_inner, destroy: boolean) {
    self_recv.trace_locker.go_switch(nextg, destroy)
}

export function (self_recv: TraceWriter).go_sys_call() {
    self_recv.trace_locker.go_sys_call()
}

export function (self_recv: TraceWriter).go_sys_exit(lost_p: boolean) {
    self_recv.trace_locker.go_sys_exit(lost_p)
}

export function (self_recv: TraceWriter).go_unpark(gp: &G_inner, skip: integer) {
    self_recv.trace_locker.go_unpark(gp, skip)
}

export function (self_recv: TraceWriter).gomaxprocs(procs: int32) {
    self_recv.trace_locker.gomaxprocs(procs)
}

export function (self_recv: TraceWriter).goroutine_stack_alloc(base: uintptr, size: uintptr) {
    self_recv.trace_locker.goroutine_stack_alloc(base, size)
}

export function (self_recv: TraceWriter).goroutine_stack_exists(base: uintptr, size: uintptr) {
    self_recv.trace_locker.goroutine_stack_exists(base, size)
}

export function (self_recv: TraceWriter).goroutine_stack_free(base: uintptr) {
    self_recv.trace_locker.goroutine_stack_free(base)
}

export function (self_recv: TraceWriter).heap_alloc(live: uint64) {
    self_recv.trace_locker.heap_alloc(live)
}

export function (self_recv: TraceWriter).heap_goal() {
    self_recv.trace_locker.heap_goal()
}

export function (self_recv: TraceWriter).heap_object_alloc(addr: uintptr, typ: &abi::Type) {
    self_recv.trace_locker.heap_object_alloc(addr, typ)
}

export function (self_recv: TraceWriter).heap_object_exists(addr: uintptr, typ: &abi::Type) {
    self_recv.trace_locker.heap_object_exists(addr, typ)
}

export function (self_recv: TraceWriter).heap_object_free(addr: uintptr) {
    self_recv.trace_locker.heap_object_free(addr)
}

export function (self_recv: TraceWriter).proc_start() {
    self_recv.trace_locker.proc_start()
}

export function (self_recv: TraceWriter).proc_steal(pp: &P) {
    self_recv.trace_locker.proc_steal(pp)
}

export function (self_recv: TraceWriter).proc_stop(pp: &P) {
    self_recv.trace_locker.proc_stop(pp)
}

export function (self_recv: TraceWriter).stw_done() {
    self_recv.trace_locker.stw_done()
}

export function (self_recv: TraceWriter).stw_start(reason: StwReason) {
    self_recv.trace_locker.stw_start(reason)
}

export function (self_recv: TraceWriter).span_alloc(s: &Mspan) {
    self_recv.trace_locker.span_alloc(s)
}

export function (self_recv: TraceWriter).span_exists(s: &Mspan) {
    self_recv.trace_locker.span_exists(s)
}

export function (self_recv: TraceWriter).span_free(s: &Mspan) {
    self_recv.trace_locker.span_free(s)
}

function (self_recv: TraceWriter).available(size: integer) -> boolean {
    return self_recv.trace_buf.available(size)
}

function (self_recv: TraceWriter).byte(v: byte) {
    self_recv.trace_buf.byte(v)
}

function (self_recv: TraceWriter).emit_unblock_status(gp: &G_inner, gen: uintptr) {
    self_recv.trace_locker.emit_unblock_status(gp, gen)
}

function (self_recv: TraceWriter).event_writer(go_status: tracev2::GoStatus, proc_status: tracev2::ProcStatus) -> TraceEventWriter {
    return self_recv.trace_locker.event_writer(go_status, proc_status)
}

function (self_recv: TraceWriter).exp_writer(exp: tracev2::Experiment) -> TraceWriter {
    return self_recv.trace_locker.exp_writer(exp)
}

function (self_recv: TraceWriter).ok() -> boolean {
    return self_recv.trace_locker.ok()
}

function (self_recv: TraceWriter).raw_event_writer() -> TraceEventWriter {
    return self_recv.trace_locker.raw_event_writer()
}

function (self_recv: TraceWriter).rtype(typ: &abi::Type) -> TraceArg {
    return self_recv.trace_locker.rtype(typ)
}

function (self_recv: TraceWriter).stack(skip: integer) -> TraceArg {
    return self_recv.trace_locker.stack(skip)
}

function (self_recv: TraceWriter).start_pc(pc: uintptr) -> TraceArg {
    return self_recv.trace_locker.start_pc(pc)
}

function (self_recv: TraceWriter).string(s: string) -> TraceArg {
    return self_recv.trace_locker.string(s)
}

function (self_recv: TraceWriter).string_data(s: string) {
    self_recv.trace_buf.string_data(s)
}

function (self_recv: TraceWriter).unique_string(s: string) -> TraceArg {
    return self_recv.trace_locker.unique_string(s)
}

function (self_recv: TraceWriter).varint(v: uint64) {
    self_recv.trace_buf.varint(v)
}

function (self_recv: TraceWriter).varint_at(pos: integer, v: uint64) {
    self_recv.trace_buf.varint_at(pos, v)
}

function (self_recv: TraceWriter).varint_reserve() -> integer {
    return self_recv.trace_buf.varint_reserve()
}

function (self_recv: TraceWriter).writer() -> TraceWriter {
    return self_recv.trace_locker.writer()
}

// TraceLocker.writer returns a traceWriter that writes into the current M's stream.
// Once this is called, the caller must guard against stack growth until
// end is called on it. Therefore, it's highly recommended to use this
// API in a "fluent" style, for example tl.writer().event(...).end().
// Better yet, callers just looking to write events should use eventWriter
// when possible, which is a much safer wrapper around this function.
// nosplit to allow for safe reentrant tracing from stack growth paths.
//x:nosplit
function (mutable tl: TraceLocker).writer() -> TraceWriter {
    if DEBUG_TRACE_REENTRANCY {
        let mutable gp = getg_inner()
        if gp == gp.m.curg {
            tl.mp.trace.oldthrowsplit = gp.throwsplit
            gp.throwsplit = true
        }
    }
    return TraceWriter { trace_locker: tl, trace_buf: tl.mp.trace.buf[tl.gen % 2][tracev2::NO_EXPERIMENT] }
}

//x:linkname unsafe_trace_writer runtime.unsafeTraceWriter
// unsafe_trace_writer produces a traceWriter that doesn't lock the trace.
// It should only be used in contexts where either:
// - Another traceLocker is held.
// - trace.gen is prevented from advancing.
// This does not have the same stack growth restrictions as traceLocker.writer.
// buf may be nil.
function unsafe_trace_writer(gen: uintptr, buf: &TraceBuf) -> TraceWriter {
    return TraceWriter { trace_locker: TraceLocker { gen: gen }, trace_buf: buf }
}

// TraceWriter.event writes out the bytes of an event into the event stream.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable w: TraceWriter).event(ev: tracev2::EventType, args: [TraceArg]...) -> TraceWriter {
    (w, _) = w.ensure(1 + (args.length() + 1) * TRACE_BYTES_PER_NUMBER)
    let mutable ts = trace_clock_now()
    if ts <= w.trace_buf.trace_buf_header.last_time {
        ts = w.trace_buf.trace_buf_header.last_time + 1
    }
    let ts_diff = (ts - w.trace_buf.trace_buf_header.last_time) as uint64
    w.trace_buf.trace_buf_header.last_time = ts
    w.trace_buf.byte(ev as byte)
    w.trace_buf.varint(ts_diff)
    for arg in args {
        w.trace_buf.varint(arg as uint64)
    }
    return w
}

// TraceWriter.end writes the buffer back into the m.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable w: TraceWriter).end() {
    if w.trace_locker.mp == nil {
        return
    }
    w.trace_locker.mp.trace.buf[w.trace_locker.gen % 2][w.exp] = w.trace_buf
    if DEBUG_TRACE_REENTRANCY {
        let mutable gp = getg_inner()
        if gp == gp.m.curg {
            gp.throwsplit = w.trace_locker.mp.trace.oldthrowsplit
        }
    }
}

// TraceWriter.ensure makes sure that at least maxSize bytes are available to write.
// Returns whether the buffer was flushed.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable w: TraceWriter).ensure(max_size: integer) -> (TraceWriter, boolean) {
    let refill = w.trace_buf == nil or not w.trace_buf.available(max_size)
    if refill {
        w = w.refill()
    }
    return (w, refill)
}

// TraceWriter.flush puts w.traceBuf on the queue of full buffers.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable w: TraceWriter).flush() -> TraceWriter {
    systemstack(function() {
        lock_inner(&trace.lock)
        if w.trace_buf != nil {
            trace_buf_flush(w.trace_buf, w.trace_locker.gen)
        }
        unlock_inner(&trace.lock)
    })
    w.trace_buf = nil
    return w
}

// TraceWriter.refill puts w.traceBuf on the queue of full buffers and refresh's w's buffer.
function (mutable w: TraceWriter).refill() -> TraceWriter {
    systemstack(function() {
        lock_inner(&trace.lock)
        if w.trace_buf != nil {
            trace_buf_flush(w.trace_buf, w.trace_locker.gen)
        }
        if trace.empty != nil {
            w.trace_buf = trace.empty
            trace.empty = w.trace_buf.trace_buf_header.link
            unlock_inner(&trace.lock)
        } else {
            unlock_inner(&trace.lock)
            w.trace_buf = sys_alloc(unsafe::sizeof(TraceBuf {}), &memstats.other_sys, "trace buffer") as &TraceBuf
            if w.trace_buf == nil {
                throw("trace: out of memory")
            }
        }
    })
    let mutable ts = trace_clock_now()
    if ts <= w.trace_buf.trace_buf_header.last_time {
        ts = w.trace_buf.trace_buf_header.last_time + 1
    }
    w.trace_buf.trace_buf_header.last_time = ts
    w.trace_buf.trace_buf_header.link = nil
    w.trace_buf.trace_buf_header.pos = 0
    let mutable m_id = ~(0 as uint64)
    if w.trace_locker.mp != nil {
        m_id = w.trace_locker.mp.procid
    }
    if w.exp == tracev2::NO_EXPERIMENT {
        w.trace_buf.byte(tracev2::EV_EVENT_BATCH as byte)
    } else {
        w.trace_buf.byte(tracev2::EV_EXPERIMENTAL_BATCH as byte)
        w.trace_buf.byte(w.exp as byte)
    }
    w.trace_buf.varint(w.trace_locker.gen as uint64)
    w.trace_buf.varint(m_id)
    w.trace_buf.varint(ts as uint64)
    w.trace_buf.trace_buf_header.len_pos = w.trace_buf.varint_reserve()
    return w
}

// TraceLocker.exp_writer returns a traceWriter that writes into the current M's stream for
// the given experiment.
function (tl: TraceLocker).exp_writer(exp: tracev2::Experiment) -> TraceWriter {
    return TraceWriter { trace_locker: tl, trace_buf: tl.mp.trace.buf[tl.gen % 2][exp], exp: exp }
}

//x:linkname unsafe_trace_exp_writer runtime.unsafeTraceExpWriter
// unsafe_trace_exp_writer produces a traceWriter for experimental trace batches
// that doesn't lock the trace. Data written to experimental batches need not
// conform to the standard trace format.
// It should only be used in contexts where either:
// - Another traceLocker is held.
// - trace.gen is prevented from advancing.
// This does not have the same stack growth restrictions as traceLocker.writer.
// buf may be nil.
function unsafe_trace_exp_writer(gen: uintptr, buf: &TraceBuf, exp: tracev2::Experiment) -> TraceWriter {
    return TraceWriter { trace_locker: TraceLocker { gen: gen }, trace_buf: buf, exp: exp }
}

// TraceBufQueue is a FIFO of traceBufs.
struct TraceBufQueue {
    head: &TraceBuf,
    tail: &TraceBuf,
}

// TraceBufQueue.push queues buf into queue of buffers.
function (mutable q: &TraceBufQueue).push(mutable buf: &TraceBuf) {
    buf.trace_buf_header.link = nil
    if q.head == nil {
        q.head = buf
    } else {
        q.tail.trace_buf_header.link = buf
    }
    q.tail = buf
}

// TraceBufQueue.pop dequeues from the queue of buffers.
function (mutable q: &TraceBufQueue).pop() -> &TraceBuf {
    let mutable buf = q.head
    if buf == nil {
        return nil
    }
    q.head = buf.trace_buf_header.link
    if q.head == nil {
        q.tail = nil
    }
    buf.trace_buf_header.link = nil
    return buf
}

function (q: &TraceBufQueue).empty() -> boolean {
    return q.head == nil
}

// TraceBufHeader is per-P tracing buffer.
struct TraceBufHeader {
    link: &TraceBuf,
    last_time: TraceTime,
    pos: integer,
    len_pos: integer,
}

// TraceBuf is per-M tracing buffer.
// TODO(mknyszek): Rename traceBuf to traceBatch, since they map 1:1 with event batches.
struct TraceBuf {
    _: sys::NotInHeap,
    trace_buf_header: TraceBufHeader,
    arr: [byte; tracev2::MAX_BATCH_SIZE - unsafe::sizeof(TraceBufHeader {})],
}

// TraceBuf.byte appends v to buf.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable buf: &TraceBuf).byte(v: byte) {
    buf.arr[buf.trace_buf_header.pos] = v
    buf.trace_buf_header.pos += 1
}

// TraceBuf.varint appends v to buf in little-endian-base-128 encoding.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable buf: &TraceBuf).varint(mutable v: uint64) {
    let mutable pos = buf.trace_buf_header.pos
    let mutable arr = buf.arr[pos..<pos + TRACE_BYTES_PER_NUMBER]
    for i in 0..<arr.length() {
        if v < 0x80 {
            pos += i + 1
            arr[i] = v as byte
            break
        }
        arr[i] = 0x80 | (v as byte)
        v >>= 7
    }
    buf.trace_buf_header.pos = pos
}

// TraceBuf.varint_reserve reserves enough space in buf to hold any varint.
// Space reserved this way can be filled in with the varintAt method.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable buf: &TraceBuf).varint_reserve() -> integer {
    let p = buf.trace_buf_header.pos
    buf.trace_buf_header.pos += TRACE_BYTES_PER_NUMBER
    return p
}

// TraceBuf.string_data appends s's data directly to buf.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable buf: &TraceBuf).string_data(s: string) {
    buf.trace_buf_header.pos += buf.arr[buf.trace_buf_header.pos..].copy_from(s)
}

// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (buf: &TraceBuf).available(size: integer) -> boolean {
    return buf.arr.length() - buf.trace_buf_header.pos >= size
}

// TraceBuf.varint_at writes varint v at byte position pos in buf. This always
// consumes traceBytesPerNumber bytes. This is intended for when the caller
// needs to reserve space for a varint but can't populate it until later.
// Use varintReserve to reserve this space.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//x:nosplit
function (mutable buf: &TraceBuf).varint_at(mutable pos: integer, mutable v: uint64) {
    {
        let mutable i = 0
        while i < TRACE_BYTES_PER_NUMBER {
            if i < TRACE_BYTES_PER_NUMBER - 1 {
                buf.arr[pos] = 0x80 | (v as byte)
            } else {
                buf.arr[pos] = v as byte
            }
            v >>= 7
            pos += 1
            i += 1
        }
    }
    if v != 0 {
        throw("v could not fit in traceBytesPerNumber")
    }
}

//x:linkname trace_buf_flush runtime.traceBufFlush
// trace_buf_flush flushes a trace buffer.
// Must run on the system stack because trace.lock must be held.
//x:systemstack
function trace_buf_flush(mutable buf: &TraceBuf, gen: uintptr) {
    assert_lock_held(&trace.lock)
    buf.varint_at(buf.trace_buf_header.len_pos, (buf.trace_buf_header.pos - (buf.trace_buf_header.len_pos + TRACE_BYTES_PER_NUMBER)) as uint64)
    trace.full[gen % 2].push(buf)
    if not trace.work_available.load() {
        trace.work_available.store(true)
    }
}
