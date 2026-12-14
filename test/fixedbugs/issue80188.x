// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80188.x
module main

import runtime

export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
}

function (t: &T).sum() -> integer {
    return t.a + t.b + t.c + t.d
}

//x:noinline
function new_t(x: integer) -> &T {
    let mutable t = &T {}
    t.a = x
    t.b = x
    t.c = x
    t.d = x
    return t
}

//x:noinline
function intptr() -> &integer {
    return &g
}

let mutable g: integer

//x:noinline
function f(x: integer) -> [&T] {
    const N = 40
    let mutable q: [&T; N] = ([&T; 40])::zero()
    for i in 0..<N {
        q[i] = new_t(x)
    }
    let mutable a: [&integer; 2] = ([&integer; 2])::zero()
    for i in 0..<a.length() {
        a[i] = intptr()
    }
    let mutable b = a[0]
    let mutable c = a[1]
    let p0 = q[0]
    let p1 = q[1]
    let p2 = q[2]
    let p3 = q[3]
    let p4 = q[4]
    let p5 = q[5]
    let p6 = q[6]
    let p7 = q[7]
    let p8 = q[8]
    let p9 = q[9]
    let p10 = q[10]
    let p11 = q[11]
    let p12 = q[12]
    let p13 = q[13]
    let p14 = q[14]
    let p15 = q[15]
    let p16 = q[16]
    let p17 = q[17]
    let p18 = q[18]
    let p19 = q[19]
    let p20 = q[20]
    let p21 = q[21]
    let p22 = q[22]
    let p23 = q[23]
    let p24 = q[24]
    let p25 = q[25]
    let p26 = q[26]
    let p27 = q[27]
    let p28 = q[28]
    let p29 = q[29]
    let p30 = q[30]
    let p31 = q[31]
    let p32 = q[32]
    let p33 = q[33]
    let p34 = q[34]
    let p35 = q[35]
    let p36 = q[36]
    let p37 = q[37]
    let p38 = q[38]
    let p39 = q[39]
    q[0] = nil
    q[1] = nil
    q[2] = nil
    q[3] = nil
    q[4] = nil
    q[5] = nil
    q[6] = nil
    q[7] = nil
    q[8] = nil
    q[9] = nil
    q[10] = nil
    q[11] = nil
    q[12] = nil
    q[13] = nil
    q[14] = nil
    q[15] = nil
    q[16] = nil
    q[17] = nil
    q[18] = nil
    q[19] = nil
    q[20] = nil
    q[21] = nil
    q[22] = nil
    q[23] = nil
    q[24] = nil
    q[25] = nil
    q[26] = nil
    q[27] = nil
    q[28] = nil
    q[29] = nil
    q[30] = nil
    q[31] = nil
    q[32] = nil
    q[33] = nil
    q[34] = nil
    q[35] = nil
    q[36] = nil
    q[37] = nil
    q[38] = nil
    q[39] = nil
    *b = 0
    *c = 0
    for _ in 0..<10000 {
    }
    let mutable z: [&T; N] = ([&T; 40])::zero()
    z[0] = p0
    z[1] = p1
    z[2] = p2
    z[3] = p3
    z[4] = p4
    z[5] = p5
    z[6] = p6
    z[7] = p7
    z[8] = p8
    z[9] = p9
    z[10] = p10
    z[11] = p11
    z[12] = p12
    z[13] = p13
    z[14] = p14
    z[15] = p15
    z[16] = p16
    z[17] = p17
    z[18] = p18
    z[19] = p19
    z[20] = p20
    z[21] = p21
    z[22] = p22
    z[23] = p23
    z[24] = p24
    z[25] = p25
    z[26] = p26
    z[27] = p27
    z[28] = p28
    z[29] = p29
    z[30] = p30
    z[31] = p31
    z[32] = p32
    z[33] = p33
    z[34] = p34
    z[35] = p35
    z[36] = p36
    z[37] = p37
    z[38] = p38
    z[39] = p39
    for _ in 0..<10000 {
    }
    let mutable r = &([&T; N])::zero()
    *r = z
    return r[..]
}

function main() {
    runtime::gomaxprocs(2)
    let c = Channel<boolean>::new()
    for _ in 0..<4 {
        concurrently { goroutine(c) }
    }
    for _ in 0..<4 {
        c.receive()
    }
}

function goroutine(c: Channel<boolean>) {
    let mutable all: [[&T]] = nil
    for x in 0..<10000 {
        all = all.appending(f(x))
    }
    for (x, a) in all {
        for t in a {
            if t.a != x or t.b != x or t.c != x or t.d != x {
                panic("bad")
            }
        }
    }
    c.send(true)
}
