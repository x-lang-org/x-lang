// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80517_1.x
module main

const TARGET_PC = 0xdeadbeef as uintptr

struct Payload {
    x: uintptr,
    y: &uintptr,
    fn: [() -> unit; 2],
}

let mutable p: Payload

let mutable v: [byte]

function init() {
    p.x = TARGET_PC
    p.y = &p.x
    p.fn[0] = function() {
    }
    p.fn[1] = function() {
    }
}

//x:noinline
function trigger(n: integer) {
    defer function() {
        recover()
    }()
    if n < p.fn.length() {
        p.fn[n & 1]()
        let s = ([byte])::with_length(n)
        v = s
    }
}

function main() {
    trigger(-1)
}
