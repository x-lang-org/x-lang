// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/typeswitch2.x
module main

import fmt

function f<T>(i: any) {
    {
        let x = i
        when x is {
            T as x => {
                fmt::println("T", x)
            }
            integer as x => {
                fmt::println("int", x)
            }
            int32 | int16 as x => {
                fmt::println("int32/int16", x)
            }
            struct { a: T, b: T } as x => {
                fmt::println("struct{T,T}", x.a, x.b)
            }
            _ => {
                fmt::println("other", x)
            }
        }
    }
}

function main() {
    f<float>(6 as float)
    f<float>(7 as integer)
    f<float>(8 as int32)
    f<float>(struct { a: float, b: float } { a: 1, b: 2 })
    f<float>(9 as int8)
    f<int32>(7 as int32)
    f<integer>(7 as int32)
    f<any>(10 as integer)
    f<interface { function m() }>(11 as integer)
}
