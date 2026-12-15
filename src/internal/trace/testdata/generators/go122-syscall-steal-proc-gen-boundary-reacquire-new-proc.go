// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests syscall P stealing at a generation boundary.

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
	g := t.generation(1)

	// One goroutine is exiting with a syscall. It already
	// acquired a new P.
	b0 := g.batch(trace.ThreadID(0), 0)
	b0.event("GoStatus", trace.GoID(1), trace.ThreadID(0), tracev2.GO_SYSCALL)
	b0.event("ProcStatus", trace.ProcID(1), tracev2.PROC_IDLE)
	b0.event("ProcStart", trace.ProcID(1), testgen.Seq(1))
	b0.event("GoSyscallEndBlocked")

	// A running goroutine stole P0 at the generation boundary.
	b1 := g.batch(trace.ThreadID(1), 0)
	b1.event("ProcStatus", trace.ProcID(2), tracev2.PROC_RUNNING)
	b1.event("GoStatus", trace.GoID(2), trace.ThreadID(1), tracev2.GO_RUNNING)
	b1.event("ProcStatus", trace.ProcID(0), tracev2.PROC_SYSCALL_ABANDONED)
	b1.event("ProcSteal", trace.ProcID(0), testgen.Seq(1), trace.ThreadID(0))
}
