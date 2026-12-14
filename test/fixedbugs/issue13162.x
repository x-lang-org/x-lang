// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that range loops over a string have the requisite side-effects.

// X 0.0.1 — test/fixedbugs/issue13162.x
module main

import fmt
import os

function check(n: integer) {
    let mutable i: integer = 0
    let mutable r: character = '\0'
    let mutable b = ([byte])::with_length(n)
    for _range_k in 0..<b.length() {
        i = _range_k
        b[i] = (i + 1) as byte
    }
    let s = b as string
    i = -1
    for (_range_k, _) in s {
        i = _range_k
        b[i] = s[i]
    }
    {
        let want = n - 1
        if i != want {
            fmt::printf("index after range with side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    i = -1
    r = '\x00'
    for (_range_k, _range_v) in s {
        i = _range_k
        r = _range_v
        b[i] = r as byte
    }
    {
        let want = n - 1
        if i != want {
            fmt::printf("index after range with side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    {
        let want = n as character
        if r != want {
            fmt::printf("rune after range with side-effect = %q want %q\n", r, want)
            os::exit(1)
        }
    }
    i = -1
    for (i, _) in s {
        b[i] = s[i]
    }
    {
        let want = -1
        if i != want {
            fmt::printf("index after range without side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    i = -1
    r = -1
    for (i, r) in s {
        b[i] = r as byte
    }
    {
        let want = -1
        if i != want {
            fmt::printf("index after range without side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    {
        let want = (-1) as character
        if r != want {
            fmt::printf("rune after range without side-effect = %q want %q\n", r, want)
            os::exit(1)
        }
    }
}

function main() {
    check(0)
    check(1)
    check(15)
}
