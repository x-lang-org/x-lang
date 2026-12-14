// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that incorrect comparisons are detected.
// Does not compile.

// X 0.0.1 — test/cmp6.x
module main

function use(_: boolean) {
}

export type T1 = &integer

export type T2 = &integer

export struct T3 {
    z: [integer],
}

let mutable t3: T3

export struct T4 {
    _pad0: [integer],
    a: float,
}

let mutable t4: T4

function main() {
    let c1: Channel<integer> = nil
    let c2: Channel<integer> = nil
    let c3: Channel<integer> = nil
    use(c1 == c2)
    use(c2 == c1)
    use(c1 == c3)
    use(c2 == c2)
    use(c3 == c1)
    use(c3 == c2)
    let p1: T1 = nil
    let p2: T2 = nil
    let p3: &integer = nil
    use(p1 == p2)
    use(p2 == p1)
    use(p1 == p3)
    use(p2 == p2)
    use(p3 == p1)
    use(p3 == p2)
    let a1: [integer; 1] = ([integer; 1])::zero()
    let a2: [() -> unit; 1] = ([() -> unit; 1])::zero()
    let a3: [() -> unit; 0] = ([() -> unit; 0])::zero()
    use(a1 == a1)
    use(a2 == a2)
    use(a3 == a3)
    use(t3 == t3)
    use(t4 == t4)
    let x: [integer] = nil
    let f: () -> unit = nil
    let m: {integer: integer} = nil
    use(x == x)
    use(f == f)
    use(m == m)
    let i: any = nil
    use(i == x)
    use(x == i)
    use(i == f)
    use(f == i)
    use(i == m)
    use(m == i)
}
