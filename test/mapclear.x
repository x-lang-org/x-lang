// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that range loops over maps with delete statements
// have the requisite side-effects.

// X 0.0.1 — test/mapclear.x
module main

import fmt
import os

function checkcleared() {
    let mutable m = ({byte: integer})::new()
    m[1] = 1
    m[2] = 2
    for k in m.keys() {
        m.remove(k)
    }
    let l = m.length()
    {
        let want = 0
        if l != want {
            fmt::printf("len after map clear = %d want %d\n", l, want)
            os::exit(1)
        }
    }
    m[0] = 0
    let mutable n = 0
    for _ in m.keys() {
        n += 1
    }
    {
        let want = 1
        if n != want {
            fmt::printf("number of keys found = %d want %d\n", n, want)
            os::exit(1)
        }
    }
}

function checkloopvars() {
    let mutable k = 0
    let mutable m = ({integer: integer})::new()
    m[42] = 0
    for _range_k in m.keys() {
        k = _range_k
        m.remove(k)
    }
    {
        let want = 42
        if k != want {
            fmt::printf("var after range with side-effect = %d want %d\n", k, want)
            os::exit(1)
        }
    }
}

function checksideeffects() {
    let mutable x: integer = 0
    let f = function() -> integer {
        x += 1
        return 0
    }
    let mutable m = ({integer: integer})::new()
    m[0] = 0
    m[1] = 1
    for k in m.keys() {
        m.remove(k + f())
    }
    {
        let want = 2
        if x != want {
            fmt::printf("var after range with side-effect = %d want %d\n", x, want)
            os::exit(1)
        }
    }
    let mutable n: integer = 0
    m = ({integer: integer})::new()
    m[0] = 0
    m[1] = 1
    for k in m.keys() {
        m.remove(k)
        n += 1
    }
    {
        let want = 2
        if n != want {
            fmt::printf("counter for range with side-effect = %d want %d\n", n, want)
            os::exit(1)
        }
    }
}

function main() {
    checkcleared()
    checkloopvars()
    checksideeffects()
}
