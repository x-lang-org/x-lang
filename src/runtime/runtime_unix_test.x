// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Only works on systems with syscall.Close.
// We need a fast system call to provoke the race,
// and Close(-1) is nearly universally fast.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || plan9

// Translated from go1.27.5 src/runtime/runtime_unix_test.go
module runtime_test

import runtime
import sync
import sync.atomic
import syscall
import testing
import unsafe as _

//go:linkname test_goroutine_profile runtime.TestGoroutineProfile
export function test_goroutine_profile(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(100))
    let mutable stop: uint32 = 0
    defer atomic::store_uint32(&stop, 1)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 4 {
            wg.add(1)
            concurrently { function() {
                while atomic::load_uint32(&stop) == 0 {
                    syscall::close(-1)
                }
                wg.done()
            }() }
            i += 1
        }
    }
    let mutable max = 10000
    if testing::short() {
        max = 100
    }
    let stk = ([runtime::StackRecord])::with_length(128)
    {
        let mutable n = 0
        while n < max {
            let (_, ok) = runtime::goroutine_profile(stk)
            if not ok {
                t.fatalf("GoroutineProfile failed")
            }
            n += 1
        }
    }
    atomic::store_uint32(&stop, 1)
    wg.wait()
}
