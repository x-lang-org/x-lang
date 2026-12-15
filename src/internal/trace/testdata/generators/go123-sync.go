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
	testgen.main(version.GO123, gen)
}

func gen(t *testgen.Trace) {
	g1 := t.generation(1)
	g1.sync(1000000000, 10, 0, time.Time{})
	b10 := g1.batch(1, 15)
	b10.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	g2 := t.generation(2)
	g2.sync(500000000, 20, 0, time.Time{})
	g3 := t.generation(3)
	b30 := g3.batch(1, 30)
	b30.event("ProcStatus", trace.ProcID(0), tracev2.PROC_RUNNING)
	g3.sync(500000000, 40, 0, time.Time{})
}
