// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// closure.go tests closure operations.

module main

import testing

//x:noinline
function testc_func_ssa() -> integer {
    let mutable a_1 = 0
    let mutable b_1 = function() {
        when {
        }
        a_1 += 1
    }
    b_1()
    b_1()
    return a_1
}

function testc_func(mutable t: &testing::T) {
    {
        let (mutable want, mutable got) = (2, testc_func_ssa())
        if got != want {
            t.errorf("expected %d, got %d", want, got)
        }
    }
}

// TestClosure tests closure related behavior.
export function test_closure(mutable t: &testing::T) {
    testc_func(t)
}
