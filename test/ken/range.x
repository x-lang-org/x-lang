// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test 'for range' on arrays, slices, and maps.

// X 0.0.1 — test/ken/range.x
module main

const SIZE = 16

let mutable a: [byte; SIZE]

let mutable p: [byte]

let mutable m: {integer: byte}

function f(k: integer) -> byte {
    return (k * 10007 % SIZE) as byte
}

function init() {
    p = ([byte])::with_length(SIZE)
    m = ({integer: byte})::new()
    {
        let mutable k = 0
        while k < SIZE {
            let v = f(k)
            a[k] = v
            p[k] = v
            m[k] = v
            k += 1
        }
    }
}

function main() {
    let mutable i: integer = 0
    i = 0
    for k in 0..<a.length() {
        let v = a[k]
        if v != f(k) {
            println("key array range", k, v, a[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key array size", i)
        panic("fail")
    }
    i = 0
    for k in 0..<p.length() {
        let v = p[k]
        if v != f(k) {
            println("key pointer range", k, v, p[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key pointer size", i)
        panic("fail")
    }
    i = 0
    for k in m.keys() {
        let v = m[k]
        if v != f(k) {
            println("key map range", k, v, m[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key map size", i)
        panic("fail")
    }
    i = 0
    for (k, v) in a {
        if v != f(k) {
            println("key:value array range", k, v, a[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key:value array size", i)
        panic("fail")
    }
    i = 0
    for (k, v) in p {
        if v != f(k) {
            println("key:value pointer range", k, v, p[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key:value pointer size", i)
        panic("fail")
    }
    i = 0
    for (k, v) in m {
        if v != f(k) {
            println("key:value map range", k, v, m[k])
            panic("fail")
        }
        i += 1
    }
    if i != SIZE {
        println("key:value map size", i)
        panic("fail")
    }
}
