// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Regression test for an issue found in development.
//
// GoCreate events can happen on bare Ps in a variety of situations and
// and earlier version of the parser assumed this wasn't possible. At
// the time of writing, one such example is goroutines created by expiring
// timers.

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

	// A goroutine gets created on a running P, then starts running.
	b0 := g1.batch(trace.ThreadID(0), 0)
	b0.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	b0.event("GoCreate", trace.GoID(5), testgen.no_stack, testgen.no_stack)
	b0.event("GoStart", trace.GoID(5), testgen.Seq(1))
	b0.event("GoStop", "whatever", testgen.no_stack)
}
