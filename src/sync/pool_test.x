// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Pool is no-op under race detector, so all these tests do not work.
//
//go:build !race

// Translated from go1.27.5 src/sync/pool_test.go
module sync_test

import runtime
import runtime.debug
import slices
import sync as .
import sync.atomic
import testing
import time
import unsafe as _

//go:linkname test_pool sync.TestPool
export function test_pool(mutable t: &testing::T) {
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    let mutable p: Pool = sync::Pool {}
    if p.get() != nil {
        t.fatal("expected empty")
    }
    runtime_proc_pin()
    p.put("a")
    p.put("b")
    {
        let g = p.get()
        if g != "a" {
            t.fatalf("got %#v; want a", g)
        }
    }
    {
        let g = p.get()
        if g != "b" {
            t.fatalf("got %#v; want b", g)
        }
    }
    {
        let g = p.get()
        if g != nil {
            t.fatalf("got %#v; want nil", g)
        }
    }
    runtime_proc_unpin()
    {
        let mutable i = 0
        while i < 100 {
            p.put("c")
            i += 1
        }
    }
    runtime::gc()
    {
        let g = p.get()
        if g != "c" {
            t.fatalf("got %#v; want c after GC", g)
        }
    }
    runtime::gc()
    {
        let g = p.get()
        if g != nil {
            t.fatalf("got %#v; want nil after second GC", g)
        }
    }
}

//go:linkname test_pool_new sync.TestPoolNew
export function test_pool_new(mutable t: &testing::T) {
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    let mutable i = 0
    let mutable p = Pool { new: function() -> any {
        i += 1
        return i
    } }
    {
        let v = p.get()
        if v != 1 {
            t.fatalf("got %v; want 1", v)
        }
    }
    {
        let v = p.get()
        if v != 2 {
            t.fatalf("got %v; want 2", v)
        }
    }
    runtime_proc_pin()
    p.put(42)
    {
        let v = p.get()
        if v != 42 {
            t.fatalf("got %v; want 42", v)
        }
    }
    runtime_proc_unpin()
    {
        let v = p.get()
        if v != 3 {
            t.fatalf("got %v; want 3", v)
        }
    }
}

//go:linkname test_pool_gc sync.TestPoolGC
// Test that Pool does not hold pointers to previously cached resources.
export function test_pool_gc(t: &testing::T) {
    test_pool_inner(t, true)
}

//go:linkname test_pool_release sync.TestPoolRelease
// Test that Pool releases resources on GC.
export function test_pool_release(t: &testing::T) {
    test_pool_inner(t, false)
}

//go:linkname test_pool_inner sync.testPool
function test_pool_inner(mutable t: &testing::T, drain: boolean) {
    if drain {
        defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    }
    let mutable p: Pool = sync::Pool {}
    const N = 100
    {
        let mutable try = 0
        while try < 3 {
            if try == 1 and testing::short() {
                break
            }
            let mutable cln: uint32 = 0
            let mutable cln1: uint32 = 0
            {
                let mutable i = 0
                while i < N {
                    let v = &string::zero()
                    runtime::add_cleanup(v, function(f: &uint32) {
                        atomic::add_uint32(f, 1)
                    }, &cln)
                    p.put(v)
                    i += 1
                }
            }
            if drain {
                {
                    let mutable i = 0
                    while i < N {
                        p.get()
                        i += 1
                    }
                }
            } else {
                runtime::gc()
            }
            runtime::gc()
            runtime_block_until_empty_cleanup_queue((5 * time::SECOND) as int64)
            {
                cln1 = atomic::load_uint32(&cln)
                if cln1 < N - 1 {
                    t.fatalf("only %v out of %v resources are cleaned up on try %v", cln1, N, try)
                }
            }
            try += 1
        }
    }
}

//go:linkname test_pool_stress sync.TestPoolStress
export function test_pool_stress(mutable t: &testing::T) {
    const P = 10
    let mutable n = 1e6 as integer
    if testing::short() {
        n /= 100
    }
    let mutable p: Pool = sync::Pool {}
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < P {
            concurrently { function() {
                let mutable v: any = 0
                {
                    let mutable j = 0
                    while j < n {
                        if v == nil {
                            v = 0
                        }
                        p.put(v)
                        v = p.get()
                        if v != nil and assert_as<integer>(v) != 0 {
                            t.errorf("expect 0, got %v", v)
                            break
                        }
                        j += 1
                    }
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < P {
            done.receive()
            i += 1
        }
    }
}

//go:linkname test_pool_dequeue sync.TestPoolDequeue
export function test_pool_dequeue(t: &testing::T) {
    test_pool_dequeue_inner(t, new_pool_dequeue(16))
}

//go:linkname test_pool_chain sync.TestPoolChain
export function test_pool_chain(t: &testing::T) {
    test_pool_dequeue_inner(t, new_pool_chain())
}

//go:linkname test_pool_dequeue_inner sync.testPoolDequeue
function test_pool_dequeue_inner(mutable t: &testing::T, d: PoolDequeue) {
    const P = 10
    let mutable n: integer = 2e6
    if testing::short() {
        n = 1e3
    }
    let mutable have = ([int32])::with_length(n)
    let mutable stop: int32 = 0
    let mutable wg: WaitGroup = sync::WaitGroup {}
    let record = function(val: integer) {
        atomic::add_int32(&have[val], 1)
        if val == n - 1 {
            atomic::store_int32(&stop, 1)
        }
    }
    {
        let mutable i = 1
        while i < P {
            wg.add(1)
            concurrently { function() {
                let mutable fail = 0
                while atomic::load_int32(&stop) == 0 {
                    let (val, ok) = d.pop_tail()
                    if ok {
                        fail = 0
                        record(assert_as<integer>(val))
                    } else {
                        {
                            fail += 1
                            if fail % 100 == 0 {
                                runtime::gosched()
                            }
                        }
                    }
                }
                wg.done()
            }() }
            i += 1
        }
    }
    let mutable n_pop_head = 0
    wg.add(1)
    concurrently { function() {
        {
            let mutable j = 0
            while j < n {
                while not d.push_head(j) {
                    runtime::gosched()
                }
                if j % 10 == 0 {
                    let (val, ok) = d.pop_head()
                    if ok {
                        n_pop_head += 1
                        record(assert_as<integer>(val))
                    }
                }
                j += 1
            }
        }
        wg.done()
    }() }
    wg.wait()
    for (i, count) in have {
        if count != 1 {
            t.errorf("expected have[%d] = 1, got %d", i, count)
        }
    }
    if not testing::short() and n_pop_head == 0 {
        t.errorf("popHead never succeeded")
    }
}

//go:linkname test_nil_pool sync.TestNilPool
export function test_nil_pool(mutable t: &testing::T) {
    let catch = function() {
        if recover() == nil {
            t.error("expected panic")
        }
    }
    let mutable p: &Pool = nil
    t.run("Get", function(mutable t: &testing::T) {
        defer catch()
        if p.get() != nil {
            t.error("expected empty")
        }
        t.error("should have panicked already")
    })
    t.run("Put", function(mutable t: &testing::T) {
        defer catch()
        p.put("a")
        t.error("should have panicked already")
    })
}

//go:linkname benchmark_pool sync.BenchmarkPool
export function benchmark_pool(mutable b: &testing::B) {
    let mutable p: Pool = sync::Pool {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            p.put(1)
            p.get()
        }
    })
}

//go:linkname benchmark_pool_overflow sync.BenchmarkPoolOverflow
export function benchmark_pool_overflow(mutable b: &testing::B) {
    let mutable p: Pool = sync::Pool {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let mutable b = 0
                while b < 100 {
                    p.put(1)
                    b += 1
                }
            }
            {
                let mutable b = 0
                while b < 100 {
                    p.get()
                    b += 1
                }
            }
        }
    })
}

//go:linkname benchmark_pool_starvation sync.BenchmarkPoolStarvation
// Simulate object starvation in order to force Ps to steal objects
// from other Ps.
export function benchmark_pool_starvation(mutable b: &testing::B) {
    let mutable p: Pool = sync::Pool {}
    let count = 100
    let count_starved = count - (((count as float32) * 0.33) as integer)
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            {
                let mutable b = 0
                while b < count_starved {
                    p.put(1)
                    b += 1
                }
            }
            {
                let mutable b = 0
                while b < count {
                    p.get()
                    b += 1
                }
            }
        }
    })
}

//go:linkname global_sink sync.globalSink
let mutable global_sink: any

//go:linkname benchmark_pool_stw sync.BenchmarkPoolSTW
export function benchmark_pool_stw(mutable b: &testing::B) {
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    let mutable mstats = runtime::MemStats {}
    let mutable pauses: [uint64] = nil
    let mutable p: Pool = sync::Pool {}
    {
        let mutable i = 0
        while i < b.n {
            // Put a large number of items into a pool.
            const N = 100000
            let item: any = 42
            {
                let mutable i = 0
                while i < N {
                    p.put(item)
                    i += 1
                }
            }
            runtime::gc()
            runtime::read_mem_stats(&mstats)
            pauses = pauses.appending(mstats.pause_ns[(mstats.num_gc + 255) % 256])
            i += 1
        }
    }
    slices::sort(pauses)
    let mutable total: uint64 = 0
    for ns in pauses {
        total += ns
    }
    b.report_metric((total as float) / (b.n as float), "ns/op")
    b.report_metric(pauses[pauses.length() * 95 / 100] as float, "p95-ns/STW")
    b.report_metric(pauses[pauses.length() * 50 / 100] as float, "p50-ns/STW")
}

//go:linkname benchmark_pool_expensive_new sync.BenchmarkPoolExpensiveNew
export function benchmark_pool_expensive_new(mutable b: &testing::B) {
    global_sink = ([byte])::with_length(8 << 20)
    defer function() {
        global_sink = nil
    }()
    let mutable p: Pool = sync::Pool {}
    let mutable n_new: uint64 = 0
    p.new = function() -> any {
        atomic::add_uint64(&n_new, 1)
        time::sleep(time::MILLISECOND)
        return 42
    }
    let mutable mstats1 = runtime::MemStats {}
    let mutable mstats2 = runtime::MemStats {}
    runtime::read_mem_stats(&mstats1)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable items = ([any])::with_length(100)
        let mutable sink: [byte] = nil
        while pb.next() {
            for i in 0..<items.length() {
                items[i] = p.get()
                sink = ([byte])::with_length(32 << 10)
            }
            for (i, v) in items {
                p.put(v)
                items[i] = nil
            }
        }
        _ = sink
    })
    runtime::read_mem_stats(&mstats2)
    b.report_metric(((mstats2.num_gc - mstats1.num_gc) as float) / (b.n as float), "GCs/op")
    b.report_metric((n_new as float) / (b.n as float), "New/op")
}
