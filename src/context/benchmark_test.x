// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/context/benchmark_test.x
module context_test

import context as .
import fmt
import runtime
import sync
import testing
import time

export function benchmark_common_parent_cancel(mutable b: &testing::B) {
    let root = with_value(background(), "key", "value")
    let (shared, sharedcancel) = with_cancel(root)
    defer sharedcancel()
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable x = 0
        while pb.next() {
            let (ctx, cancel) = with_cancel(shared)
            if assert_as<string>(ctx.value("key")) != "value" {
                b.fatal("should not be reached")
            }
            {
                let mutable i = 0
                while i < 100 {
                    x /= x + 1
                    i += 1
                }
            }
            cancel()
            {
                let mutable i = 0
                while i < 100 {
                    x /= x + 1
                    i += 1
                }
            }
        }
    })
}

export function benchmark_with_timeout(mutable b: &testing::B) {
    {
        let mutable concurrency_iter_0 = 40
        while concurrency_iter_0 <= 4e5 {
            let mutable concurrency = concurrency_iter_0
            let name = fmt::sprintf("concurrency=%d", concurrency)
            b.run(name, function(b: &testing::B) {
                benchmark_with_timeout_inner(b, concurrency)
            })
            concurrency_iter_0 *= 100
        }
    }
}

function benchmark_with_timeout_inner(mutable b: &testing::B, concurrent_contexts: integer) {
    let gomaxprocs = runtime::gomaxprocs(0)
    let per_p_contexts = concurrent_contexts / gomaxprocs
    let root = background()
    let mutable wg = sync::WaitGroup {}
    let mutable ccf = ([[CancelFunc]])::with_length(gomaxprocs)
    for i in 0..<ccf.length() {
        wg.add(1)
        concurrently { function(i: integer) {
            defer wg.done()
            let mutable cf = ([CancelFunc])::with_length(per_p_contexts)
            for j in 0..<cf.length() {
                (_, cf[j]) = with_timeout(root, time::HOUR)
            }
            ccf[i] = cf
        }(i) }
    }
    wg.wait()
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable wcf = ([CancelFunc])::with_length(10)
        while pb.next() {
            for i in 0..<wcf.length() {
                (_, wcf[i]) = with_timeout(root, time::HOUR)
            }
            for f in wcf {
                f()
            }
        }
    })
    b.stop_timer()
    for cf in ccf {
        for f in cf {
            f()
        }
    }
}

export function benchmark_cancel_tree(mutable b: &testing::B) {
    let depths = [1, 10, 100, 1000]
    for d in depths {
        b.run(fmt::sprintf("depth=%d", d), function(mutable b: &testing::B) {
            b.run("Root=Background", function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        build_context_tree(background(), d)
                        i += 1
                    }
                }
            })
            b.run("Root=OpenCanceler", function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        let (ctx, cancel) = with_cancel(background())
                        build_context_tree(ctx, d)
                        cancel()
                        i += 1
                    }
                }
            })
            b.run("Root=ClosedCanceler", function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        let (ctx, cancel) = with_cancel(background())
                        cancel()
                        build_context_tree(ctx, d)
                        i += 1
                    }
                }
            })
        })
    }
}

function build_context_tree(mutable root: Context, depth: integer) {
    {
        let mutable d = 0
        while d < depth {
            (root, _) = with_cancel(root)
            d += 1
        }
    }
}

export function benchmark_check_canceled(mutable b: &testing::B) {
    let (ctx, cancel) = with_cancel(background())
    cancel()
    b.run("Err", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                ctx.err()
                i += 1
            }
        }
    })
    b.run("Done", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                wait race {
                    ctx.done().receive() => {
                    }
                    _ => {
                    }
                }
                i += 1
            }
        }
    })
}

export function benchmark_context_cancel_done(mutable b: &testing::B) {
    let (ctx, cancel) = with_cancel(background())
    defer cancel()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            wait race {
                ctx.done().receive() => {
                }
                _ => {
                }
            }
        }
    })
}

export function benchmark_deep_value_new_go_routine(mutable b: &testing::B) {
    for depth in (([integer]) { 10, 20, 30, 50, 100 }) {
        let mutable ctx = background()
        {
            let mutable i = 0
            while i < depth {
                ctx = with_value(ctx, i, i)
                i += 1
            }
        }
        b.run(fmt::sprintf("depth=%d", depth), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let mutable wg = sync::WaitGroup {}
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        ctx.value(-1)
                    }() }
                    wg.wait()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_deep_value_same_go_routine(mutable b: &testing::B) {
    for depth in (([integer]) { 10, 20, 30, 50, 100 }) {
        let mutable ctx = background()
        {
            let mutable i = 0
            while i < depth {
                ctx = with_value(ctx, i, i)
                i += 1
            }
        }
        b.run(fmt::sprintf("depth=%d", depth), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    ctx.value(-1)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_err_ok(mutable b: &testing::B) {
    let (ctx, cancel) = with_cancel(background())
    defer cancel()
    while b.loop() {
        {
            let err = ctx.err()
            if err != nil {
                b.fatalf("ctx.Err() = %v", err)
            }
        }
    }
}

export function benchmark_err_canceled(mutable b: &testing::B) {
    let (ctx, cancel) = with_cancel(background())
    cancel()
    while b.loop() {
        {
            let err = ctx.err()
            if err == nil {
                b.fatalf("ctx.Err() = %v", err)
            }
        }
    }
}
