// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests syscall P stealing from a goroutine and thread
// that have been in a syscall the entire generation.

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
    b0.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_SYSCALL_ABANDONED)
    b0.event("ProcSteal", (0 as trace::ProcID), (1 as testgen::Seq), (1 as trace::ThreadID))
    let mutable bz = g.batch(trace::NO_THREAD, 0)
    bz.event("GoStatus", (1 as trace::GoID), (1 as trace::ThreadID), tracev2::GO_SYSCALL)
}
