// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug201.x
module main

export struct T1 {
    x: integer,
    y: integer,
}

export struct T2 {
    z: byte,
    w: byte,
}

export type T3 = T1

export type MyInt = integer

function (MyInt).m(_: &T1) {
}

function main() {
    {
        let i: any = &T1 {}
        let (_, ok1) = try_as<&T1>(i)
        let (_, ok2) = try_as<&T2>(i)
        let (_, ok3) = try_as<&T3>(i)
        if not ok1 or ok2 or ok3 {
            println("*T1", ok1, ok2, ok3)
            panic("fail")
        }
    }
    {
        let i: any = 0 as MyInt
        let (_, ok1) = try_as<interface { private function m(_: &T1) }>(i)
        let (_, ok2) = try_as<interface { private function m(_: &T2) }>(i)
        let (_, ok3) = try_as<interface { private function m(_: &T3) }>(i)
        if not ok1 or ok2 or ok3 {
            println("T", ok1, ok2, ok3)
            panic("fail")
        }
    }
}
