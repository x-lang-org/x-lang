// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that SIGSETXID runs on signal stack, since it's likely to
// overflow if it runs on the Go stack.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9400_linux.go
module cgotest

import "C" as c
import runtime
import runtime.debug
import sync.atomic
import testing
import cmd.cgo.internal.test.issue9400

function test9400(mutable t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(2))
    atomic::store_int32(&issue9400::baton, 0)
    concurrently { function() {
        while atomic::load_int32(&issue9400::baton) == 0 {
            runtime::gosched()
        }
        runtime::lock_os_thread()
        c::setgid(0)
        atomic::store_int32(&issue9400::baton, 0)
    }() }
    // Grow the stack and put down a test pattern
    const PATTERN = 0x123456789abcdef
    let mutable big: [uint64; 1024] = ([uint64; 1024])::zero()
    for i in 0..<big.length() {
        big[i] = PATTERN
    }
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    runtime::gc()
    issue9400::rewind_and_setgid()
    for i in 0..<big.length() {
        if big[i] != PATTERN {
            t.common.fatalf("entry %d of test pattern is wrong; %#x != %#x", i, big[i], PATTERN as uint64)
        }
    }
}
