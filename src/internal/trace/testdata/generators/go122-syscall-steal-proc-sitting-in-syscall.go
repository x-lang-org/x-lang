// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests syscall P stealing from a goroutine and thread
// that have been in a syscall the entire generation.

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

	// Steal proc from a goroutine that's been blocked
	// in a syscall the entire generation.
	b0 := g.batch(trace.ThreadID(0), 0)
	b0.event("ProcStatus", trace.ProcID(0), tracev2.PROC_SYSCALL_ABANDONED)
	b0.event("ProcSteal", trace.ProcID(0), testgen.Seq(1), trace.ThreadID(1))

	// Status event for a goroutine blocked in a syscall for the entire generation.
	bz := g.batch(trace.NO_THREAD, 0)
	bz.event("GoStatus", trace.GoID(1), trace.ThreadID(1), tracev2.GO_SYSCALL)
}
