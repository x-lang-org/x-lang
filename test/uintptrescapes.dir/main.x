// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/uintptrescapes.dir/main.x
module main

import fmt
import os
import sync
import unsafe
import "./a"

export function f1() -> integer {
    let mutable buf: [integer; 1024] = ([integer; 1024])::zero()
    a::f1((&buf[0]) as unsafe::Pointer as uintptr)
    return buf[0]
}

export function f2() -> integer {
    let mutable buf: [integer; 1024] = ([integer; 1024])::zero()
    a::f2((&buf[0]) as unsafe::Pointer as uintptr)
    return buf[0]
}

let t = a::get_t()

export function m1() -> integer {
    let mutable buf: [integer; 1024] = ([integer; 1024])::zero()
    t.m1((&buf[0]) as unsafe::Pointer as uintptr)
    return buf[0]
}

export function m2() -> integer {
    let mutable buf: [integer; 1024] = ([integer; 1024])::zero()
    t.m2((&buf[0]) as unsafe::Pointer as uintptr)
    return buf[0]
}

function main() {
    let mutable wg = sync::WaitGroup {}
    wg.add(4)
    let c = Channel<boolean>::new(4)
    concurrently { function() {
        defer wg.done()
        let b = f1()
        if b != 42 {
            fmt::printf("F1: got %d, want 42\n", b)
            c.send(false)
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let b = f2()
        if b != 42 {
            fmt::printf("F2: got %d, want 42\n", b)
            c.send(false)
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let b = m1()
        if b != 42 {
            fmt::printf("M1: got %d, want 42\n", b)
            c.send(false)
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let b = m2()
        if b != 42 {
            fmt::printf("M2: got %d, want 42\n", b)
            c.send(false)
        }
    }() }
    wg.wait()
    wait race {
        c.receive() => {
            os::exit(1)
        }
        _ => {
        }
    }
}
