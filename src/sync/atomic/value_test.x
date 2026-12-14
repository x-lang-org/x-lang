// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/atomic/value_test.go
module atomic_test

import math.rand
import runtime
import strconv
import sync
import sync.atomic
import sync.atomic as .
import testing
import unsafe as _

//go:linkname test_value sync/atomic.TestValue
export function test_value(mutable t: &testing::T) {
    let mutable v: Value = atomic::Value {}
    if v.load() != nil {
        t.fatal("initial Value is not nil")
    }
    v.store(42)
    let mutable x = v.load()
    {
        let (xx, ok) = try_as<integer>(x)
        if not ok or xx != 42 {
            t.fatalf("wrong value: got %+v, want 42", x)
        }
    }
    v.store(84)
    x = v.load()
    {
        let (xx, ok) = try_as<integer>(x)
        if not ok or xx != 84 {
            t.fatalf("wrong value: got %+v, want 84", x)
        }
    }
}

//go:linkname test_value_large sync/atomic.TestValueLarge
export function test_value_large(mutable t: &testing::T) {
    let mutable v: Value = atomic::Value {}
    v.store("foo")
    let mutable x = v.load()
    {
        let (xx, ok) = try_as<string>(x)
        if not ok or xx != "foo" {
            t.fatalf("wrong value: got %+v, want foo", x)
        }
    }
    v.store("barbaz")
    x = v.load()
    {
        let (xx, ok) = try_as<string>(x)
        if not ok or xx != "barbaz" {
            t.fatalf("wrong value: got %+v, want barbaz", x)
        }
    }
}

//go:linkname test_value_panic sync/atomic.TestValuePanic
export function test_value_panic(mutable t: &testing::T) {
    const NIL_ERR = "sync/atomic: store of nil value into Value"
    const BAD_ERR = "sync/atomic: store of inconsistently typed value into Value"
    let mutable v: Value = atomic::Value {}
    function() {
        defer function() {
            let err = recover()
            if err != NIL_ERR {
                t.fatalf("inconsistent store panic: got '%v', want '%v'", err, NIL_ERR)
            }
        }()
        v.store(nil)
    }()
    v.store(42)
    function() {
        defer function() {
            let err = recover()
            if err != BAD_ERR {
                t.fatalf("inconsistent store panic: got '%v', want '%v'", err, BAD_ERR)
            }
        }()
        v.store("foo")
    }()
    function() {
        defer function() {
            let err = recover()
            if err != NIL_ERR {
                t.fatalf("inconsistent store panic: got '%v', want '%v'", err, NIL_ERR)
            }
        }()
        v.store(nil)
    }()
}

//go:linkname test_value_concurrent sync/atomic.TestValueConcurrent
export function test_value_concurrent(mutable t: &testing::T) {
    let tests: [[any]] = [[0 as uint16, ~(0 as uint16), (1 + (2 << 8)) as uint16, (3 + (4 << 8)) as uint16], [0 as uint32, ~(0 as uint32), (1 + (2 << 16)) as uint32, (3 + (4 << 16)) as uint32], [0 as uint64, ~(0 as uint64), (1 + (2 << 32)) as uint64, (3 + (4 << 32)) as uint64], [complex(0, 0), complex(1, 2), complex(3, 4), complex(5, 6)]]
    let mutable p = 4 * runtime::gomaxprocs(0)
    let mutable n = 1e5 as integer
    if testing::short() {
        p /= 2
        n = 1e3
    }
    for test in tests {
        let mutable v: Value = atomic::Value {}
        let done = Channel<boolean>::new(p)
        {
            let mutable i = 0
            while i < p {
                concurrently { function() {
                    let mutable r = rand::new(rand::new_source(rand::int63()))
                    let mutable expected = true
                    label 'loop:
                    let mutable j = 0
                    while j < n {
                        let mutable x = test[r.intn(test.length())]
                        v.store(x)
                        x = v.load()
                        for x1 in test {
                            if x == x1 {
                                j += 1
                                continue 'loop
                            }
                        }
                        t.logf("loaded unexpected value %+v, want %+v", x, test)
                        expected = false
                        break
                        j += 1
                    }
                    done.send(expected)
                }() }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < p {
                if not (done.receive()) {
                    t.fail_now()
                }
                i += 1
            }
        }
    }
}

//go:linkname benchmark_value_read sync/atomic.BenchmarkValueRead
export function benchmark_value_read(mutable b: &testing::B) {
    let mutable v: Value = atomic::Value {}
    v.store(&integer::zero())
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let x = assert_as<&integer>(v.load())
            if *x != 0 {
                b.fatalf("wrong value: got %v, want 0", *x)
            }
        }
    })
}

//go:linkname value_swap_tests sync/atomic.Value_SwapTests
export let value_swap_tests: [struct { init: any, new: any, want: any, err: any }] = [struct { init: any, new: any, want: any, err: any } { init: nil, new: nil, err: "sync/atomic: swap of nil value into Value" }, struct { init: any, new: any, want: any, err: any } { init: nil, new: true, want: nil, err: nil }, struct { init: any, new: any, want: any, err: any } { init: true, new: "", err: "sync/atomic: swap of inconsistently typed value into Value" }, struct { init: any, new: any, want: any, err: any } { init: true, new: false, want: true, err: nil }]

//go:linkname test_value_swap sync/atomic.TestValue_Swap
export function test_value_swap(mutable t: &testing::T) {
    for (i, tt) in value_swap_tests {
        t.run(strconv::itoa(i), function(mutable t: &testing::T) {
            let mutable v: Value = atomic::Value {}
            if tt.init != nil {
                v.store(tt.init)
            }
            defer function() {
                let err = recover()
                when {
                    tt.err == nil and err != nil => {
                        t.errorf("should not panic, got %v", err)
                    }
                    tt.err != nil and err == nil => {
                        t.errorf("should panic %v, got <nil>", tt.err)
                    }
                }
            }()
            {
                let got = v.swap(tt.new)
                if got != tt.want {
                    t.errorf("got %v, want %v", got, tt.want)
                }
            }
            {
                let got = v.load()
                if got != tt.new {
                    t.errorf("got %v, want %v", got, tt.new)
                }
            }
        })
    }
}

//go:linkname test_value_swap_concurrent sync/atomic.TestValueSwapConcurrent
export function test_value_swap_concurrent(mutable t: &testing::T) {
    let mutable v: Value = atomic::Value {}
    let mutable count: uint64 = 0
    let mutable g = sync::WaitGroup {}
    let mutable m: uint64 = 10000
    let mutable n: uint64 = 10000
    if testing::short() {
        m = 1000
        n = 1000
    }
    {
        let mutable i = 0 as uint64
        while i < m * n {
            g.add(1)
            concurrently { function() {
                let mutable c: uint64 = 0
                {
                    let mutable new = i
                    while new < i + n {
                        {
                            let old = v.swap(new)
                            if old != nil {
                                c += assert_as<uint64>(old)
                            }
                        }
                        new += 1
                    }
                }
                atomic::add_uint64(&count, c)
                g.done()
            }() }
            i += n
        }
    }
    g.wait()
    {
        let want = (m * n - 1) * m * n / 2
        let got = count + assert_as<uint64>(v.load())
        if got != want {
            t.errorf("sum from 0 to %d was %d, want %v", m * n - 1, got, want)
        }
    }
}

//go:linkname heap_a sync/atomic.heapA
let heap_a = struct { uint: uint } { uint: 0 }

//go:linkname heap_b sync/atomic.heapB
let heap_b = struct { uint: uint } { uint: 0 }

//go:linkname value_compare_and_swap_tests sync/atomic.Value_CompareAndSwapTests
export let value_compare_and_swap_tests: [struct { init: any, new: any, old: any, want: boolean, err: any }] = [struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: nil,
    new: nil,
    old: nil,
    err: "sync/atomic: compare and swap of nil value into Value",
}, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: nil,
    new: true,
    old: "",
    err: "sync/atomic: compare and swap of inconsistently typed values into Value",
}, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: nil,
    new: true,
    old: true,
    want: false,
    err: nil,
}, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: nil,
    new: true,
    old: nil,
    want: true,
    err: nil,
}, struct { init: any, new: any, old: any, want: boolean, err: any } { init: true, new: "", err: "sync/atomic: compare and swap of inconsistently typed value into Value" }, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: true,
    new: true,
    old: false,
    want: false,
    err: nil,
}, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: true,
    new: true,
    old: true,
    want: true,
    err: nil,
}, struct { init: any, new: any, old: any, want: boolean, err: any } {
    init: heap_a,
    new: struct { uint: uint } { uint: 1 },
    old: heap_b,
    want: true,
    err: nil,
}]

//go:linkname test_value_compare_and_swap sync/atomic.TestValue_CompareAndSwap
export function test_value_compare_and_swap(mutable t: &testing::T) {
    for (i, tt) in value_compare_and_swap_tests {
        t.run(strconv::itoa(i), function(mutable t: &testing::T) {
            let mutable v: Value = atomic::Value {}
            if tt.init != nil {
                v.store(tt.init)
            }
            defer function() {
                let err = recover()
                when {
                    tt.err == nil and err != nil => {
                        t.errorf("got %v, wanted no panic", err)
                    }
                    tt.err != nil and err == nil => {
                        t.errorf("did not panic, want %v", tt.err)
                    }
                }
            }()
            {
                let got = v.compare_and_swap(tt.old, tt.new)
                if got != tt.want {
                    t.errorf("got %v, want %v", got, tt.want)
                }
            }
        })
    }
}

//go:linkname test_value_compare_and_swap_concurrent sync/atomic.TestValueCompareAndSwapConcurrent
export function test_value_compare_and_swap_concurrent(mutable t: &testing::T) {
    let mutable v: Value = atomic::Value {}
    let mutable w = sync::WaitGroup {}
    v.store(0)
    let mutable m = 1000
    let mutable n = 100
    if testing::short() {
        m = 100
        n = 100
    }
    {
        let mutable i = 0
        while i < m {
            w.add(1)
            concurrently { function() {
                {
                    let mutable j = i
                    while j < m * n {
                        if v.compare_and_swap(j, j + 1) {
                            j += m
                        }
                        runtime::gosched()
                    }
                }
                w.done()
            }() }
            i += 1
        }
    }
    w.wait()
    {
        let stop = assert_as<integer>(v.load())
        if stop != m * n {
            t.errorf("did not get to %v, stopped at %v", m * n, stop)
        }
    }
}
