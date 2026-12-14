// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that the escape analysis is working.
// Compiles but does not run.  Inlining is disabled.
// Registerization is disabled too (-N), which should
// have no effect on escape analysis.

// X 0.0.1 — test/fixedbugs/issue13799.x
module main

import fmt

function main() {
    {
        let mutable iter = 0
        loop {
            if iter % 50 == 0 {
                fmt::println(iter)
            }
            test1(iter)
            test2(iter)
            test3(iter)
            test4(iter)
            test5(iter)
            test6(iter)
            iter += 1
        }
    }
}

function test1(iter: integer) {
    const MAX_I = 500
    let mutable m = ({integer: [integer]})::new()
    let mutable fn: () -> unit = nil
    let mutable i = 0
    while i < MAX_I {
        let mutable j = 0
        fn = function() {
            m[i] = m[i].appending(0)
            if j < 25 {
                j += 1
                fn()
            }
        }
        fn()
        i += 1
    }
    if m.length() != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, len(m) = %d", iter, MAX_I, m.length()))
    }
}

function test2(iter: integer) {
    const MAX_I = 500
    let mutable m = ({integer: [integer]})::new()
    {
        let mutable i = 0
        while i < MAX_I {
            let mutable fn: () -> unit = nil
            let mutable j = 0
            fn = function() {
                m[i] = m[i].appending(0)
                if j < 25 {
                    j += 1
                    fn()
                }
            }
            fn()
            i += 1
        }
    }
    if m.length() != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, len(m) = %d", iter, MAX_I, m.length()))
    }
}

function test3(iter: integer) {
    const MAX_I = 500
    let mutable x: integer = 0
    let mutable m = &x
    let mutable fn: () -> unit = nil
    {
        let mutable i = 0
        while i < MAX_I {
            let mutable j = 0
            fn = function() {
                if j < 100 {
                    j += 1
                    fn()
                } else {
                    *m = *m + 1
                }
            }
            fn()
            i += 1
        }
    }
    if *m != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, *m = %d", iter, MAX_I, *m))
    }
}

function test4(iter: integer) {
    const MAX_I = 500
    let mutable x: integer = 0
    let mutable m = &x
    {
        let mutable i = 0
        while i < MAX_I {
            let mutable fn: () -> unit = nil
            let mutable j = 0
            fn = function() {
                if j < 100 {
                    j += 1
                    fn()
                } else {
                    *m = *m + 1
                }
            }
            fn()
            i += 1
        }
    }
    if *m != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, *m = %d", iter, MAX_I, *m))
    }
}

struct Str {
    m: &integer,
}

function recur1(mutable j: integer, mutable s: &Str) {
    if j < 100 {
        j += 1
        recur1(j, s)
    } else {
        *s.m += 1
    }
}

function test5(iter: integer) {
    const MAX_I = 500
    let mutable x: integer = 0
    let m = &x
    let mutable fn: &Str = nil
    {
        let mutable i = 0
        while i < MAX_I {
            fn = &Str { m: m }
            recur1(0, fn)
            i += 1
        }
    }
    if *m != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, *m = %d", iter, MAX_I, *m))
    }
}

function test6(iter: integer) {
    const MAX_I = 500
    let mutable x: integer = 0
    let m = &x
    {
        let mutable i = 0
        while i < MAX_I {
            let mutable fn: &Str = nil
            fn = &Str { m: m }
            recur1(0, fn)
            i += 1
        }
    }
    if *m != MAX_I {
        panic(fmt::sprintf("iter %d: maxI = %d, *m = %d", iter, MAX_I, *m))
    }
}
