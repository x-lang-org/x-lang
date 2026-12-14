// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test equality and inequality operations.

// X 0.0.1 — test/cmp.x
module main

import os
import unsafe

let mutable global: boolean

function use(b: boolean) {
    global = b
}

function stringptr(mutable s: string) -> uintptr {
    return *((&s) as unsafe::Pointer as &uintptr)
}

function isfalse(b: boolean) {
    if b {
        panic("wanted false, got true")
    }
}

function istrue(b: boolean) {
    if not b {
        panic("wanted true, got false")
    }
}

export type T = &integer

export type X = integer

function (X).x() {
}

function main() {
    let a: [integer] = nil
    let b: {string: integer} = nil
    let c: string = "hello"
    let mutable d: string = "hel"
    d = d + "lo"
    if os::getenv("GOSSAINTERP") == "" {
        if stringptr(c) == stringptr(d) {
            panic("compiler too smart -- got same string")
        }
    }
    let e = Channel<integer>::new()
    let ia: any = a
    let ib: any = b
    let ic: any = c
    let id: any = d
    let ie: any = e
    isfalse(ia == ib)
    isfalse(ia == ic)
    isfalse(ia == id)
    isfalse(ib == ic)
    isfalse(ib == id)
    istrue(ic == id)
    istrue(ie == ie)
    istrue(ia != ib)
    istrue(ia != ic)
    istrue(ia != id)
    istrue(ib != ic)
    istrue(ib != id)
    isfalse(ic != id)
    isfalse(ie != ie)
    istrue(c == id)
    istrue(e == ie)
    isfalse(ia == c)
    isfalse(ia == d)
    isfalse(ib == c)
    isfalse(ib == d)
    istrue(ic == d)
    istrue(ie == e)
    isfalse(c != id)
    isfalse(e != ie)
    istrue(ia != c)
    istrue(ia != d)
    istrue(ib != c)
    istrue(ib != d)
    isfalse(ic != d)
    isfalse(ie != e)
    let g: uint64 = 123
    let h: int64 = 123
    let ig: any = g
    let ih: any = h
    isfalse(ig == ih)
    istrue(ig != ih)
    let mutable m = ({any: integer})::new()
    m[ic] = 1
    m[id] = 2
    if m[c] != 2 {
        println("m[c] = ", m[c])
        panic("bad m[c]")
    }
    {
        interface I1 {
            private function x()
        }
        interface I2 {
            private function x()
        }
        let a1 = 0 as X as I1
        let b1 = 1 as X as I1
        let a2 = 0 as X as I2
        let b2 = 1 as X as I2
        let a3 = a2 as I1
        let a4 = a1 as I2
        let e: any = 0 as X
        let a5 = assert_as<I1>(e)
        let a6 = assert_as<I2>(e)
        isfalse(a1 == b1)
        isfalse(a1 == b2)
        isfalse(a2 == b1)
        isfalse(a2 == b2)
        istrue(a1 == a2)
        istrue(a1 == a3)
        istrue(a1 == a4)
        istrue(a1 == a5)
        istrue(a1 == a6)
        istrue(a2 == a3)
        istrue(a2 == a4)
        istrue(a2 == a5)
        istrue(a2 == a6)
        istrue(a3 == a4)
        istrue(a3 == a5)
        istrue(a3 == a6)
        istrue(a4 == a5)
        istrue(a4 == a6)
        istrue(a5 == a6)
    }
    {
        let c = Channel<integer>::new()
        let c1 = c as Channel<integer>
        let c2 = c as Channel<integer>
        istrue(c == c1)
        istrue(c == c2)
        istrue(c1 == c)
        istrue(c2 == c)
        isfalse(c != c1)
        isfalse(c != c2)
        isfalse(c1 != c)
        isfalse(c2 != c)
        let d = Channel<integer>::new()
        isfalse(c == d)
        isfalse(d == c)
        isfalse(d == c1)
        isfalse(d == c2)
        isfalse(c1 == d)
        isfalse(c2 == d)
        istrue(c != d)
        istrue(d != c)
        istrue(d != c1)
        istrue(d != c2)
        istrue(c1 != d)
        istrue(c2 != d)
    }
    {
        let x = &integer::zero()
        let y: T = nil
        let z: T = x
        isfalse(x == y)
        istrue(x == z)
        isfalse(y == z)
        isfalse(y == x)
        istrue(z == x)
        isfalse(z == y)
        istrue(x != y)
        isfalse(x != z)
        istrue(y != z)
        istrue(y != x)
        isfalse(z != x)
        istrue(z != y)
    }
    {
        let x = struct { x: integer, y: string } { x: 1, y: "hi" }
        let y = struct { x: integer, y: string } { x: 2, y: "bye" }
        let z = struct { x: integer, y: string } { x: 1, y: "hi" }
        isfalse(x == y)
        isfalse(y == x)
        isfalse(y == z)
        isfalse(z == y)
        istrue(x == z)
        istrue(z == x)
        istrue(x != y)
        istrue(y != x)
        istrue(y != z)
        istrue(z != y)
        isfalse(x != z)
        isfalse(z != x)
        let mutable m = ({struct { x: integer, y: string }: integer})::new()
        m[x] = 10
        m[y] = 20
        m[z] = 30
        istrue(m[x] == 30)
        istrue(m[y] == 20)
        istrue(m[z] == 30)
        istrue(m[x] != 10)
        isfalse(m[x] != 30)
        isfalse(m[y] != 20)
        isfalse(m[z] != 30)
        isfalse(m[x] == 10)
        let mutable m1 = ({struct { x: integer, y: string }: struct { x: integer, y: string }})::new()
        m1[x] = x
        m1[y] = y
        m1[z] = z
        istrue(m1[x] == z)
        istrue(m1[y] == y)
        istrue(m1[z] == z)
        istrue(m1[x] == x)
        isfalse(m1[x] != z)
        isfalse(m1[y] != y)
        isfalse(m1[z] != z)
        isfalse(m1[x] != x)
        let ix: any = x
        let iy: any = y
        let iz: any = z
        isfalse(ix == iy)
        isfalse(iy == ix)
        isfalse(iy == iz)
        isfalse(iz == iy)
        istrue(ix == iz)
        istrue(iz == ix)
        isfalse(x == iy)
        isfalse(y == ix)
        isfalse(y == iz)
        isfalse(z == iy)
        istrue(x == iz)
        istrue(z == ix)
        isfalse(ix == y)
        isfalse(iy == x)
        isfalse(iy == z)
        isfalse(iz == y)
        istrue(ix == z)
        istrue(iz == x)
        istrue(ix != iy)
        istrue(iy != ix)
        istrue(iy != iz)
        istrue(iz != iy)
        isfalse(ix != iz)
        isfalse(iz != ix)
        istrue(x != iy)
        istrue(y != ix)
        istrue(y != iz)
        istrue(z != iy)
        isfalse(x != iz)
        isfalse(z != ix)
        istrue(ix != y)
        istrue(iy != x)
        istrue(iy != z)
        istrue(iz != y)
        isfalse(ix != z)
        isfalse(iz != x)
    }
    {
        let x = struct { x: integer, _string: string, y: float, _float_1: float, z: integer } { x: 1, y: 2, z: 3 }
        let ix: any = x
        istrue(x == x)
        istrue(x == ix)
        istrue(ix == x)
        istrue(ix == ix)
    }
    {
        let x = ([string; 2]) { "1", "hi" }
        let y = ([string; 2]) { "2", "bye" }
        let z = ([string; 2]) { "1", "hi" }
        isfalse(x == y)
        isfalse(y == x)
        isfalse(y == z)
        isfalse(z == y)
        istrue(x == z)
        istrue(z == x)
        istrue(x != y)
        istrue(y != x)
        istrue(y != z)
        istrue(z != y)
        isfalse(x != z)
        isfalse(z != x)
        let mutable m = ({[string; 2]: integer})::new()
        m[x] = 10
        m[y] = 20
        m[z] = 30
        istrue(m[x] == 30)
        istrue(m[y] == 20)
        istrue(m[z] == 30)
        isfalse(m[x] != 30)
        isfalse(m[y] != 20)
        isfalse(m[z] != 30)
        let ix: any = x
        let iy: any = y
        let iz: any = z
        isfalse(ix == iy)
        isfalse(iy == ix)
        isfalse(iy == iz)
        isfalse(iz == iy)
        istrue(ix == iz)
        istrue(iz == ix)
        isfalse(x == iy)
        isfalse(y == ix)
        isfalse(y == iz)
        isfalse(z == iy)
        istrue(x == iz)
        istrue(z == ix)
        isfalse(ix == y)
        isfalse(iy == x)
        isfalse(iy == z)
        isfalse(iz == y)
        istrue(ix == z)
        istrue(iz == x)
        istrue(ix != iy)
        istrue(iy != ix)
        istrue(iy != iz)
        istrue(iz != iy)
        isfalse(ix != iz)
        isfalse(iz != ix)
        istrue(x != iy)
        istrue(y != ix)
        istrue(y != iz)
        istrue(z != iy)
        isfalse(x != iz)
        isfalse(z != ix)
        istrue(ix != y)
        istrue(iy != x)
        istrue(iy != z)
        istrue(iz != y)
        isfalse(ix != z)
        isfalse(iz != x)
    }
    {
        type Mybool = boolean
        let mutable b: Mybool = false
        struct T_1 {
            data: [byte; 20],
        }
        let x = T_1 {}
        let y = T_1 {}
        b = x == y
        istrue(x == y)
        istrue(b as boolean)
        let m = ({string: [any; 10]})::new()
        b = m["x"] == m["y"]
        istrue(m["x"] == m["y"])
        istrue(b as boolean)
    }
    should_panic(p1)
    should_panic(p2)
    should_panic(p3)
    should_panic(p4)
}

function p1() {
    let a: [integer] = nil
    let ia: any = a
    use(ia == ia)
}

function p2() {
    let b: [integer] = nil
    let ib: any = b
    use(ib == ib)
}

function p3() {
    let a: [integer] = nil
    let ia: any = a
    let mutable m = ({any: integer})::new()
    m[ia] = 1
}

function p4() {
    let b: [integer] = nil
    let ib: any = b
    let mutable m = ({any: integer})::new()
    m[ib] = 1
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("function should panic")
        }
    }()
    f()
}
