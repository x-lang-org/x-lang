// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that method calls through an interface always
// call the locally defined method localT.m independent
// at which embedding level it is and in which order
// embedding is done.

// X 0.0.1 — test/fixedbugs/bug424.dir/main.x
module main

import "./lib"
import reflect
import fmt

interface LocalI {
    private function m() -> string
}

struct LocalT {}

function (t: &LocalT).m() -> string {
    return "main.localT.m"
}

struct MyT1 {
    local_t: LocalT,
}

function (self_recv: &MyT1).m() -> string {
    return self_recv.local_t.m()
}

struct MyT2 {
    local_t: LocalT,
    export t: lib::T,
}

function (self_recv: &MyT2).m() -> string {
    return self_recv.local_t.m()
}

struct MyT3 {
    export t: lib::T,
    local_t: LocalT,
}

function (self_recv: &MyT3).m() -> string {
    return self_recv.local_t.m()
}

function main() {
    let mutable i: LocalI = nil
    i = &LocalT {}
    if i.m() != "main.localT.m" {
        println("BUG: localT:", i.m(), "called")
    }
    i = &MyT1 {}
    if i.m() != "main.localT.m" {
        println("BUG: myT1:", i.m(), "called")
    }
    i = &MyT2 {}
    if i.m() != "main.localT.m" {
        println("BUG: myT2:", i.m(), "called")
    }
    let mutable t3 = &MyT3 {}
    if t3.local_t.m() != "main.localT.m" {
        println("BUG: t3:", t3.local_t.m(), "called")
    }
    i = &MyT3 {}
    if i.m() != "main.localT.m" {
        let t = reflect::type_of(i)
        let n = t.num_method()
        {
            let mutable j = 0
            while j < n {
                let m = t.method(j)
                fmt::printf("#%d: %s.%s %s\n", j, m.pkg_path, m.name, m.type)
                j += 1
            }
        }
        println("BUG: myT3:", i.m(), "called")
    }
    let mutable t4: struct { local_t: LocalT, export t: lib::T } = struct { local_t: LocalT, export t: any } {}
    if t4.local_t.m() != "main.localT.m" {
        println("BUG: t4:", t4.local_t.m(), "called")
    }
    i = &t4
    if i.m() != "main.localT.m" {
        println("BUG: myT4:", i.m(), "called")
    }
    let mutable t5: struct { export t: lib::T, local_t: LocalT } = struct { export t: any, local_t: LocalT } {}
    if t5.local_t.m() != "main.localT.m" {
        println("BUG: t5:", t5.local_t.m(), "called")
    }
    i = &t5
    if i.m() != "main.localT.m" {
        println("BUG: myT5:", i.m(), "called")
    }
}
