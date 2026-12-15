// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Regression test for an issue found in development.
//
// The core of the issue is that if generation counters
// aren't considered as part of sequence numbers, then
// it's possible to accidentally advance without a
// GoStatus event.
//
// The situation is one in which it just so happens that
// an event on the frontier for a following generation
// has a sequence number exactly one higher than the last
// sequence number for e.g. a goroutine in the previous
// generation. The parser should wait to find a GoStatus
// event before advancing into the next generation at all.
// It turns out this situation is pretty rare; the GoStatus
// event almost always shows up first in practice. But it
// can and did happen.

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
    let mutable b10 = g1.batch((0 as trace::ThreadID), 0)
    b10.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b10.event("GoStatus", (1 as trace::GoID), (0 as trace::ThreadID), tracev2::GO_RUNNING)
    b10.event("GoStop", "whatever", testgen::no_stack)
    let mutable b11 = g1.batch((1 as trace::ThreadID), 0)
    b11.event("ProcStatus", (1 as trace::ProcID), tracev2::PROC_RUNNING)
    b11.event("GoStart", (1 as trace::GoID), (1 as testgen::Seq))
    b11.event("GoStop", "whatever", testgen::no_stack)
    let mutable g2 = t.generation(2)
    let mutable b21 = g2.batch((1 as trace::ThreadID), 3)
    b21.event("ProcStatus", (1 as trace::ProcID), tracev2::PROC_RUNNING)
    b21.event("GoStart", (1 as trace::GoID), (2 as testgen::Seq))
    let mutable b20 = g2.batch((0 as trace::ThreadID), 5)
    b20.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    b20.event("GoStatus", (1 as trace::GoID), (0 as trace::ThreadID), tracev2::GO_RUNNABLE)
    b20.event("GoStart", (1 as trace::GoID), (1 as testgen::Seq))
    b20.event("GoStop", "whatever", testgen::no_stack)
}
