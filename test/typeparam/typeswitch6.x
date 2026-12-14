// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/typeswitch6.x
module main

function f<T>(i: any) {
    when i is {
        T => {
            println("T")
        }
        integer => {
            println("int")
        }
        _ => {
            println("other")
        }
    }
}

type Myint = integer

function (Myint).foo() {
}

function main() {
    f<any>(nil)
    f<any>(6)
    f<interface { private function foo() }>(nil)
    f<interface { private function foo() }>(7)
    f<interface { private function foo() }>(8 as Myint)
}
