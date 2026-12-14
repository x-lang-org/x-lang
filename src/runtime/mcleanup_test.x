// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mcleanup_test.go
module runtime_test

import internal.runtime.atomic
import runtime
import sync
import testing
import time
import unsafe

//go:linkname test_cleanup runtime.TestCleanup
export function test_cleanup(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(1)
    let done = Channel<boolean>::new(1)
    let want = 97531
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            if x != want {
                t.errorf("cleanup %d, want %d", x, want)
            }
            ch.send(true)
        }
        runtime::add_cleanup(v, cleanup, 97531)
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
}

//go:linkname test_cleanup_multiple runtime.TestCleanupMultiple
export function test_cleanup_multiple(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(3)
    let done = Channel<boolean>::new(1)
    let want = 97531
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            if x != want {
                t.errorf("cleanup %d, want %d", x, want)
            }
            ch.send(true)
        }
        runtime::add_cleanup(v, cleanup, 97531)
        runtime::add_cleanup(v, cleanup, 97531)
        runtime::add_cleanup(v, cleanup, 97531)
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
    ch.receive()
    ch.receive()
}

//go:linkname test_cleanup_zero_sized_struct runtime.TestCleanupZeroSizedStruct
export function test_cleanup_zero_sized_struct(t: &testing::T) {
    struct Z {}
    let z = &Z {}
    runtime::add_cleanup(z, function(s: string) {
    }, "foo")
}

//go:linkname test_cleanup_after_finalizer runtime.TestCleanupAfterFinalizer
export function test_cleanup_after_finalizer(mutable t: &testing::T) {
    let ch = Channel<integer>::new(2)
    let done = Channel<boolean>::new(1)
    let want = 97531
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let finalizer = function(x: &integer) {
            ch.send(1)
        }
        let cleanup = function(x: integer) {
            if x != want {
                t.errorf("cleanup %d, want %d", x, want)
            }
            ch.send(2)
        }
        runtime::add_cleanup(v, cleanup, 97531)
        runtime::set_finalizer(v, finalizer)
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    let mutable result: integer = 0
    result = ch.receive()
    if result != 1 {
        t.errorf("result %d, want 1", result)
    }
    runtime::gc()
    result = ch.receive()
    if result != 2 {
        t.errorf("result %d, want 2", result)
    }
}

//go:linkname test_cleanup_interior_pointer runtime.TestCleanupInteriorPointer
export function test_cleanup_interior_pointer(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(3)
    let done = Channel<boolean>::new(1)
    let want = 97531
    concurrently { function() {
        // Allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            p: unsafe::Pointer,
            i: integer,
            a: integer,
            b: integer,
            c: integer,
        }
        let mutable ts = &T {}
        ts.a = 97531
        ts.b = 97531
        ts.c = 97531
        let cleanup = function(x: integer) {
            if x != want {
                t.errorf("cleanup %d, want %d", x, want)
            }
            ch.send(true)
        }
        runtime::add_cleanup(&ts.a, cleanup, 97531)
        runtime::add_cleanup(&ts.b, cleanup, 97531)
        runtime::add_cleanup(&ts.c, cleanup, 97531)
        ts = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
    ch.receive()
    ch.receive()
}

//go:linkname test_cleanup_stop runtime.TestCleanupStop
export function test_cleanup_stop(mutable t: &testing::T) {
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            t.error("cleanup called, want no cleanup called")
        }
        let c = runtime::add_cleanup(v, cleanup, 97531)
        c.stop()
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
}

//go:linkname test_cleanup_stop_multiple runtime.TestCleanupStopMultiple
export function test_cleanup_stop_multiple(mutable t: &testing::T) {
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            t.error("cleanup called, want no cleanup called")
        }
        let c = runtime::add_cleanup(v, cleanup, 97531)
        c.stop()
        c.stop()
        c.stop()
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
}

//go:linkname test_cleanup_stopinterleaved_multiple runtime.TestCleanupStopinterleavedMultiple
export function test_cleanup_stopinterleaved_multiple(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(3)
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        // allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            if x != 1 {
                t.error("cleanup called, want no cleanup called")
            }
            ch.send(true)
        }
        runtime::add_cleanup(v, cleanup, 1)
        runtime::add_cleanup(v, cleanup, 2).stop()
        runtime::add_cleanup(v, cleanup, 1)
        runtime::add_cleanup(v, cleanup, 2).stop()
        runtime::add_cleanup(v, cleanup, 1)
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
    ch.receive()
    ch.receive()
}

//go:linkname test_cleanup_stop_after_cleanup_runs runtime.TestCleanupStopAfterCleanupRuns
export function test_cleanup_stop_after_cleanup_runs(t: &testing::T) {
    let ch = Channel<boolean>::new(1)
    let done = Channel<boolean>::new(1)
    let mutable stop: () -> unit = nil
    concurrently { function() {
        // Allocate struct with pointer to avoid hitting tinyalloc.
        // Otherwise we can't be sure when the allocation will
        // be freed.
        struct T {
            v: integer,
            p: unsafe::Pointer,
        }
        let mutable v = &(&T {}).v
        *v = 97531
        let cleanup = function(x: integer) {
            ch.send(true)
        }
        let cl = runtime::add_cleanup(v, cleanup, 97531)
        v = nil
        stop = cl.stop
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
    stop()
}

//go:linkname test_cleanup_pointer_equals_arg runtime.TestCleanupPointerEqualsArg
export function test_cleanup_pointer_equals_arg(mutable t: &testing::T) {
    defer function() {
        let want = "runtime.AddCleanup: ptr is equal to arg, cleanup will never run"
        {
            let r = recover()
            if r == nil {
                t.error("want panic, test did not panic")
            } else if r == want {
            } else {
                t.errorf("wrong panic: want=%q, got=%q", want, r)
            }
        }
    }()
    // allocate struct with pointer to avoid hitting tinyalloc.
    // Otherwise we can't be sure when the allocation will
    // be freed.
    struct T {
        v: integer,
        p: unsafe::Pointer,
    }
    let mutable v = &(&T {}).v
    *v = 97531
    runtime::add_cleanup(v, function(x: &integer) {
    }, v)
    v = nil
    runtime::gc()
}

//go:linkname test_cleanup_lost runtime.TestCleanupLost
// Checks to make sure cleanups aren't lost when there are a lot of them.
export function test_cleanup_lost(mutable t: &testing::T) {
    struct T {
        v: integer,
        p: unsafe::Pointer,
    }
    let mutable cleanups = 10_000
    if testing::short() {
        cleanups = 100
    }
    let n = runtime::gomaxprocs(-1)
    let want = n * cleanups
    let mutable got = atomic::Uint64 {}
    let mutable wg = sync::WaitGroup {}
    for i in 0..<n {
        wg.add(1)
        concurrently { function(i: integer) {
            defer wg.done()
            for _ in 0..<cleanups {
                let mutable v = &(&T {}).v
                *v = 97531
                runtime::add_cleanup(v, function(_: integer) {
                    got.add(1)
                }, 97531)
            }
        }(i) }
    }
    wg.wait()
    runtime::gc()
    let timeout = 10 * time::SECOND
    let empty = runtime::block_until_empty_cleanup_queue(timeout as int64)
    if not empty {
        t.errorf("failed to drain cleanup queue within %s", timeout)
    }
    {
        let got = got.load() as integer
        if got != want {
            t.errorf("%d cleanups executed, expected %d", got, want)
        }
    }
}

//go:linkname test_cleanup_unreachable_pointer runtime.TestCleanupUnreachablePointer
export function test_cleanup_unreachable_pointer(mutable t: &testing::T) {
    defer function() {
        if recover() == nil {
            t.error("AddCleanup failed to detect self-pointer")
        }
    }()
    struct T {
        p: &byte,
        f: integer,
    }
    let mutable v = &T {}
    runtime::add_cleanup(v, function(_: &integer) {
        t.error("cleanup ran unexpectedly")
    }, &v.f)
}

//go:linkname test_cleanup_unreachable_closure runtime.TestCleanupUnreachableClosure
export function test_cleanup_unreachable_closure(mutable t: &testing::T) {
    defer function() {
        if recover() == nil {
            t.error("AddCleanup failed to detect closure pointer")
        }
    }()
    struct T {
        p: &byte,
        f: integer,
    }
    let v = &T {}
    runtime::add_cleanup(v, function(_: integer) {
        t.log(v.f)
        t.error("cleanup ran unexpectedly")
    }, 0)
}

//go:linkname benchmark_add_cleanup_and_stop runtime.BenchmarkAddCleanupAndStop
// benchmark_add_cleanup_and_stop benchmarks adding and removing a cleanup
// from the same allocation.
// At face value, this benchmark is unrealistic, since no program would
// do this in practice. However, adding cleanups to new allocations in a
// loop is also unrealistic. It adds additional unused allocations,
// exercises uncommon performance pitfalls in AddCleanup (traversing the
// specials list, which should just be its own benchmark), and executing
// cleanups at a frequency that is unlikely to appear in real programs.
// This benchmark is still useful however, since we can get a low-noise
// measurement of the cost of AddCleanup and Stop all in one without the
// above pitfalls: we can measure the pure overhead. We can then separate
// out the cost of each in CPU profiles if we so choose (they're not so
// inexpensive as to make this infeasible).
export function benchmark_add_cleanup_and_stop(mutable b: &testing::B) {
    b.report_allocs()
    struct T {
        v: integer,
        p: unsafe::Pointer,
    }
    let x = &T {}
    while b.loop() {
        runtime::add_cleanup(x, function(_: integer) {
        }, 14).stop()
    }
}
