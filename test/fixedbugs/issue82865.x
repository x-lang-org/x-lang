// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 82865: unsafe.Pointer arithmetic guarded by a nil check must
// not be lifted out of its loop. For a nil base, the lifted value is a
// bad pointer that is live across the calls in the loop.

// X 0.0.1 — test/fixedbugs/issue82865.x
module main

import unsafe

export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
}

export struct U {
    export t: T,
    s: [integer],
}

// s_of returns the s field of the U that t is part of.
function s_of(t: &T) -> &[integer] {
    return unsafe::add(t as unsafe::Pointer, unsafe::sizeof(T {})) as &[integer]
}

//x:noinline
function first(s: &[integer]) -> integer {
    return (*s)[0]
}

// grow has a large frame, so calling it on a new task grows
// the stack, which checks the pointers in its callers' frames.
//x:noinline
function grow(i: integer) -> integer {
    let buf: [byte; 16 << 10] = ([byte; 16384])::zero()
    return use(buf[..], i)
}

//x:noinline
function use(b: [byte], i: integer) -> integer {
    return b.length() + (i & 1)
}

//x:noinline
function sum(t: &T, n: integer) -> integer {
    let mutable r = 0
    {
        let mutable i = 0
        while i < n {
            if t != nil {
                r += first(s_of(t))
            }
            r += grow(i)
            i += 1
        }
    }
    return r
}

function main() {
    let mutable u = &U { s: [1] }
    for _ in 0..<100 {
        let done = Channel<integer>::new()
        concurrently { function() {
            done.send(sum(nil, 2) + sum(&u.t, 2))
        }() }
        done.receive()
    }
}
