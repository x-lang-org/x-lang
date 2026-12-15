// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import testing

export struct P {
    x: integer,
    y: integer,
}

export struct S {
    s1: P,
    s2: P,
}

export function test_no_race_comp(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S = S {}
    concurrently { function() {
            s.s2.x = 1
            c.send(true)
        }() }
    s.s2.y = 2
    c.receive()
}

export function test_no_race_comp2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S = S {}
    concurrently { function() {
            s.s1.x = 1
            c.send(true)
        }() }
    s.s1.y = 2
    c.receive()
}

export function test_race_comp(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S = S {}
    concurrently { function() {
            s.s2.y = 1
            c.send(true)
        }() }
    s.s2.y = 2
    c.receive()
}

export function test_race_comp2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S = S {}
    concurrently { function() {
            s.s1.x = 1
            c.send(true)
        }() }
    s = S {}
    c.receive()
}

export function test_race_comp3(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S = S {}
    concurrently { function() {
            s.s2.y = 1
            c.send(true)
        }() }
    s = S {}
    c.receive()
}

export function test_race_comp_array(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s = ([S])::with_length(10)
    let mutable x = 4
    concurrently { function() {
            s[x].s2.y = 1
            c.send(true)
        }() }
    x = 5
    c.receive()
}

export type P2 = P

export type S2 = S

export function test_race_conv1(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p: P2 = P {}
    concurrently { function() {
            p.x = 1
            c.send(true)
        }() }
    _ = (p as P).x
    c.receive()
}

export function test_race_conv2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p: P2 = P {}
    concurrently { function() {
            p.x = 1
            c.send(true)
        }() }
    let mutable ptr = &p
    _ = ((*ptr) as P).x
    c.receive()
}

export function test_race_conv3(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable s: S2 = S {}
    concurrently { function() {
            s.s1.x = 1
            c.send(true)
        }() }
    _ = ((s as S).s1 as P2).x
    c.receive()
}

export struct X {
    export v: [P; 4],
}

export type X2 = X

export function test_race_conv4(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable x: X2 = X {}
    concurrently { function() {
            x.v[1].x = 1
            c.send(true)
        }() }
    _ = ((x as X).v[1] as P2).x
    c.receive()
}

export struct Ptr {
    s1: &P,
    s2: &P,
}

export function test_no_race_comp_ptr(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p = Ptr { s1: &P {}, s2: &P {} }
    concurrently { function() {
            p.s1.x = 1
            c.send(true)
        }() }
    p.s1.y = 2
    c.receive()
}

export function test_no_race_comp_ptr2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p = Ptr { s1: &P {}, s2: &P {} }
    concurrently { function() {
            p.s1.x = 1
            c.send(true)
        }() }
    _ = p
    c.receive()
}

export function test_race_comp_ptr(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p = Ptr { s1: &P {}, s2: &P {} }
    concurrently { function() {
            p.s2.x = 1
            c.send(true)
        }() }
    p.s2.x = 2
    c.receive()
}

export function test_race_comp_ptr2(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable p = Ptr { s1: &P {}, s2: &P {} }
    concurrently { function() {
            p.s2.x = 1
            c.send(true)
        }() }
    p.s2 = &P {}
    c.receive()
}
