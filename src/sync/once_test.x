// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/once_test.go
module sync_test

import sync as .
import testing
import unsafe as _

type One = integer

export function (mutable o: &One).increment() {
    *o += 1
}

function run(mutable t: &testing::T, mutable once: &Once, mutable o: &One, c: Channel<boolean>) {
    once.do(function() {
        o.increment()
    })
    {
        let v = *o
        if v != 1 {
            t.errorf("once failed inside run: %d is not 1", v)
        }
    }
    c.send(true)
}

//go:linkname test_once sync.TestOnce
export function test_once(mutable t: &testing::T) {
    let o = &One::zero()
    let once = &Once {}
    let c = Channel<boolean>::new()
    const N = 10
    {
        let mutable i = 0
        while i < N {
            concurrently { run(t, once, o, c) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            c.receive()
            i += 1
        }
    }
    if *o != 1 {
        t.errorf("once failed outside run: %d is not 1", *o)
    }
}

//go:linkname test_once_panic sync.TestOncePanic
export function test_once_panic(mutable t: &testing::T) {
    let mutable once: Once = sync::Once {}
    function() {
        defer function() {
            {
                let r = recover()
                if r == nil {
                    t.fatalf("Once.Do did not panic")
                }
            }
        }()
        once.do(function() {
            panic("failed")
        })
    }()
    once.do(function() {
        t.fatalf("Once.Do called twice")
    })
}

//go:linkname benchmark_once sync.BenchmarkOnce
export function benchmark_once(mutable b: &testing::B) {
    let mutable once: Once = sync::Once {}
    let f = function() {
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            once.do(f)
        }
    })
}
