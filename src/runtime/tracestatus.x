// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace goroutine and P status management.

// Translated from go1.27.5 src/runtime/tracestatus.go
module runtime

import internal.runtime.atomic
import internal.trace.tracev2
import unsafe as _

// TraceWriter.write_go_status emits a GoStatus event as well as any active ranges on the task.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//go:nosplit
function (mutable w: TraceWriter).write_go_status(goid: uint64, mid: int64, status: tracev2::GoStatus, mark_assist: boolean, stack_id: uint64) -> TraceWriter {
    if status == tracev2::GO_BAD {
        print("runtime: goid=", goid, "\n")
        throw("attempted to trace a bad status for a goroutine")
    }
    if stack_id == 0 {
        w = w.event(tracev2::EV_GO_STATUS, goid as TraceArg, mid as uint64 as TraceArg, status as TraceArg)
    } else {
        w = w.event(tracev2::EV_GO_STATUS_STACK, goid as TraceArg, mid as uint64 as TraceArg, status as TraceArg, stack_id as TraceArg)
    }
    if mark_assist {
        w = w.event(tracev2::EV_GC_MARK_ASSIST_ACTIVE, goid as TraceArg)
    }
    return w
}

// TraceWriter.write_proc_status_for_p emits a ProcStatus event for the provided p based on its status.
// The caller must fully own pp and it must be prevented from transitioning (e.g. this can be
// called by a forEachP callback or from a STW).
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//go:nosplit
function (mutable w: TraceWriter).write_proc_status_for_p(mutable pp: &P, in_stw: boolean) -> TraceWriter {
    if not pp.trace.trace_sched_resource_state.acquire_status(w.trace_locker.gen) {
        return w
    }
    let mutable status: tracev2::ProcStatus = 0
    when pp.status is {
        PIDLE | PGCSTOP => {
            status = tracev2::PROC_IDLE
            if pp.status == PGCSTOP and in_stw {
                status = tracev2::PROC_RUNNING
            }
        }
        PRUNNING => {
            status = tracev2::PROC_RUNNING
            if w.trace_locker.mp.p.ptr() == pp and w.trace_locker.mp.curg != nil and readgstatus(w.trace_locker.mp.curg) & ~(GSCAN as uint32) == GSYSCALL {
                status = tracev2::PROC_SYSCALL
            }
        }
        _ => {
            throw("attempt to trace invalid or unsupported P status")
        }
    }
    w = w.write_proc_status(pp.id as uint64, status, pp.trace.in_sweep)
    return w
}

// TraceWriter.write_proc_status emits a ProcStatus event with all the provided information.
// The caller must have taken ownership of a P's status writing, and the P must be
// prevented from transitioning.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//go:nosplit
function (mutable w: TraceWriter).write_proc_status(pid: uint64, status: tracev2::ProcStatus, in_sweep: boolean) -> TraceWriter {
    if status == tracev2::PROC_BAD {
        print("runtime: pid=", pid, "\n")
        throw("attempted to trace a bad status for a proc")
    }
    w = w.event(tracev2::EV_PROC_STATUS, pid as TraceArg, status as TraceArg)
    if in_sweep {
        w = w.event(tracev2::EV_GC_SWEEP_ACTIVE, pid as TraceArg)
    }
    return w
}

//go:linkname go_status_to_trace_go_status runtime.goStatusToTraceGoStatus
// go_status_to_trace_go_status translates the internal status to tracGoStatus.
// status must not be _Gdead or any status whose name has the suffix "_unused."
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//go:nosplit
function go_status_to_trace_go_status(status: uint32, wr: WaitReason) -> tracev2::GoStatus {
    let mutable tgs: tracev2::GoStatus = 0
    when status & ~(GSCAN as uint32) is {
        GRUNNABLE => {
            tgs = tracev2::GO_RUNNABLE
        }
        GRUNNING | GCOPYSTACK => {
            tgs = tracev2::GO_RUNNING
        }
        GSYSCALL => {
            tgs = tracev2::GO_SYSCALL
        }
        GWAITING | GPREEMPTED | GLEAKED => {
            tgs = tracev2::GO_WAITING
            if status == GWAITING and wr.is_waiting_for_suspend_g() {
                tgs = tracev2::GO_RUNNING
            }
        }
        GDEAD | GDEADEXTRA => {
            throw("tried to trace dead goroutine")
        }
        _ => {
            throw("tried to trace goroutine with invalid or unsupported status")
        }
    }
    return tgs
}

// TraceSchedResourceState is shared state for scheduling resources (i.e. fields common to
// both Gs and Ps).
struct TraceSchedResourceState {
    status_traced: [atomic::Uint32; 3],
    seq: [uint64; 2],
}

// TraceSchedResourceState.acquire_status acquires the right to emit a Status event for the scheduling resource.
// nosplit because it's part of writing an event for an M, which must not
// have any stack growth.
//go:nosplit
function (mutable r: &TraceSchedResourceState).acquire_status(gen: uintptr) -> boolean {
    if not r.status_traced[gen % 3].compare_and_swap(0, 1) {
        return false
    }
    r.ready_next_gen(gen)
    return true
}

// TraceSchedResourceState.ready_next_gen readies r for the generation following gen.
function (mutable r: &TraceSchedResourceState).ready_next_gen(gen: uintptr) {
    let next_gen = trace_next_gen(gen)
    r.seq[next_gen % 2] = 0
    r.status_traced[next_gen % 3].store(0)
}

// TraceSchedResourceState.status_was_traced returns true if the sched resource's status was already acquired for tracing.
function (mutable r: &TraceSchedResourceState).status_was_traced(gen: uintptr) -> boolean {
    return r.status_traced[gen % 3].load() != 0
}

// TraceSchedResourceState.set_status_traced indicates that the resource's status was already traced, for example
// when a task is created.
function (mutable r: &TraceSchedResourceState).set_status_traced(gen: uintptr) {
    r.status_traced[gen % 3].store(1)
}

// TraceSchedResourceState.next_seq returns the next sequence number for the resource.
function (mutable r: &TraceSchedResourceState).next_seq(gen: uintptr) -> TraceArg {
    r.seq[gen % 2] += 1
    return r.seq[gen % 2] as TraceArg
}
