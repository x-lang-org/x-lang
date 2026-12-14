// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the internal "algorithms" for objects larger than a word: hashing, equality etc.

// X 0.0.1 — test/bigalg.x
module main

export struct T {
    a: float,
    b: int64,
    c: string,
    d: byte,
}

let a = [1, 2, 3]

export let mutable nil_val: [integer]

function arraycmptest() {
    if nil_val != nil {
        println("fail1:", nil_val, "!= nil")
        panic("bigalg")
    }
    if nil != nil_val {
        println("fail2: nil !=", nil_val)
        panic("bigalg")
    }
    if a == nil or nil == a {
        println("fail3:", a, "== nil")
        panic("bigalg")
    }
}

export function same_array(mutable a: [integer], mutable b: [integer]) -> boolean {
    if a.length() != b.length() or a.capacity() != b.capacity() {
        return false
    }
    if a.length() > 0 and &a[0] != &b[0] {
        return false
    }
    return true
}

let t = T { a: 1.5, b: 123, c: "hello", d: 255 }

let mt = ({integer: T})::new()

let ma = ({integer: [integer]})::new()

function maptest() {
    mt[0] = t
    let t1 = mt[0]
    if t1.a != t.a or t1.b != t.b or t1.c != t.c or t1.d != t.d {
        println("fail: map val struct", t1.a, t1.b, t1.c, t1.d)
        panic("bigalg")
    }
    ma[1] = a
    let a1 = ma[1]
    if not same_array(a, a1) {
        println("fail: map val array", a, a1)
        panic("bigalg")
    }
}

let ct = Channel<T>::new()

let ca = Channel<[integer]>::new()

function send() {
    ct.send(t)
    ca.send(a)
}

function chantest() {
    concurrently { send() }
    let t1 = ct.receive()
    if t1.a != t.a or t1.b != t.b or t1.c != t.c or t1.d != t.d {
        println("fail: map val struct", t1.a, t1.b, t1.c, t1.d)
        panic("bigalg")
    }
    let a1 = ca.receive()
    if not same_array(a, a1) {
        println("fail: map val array", a, a1)
        panic("bigalg")
    }
}

export struct E {}

let mutable e: E

function interfacetest() {
    let mutable i: any = nil
    i = a
    let mutable a1 = assert_as<[integer]>(i)
    if not same_array(a, a1) {
        println("interface <-> []int", a, a1)
        panic("bigalg")
    }
    let mutable pa = &([integer])::zero()
    *pa = a
    i = pa
    a1 = *assert_as<&[integer]>(i)
    if not same_array(a, a1) {
        println("interface <-> *[]int", a, a1)
        panic("bigalg")
    }
    i = t
    let t1 = assert_as<T>(i)
    if t1.a != t.a or t1.b != t.b or t1.c != t.c or t1.d != t.d {
        println("interface <-> struct", t1.a, t1.b, t1.c, t1.d)
        panic("bigalg")
    }
    i = e
    let e1 = assert_as<E>(i)
    _ = e1
}

function main() {
    arraycmptest()
    maptest()
    chantest()
    interfacetest()
}
