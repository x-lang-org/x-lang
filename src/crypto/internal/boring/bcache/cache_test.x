// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/boring/bcache/cache_test.go
module bcache

import fmt
import runtime
import sync
import sync.atomic
import testing
import unsafe as _

//go:linkname registered_cache crypto/internal/boring/bcache.registeredCache
let mutable registered_cache: Cache<integer, int32>

function init() {
    registered_cache.register()
}

let mutable seq: atomic::Uint32

function next<T: integer | int32>() -> &T {
    let mutable x = &T::zero()
    *x = seq.add(1) as T
    return x
}

function str<T: integer | int32>(x: &T) -> string {
    if x == nil {
        return "nil"
    }
    return fmt::sprint(*x)
}

//go:linkname test_cache crypto/internal/boring/bcache.TestCache
export function test_cache(mutable t: &testing::T) {
    let mutable c = &Cache<integer, int32> {}
    let mutable m = ({&integer: &int32})::new()
    {
        let mutable i = 0
        while i < 10000 {
            let k = next<integer>()
            let v = next<int32>()
            m[k] = v
            c.put(k, v)
            i += 1
        }
    }
    let mutable n = 0
    for k in m.keys() {
        let v = next<int32>()
        m[k] = v
        c.put(k, v)
        {
            n += 1
            if n >= 2000 {
                break
            }
        }
    }
    for (k, v) in m {
        {
            let cv = c.get(k)
            if cv != v {
                t.fatalf("c.Get(%v) = %v, want %v", str(k), str(cv), str(v))
            }
        }
    }
    c.clear()
    for k in m.keys() {
        {
            let cv = c.get(k)
            if cv != nil {
                t.fatalf("after GC, c.Get(%v) = %v, want nil", str(k), str(cv))
            }
        }
    }
    c = &registered_cache
    for (k, v) in m {
        c.put(k, v)
    }
    runtime::gc()
    for k in m.keys() {
        {
            let cv = c.get(k)
            if cv != nil {
                t.fatalf("after Clear, c.Get(%v) = %v, want nil", str(k), str(cv))
            }
        }
    }
    c = &Cache<integer, int32> {}
    let mutable barrier = sync::WaitGroup {}
    let mutable wg = sync::WaitGroup {}
    const N = 100
    barrier.add(N)
    wg.add(N)
    let mutable lost: int32 = 0
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                defer wg.done()
                let mutable m = ({&integer: &int32})::new()
                {
                    let mutable j = 0
                    while j < CACHE_SIZE {
                        let k = next<integer>()
                        let v = next<int32>()
                        m[k] = v
                        c.put(k, v)
                        j += 1
                    }
                }
                barrier.done()
                barrier.wait()
                for (k, v) in m {
                    {
                        let cv = c.get(k)
                        if cv != v {
                            t.errorf("c.Get(%v) = %v, want %v", str(k), str(cv), str(v))
                            atomic::add_int32(&lost, +1)
                        }
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
    if lost != 0 {
        t.errorf("lost %d entries", lost)
    }
}
