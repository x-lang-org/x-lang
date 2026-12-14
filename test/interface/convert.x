// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test all the different interface conversion runtime functions.

// X 0.0.1 — test/interface/convert.x
module main

export interface Stringer {
    function string() -> string
}

export interface StringLengther {
    function string() -> string
    function length() -> integer
}

export interface Empty {}

export type T = string

export function (t: T).string() -> string {
    return t as string
}

export function (t: T).length() -> integer {
    return t.length()
}

export type U = string

export function (u: U).string() -> string {
    return u as string
}

let t = "hello" as T

let u = "goodbye" as U

let mutable e: Empty

let s: Stringer = t

let sl: StringLengther = t

let mutable i: integer

let mutable ok: boolean

function hello(s: string) {
    if s != "hello" {
        println("not hello: ", s)
        panic("fail")
    }
}

function five(i: integer) {
    if i != 5 {
        println("not 5: ", i)
        panic("fail")
    }
}

function true_val(ok: boolean) {
    if not ok {
        panic("not true")
    }
}

function false_val(ok: boolean) {
    if ok {
        panic("not false")
    }
}

function main() {
    s = t
    hello(s.string())
    t = assert_as<T>(s)
    hello(t.string())
    e = t
    t = assert_as<T>(e)
    hello(t.string())
    sl = t
    hello(sl.string())
    five(sl.length())
    s = sl
    hello(s.string())
    sl = assert_as<StringLengther>(s)
    hello(sl.string())
    five(sl.length())
    e = s
    hello((assert_as<T>(e)).string())
    s = assert_as<Stringer>(e)
    hello(s.string())
    (t, ok) = try_as<T>(s)
    true(ok)
    hello(t.string())
    (_, ok) = try_as<U>(s)
    false(ok)
    (sl, ok) = try_as<StringLengther>(s)
    true(ok)
    hello(sl.string())
    five(sl.length())
    s = u
    (sl, ok) = try_as<StringLengther>(s)
    false(ok)
    (t, ok) = try_as<T>(e)
    true(ok)
    hello(t.string())
    (i, ok) = try_as<integer>(e)
    false(ok)
    (sl, ok) = try_as<StringLengther>(e)
    true(ok)
    hello(sl.string())
    five(sl.length())
    e = u
    (sl, ok) = try_as<StringLengther>(e)
    false(ok)
}
