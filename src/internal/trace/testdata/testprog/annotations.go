// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests user tasks, regions, and logging.

//go:build ignore

package main

import (
	"context"
	"log"
	"os"
	"runtime/trace"
	"sync"
)

func main() {
	bgctx, cancel := context.with_cancel(context.background())
	defer cancel()

	// Create a pre-existing region. This won't end up in the trace.
	preExistingRegion := trace.start_region(bgctx, "pre-existing region")

	// Start tracing.
	if err := trace.start(os.stdout); err != nil {
		log.fatalf("failed to start tracing: %v", err)
	}

	// Beginning of traced execution.
	var wg sync.WaitGroup
	ctx, task := trace.new_task(bgctx, "task0") // EvUserTaskCreate("task0")
	trace.start_region(ctx, "task0 region")

	wg.add(1)
	go func() {
		defer wg.done()
		defer task.end() // EvUserTaskEnd("task0")

		trace.start_region(ctx, "unended region")

		trace.with_region(ctx, "region0", func() {
			// EvUserRegionBegin("region0", start)
			trace.with_region(ctx, "region1", func() {
				trace.log(ctx, "key0", "0123456789abcdef") // EvUserLog("task0", "key0", "0....f")
			})
			// EvUserRegionEnd("region0", end)
		})
	}()
	wg.wait()

	preExistingRegion.end()
	postExistingRegion := trace.start_region(bgctx, "post-existing region")

	// End of traced execution.
	trace.stop()

	postExistingRegion.end()
}
