// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// CPU profile -> trace

// X 0.0.2 — src/runtime/tracecpu.x
module runtime

import internal.trace.tracev2
import unsafe as _

//x:linkname trace_init_read_cpu runtime.traceInitReadCPU
// trace_init_read_cpu initializes CPU profile -> tracer state for tracing.
// Returns a profBuf for reading from.
function trace_init_read_cpu() {
    if trace_enabled() {
        throw("traceInitReadCPU called with trace enabled")
    }
    trace.cpu_log_read[0] = new_prof_buf_inner(3, PROF_BUF_WORD_COUNT, PROF_BUF_TAG_COUNT)
    trace.cpu_log_read[1] = new_prof_buf_inner(3, PROF_BUF_WORD_COUNT, PROF_BUF_TAG_COUNT)
    trace.cpu_log_write[0].store(trace.cpu_log_read[0])
    trace.cpu_log_write[1].store(trace.cpu_log_read[1])
}

//x:linkname trace_start_read_cpu runtime.traceStartReadCPU
// trace_start_read_cpu creates a task to start reading CPU profile
// data into an active trace.
// traceAdvanceSema must be held.
function trace_start_read_cpu() {
    if not trace_enabled() {
        throw("traceStartReadCPU called with trace disabled")
    }
    trace.cpu_sleep = new_wakeable_sleep()
    let done = Channel<struct {}>::new(1)
    concurrently { function() {
        while trace_enabled() {
            trace.cpu_sleep.sleep(100_000_000)
            let tl = trace_acquire()
            if not tl.ok() {
                break
            }
            let keep_going = trace_read_cpu(tl.gen)
            trace_release(tl)
            if not keep_going {
                break
            }
        }
        done.send(struct {})
    }() }
    trace.cpu_log_done = done
}

//x:linkname trace_stop_read_cpu runtime.traceStopReadCPU
// trace_stop_read_cpu blocks until the trace CPU reading task exits.
// traceAdvanceSema must be held, and tracing must be disabled.
function trace_stop_read_cpu() {
    if trace_enabled() {
        throw("traceStopReadCPU called with trace enabled")
    }
    trace.cpu_log_write[0].store(nil)
    trace.cpu_log_write[1].store(nil)
    trace.cpu_log_read[0].close_inner()
    trace.cpu_log_read[1].close_inner()
    trace.cpu_sleep.wake()
    trace.cpu_log_done.receive()
    trace.cpu_log_done = nil
    trace.cpu_log_read[0] = nil
    trace.cpu_log_read[1] = nil
    trace.cpu_sleep.close()
}

//x:linkname trace_read_cpu runtime.traceReadCPU
// trace_read_cpu attempts to read from the provided profBuf[gen%2] and write
// into the trace. Returns true if there might be more to read or false
// if the profBuf is closed or the caller should otherwise stop reading.
// The caller is responsible for ensuring that gen does not change. Either
// the caller must be in a traceAcquire/traceRelease block, or must be calling
// with traceAdvanceSema held.
// No more than one task may be in traceReadCPU for the same
// profBuf at a time.
// Must not run on the system stack because profBuf.read performs race
// operations.
function trace_read_cpu(gen: uintptr) -> boolean {
    let mutable pc_buf: [uintptr; tracev2::MAX_FRAMES_PER_STACK] = ([uintptr; 128])::zero()
    let (mutable data, mutable tags, eof) = trace.cpu_log_read[gen % 2].read_inner(PROF_BUF_NON_BLOCKING_inner)
    while data.length() > 0 {
        if data.length() < 4 or data[0] > data.length() as uint64 {
            break
        }
        if data[0] < 4 or (tags != nil and tags.length() < 1) {
            break
        }
        if tags.length() < 1 {
            break
        }
        let record_len = data[0]
        let timestamp = data[1]
        let mutable ppid = data[2] >> 1
        {
            let has_p = data[2] & 0b1 != 0
            if not has_p {
                ppid = ~(0 as uint64)
            }
        }
        let goid = data[3]
        let mpid = data[4]
        let stk = data[5..<record_len]
        let is_overflow_record = stk.length() == 1 and data[2] == 0 and data[3] == 0 and data[4] == 0
        data = data[record_len..]
        tags = tags[1..]
        if is_overflow_record {
            continue
        }
        let mutable nstk = 1
        pc_buf[0] = LOGICAL_STACK_SENTINEL
        while nstk < pc_buf.length() and nstk - 1 < stk.length() {
            pc_buf[nstk] = stk[nstk - 1] as uintptr
            nstk += 1
        }
        let mutable w = unsafe_trace_writer(gen, trace.cpu_buf[gen % 2])
        let mutable flushed: boolean = false
        (w, flushed) = w.ensure(2 + 5 * TRACE_BYTES_PER_NUMBER)
        if flushed {
            w.trace_buf.byte(tracev2::EV_CPU_SAMPLES as byte)
        }
        let stack_id = trace.stack_tab[gen % 2].put(pc_buf[..<nstk])
        w.trace_buf.byte(tracev2::EV_CPU_SAMPLE as byte)
        w.trace_buf.varint(timestamp)
        w.trace_buf.varint(mpid)
        w.trace_buf.varint(ppid)
        w.trace_buf.varint(goid)
        w.trace_buf.varint(stack_id)
        trace.cpu_buf[gen % 2] = w.trace_buf
    }
    return not eof
}

//x:linkname trace_cpu_flush runtime.traceCPUFlush
// trace_cpu_flush flushes trace.cpuBuf[gen%2]. The caller must be certain that gen
// has completed and that there are no more writers to it.
function trace_cpu_flush(gen: uintptr) {
    {
        let buf = trace.cpu_buf[gen % 2]
        if buf != nil {
            systemstack(function() {
                lock_inner(&trace.lock)
                trace_buf_flush(buf, gen)
                unlock_inner(&trace.lock)
                trace.cpu_buf[gen % 2] = nil
            })
        }
    }
}

//x:linkname trace_cpu_sample runtime.traceCPUSample
// trace_cpu_sample writes a CPU profile sample stack to the execution tracer's
// profiling buffer. It is called from a signal handler, so is limited in what
// it can do. mp must be the thread that is currently stopped in a signal.
function trace_cpu_sample(gp: &G_inner, mutable mp: &M_inner, pp: &P, stk: [uintptr]) {
    if not trace_enabled() {
        return
    }
    if mp == nil {
        return
    }
    let mutable locked = false
    if not mp.trace.writing.load() {
        mp.trace.writing.store(true)
        locked = true
    }
    let gen = trace.gen.load()
    if gen == 0 {
        if locked {
            mp.trace.writing.store(false)
        }
        return
    }
    let now = trace_clock_now()
    let mutable hdr: [uint64; 3] = ([uint64; 3])::zero()
    if pp != nil {
        hdr[0] = ((pp.id as uint64) << 1) | 0b1
    } else {
        hdr[0] = 0b10
    }
    if gp != nil {
        hdr[1] = gp.goid
    }
    hdr[2] = mp.procid
    while not trace.signal_lock.compare_and_swap(0, 1) {
        osyield()
    }
    {
        let mutable log = trace.cpu_log_write[gen % 2].load()
        if log != nil {
            log.write_inner(nil, now as int64, hdr[..], stk)
        }
    }
    trace.signal_lock.store(0)
    if locked {
        mp.trace.writing.store(false)
    }
}
