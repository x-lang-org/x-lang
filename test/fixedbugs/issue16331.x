// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Perform tracebackdefers with a deferred reflection method.

// X 0.0.1 — test/fixedbugs/issue16331.x
module main

import reflect

export struct T {}

export function (T).m() {
}

export function f(args: [reflect::Value]) -> [reflect::Value] {
    return nil
}

function main() {
    let done = Channel<boolean>::new()
    concurrently { function() {
        let t = reflect::type_of(nil as () -> unit)
        let f_1 = assert_as<() -> unit>(reflect::make_func(t, f).interface())
        defer f_1()
        growstack(10000)
        done.send(true)
    }() }
    done.receive()
    concurrently { function() {
        let f_1 = assert_as<() -> unit>(reflect::value_of(T {}).method(0).interface())
        defer f_1()
        growstack(10000)
        done.send(true)
    }() }
    done.receive()
}

function growstack(x: integer) {
    if x == 0 {
        return
    }
    growstack(x - 1)
}
