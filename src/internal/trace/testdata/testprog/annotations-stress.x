// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests user tasks, regions, and logging.

//x:build ignore

module main

import context
import fmt
import log
import os
import runtime.trace
import time

function main() {
    let mutable base_ctx = context::background()
    let (mutable ctx0, mutable t0) = trace::new_task(base_ctx, "parent")
    let (mutable ctx1, mutable t1) = trace::new_task(ctx0, "type1")
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    t1.end()
    let (mutable ctx2, mutable t2) = trace::new_task(ctx0, "type2")
    let (mutable ctx3, mutable t3) = trace::new_task(base_ctx, "type3")
    {
        let mutable i = 0
        while i < 2 {
            do(base_ctx, 4)
            do(ctx0, 2)
            do(ctx1, 3)
            do(ctx2, 6)
            do(ctx3, 5)
            i += 1
        }
    }
    t3.end()
    trace::stop()
    t2.end()
    t0.end()
}

function do(mutable ctx: context::Context, mutable k: integer) {
    trace::log(ctx, "log", "before do")
    let mutable t: &trace::Task = nil
    (ctx, t) = trace::new_task(ctx, "do")
    defer t.end()
    trace::log(ctx, "log2", "do")
    trace::with_region(ctx, "fanout", function() {
        {
            let mutable i = 0
            while i < k {
                concurrently { function(mutable i_1: integer) {
                        trace::with_region(ctx, fmt::sprintf("region%d", i_1), function() {
                            trace::logf(ctx, "log", "fanout region%d", i_1)
                            if i_1 == 2 {
                                do(ctx, 0)
                                return
                            }
                        })
                    }(i) }
                i += 1
            }
        }
    })
    time::sleep(10 * time::MILLISECOND)
}
