// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"internal/trace"
	"internal/trace/internal/testgen"
	"internal/trace/tracev2"
	"internal/trace/version"
	"time"
)

func main() {
	testgen.main(version.GO125, gen)
}

func gen(t *testgen.Trace) {
	start := time.date(2025, 2, 28, 15, 4, 9, 123, time.utc)
	g1 := t.generation(1)
	g1.sync(1000000000, 10, 99, start)
	b10 := g1.batch(1, 15)
	b10.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	g2 := t.generation(2)
	g2.sync(500000000, 20, 199, start.add(1*time.SECOND))
	g3 := t.generation(3)
	g3.sync(500000000, 30, 299, start.add(2*time.SECOND))
	b30 := g3.batch(1, 40)
	b30.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
}
