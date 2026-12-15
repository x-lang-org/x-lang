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
	g1 := t.generation(1)

	// A running goroutine blocks.
	b10 := g1.batch(trace.ThreadID(0), 0)
	b10.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	b10.event("GoStatus", trace.GoID(1), trace.ThreadID(0), tracev2.GO_RUNNING)
	b10.event("GoStop", "whatever", testgen.no_stack)

	// The running goroutine gets unblocked.
	b11 := g1.batch(trace.ThreadID(1), 0)
	b11.event("ProcStatus", trace.ProcID(1), tracev2.PROC_RUNNING)
	b11.event("GoStart", trace.GoID(1), testgen.Seq(1))
	b11.event("GoStop", "whatever", testgen.no_stack)

	g2 := t.generation(2)

	// Start running the goroutine, but later.
	b21 := g2.batch(trace.ThreadID(1), 3)
	b21.event("ProcStatus", trace.ProcID(1), tracev2.PROC_RUNNING)
	b21.event("GoStart", trace.GoID(1), testgen.Seq(2))

	// The goroutine starts running, then stops, then starts again.
	b20 := g2.batch(trace.ThreadID(0), 5)
	b20.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	b20.event("GoStatus", trace.GoID(1), trace.ThreadID(0), tracev2.GO_RUNNABLE)
	b20.event("GoStart", trace.GoID(1), testgen.Seq(1))
	b20.event("GoStop", "whatever", testgen.no_stack)
}
