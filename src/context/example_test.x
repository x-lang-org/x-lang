// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/context/example_test.go
module context_test

import context
import errors
import fmt
import net
import sync
import time

let never_ready = Channel<struct {}>::new()

// This example demonstrates the use of a cancelable context to prevent a
// task leak. By the end of the example function, the task started
// by gen will return without leaking.
export function example_with_cancel() {
    let gen = function(ctx: context::Context) -> Channel<integer> {
        let dst = Channel<integer>::new()
        let mutable n = 1
        concurrently { function() {
            loop {
                wait race {
                    ctx.done().receive() => {
                        return
                    }
                    dst.send(n) => {
                        n += 1
                    }
                }
            }
        }() }
        return dst
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    for n in gen(ctx) {
        fmt::println(n)
        if n == 5 {
            break
        }
    }
}

// This example passes a context with an arbitrary deadline to tell a blocking
// function that it should abandon its work as soon as it gets to it.
export function example_with_deadline() {
    let d = time::now().add(SHORT_DURATION)
    let (ctx, cancel) = context::with_deadline(context::background(), d)
    defer cancel()
    wait race {
        never_ready.receive() => {
            fmt::println("ready")
        }
        ctx.done().receive() => {
            fmt::println(ctx.err())
        }
    }
}

// This example passes a context with a timeout to tell a blocking function that
// it should abandon its work after the timeout elapses.
export function example_with_timeout() {
    let (ctx, cancel) = context::with_timeout(context::background(), SHORT_DURATION)
    defer cancel()
    wait race {
        never_ready.receive() => {
            fmt::println("ready")
        }
        ctx.done().receive() => {
            fmt::println(ctx.err())
        }
    }
}

// This example demonstrates how a value can be passed to the context
// and also how to retrieve it if it exists.
export function example_with_value() {
    type FavContextKey = string
    let f = function(ctx: context::Context, k: FavContextKey) {
        {
            let v = ctx.value(k)
            if v != nil {
                fmt::println("found value:", v)
                return
            }
        }
        fmt::println("key not found:", k)
    }
    let k = "language" as FavContextKey
    let ctx = context::with_value(context::background(), k, "Go")
    f(ctx, k)
    f(ctx, "color" as FavContextKey)
}

// This example uses AfterFunc to define a function which waits on a sync.Cond,
// stopping the wait when a context is canceled.
export function example_after_func_cond() {
    let wait_on_cond = function(ctx: context::Context, mutable cond: &sync::Cond, condition_met: () -> boolean) -> Error {
        let stopf = context::after_func(ctx, function() {
            cond.l.lock()
            defer cond.l.unlock()
            cond.broadcast()
        })
        defer stopf()
        while not condition_met() {
            cond.wait()
            if ctx.err() != nil {
                return ctx.err()
            }
        }
        return nil
    }
    let cond = sync::new_cond(&sync::Mutex {})
    let mutable wg = sync::WaitGroup {}
    for _ in 0..<4 {
        wg.go(function() {
            let (ctx, cancel) = context::with_timeout(context::background(), 1 * time::MILLISECOND)
            defer cancel()
            cond.l.lock()
            defer cond.l.unlock()
            let err = wait_on_cond(ctx, cond, function() -> boolean {
                return false
            })
            fmt::println(err)
        })
    }
    wg.wait()
}

// This example uses AfterFunc to define a function which reads from a net.Conn,
// stopping the read when a context is canceled.
export function example_after_func_connection() {
    let read_from_conn = function(ctx: context::Context, conn: net::Conn, b: [byte]) -> (integer, Error) {
        let mutable n: integer = 0
        let mutable err: Error = nil
        let stopc = Channel<struct {}>::new()
        let stop = context::after_func(ctx, function() {
            conn.set_read_deadline(time::now())
            stopc.close()
        })
        (n, err) = conn.read(b)
        if not stop() {
            stopc.receive()
            conn.set_read_deadline(time::Time {})
            return (n, ctx.err())
        }
        return (n, err)
    }
    let (listener, mutable err) = net::listen("tcp", "localhost:0")
    if err != nil {
        fmt::println(err)
        return
    }
    defer listener.close()
    let mutable conn: net::Conn = nil
    (conn, err) = net::dial(listener.addr().network(), listener.addr().string())
    if err != nil {
        fmt::println(err)
        return
    }
    defer conn.close()
    let (ctx, cancel) = context::with_timeout(context::background(), 1 * time::MILLISECOND)
    defer cancel()
    let b = ([byte])::with_length(1024)
    (_, err) = read_from_conn(ctx, conn, b)
    fmt::println(err)
}

// This example uses AfterFunc to define a function which combines
// the cancellation signals of two Contexts.
export function example_after_func_merge() {
    let merge_cancel = function(mutable ctx: context::Context, cancel_ctx: context::Context) -> (context::Context, context::CancelFunc) {
        let mutable cancel: context::CancelCauseFunc = nil
        (ctx, cancel) = context::with_cancel_cause(ctx)
        let stop = context::after_func(cancel_ctx, function() {
            cancel(context::cause(cancel_ctx))
        })
        return (ctx, function() {
            stop()
            cancel(context::canceled)
        })
    }
    let (ctx1, cancel1) = context::with_cancel_cause(context::background())
    defer cancel1(errors::new("ctx1 canceled"))
    let (ctx2, cancel2) = context::with_cancel_cause(context::background())
    let (merged_ctx, merged_cancel) = merge_cancel(ctx1, ctx2)
    defer merged_cancel()
    cancel2(errors::new("ctx2 canceled"))
    merged_ctx.done().receive()
    fmt::println(context::cause(merged_ctx))
}
