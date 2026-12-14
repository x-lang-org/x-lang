// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure return values aren't scanned until they
// are initialized, when calling functions and methods
// via reflect.

// X 0.0.1 — test/fixedbugs/issue27695b.x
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

function f(d: () -> &byte) -> &byte {
    g(bad_ptr)
    return d()
}

//x:noinline
function g(x: uintptr) {
}

export struct T {}

export function (t: &T).foo() -> &byte {
    runtime::gc()
    return nil
}

function main() {
    let d = assert_as<() -> &byte>(reflect::make_func(reflect::type_of(function() -> &byte {
        return nil
    }), function(args: [reflect::Value]) -> [reflect::Value] {
        runtime::gc()
        return [reflect::value_of(nil as &byte)]
    }).interface())
    f(d)
    let e = assert_as<() -> &byte>(reflect::value_of(&T {}).method(0).interface())
    f(e)
}
