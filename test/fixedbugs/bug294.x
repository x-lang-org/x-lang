// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/800

// X 0.0.1 — test/fixedbugs/bug294.x
module main

let mutable log: string

export type T = integer

function (t: T).a(s: string) -> T {
    log += "a(" + s + ")"
    return t
}

function (T).b(s: string) -> string {
    log += "b"
    return s
}

export type F = (string) -> F

function a(s: string) -> F {
    log += "a(" + s + ")"
    return a as F
}

function b(s: string) -> string {
    log += "b"
    return s
}

export interface I {
    private function a(s: string) -> I
    private function b(s: string) -> string
}

export type T1 = integer

function (t: T1).a(s: string) -> I {
    log += "a(" + s + ")"
    return t
}

function (T1).b(s: string) -> string {
    log += "b"
    return s
}

let ok = true

function bad() {
    if not ok {
        println("BUG")
        ok = false
    }
    println(log)
}

function main() {
    let t: T = 0
    {
        t.a("1").a(t.b("2"))
        if log != "a(1)ba(2)" {
            bad()
        }
    }
    log = ""
    {
        a("3")(b("4"))(b("5"))
        if log != "a(3)ba(4)ba(5)" {
            bad()
        }
    }
    log = ""
    let i: I = 0 as T1
    {
        i.a("6").a(i.b("7")).a(i.b("8")).a(i.b("9"))
        if log != "a(6)ba(7)ba(8)ba(9)" {
            bad()
        }
    }
}
