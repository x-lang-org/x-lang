// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4316: the stack overflow check in the linker
// is confused when it encounters a split-stack function
// that needs 0 bytes of stack space.

// X 0.0.1 — test/fixedbugs/issue4316.x
module main

export type Peano = &Peano

function make_peano(n: integer) -> &Peano {
    if n == 0 {
        return nil
    }
    let mutable p = make_peano(n - 1) as Peano
    return &p
}

let mutable count_arg: Peano

let mutable count_result: integer

function count_peano() {
    if count_arg == nil {
        count_result = 0
        return
    }
    count_arg = *count_arg
    count_peano()
    count_result += 1
}

let s = "(())"

let p_t = 0

function p() {
    if p_t >= s.length() {
        return
    }
    if s[p_t] == '(' {
        p_t += 1
        p()
        if p_t < s.length() and s[p_t] == ')' {
            p_t += 1
        } else {
            return
        }
        p()
    }
}

function main() {
    count_arg = make_peano(4096)
    count_peano()
    if count_result != 4096 {
        println("countResult =", count_result)
        panic("countResult != 4096")
    }
    p()
}
