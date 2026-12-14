// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59680.x
module main

import sync
import time

export struct B {
    pid: integer,
    f: () -> (uint64, Error),
    wg: sync::WaitGroup,
    v: uint64,
}

function new_b(pid: integer) -> &B {
    return &B { pid: pid }
}

//x:noinline
export function sq(i: integer) -> uint64 {
    s += 1
    return (i * i) as uint64
}

export type RO = (&B) -> unit

export let rosl: [RO] = [bad()]

export function bad() -> RO {
    return function(mutable b: &B) {
        b.f = function() -> (uint64, Error) {
            return (sq(b.pid), nil)
        }
    }
}

function (mutable b: &B).startit() -> Channel<struct {}> {
    let stop = Channel<struct {}>::new()
    b.wg.add(1)
    concurrently { function() {
        defer b.wg.done()
        let mutable v: uint64 = 0
        loop {
            wait race {
                stop.receive() => {
                    b.v = v
                    return
                }
                time::after(1 * time::MILLISECOND).receive() => {
                    let (r, err) = b.f()
                    if err != nil {
                        panic("bad")
                    }
                    v = r
                }
            }
        }
    }() }
    return stop
}

export let mutable s: integer

export let mutable g: integer

//x:noinline
function rec(x: integer) -> integer {
    if x == 0 {
        return 9
    }
    return rec(x - 1) + 1
}

//x:noinline
function recur(x: integer) {
    {
        let mutable i = 0
        while i < x {
            g = rec(i)
            i += 1
        }
    }
}

function main() {
    let mutable b = new_b(17)
    for opt in rosl {
        opt(b)
    }
    let stop = b.startit()
    recur(10101)
    if stop != nil {
        stop.send(struct {})
    }
}
