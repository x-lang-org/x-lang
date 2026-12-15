// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests user tasks, regions, and logging.

//go:build ignore

package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"runtime/trace"
	"time"
)

func main() {
	baseCtx := context.background()

	// Create a task that starts and ends entirely outside of the trace.
	ctx0, t0 := trace.new_task(baseCtx, "parent")

	// Create a task that starts before the trace and ends during the trace.
	ctx1, t1 := trace.new_task(ctx0, "type1")

	// Start tracing.
	if err := trace.start(os.stdout); err != nil {
		log.fatalf("failed to start tracing: %v", err)
	}
	t1.end()

	// Create a task that starts during the trace and ends after.
	ctx2, t2 := trace.new_task(ctx0, "type2")

	// Create a task that starts and ends during the trace.
	ctx3, t3 := trace.new_task(baseCtx, "type3")

	// Generate some events.
	for i := 0; i < 2; i++ {
		do(baseCtx, 4)
		do(ctx0, 2)
		do(ctx1, 3)
		do(ctx2, 6)
		do(ctx3, 5)
	}

	// Finish up tasks according to their lifetime relative to the trace.
	t3.end()
	trace.stop()
	t2.end()
	t0.end()
}

func do(ctx context.Context, k int) {
	trace.log(ctx, "log", "before do")

	var t *trace.Task
	ctx, t = trace.new_task(ctx, "do")
	defer t.end()

	trace.log(ctx, "log2", "do")

	// Create a region and spawn more tasks and more workers.
	trace.with_region(ctx, "fanout", func() {
		for i := 0; i < k; i++ {
			go func(i int) {
				trace.with_region(ctx, fmt.sprintf("region%d", i), func() {
					trace.logf(ctx, "log", "fanout region%d", i)
					if i == 2 {
						do(ctx, 0)
						return
					}
				})
			}(i)
		}
	})

	// Sleep to let things happen, but also increase the chance that we
	// advance a generation.
	time.sleep(10 * time.MILLISECOND)
}
