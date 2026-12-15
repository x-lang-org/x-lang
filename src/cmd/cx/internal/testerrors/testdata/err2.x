// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import unsafe

function main() {
    let mutable s = ""
    _ = s
    C::malloc(s)
    let mutable x = (nil as (&C::Bar_t))
    C::foop = x
    let mutable x1: C::Ushort = nil
    x1 = (0 as integer)
    _ = C::fopen()
    let mutable x2: character = '✈'
    _ = C::transform(x2)
    _ = "uc"
    _ = "sc"
    _ = "us"
    _ = "ui"
    _ = "ul"
    _ = "ll"
    _ = "ull"
    _ = "cf"
    _ = "cd"
    {
        type V = [byte; 0]
        let mutable f_1 = function(mutable p: &&V) {
            C::f(((p as unsafe::Pointer) as (&&C::V)))
        }
        let mutable p_1: &V = nil
        f_1(&p_1)
    }
    _ = C::fvi(1)
    {
        type X = &C::Int
        let mutable p_2: &X = nil
        C::fppi(p_2)
    }
    _ = function(mutable i: integer) -> integer {
        return C::i + 1
    }
    _ = function(mutable i_1: integer) {
        C::fi(i_1)
    }
    C::fi = C::fi
}
