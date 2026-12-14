// errorcheck -0 -m=2
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test keeping statements results in testing.B.Loop alive.
// See issue #61515, #73137.

// X 0.0.1 — test/bloop.x
module foo

import testing

function caninline(x: integer) -> integer {
    return x
}

function caninline_multi(x: integer) -> (integer, integer) {
    return (x, x)
}

let mutable something: integer

function caninline_no_ret(x: integer) {
    something = x
}

function caninline_variadic(x: [integer]...) {
    something = x[0]
}

function receiver(f: () -> unit) {
    f()
}

function argument() {
}

function test(mutable b: &testing::B, mutable localsink: integer, mutable cond: integer) {
    {
        let mutable i = 0
        while i < b.n {
            caninline(1)
            i += 1
        }
    }
    let mutable somethingptr = &something
    while b.loop() {
        caninline(1)
        caninline_no_ret(1)
        caninline_variadic(1)
        caninline_variadic(localsink)
        localsink = caninline(1)
        localsink += 5
        (localsink, cond) = (1, 2)
        *somethingptr = 1
        if cond > 0 {
            caninline(1)
        }
        when cond is {
            2 => {
                caninline(1)
            }
        }
        {
            caninline(1)
        }
        _ = caninline(1)
        (_, _) = caninline_multi(1)
        (_, _) = (caninline(1), caninline(2))
        receiver(argument)
    }
}
