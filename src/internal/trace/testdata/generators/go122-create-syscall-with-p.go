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

package main

import (
	"internal/trace"
	"internal/trace/internal/testgen"
	"internal/trace/tracev2"
	"internal/trace/version"
)

func main() {
	testgen.main(version.GO122, gen)
}

func gen(t *testgen.Trace) {
	t.expect_failure(".*expected a proc but didn't have one.*")

	g := t.generation(1)

	// A C thread calls into Go and acquires a P. It returns
	// back to C, destroying the G. It then comes back to Go
	// on the same thread and again returns to C.
	//
	// Note: on pthread platforms this can't happen on the
	// same thread because the m is stashed in TLS between
	// calls into Go, until the thread dies. This is still
	// possible on other platforms, however.
	b0 := g.batch(trace.ThreadID(0), 0)
	b0.event("GoCreateSyscall", trace.GoID(4))
	b0.event("ProcStatus", trace.ProcID(0), tracev2.PROC_IDLE)
	b0.event("ProcStart", trace.ProcID(0), testgen.Seq(1))
	b0.event("GoSyscallEndBlocked")
	b0.event("GoStart", trace.GoID(4), testgen.Seq(1))
	b0.event("GoSyscallBegin", testgen.Seq(2), testgen.no_stack)
	b0.event("GoDestroySyscall")
	b0.event("GoCreateSyscall", trace.GoID(4))
	b0.event("GoSyscallEnd")
	b0.event("GoSyscallBegin", testgen.Seq(3), testgen.no_stack)
	b0.event("GoDestroySyscall")
}
