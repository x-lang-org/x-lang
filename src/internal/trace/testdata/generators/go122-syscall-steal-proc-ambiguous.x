// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests syscall P stealing.
//
// Specifically, it tests a scenario wherein, without a
// P sequence number of GoSyscallBegin, the syscall that
// a ProcSteal applies to is ambiguous. This only happens in
// practice when the events aren't already properly ordered
// by timestamp, since the ProcSteal won't be seen until after
// the correct GoSyscallBegin appears on the frontier.

module main

import internal.trace
import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version

function main() {
    testgen::main(version::GO122, gen)
}

function gen(mutable t: &testgen::Trace) {
    t.disable_timestamps()
    let mutable g = t.generation(1)
    let mutable b0 = g.batch((0 as trace::ThreadID), 0)
    b0.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b0.event("GoStatus", (1 as trace::GoID), (0 as trace::ThreadID), tracev2::GO_RUNNING)
    b0.event("GoSyscallBegin", (1 as testgen::Seq), testgen::no_stack)
    b0.event("GoSyscallEnd")
    b0.event("GoSyscallBegin", (2 as testgen::Seq), testgen::no_stack)
    b0.event("GoSyscallEndBlocked")
    let mutable b1 = g.batch((1 as trace::ThreadID), 0)
    b1.event("ProcStatus", (2 as trace::ProcID), tracev2::PROC_RUNNING)
    b1.event("GoStatus", (2 as trace::GoID), (1 as trace::ThreadID), tracev2::GO_RUNNING)
    b1.event("ProcSteal", (0 as trace::ProcID), (3 as testgen::Seq), (0 as trace::ThreadID))
}
