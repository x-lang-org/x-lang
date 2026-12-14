// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21687: cmd/compile evaluates x twice in "x op= y", which was
// detectable if evaluating y affects x.

// X 0.0.1 — test/fixedbugs/issue21687.x
module main

function ptrs() -> (integer, integer) {
    let mutable one = 1
    let mutable two = 2
    let mutable x = &one
    *x += function() -> integer {
        x = &two
        return 0
    }()
    return (one, two)
}

function slices() -> (integer, integer) {
    let one = [1]
    let two = [2]
    let mutable x = one
    x[0] += function() -> integer {
        x = two
        return 0
    }()
    return (one[0], two[0])
}

function maps() -> (integer, integer) {
    let one = { 0: 1 }
    let two = { 0: 2 }
    let mutable x = one
    x[0] += function() -> integer {
        x = two
        return 0
    }()
    return (one[0], two[0])
}

let tests = ([() -> (integer, integer); 3]) { ptrs, slices, maps }

function main() {
    let mutable bad = 0
    for (i, f) in tests {
        {
            let (a, b) = f()
            if a + b != 3 {
                println(i, a, b)
                bad += 1
            }
        }
    }
    if bad != 0 {
        panic(bad)
    }
}
