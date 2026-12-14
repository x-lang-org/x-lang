// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59378.x
module p

function f_inner() {
    f([], function(_: &integer) -> boolean {
        return true
    })
}

export function f<S: [E], E>(a: S, fn: (&E) -> boolean) {
    for v in a {
        g(a, function(e: E) -> boolean {
            return fn(&v)
        })
    }
}

export function g<E>(s: [E], f: (E) -> boolean) -> integer {
    for (i, v) in s {
        if f(v) {
            return i
        }
    }
    return -1
}
