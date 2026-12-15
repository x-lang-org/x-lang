// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Regression test for an issue found in development.
//
// The issue is that EvUserTaskEnd events don't carry the
// task type with them, so the parser needs to track that
// information. But if the parser just tracks the string ID
// and not the string itself, that string ID may not be valid
// for use in future generations.

module main

import internal.trace
import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version

function main() {
    testgen::main(version::GO122, gen)
}

function gen(mutable t: &testgen::Trace) {
    let mutable g1 = t.generation(1)
    let mutable b1 = g1.batch((0 as trace::ThreadID), 0)
    b1.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b1.event("GoStatus", (1 as trace::GoID), (0 as trace::ThreadID), tracev2::GO_RUNNING)
    b1.event("UserTaskBegin", (2 as trace::TaskID), (0 as trace::TaskID), "my task", testgen::no_stack)
    let mutable g2 = t.generation(2)
    let mutable b2 = g2.batch((0 as trace::ThreadID), 5)
    b2.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b2.event("GoStatus", (1 as trace::GoID), (0 as trace::ThreadID), tracev2::GO_RUNNING)
    b2.event("UserTaskEnd", (2 as trace::TaskID), testgen::no_stack)
}
