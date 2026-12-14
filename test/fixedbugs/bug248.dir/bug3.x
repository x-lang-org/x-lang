// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug248.dir/bug3.x
module main

import "./bug0" as p0
import "./bug1" as p1
import reflect
import strings

let mutable v0: p0::T

let mutable v1: p1::T

export interface I0 {
    function m(_: p0::T)
}

export interface I1 {
    function m(_: p1::T)
}

type T0 = integer

export function (T0).m(_: p0::T) {
}

type T1 = float

export function (T1).m(_: p1::T) {
}

let i0: I0 = 0 as T0

let i1: I1 = 0 as T1

let p0i: p0::I = 0 as T0

let p1i: p1::I = 0 as T1

function main() {
    {
        let s = reflect::type_of(v0).pkg_path()
        if not strings::has_suffix(s, "/bug0") and not strings::has_prefix(s, "bug0") {
            println("bad v0 path", s.length(), s)
            panic("fail")
        }
    }
    {
        let s = reflect::type_of(v1).pkg_path()
        if not strings::has_suffix(s, "/bug1") and not strings::has_prefix(s, "bug1") {
            println("bad v1 path", s)
            panic("fail")
        }
    }
    let mutable i: any = 0 as T0
    {
        let (_, ok) = try_as<I1>(i)
        if ok {
            println("used t0 as i1")
            panic("fail")
        }
    }
    {
        let (_, ok) = try_as<p1::I>(i)
        if ok {
            println("used t0 as p1.I")
            panic("fail")
        }
    }
    i = 1 as T1
    {
        let (_, ok) = try_as<I0>(i)
        if ok {
            println("used t1 as i0")
            panic("fail")
        }
    }
    {
        let (_, ok) = try_as<p0::I>(i)
        if ok {
            println("used t1 as p0.I")
            panic("fail")
        }
    }
    {
        let mutable j = 0
        while j < 3 {
            when j is {
                0 => {
                    i = p0::T {}
                }
                1 => {
                    i = p1::T {}
                }
                2 => {
                    i = 3.14
                }
            }
            when i is {
                p0::T => {
                    if j != 0 {
                        println("type switch p0.T")
                        panic("fail")
                    }
                }
                p1::T => {
                    if j != 1 {
                        println("type switch p1.T")
                        panic("fail")
                    }
                }
                _ => {
                    if j != 2 {
                        println("type switch default", j)
                        panic("fail")
                    }
                }
            }
            j += 1
        }
    }
}
