// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests a G being created from within a syscall.
//
// Specifically, it tests a scenario wherein a C
// thread is calling into Go, creating a goroutine in
// a syscall (in the tracer's model). Because the actual
// m can be reused, it's possible for that m to have never
// had its P (in _Psyscall) stolen if the runtime doesn't
// model the scenario correctly. Make sure we reject such
// traces.

module main

import internal.trace
import internal.trace.internal.testgen
import internal.trace.tracev2
import internal.trace.version

function main() {
    testgen::main(version::GO122, gen)
}

function gen(mutable t: &testgen::Trace) {
    t.expect_failure(".*expected a proc but didn't have one.*")
    let mutable g = t.generation(1)
    let mutable b0 = g.batch((0 as trace::ThreadID), 0)
    b0.event("GoCreateSyscall", (4 as trace::GoID))
    b0.event("ProcStatus", (0 as trace::ProcID), tracev2::PROC_IDLE)
    b0.event("ProcStart", (0 as trace::ProcID), (1 as testgen::Seq))
    b0.event("GoSyscallEndBlocked")
    b0.event("GoStart", (4 as trace::GoID), (1 as testgen::Seq))
    b0.event("GoSyscallBegin", (2 as testgen::Seq), testgen::no_stack)
    b0.event("GoDestroySyscall")
    b0.event("GoCreateSyscall", (4 as trace::GoID))
    b0.event("GoSyscallEnd")
    b0.event("GoSyscallBegin", (3 as testgen::Seq), testgen::no_stack)
    b0.event("GoDestroySyscall")
}
