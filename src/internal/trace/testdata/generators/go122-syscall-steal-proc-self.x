// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests syscall P stealing.
//
// Specifically, it tests a scenario where a thread 'steals'
// a P from itself. It's just a ProcStop with extra steps when
// it happens on the same P.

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
    b0.event("ProcSteal", (0 as trace::ProcID), (2 as testgen::Seq), (0 as trace::ThreadID))
    b0.event("ProcStart", (0 as trace::ProcID), (3 as testgen::Seq))
    b0.event("GoSyscallEndBlocked")
}
