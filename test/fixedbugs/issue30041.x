// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 30041: copying results of a reflect-generated
// call on stack should not have write barrier.

// X 0.0.1 — test/fixedbugs/issue30041.x
module main

import reflect
import runtime
import unsafe

let mutable bad_ptr: uintptr

let mutable sink: [byte]

function init() {
    let mutable b = ([byte])::with_length((1 << 16) - 1)
    sink = b
    bad_ptr = ((&b[b.length() - 1]) as unsafe::Pointer as uintptr) + 1
}

type Ft = () -> &integer

let mutable fn: Ft

function rf(_: [reflect::Value]) -> [reflect::Value] {
    let a = reflect::value_of(nil as &integer)
    return [a]
}

export const N = 1000

function main() {
    fn = assert_as<Ft>(reflect::make_func(reflect::type_of(fn), rf).interface())
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                runtime::gc()
                i += 1
            }
        }
    }() }
    let mutable x: [uintptr; 10] = ([uintptr; 10])::zero()
    for i in 0..<x.length() {
        x[i] = bad_ptr
    }
    {
        let mutable i = 0
        while i < N {
            runtime::gosched()
            use(x)
            fn()
            i += 1
        }
    }
}

//x:noinline
function use(_: [uintptr; 10]) {
}
