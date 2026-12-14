// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue72063.x
module main

import fmt

// y is the Y-combinator based on https://dreamsongs.com/Files/WhyOfY.pdf
export function y<Endo: (RecFct) -> RecFct, RecFct: (T) -> R, T, R>(f: Endo) -> RecFct {
    type Internal<RecFct: (T) -> R, T, R> = (Internal<RecFct, T, R>) -> RecFct
    let g = function(h: Internal<RecFct, T, R>) -> RecFct {
        return function(t: T) -> R {
            return f(h(h))(t)
        }
    }
    return g(g)
}

function main() {
    let fct = y(function(r: (integer) -> integer) -> (integer) -> integer {
        return function(n: integer) -> integer {
            if n <= 0 {
                return 1
            }
            return n * r(n - 1)
        }
    })
    let want = 3628800
    {
        let got = fct(10)
        if got != want {
            let msg = fmt::sprintf("unexpected result, got: %d, want: %d", got, want)
            panic(msg)
        }
    }
}
