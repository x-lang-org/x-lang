// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue57184.x
module main

import log
import reflect
import sort

function main() {
    const LENGTH = 257
    let mutable x = ([int64])::with_length(LENGTH)
    {
        let mutable i = 0
        while i < LENGTH {
            x[i] = (i as int64) * 27644437 % (LENGTH as int64)
            i += 1
        }
    }
    let is_less_static = function(i: integer, j: integer) -> boolean {
        return x[i] < x[j]
    }
    let is_less_reflect = assert_as<(integer, integer) -> boolean>(reflect::make_func(reflect::type_of(is_less_static), function(args: [reflect::Value]) -> [reflect::Value] {
        let i = args[0].int()
        let j = args[1].int()
        let b = x[i] < x[j]
        return [reflect::value_of(b)]
    }).interface())
    sort::slice_stable(x, is_less_reflect)
    {
        let mutable i = 0
        while i < LENGTH - 1 {
            if x[i] >= x[i + 1] {
                log::fatalf("not sorted! (length=%v, idx=%v)\n%v\n", LENGTH, i, x)
            }
            i += 1
        }
    }
}
