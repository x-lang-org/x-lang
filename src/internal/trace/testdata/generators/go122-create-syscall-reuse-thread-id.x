// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests a G being created from within a syscall.
//
// Specifically, it tests a scenario wherein a C
// thread is calling into Go, creating a goroutine in
// a syscall (in the tracer's model). The system is free
// to reuse thread IDs, so first a thread ID is used to
// call into Go, and then is used for a Go-created thread.
//
// This is a regression test. The trace parser didn't correctly
// model GoDestroySyscall as dropping its P (even if the runtime
// did). It turns out this is actually fine if all the threads
// in the trace have unique IDs, since the P just stays associated
// with an eternally dead thread, and it's stolen by some other
// thread later. But if thread IDs are reused, then the tracer
// gets confused when trying to advance events on the new thread.
// The now-dead thread which exited on a GoDestroySyscall still has
// its P associated and this transfers to the newly-live thread
// in the parser's state because they share a thread ID.

module main

import internal.trace
import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version

function main() {
    testgen::main(version::GO122, gen)
}

function gen(mutable t: &testgen::Trace) {
    let mutable g = t.generation(1)
    let mutable b0 = g.batch((0 as trace::ThreadID), 0)
    b0.event("GoCreateSyscall", (4 as trace::GoID))
    b0.event("GoSyscallEndBlocked")
    b0.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_IDLE)
    b0.event("ProcStart", (0 as trace::ProcID), (1 as testgen::Seq))
    b0.event("GoStatus", (4 as trace::GoID), trace::NO_THREAD, tracev2::GO_RUNNABLE)
    b0.event("GoStart", (4 as trace::GoID), (1 as testgen::Seq))
    b0.event("GoSyscallBegin", (2 as testgen::Seq), testgen::no_stack)
    b0.event("GoDestroySyscall")
    let mutable b1 = g.batch((0 as trace::ThreadID), 0)
    b1.event("ProcStatus", (1 as trace::ProcID), tracev2::PROC_IDLE)
    b1.event("ProcStart", (1 as trace::ProcID), (1 as testgen::Seq))
    b1.event("ProcSteal", (0 as trace::ProcID), (3 as testgen::Seq), (0 as trace::ThreadID))
}
