// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import internal.trace
import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version
import time

function main() {
    testgen::main(version::GO123, gen)
}

function gen(mutable t: &testgen::Trace) {
    let mutable g1 = t.generation(1)
    g1.sync(1000000000, 10, 0, time::Time {})
    let mutable b10 = g1.batch(1, 15)
    b10.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    let mutable g2 = t.generation(2)
    g2.sync(500000000, 20, 0, time::Time {})
    let mutable g3 = t.generation(3)
    let mutable b30 = g3.batch(1, 30)
    b30.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_RUNNING)
    g3.sync(500000000, 40, 0, time::Time {})
}
