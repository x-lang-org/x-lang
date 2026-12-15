// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests user tasks, regions, and logging.

//x:build ignore

module main

import context
import log
import os
import runtime.trace
import sync

function main() {
    let (mutable bgctx, mutable cancel) = context::with_cancel(context::background())
    defer cancel()
    let mutable pre_existing_region = trace::start_region(bgctx, "pre-existing region")
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let (mutable ctx, mutable task) = trace::new_task(bgctx, "task0")
    trace::start_region(ctx, "task0 region")
    wg.add(1)
    concurrently { function() {
            defer wg.done()
            defer task.end()
            trace::start_region(ctx, "unended region")
            trace::with_region(ctx, "region0", function() {
                trace::with_region(ctx, "region1", function() {
                    trace::log(ctx, "key0", "0123456789abcdef")
                })
            })
        }() }
    wg.wait()
    pre_existing_region.end()
    let mutable post_existing_region = trace::start_region(bgctx, "post-existing region")
    trace::stop()
    post_existing_region.end()
}
