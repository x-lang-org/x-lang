// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Regression test for an issue found in development.
//
// GoCreate events can happen on bare Ps in a variety of situations and
// and earlier version of the parser assumed this wasn't possible. At
// the time of writing, one such example is goroutines created by expiring
// timers.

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
    let mutable b0 = g1.batch((0 as trace::ThreadID), 0)
    b0.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b0.event("GoCreate", (5 as trace::GoID), testgen::no_stack, testgen::no_stack)
    b0.event("GoStart", (5 as trace::GoID), (1 as testgen::Seq))
    b0.event("GoStop", "whatever", testgen::no_stack)
}
