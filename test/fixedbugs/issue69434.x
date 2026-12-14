// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue69434.x
module main

import iter

export function all() -> iter::Seq<integer> {
    return function(yield: (integer) -> boolean) {
        {
            let mutable i = 0
            while i < 10 {
                grow_stack(512)
                if not yield(i) {
                    return
                }
                i += 1
            }
        }
    }
}

export struct S {
    round: integer,
}

export function new_s(round: integer) -> &S {
    let s = &S { round: round }
    return s
}

function (s: &S).check(round: integer) {
    if s.round != round {
        panic("bad round")
    }
}

function f() {
    let mutable rounds = 0
    let mutable s = new_s(rounds)
    s.check(rounds)
    for _ in all() {
        s.check(rounds)
        rounds += 1
        s = new_s(rounds)
        s.check(rounds)
    }
}

function grow_stack(i: integer) {
    if i == 0 {
        return
    }
    grow_stack(i - 1)
}

function main() {
    f()
}
