// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/issue50182_test.go
module test

import fmt
import sort
import testing

// Test that calling methods on generic types doesn't cause allocations.
function generic_sorted<T: sort::Interface>(data: T) -> boolean {
    let n = data.len()
    {
        let mutable i = n - 1
        while i > 0 {
            if data.less(i, i - 1) {
                return false
            }
            i -= 1
        }
    }
    return true
}

export function test_generic_sorted(mutable t: &testing::T) {
    let data = [-10, -5, 0, 1, 2, 3, 5, 7, 11, 100, 100, 100, 1000, 10000]
    let f = function() {
        generic_sorted(data)
    }
    {
        let n = testing::allocs_per_run(10, f)
        if n > 0 {
            t.common.errorf("got %f allocs, want 0", n)
        }
    }
}

// Test that escape analysis correctly tracks escaping inside of methods
// called on generic types.
interface Fooer {
    function foo()
}

export struct P {
    p: &integer,
    q: integer,
}

let mutable esc: [&integer] = nil

function (p: P).foo() {
    esc = esc.appending(p.p)
}

function f<T: Fooer>(t: T) {
    t.foo()
}

export function test_generic_escape(t: &testing::T) {
    {
        let mutable i = 0
        while i < 4 {
            let mutable x: integer = 77 + i
            let p = P { p: &x }
            f(p)
            i += 1
        }
    }
    for (i, p) in esc {
        {
            let got = *p
            let want = 77 + i
            if got != want {
                panic(fmt::sprintf("entry %d: got %d, want %d", i, got, want))
            }
        }
    }
}
