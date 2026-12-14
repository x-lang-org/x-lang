// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/par/work_test.go
module par

import sync.atomic
import testing
import time

export function test_work(mutable t: &testing::T) {
    let mutable w = Work<integer> {}
    const N = 10000
    let mutable n = 0 as int32
    w.add(N)
    w.do(100, function(i: integer) {
        atomic::add_int32(&n, 1)
        if i >= 2 {
            w.add(i - 1)
            w.add(i - 2)
        }
        w.add(i >> 1)
        w.add((i >> 1) ^ 1)
    })
    if n != N + 1 {
        t.common.fatalf("ran %d items, expected %d", n, N + 1)
    }
}

export function test_work_parallel(mutable t: &testing::T) {
    {
        let mutable tries = 0
        while tries < 10 {
            let mutable w = Work<integer> {}
            const N = 100
            {
                let mutable i = 0
                while i < N {
                    w.add(i)
                    i += 1
                }
            }
            let start = time::now()
            let mutable n: int32 = 0
            w.do(N, function(x: integer) {
                time::sleep(1 * time::MILLISECOND)
                atomic::add_int32(&n, +1)
            })
            if n != N {
                t.common.fatalf("par.Work.Do did not do all the work")
            }
            if time::since(start) < N / 2 * time::MILLISECOND {
                return
            }
            tries += 1
        }
    }
    t.common.fatalf("par.Work.Do does not seem to be parallel")
}

export function test_cache(mutable t: &testing::T) {
    let mutable cache = Cache<integer, integer> {}
    let mutable n = 1
    let mutable v = cache.do(1, function() -> integer {
        n += 1
        return n
    })
    if v != 2 {
        t.common.fatalf("cache.Do(1) did not run f")
    }
    v = cache.do(1, function() -> integer {
        n += 1
        return n
    })
    if v != 2 {
        t.common.fatalf("cache.Do(1) ran f again!")
    }
    v = cache.do(2, function() -> integer {
        n += 1
        return n
    })
    if v != 3 {
        t.common.fatalf("cache.Do(2) did not run f")
    }
    v = cache.do(1, function() -> integer {
        n += 1
        return n
    })
    if v != 2 {
        t.common.fatalf("cache.Do(1) did not returned saved value from original cache.Do(1)")
    }
}
