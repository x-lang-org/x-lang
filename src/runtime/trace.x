// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// # Go execution tracer
//
// The tracer captures a wide range of execution events like goroutine
// creation/blocking/unblocking, syscall enter/exit/block, GC-related events,
// changes of heap size, processor start/stop, etc and writes them to a buffer
// in a compact form. A precise nanosecond-precision timestamp and a stack
// trace is captured for most events.
//
// ## Design
//
// The basic idea behind the execution tracer is to have per-M buffers that
// trace data may be written into. Each M maintains a write flag indicating whether
// its trace buffer is currently in use.
//
// Tracing is initiated by StartTrace, and proceeds in "generations," with each
// generation being marked by a call to traceAdvance, to advance to the next
// generation. Generations are a global synchronization point for trace data,
// and we proceed to a new generation by moving forward trace.gen. Each M reads
// trace.gen under its own write flag to determine which generation it is writing
// trace data for. To this end, each M has 2 slots for buffers: one slot for the
// previous generation, one slot for the current one. It uses tl.gen to select
// which buffer slot to write to. Simultaneously, traceAdvance uses the write flag
// to determine whether every thread is guaranteed to observe an updated
// trace.gen. Once it is sure, it may then flush any buffers that are left over
// from the previous generation safely, since it knows the Ms will not mutate
// it.
//
// Flushed buffers are processed by the ReadTrace function, which is called by
// the trace reader goroutine. The first goroutine to call ReadTrace is designated
// as the trace reader goroutine until tracing completes. (There may only be one at
// a time.)
//
// Once all buffers are flushed, any extra post-processing complete, and flushed
// buffers are processed by the trace reader goroutine, the trace emits an
// EndOfGeneration event to mark the global synchronization point in the trace.
//
// All other trace features, including CPU profile samples, stack information,
// string tables, etc. all revolve around this generation system, and typically
// appear in pairs: one for the previous generation, and one for the current one.
// Like the per-M buffers, which of the two is written to is selected using trace.gen,
// and anything managed this way must similarly be mutated only in traceAdvance or
// under the M's write flag.
//
// Trace events themselves are simple. They consist of a single byte for the event type,
// followed by zero or more LEB128-encoded unsigned varints. They are decoded using
// a pre-determined table for each trace version: internal/trace/tracev2.specs.
//
// To avoid relying on timestamps for correctness and validation, each G and P have
// sequence counters that are written into trace events to encode a partial order.
// The sequence counters reset on each generation. Ms do not need sequence counters
// because they are the source of truth for execution: trace events, and even whole
// buffers, are guaranteed to appear in order in the trace data stream, simply because
// that's the order the thread emitted them in.
//
// See traceruntime.go for the API the tracer exposes to the runtime for emitting events.
//
// In each generation, we ensure that we enumerate all goroutines, such that each
// generation's data is fully self-contained. This makes features like the flight
// recorder easy to implement. To this end, we guarantee that every live goroutine is
// listed at least once by emitting a status event for the goroutine, indicating its
// starting state. These status events are emitted based on context, generally based
// on the event that's about to be emitted.
//
// The traceEventWriter type encapsulates these details, and is the backbone of
// the API exposed in traceruntime.go, though there are deviations where necessary.
//
// This is the overall design, but as always, there are many details. Beyond this,
// look to the invariants and select corner cases below and the code itself for the
// source of truth.
//
// See https://go.dev/issue/60773 for a link to a more complete design with rationale,
// though parts of it are out-of-date.
//
// ## Invariants
//
// 1. An m that has a trace buffer MUST be on either the allm or sched.freem lists.
//
// Otherwise, traceAdvance might miss an M with a buffer that needs to be flushed.
//
// 2. Trace buffers MUST only be mutated in traceAdvance or under a traceAcquire/traceRelease.
//
// Otherwise, traceAdvance may race with Ms writing trace data when trying to flush buffers.
//
// 3. traceAdvance MUST NOT return until all of the current generation's buffers are flushed.
//
// Otherwise, callers cannot rely on all the data they need being available (for example, for
// the flight recorder).
//
// 4. P and goroutine state transition events MUST be emitted by an M that owns its ability
//    to transition.
//
// What this means is that the M must either be the owner of the P, the owner of the goroutine,
// or owner of a non-running goroutine's _Gscan bit. There are a lot of bad things that can
// happen if this invariant isn't maintained, mostly around generating inconsistencies in the
// trace due to racy emission of events.
//
// 5. Acquisition of a P (pidleget or takeP/gcstopP) MUST NOT be performed under a traceAcquire/traceRelease pair.
//
// Notably, it's important that traceAcquire/traceRelease not cover a state in which the
// goroutine or P is not yet owned. For example, if traceAcquire is held across both wirep and
// pidleget, then we could end up emitting an event in the wrong generation. Suppose T1
// traceAcquires in generation 1, a generation transition happens, T2 emits a ProcStop and
// executes pidleput in generation 2, and finally T1 calls pidleget and emits ProcStart.
// The ProcStart must follow the ProcStop in the trace to make any sense, but ProcStop was
// emitted in a latter generation.
//
// 6. Goroutine state transitions, with the exception of transitions into _Grunning, MUST be
//    performed under the traceAcquire/traceRelease pair where the event is emitted.
//
// Otherwise, traceAdvance may observe a goroutine state that is inconsistent with the
// events being emitted. traceAdvance inspects all goroutines' states in order to emit
// a status event for any goroutine that did not have an event emitted for it already.
// If the generation then advances in between that observation and the event being emitted,
// then the trace will contain a status that doesn't line up with the event. For example,
// if the event is emitted after the state transition _Gwaiting -> _Grunnable, then
// traceAdvance may observe the goroutine in _Grunnable, emit a status event, advance the
// generation, and the following generation contains a GoUnblock event. The trace parser
// will get confused because it sees that goroutine in _Grunnable in the previous generation
// trying to be transitioned from _Gwaiting into _Grunnable in the following one. Something
// similar happens if the trace event is emitted before the state transition, so that does
// not help either.
//
// Transitions to _Grunning do not have the same problem because traceAdvance is unable to
// observe running goroutines directly. It must stop them, or wait for them to emit an event.
// Note that it cannot even stop them with asynchronous preemption in any "bad" window between
// the state transition to _Grunning and the event emission because async preemption cannot
// stop goroutines in the runtime.
//
// 7. Goroutine state transitions into _Grunning MUST emit an event for the transition after
//    the state transition.
//
// This follows from invariants (4), (5), and the explanation of (6).
// The relevant part of the previous invariant is that in order for the tracer to be unable to
// stop a goroutine, it must be in _Grunning and in the runtime. So to close any windows between
// event emission and the state transition, the event emission must happen *after* the transition
// to _Grunning.
//
// ## Select corner cases
//
// ### CGO calls / system calls
//
// CGO calls and system calls are mostly straightforward, except for P stealing. For historical
// reasons, this introduces a new trace-level P state called ProcSyscall which used to model
// _Psyscall (now _Psyscall_unused). This state is used to indicate in the trace that a P
// is eligible for stealing as part of the parser's ordering logic.
//
// Another quirk of this corner case is the ProcSyscallAbandoned trace-level P state, which
// is used only in status events to indicate a relaxation of verification requirements. It
// means that if the execution trace parser can't find the corresponding thread that the P
// was stolen from in the state it expects it to be, to accept the trace anyway. This is also
// historical. When _Psyscall still existed, one would steal and then ProcSteal, and there
// was no ordering between the ProcSteal and the subsequent GoSyscallEndBlocked. One clearly
// happened before the other, but since P stealing was a single atomic, there was no way
// to enforce the order. The GoSyscallEndBlocked thread could move on and end up in any
// state, and the GoSyscallEndBlocked could be in a completely different generation to the
// ProcSteal. Today this is no longer possible as the ProcSteal is always ordered before
// the GoSyscallEndBlocked event in the runtime.
//
// Both ProcSyscall and ProcSyscallAbandoned are likely no longer be necessary.
//
// ### CGO callbacks
//
// When a C thread calls into Go, the execution tracer models that as the creation of a new
// goroutine. When the thread exits back into C, that is modeled as the destruction of that
// goroutine. These are the GoCreateSyscall and GoDestroySyscall events, which represent the
// creation and destruction of a goroutine with its starting and ending states being _Gsyscall.
//
// This model is simple to reason about but contradicts the runtime implementation, which
// doesn't do this directly for performance reasons. The runtime implementation instead caches
// a G on the M created for the C thread. On Linux this M is then cached in the thread's TLS,
// and on other systems, the M is put on a global list on exit from Go. We need to do some
// extra work to make sure that this is modeled correctly in the tracer. For example,
// a C thread exiting Go may leave a P hanging off of its M (whether that M is kept in TLS
// or placed back on a list). In order to correctly model goroutine creation and destruction,
// we must behave as if the P was at some point stolen by the runtime, if the C thread
// reenters Go with the same M (and thus, same P) once more.

// X 0.0.1 — src/runtime/trace.x
module runtime

import internal.runtime.atomic
import internal.trace.tracev2
import unsafe

// trace is global tracing context.
let mutable trace: struct { lock: Mutex_inner, reading: &TraceBuf, empty: &TraceBuf, full: [TraceBufQueue; 2], work_available: atomic::Bool, reader_gen: atomic::Uintptr, flushed_gen: atomic::Uintptr, header_written: boolean, end_of_generation_written: boolean, done_sema: [uint32; 2], stack_tab: [TraceStackTable_inner; 2], string_tab: [TraceStringTable; 2], type_tab: [TraceTypeTable; 2], cpu_log_read: [&ProfBuf_inner; 2], signal_lock: atomic::Uint32, cpu_log_write: [atomic::Pointer<ProfBuf_inner>; 2], cpu_sleep: &WakeableSleep, cpu_log_done: Channel<struct {}>, cpu_buf: [&TraceBuf; 2], reader: atomic::Pointer<G_inner>, mark_worker_labels: [[TraceArg; gc_mark_worker_mode_strings.length()]; 2], go_stop_reasons: [[TraceArg; trace_go_stop_reason_strings.length()]; 2], go_block_reasons: [[TraceArg; trace_block_reason_strings.length()]; 2], enabled: boolean, enabled_with_alloc_free: boolean, gen: atomic::Uintptr, last_non_zero_gen: uintptr, shutdown: atomic::Bool, exiting_syscall: atomic::Int32, seq_gc: uint64, min_page_heap_addr: uint64, debug_malloc: boolean }

//x:linkname trace_advance_sema runtime.traceAdvanceSema
let mutable trace_advance_sema: uint32 = 1

//x:linkname trace_shutdown_sema runtime.traceShutdownSema
let mutable trace_shutdown_sema: uint32 = 1

//x:linkname start_trace runtime.StartTrace
// start_trace enables tracing for the current process.
// While tracing, the data will be buffered and available via `read_trace`.
// StartTrace returns an error if tracing is already enabled.
// Most clients should use the [runtime/trace] package or the [testing] package's
// -test.trace flag instead of calling StartTrace directly.
export function start_trace() -> Error {
    if trace_enabled() or trace_shutting_down() {
        return "tracing is already enabled" as ErrorString
    }
    semacquire_inner(&trace_shutdown_sema)
    semrelease(&trace_shutdown_sema)
    semacquire_inner(&trace_advance_sema)
    trace_init_read_cpu()
    let first_gen = trace_next_gen(trace.last_non_zero_gen)
    trace.seq_gc = 1
    trace.header_written = false
    trace.reader_gen.store(first_gen)
    trace.flushed_gen.store(0)
    trace_register_labels_and_reasons(first_gen)
    let frequency = trace_clock_units_per_second()
    let stw = stop_the_world(STW_START_TRACE)
    lock_inner(&sched.sysmonlock)
    trace.min_page_heap_addr = mheap_.pages.in_use_field.ranges[0].base.addr() as uint64
    for pp in allp {
        pp.trace.m_syscall_id = -1
    }
    trace.enabled = true
    if debug.traceallocfree.load() != 0 {
        trace.debug_malloc = debug.malloc
        trace.enabled_with_alloc_free = true
        debug.malloc = true
    }
    trace.gen.store(first_gen)
    while trace.exiting_syscall.load() != 0 {
        osyield()
    }
    let tl = trace_acquire()
    trace_sync_batch(first_gen, frequency)
    tl.gomaxprocs(gomaxprocs_inner)
    tl.stw_start(STW_START_TRACE)
    if gcphase == G_CMARK or gcphase == G_CMARKTERMINATION {
        tl.gc_active()
    }
    if trace.enabled_with_alloc_free {
        trace_snapshot_memory(first_gen)
    }
    tl.heap_goal()
    trace_release(tl)
    unlock_inner(&sched.sysmonlock)
    start_the_world(stw)
    trace_start_read_cpu()
    trace_advancer.start()
    semrelease(&trace_advance_sema)
    return nil
}

//x:linkname stop_trace runtime.StopTrace
// stop_trace stops tracing, if it was previously enabled.
// StopTrace only returns after all the reads for the trace have completed.
export function stop_trace() {
    trace_advance(true)
}

// trace_advance moves tracing to the next generation, and cleans up the current generation,
// ensuring that it's flushed out before returning. If stopTrace is true, it disables tracing
// altogether instead of advancing to the next generation.
// traceAdvanceSema must not be held.
// traceAdvance is called by runtime/trace and golang.org/x/exp/trace using linkname.
//x:linkname trace_advance runtime.traceAdvance
function trace_advance(stop_trace: boolean) {
    semacquire_inner(&trace_advance_sema)
    let gen = trace.gen.load()
    if gen == 0 {
        semrelease(&trace_advance_sema)
        return
    }
    // Collect all the untraced Gs.
    struct UntracedG {
        gp: &G_inner,
        goid: uint64,
        mid: int64,
        stack_id: uint64,
        status: uint32,
        waitreason: WaitReason,
        in_mark_assist: boolean,
    }
    let mutable untraced_gs: [UntracedG] = nil
    for_each_g_race(function(mutable gp: &G_inner) {
        gp.trace.trace_sched_resource_state.ready_next_gen(gen)
        if gp.trace.trace_sched_resource_state.status_was_traced(gen) {
            return
        }
        let mutable ug = UntracedG { gp: gp, mid: -1 }
        systemstack(function() {
            let me = getg_inner().m.curg
            cas_g_to_waiting_for_suspend_g(me, GRUNNING, WAIT_REASON_TRACE_GOROUTINE_STATUS)
            let s = suspend_g(gp)
            if not s.dead {
                ug.goid = s.g.goid
                if s.g.m != nil {
                    ug.mid = s.g.m.procid as int64
                }
                ug.status = readgstatus(s.g) & ~(GSCAN as uint32)
                ug.waitreason = s.g.waitreason
                ug.in_mark_assist = s.g.in_mark_assist
                ug.stack_id = trace_stack_inner(0, gp, &trace.stack_tab[gen % 2])
            }
            resume_g(s)
            casgstatus(me, GWAITING, GRUNNING)
        })
        if ug.goid != 0 {
            untraced_gs = untraced_gs.appending(ug)
        }
    })
    if not stop_trace {
        trace_register_labels_and_reasons(trace_next_gen(gen))
    }
    let frequency = trace_clock_units_per_second()
    semacquire_inner(&worldsema)
    for_each_p(WAIT_REASON_TRACE_PROC_STATUS, function(mutable pp: &P) {
        let tl = trace_acquire()
        if not pp.trace.trace_sched_resource_state.status_was_traced(tl.gen) {
            tl.writer().write_proc_status_for_p(pp, false).end()
        }
        trace_release(tl)
    })
    for pp in allp[allp.length()..<allp.capacity()] {
        pp.trace.trace_sched_resource_state.ready_next_gen(gen)
    }
    let mp = acquirem_inner()
    trace.last_non_zero_gen = gen
    if stop_trace {
        systemstack(function() {
            lock_inner(&trace.lock)
            trace.shutdown.store(true)
            trace.gen.store(0)
            unlock_inner(&trace.lock)
            trace.enabled = false
        })
    } else {
        trace.gen.store(trace_next_gen(gen))
    }
    if not stop_trace {
        let tl = trace_acquire()
        trace_sync_batch(tl.gen, frequency)
        tl.gomaxprocs(gomaxprocs_inner)
        trace_release(tl)
    }
    if not stop_trace and (gcphase == G_CMARK or gcphase == G_CMARKTERMINATION) {
        let tl = trace_acquire()
        tl.gc_active()
        trace_release(tl)
    }
    releasem_inner(mp)
    semrelease(&worldsema)
    lock_inner(&sched.lock)
    let mutable m_to_flush = allm
    {
        let mutable mp = m_to_flush
        while mp != nil {
            mp.trace.link = mp.alllink
            mp = mp.alllink
        }
    }
    {
        let mutable mp = sched.freem
        while mp != nil {
            mp.trace.link = m_to_flush
            m_to_flush = mp
            mp = mp.freelink
        }
    }
    unlock_inner(&sched.lock)
    // Iterate over our snapshot, flushing every buffer until we're done.
    // Because trace writers read the generation while the write flag is
    // held, we can be certain that when there are no writers there are
    // also no stale generation values left. Therefore, it's safe to flush
    // any buffers that remain in that generation's slot.
    const DEBUG_DEADLOCK = false
    systemstack(function() {
        let mutable i = 0
        let mutable detected_deadlock = false
        while m_to_flush != nil {
            let mutable prev = &m_to_flush
            {
                let mutable mp = *prev
                while mp != nil {
                    if mp.trace.writing.load() {
                        prev = &mp.trace.link
                        mp = mp.trace.link
                        continue
                    }
                    lock_inner(&trace.lock)
                    for (exp, buf) in mp.trace.buf[gen % 2] {
                        if buf != nil {
                            trace_buf_flush(buf, gen)
                            mp.trace.buf[gen % 2][exp] = nil
                        }
                    }
                    unlock_inner(&trace.lock)
                    *prev = mp.trace.link
                    mp.trace.link = nil
                    mp = *prev
                }
            }
            if m_to_flush != nil {
                osyield()
            }
            if DEBUG_DEADLOCK {
                if i > 100000 and not detected_deadlock {
                    detected_deadlock = true
                    println("runtime: failing to flush")
                    {
                        let mutable mp = m_to_flush
                        while mp != nil {
                            print("runtime: m=", mp.id, "\n")
                            mp = mp.trace.link
                        }
                    }
                }
                i += 1
            }
        }
    })
    let mutable status_writer = unsafe_trace_writer(gen, nil)
    for ug in untraced_gs {
        if ug.gp.trace.trace_sched_resource_state.status_was_traced(gen) {
            continue
        }
        let status = go_status_to_trace_go_status(ug.status, ug.waitreason)
        status_writer = status_writer.write_go_status(ug.goid, ug.mid, status, ug.in_mark_assist, ug.stack_id)
    }
    status_writer.flush().end()
    trace_read_cpu(gen)
    trace_cpu_flush(gen)
    trace.stack_tab[gen % 2].dump(gen)
    trace.type_tab[gen % 2].dump(gen)
    trace.string_tab[gen % 2].reset(gen)
    systemstack(function() {
        lock_inner(&trace.lock)
        trace.flushed_gen.store(gen)
        unlock_inner(&trace.lock)
    })
    if stop_trace {
        semacquire_inner(&trace_shutdown_sema)
        trace_stop_read_cpu()
        if trace.enabled_with_alloc_free {
            trace.enabled_with_alloc_free = false
            debug.malloc = trace.debug_malloc
        }
    }
    semacquire_inner(&trace.done_sema[gen % 2])
    if RACEENABLED_inner {
        raceacquire((&trace.done_sema[gen % 2]) as unsafe::Pointer)
    }
    systemstack(function() {
        lock_inner(&trace.lock)
        if not trace.full[gen % 2].empty() {
            throw("trace: non-empty full trace buffer for done generation")
        }
        if stop_trace {
            if not trace.full[1 - gen % 2].empty() {
                throw("trace: non-empty full trace buffer for next generation")
            }
            if trace.reading != nil or trace.reader.load() != nil {
                throw("trace: reading after shutdown")
            }
            while trace.empty != nil {
                let buf = trace.empty
                trace.empty = buf.trace_buf_header.link
                sys_free(buf as unsafe::Pointer, unsafe::sizeof(*buf), &memstats.other_sys)
            }
            trace.header_written = false
            trace.shutdown.store(false)
        }
        unlock_inner(&trace.lock)
    })
    if stop_trace {
        let mp = acquirem_inner()
        for pp in allp[..<allp.capacity()] {
            pp.trace.in_sweep = false
            pp.trace.may_sweep = false
            pp.trace.swept = 0
            pp.trace.reclaimed = 0
        }
        releasem_inner(mp)
    }
    semrelease1_inner(&trace_advance_sema, true, 0)
    if stop_trace {
        trace_advancer.stop()
        semrelease(&trace_shutdown_sema)
    }
}

//x:linkname trace_next_gen runtime.traceNextGen
function trace_next_gen(gen: uintptr) -> uintptr {
    if gen == ~(0 as uintptr) {
        return 4
    }
    return gen + 1
}

//x:linkname trace_register_labels_and_reasons runtime.traceRegisterLabelsAndReasons
// trace_register_labels_and_reasons re-registers mark worker labels and
// task stop/block reasons in the string table for the provided
// generation. Note: the provided generation must not have started yet.
function trace_register_labels_and_reasons(gen: uintptr) {
    for (i, label) in gc_mark_worker_mode_strings[..] {
        trace.mark_worker_labels[gen % 2][i] = trace.string_tab[gen % 2].put(gen, label) as TraceArg
    }
    for (i, str) in trace_block_reason_strings[..] {
        trace.go_block_reasons[gen % 2][i] = trace.string_tab[gen % 2].put(gen, str) as TraceArg
    }
    for (i, str) in trace_go_stop_reason_strings[..] {
        trace.go_stop_reasons[gen % 2][i] = trace.string_tab[gen % 2].put(gen, str) as TraceArg
    }
}

//x:linkname read_trace runtime.ReadTrace
// read_trace returns the next chunk of binary tracing data, blocking until data
// is available. If tracing is turned off and all the data accumulated while it
// was on has been returned, ReadTrace returns nil. The caller must copy the
// returned data before calling ReadTrace again.
// ReadTrace must be called from one task at a time.
export function read_trace() -> [byte] {
    let mutable buf: [byte] = nil
    label 'top:
    let mutable park: boolean = false
    systemstack(function() {
        (buf, park) = read_trace0()
    })
    if park {
        gopark(function(gp: &G_inner, _: unsafe::Pointer) -> boolean {
            if not trace.reader.compare_and_swap_no_wb(nil, gp) {
                return false
            }
            {
                let g2 = trace_reader()
                if gp == g2 {
                    return false
                } else if g2 != nil {
                    printlock()
                    println("runtime: got trace reader", g2, g2.goid)
                    throw("unexpected trace reader")
                }
            }
            return true
        }, nil, WAIT_REASON_TRACE_READER_BLOCKED, TRACE_BLOCK_SYSTEM_GOROUTINE, 2)
        jump 'top
    }
    return buf
}

//x:linkname read_trace0 runtime.readTrace0
// read_trace0 is ReadTrace's continuation on g0. This must run on the
// system stack because it acquires trace.lock.
//x:systemstack
function read_trace0() -> ([byte], boolean) {
    if RACEENABLED_inner {
        if getg_inner().racectx != 0 {
            throw("expected racectx == 0")
        }
        getg_inner().racectx = getg_inner().m.curg.racectx
        defer function() {
            getg_inner().racectx = 0
        }()
    }
    lock_inner(&trace.lock)
    if trace.reader.load() != nil {
        unlock_inner(&trace.lock)
        println("runtime: ReadTrace called from multiple goroutines simultaneously")
        return (nil, false)
    }
    {
        let mutable buf = trace.reading
        if buf != nil {
            buf.trace_buf_header.link = trace.empty
            trace.empty = buf
            trace.reading = nil
        }
    }
    if not trace.header_written {
        trace.header_written = true
        unlock_inner(&trace.lock)
        return ("go 1.26 trace\x00\x00\x00" as [byte], false)
    }
    if trace.reader_gen.load() == 0 {
        trace.reader_gen.store(1)
    }
    let mutable gen: uintptr = 0
    loop {
        assert_lock_held(&trace.lock)
        gen = trace.reader_gen.load()
        if not trace.full[gen % 2].empty() {
            break
        }
        if trace.flushed_gen.load() == gen {
            if not trace.end_of_generation_written {
                trace.end_of_generation_written = true
                unlock_inner(&trace.lock)
                return ([tracev2::EV_END_OF_GENERATION as byte], false)
            }
            trace.end_of_generation_written = false
            if trace.shutdown.load() {
                unlock_inner(&trace.lock)
                if RACEENABLED_inner {
                    racerelease((&trace.done_sema[gen % 2]) as unsafe::Pointer)
                }
                semrelease(&trace.done_sema[gen % 2])
                return (nil, false)
            }
            trace.reader_gen.store(trace.gen.load())
            unlock_inner(&trace.lock)
            if RACEENABLED_inner {
                racerelease((&trace.done_sema[gen % 2]) as unsafe::Pointer)
            }
            semrelease(&trace.done_sema[gen % 2])
            lock_inner(&trace.lock)
            continue
        }
        trace.work_available.store(false)
        unlock_inner(&trace.lock)
        return (nil, true)
    }
    let tbuf = trace.full[gen % 2].pop()
    trace.reading = tbuf
    unlock_inner(&trace.lock)
    return (tbuf.arr[..<tbuf.trace_buf_header.pos], false)
}

//x:linkname trace_reader runtime.traceReader
// trace_reader returns the trace reader that should be woken up, if any.
// Callers should first check (traceEnabled() || traceShuttingDown()).
// This must run on the system stack because it acquires trace.lock.
//x:systemstack
function trace_reader() -> &G_inner {
    let gp = trace_reader_available()
    if gp == nil or not trace.reader.compare_and_swap_no_wb(gp, nil) {
        return nil
    }
    return gp
}

//x:linkname trace_reader_available runtime.traceReaderAvailable
// trace_reader_available returns the trace reader if it is not currently
// scheduled and should be. Callers should first check that
// (traceEnabled() || traceShuttingDown()) is true.
function trace_reader_available() -> &G_inner {
    if trace.flushed_gen.load() == trace.reader_gen.load() or trace.work_available.load() {
        return trace.reader.load()
    }
    return nil
}

//x:linkname trace_advancer runtime.traceAdvancer
// Trace advancer task.
let mutable trace_advancer: TraceAdvancerState

struct TraceAdvancerState {
    timer: &WakeableSleep,
    done: Channel<struct {}>,
}

// TraceAdvancerState.start starts a new traceAdvancer.
function (mutable s: &TraceAdvancerState).start() {
    s.done = Channel<struct {}>::new()
    s.timer = new_wakeable_sleep()
    concurrently { function() {
        while trace_enabled() {
            s.timer.sleep(debug.traceadvanceperiod as int64)
            trace_advance(false)
        }
        s.done.send(struct {})
    }() }
}

// TraceAdvancerState.stop stops a traceAdvancer and blocks until it exits.
function (mutable s: &TraceAdvancerState).stop() {
    s.timer.wake()
    s.done.receive()
    s.done.close()
    s.timer.close()
}

// traceAdvancePeriod is the approximate period between
// new generations.
const DEFAULT_TRACE_ADVANCE_PERIOD = 1e9

// WakeableSleep manages a wakeable task sleep.
// Users of this type must call init before first use and
// close to free up resources. Once close is called, init
// must be called before another use.
struct WakeableSleep {
    timer: &Timer,
    lock: Mutex_inner,
    wakeup: Channel<struct {}>,
}

//x:linkname new_wakeable_sleep runtime.newWakeableSleep
// new_wakeable_sleep initializes a new wakeableSleep and returns it.
function new_wakeable_sleep() -> &WakeableSleep {
    let mutable s = &WakeableSleep {}
    lock_init(&s.lock, LOCK_RANK_WAKEABLE_SLEEP)
    s.wakeup = Channel<struct {}>::new(1)
    s.timer = &Timer {}
    let f = function(s: any, _: uintptr, _: int64) {
        (assert_as<&WakeableSleep>(s)).wake()
    }
    s.timer.init(f, s)
    return s
}

// WakeableSleep.sleep sleeps for the provided duration in nanoseconds or until
// another task calls wake.
// Must not be called by more than one task at a time and
// must not be called concurrently with close.
function (mutable s: &WakeableSleep).sleep(ns: int64) {
    s.timer.reset(nanotime_inner() + ns, 0)
    lock_inner(&s.lock)
    if RACEENABLED_inner {
        raceacquire((&s.lock) as unsafe::Pointer)
    }
    let wakeup = s.wakeup
    if RACEENABLED_inner {
        racerelease((&s.lock) as unsafe::Pointer)
    }
    unlock_inner(&s.lock)
    wakeup.receive()
    s.timer.stop()
}

// WakeableSleep.wake awakens any task sleeping on the timer.
// Safe for concurrent use with all other methods.
function (mutable s: &WakeableSleep).wake() {
    lock_inner(&s.lock)
    if RACEENABLED_inner {
        raceacquire((&s.lock) as unsafe::Pointer)
    }
    if s.wakeup != nil {
        wait race {
            s.wakeup.send(struct {}) => {
            }
            _ => {
            }
        }
    }
    if RACEENABLED_inner {
        racerelease((&s.lock) as unsafe::Pointer)
    }
    unlock_inner(&s.lock)
}

// WakeableSleep.close wakes any task sleeping on the timer and prevents
// further sleeping on it.
// Once close is called, the wakeableSleep must no longer be used.
// It must only be called once no task is sleeping on the
// timer *and* nothing else will call wake concurrently.
function (mutable s: &WakeableSleep).close() {
    lock_inner(&s.lock)
    if RACEENABLED_inner {
        raceacquire((&s.lock) as unsafe::Pointer)
    }
    let wakeup = s.wakeup
    s.wakeup = nil
    wakeup.close()
    if RACEENABLED_inner {
        racerelease((&s.lock) as unsafe::Pointer)
    }
    unlock_inner(&s.lock)
    return
}
