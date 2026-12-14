// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure return values aren't scanned until they
// are initialized, when calling functions and methods
// via reflect.

// X 0.0.1 — test/fixedbugs/issue27695c.x
module main

import io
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

function f(d: (Error) -> Error) -> Error {
    g(bad_ptr, bad_ptr, bad_ptr, bad_ptr)
    return d(io::eof)
}

//x:noinline
function g(x: uintptr, y: uintptr, z: uintptr, w: uintptr) {
}

export struct T {}

export function (t: &T).foo(e: Error) -> Error {
    runtime::gc()
    return e
}

function main() {
    let d = assert_as<(Error) -> Error>(reflect::make_func(reflect::type_of(function(e: Error) -> Error {
        return e
    }), function(args: [reflect::Value]) -> [reflect::Value] {
        runtime::gc()
        return args
    }).interface())
    f(d)
    let x = assert_as<(Error) -> Error>(reflect::value_of(&T {}).method(0).interface())
    f(x)
}
