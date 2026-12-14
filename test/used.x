// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/used.x
module p

import unsafe

export const C = 1

let mutable x: integer

let mutable x1: integer

let mutable x2: integer

let mutable b: boolean

let mutable s: string

let mutable c: Channel<integer>

let mutable cp: complex64

let mutable slice: [integer]

let mutable array: [integer; 2]

let mutable bytes: [byte]

let mutable runes: [character]

let mutable r: character

function f0() {
}

function f1() -> integer {
    return 1
}

function f2() -> (integer, integer) {
    return (1, 1)
}

export struct T {
    export x: integer,
}

export function (T).m1() -> integer {
    return 1
}

export function (T).m0() {
}

export function (T).m() {
}

let mutable t: T

let mutable tp: &T

export interface I {
    function m()
}

let mutable i: I

let mutable m: {integer: integer}

function _() {
    x1
    nil
    C
    1
    x + x
    x - x
    x | x
    "a" + s
    &x
    b and b
    slice.appending(1)
    bytes as string
    runes as string
    f0()
    f1()
    f2()
    _ = f0()
    _ = f1()
    (_, _) = f2()
    _ = f2()
    _ = (f1(), 0)
    T::m0
    t.m0
    cap
    slice.capacity()
    c.close()
    _ = c.close()
    function() {
    }
    X {}
    ({string: integer})::new()
    struct {}
    ([integer; 1])::zero()
    nil as [integer]
    &struct {}
    x as float32
    t as I
    x as integer
    slice.copy_from(slice)
    _ = slice.copy_from(slice)
    m.remove(1)
    _ = m.remove(1)
    t.x
    tp.x
    t.m
    I::m
    assert_as<T>(i)
    x == x
    x != x
    x != x
    x < x
    x >= x
    x > x
    *tp
    slice[0]
    m[1]
    slice.length()
    Channel<integer>::new()
    ({integer: integer})::new()
    ([integer])::with_length(1)
    x * x
    x / x
    x % x
    x << x
    x >> x
    x & x
    x & ~x
    &integer::zero()
    not b
    ~x
    +x
    -x
    b or b
    panic(1)
    _ = panic(1)
    print(1)
    _ = print(1)
    println(1)
    _ = println(1)
    c.send(1)
    slice[1..<1]
    array[1..<1]
    s[1..<1]
    slice[1..<1].clip()
    array[1..<1].clip()
    recover()
    c.receive()
    r as string
    0
    cp.real()
    cp.imag()
    complex(1, 2)
    unsafe::alignof(t.x)
    unsafe::offsetof(t.x)
    unsafe::sizeof(t)
    _ = int_val
    x
    _ = &Len::zero()
    _ = &integer::zero()
}
