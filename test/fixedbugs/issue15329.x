// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Previously, cmd/compile would rewrite
//
//     check(unsafe.Pointer(testMeth(1).Pointer()), unsafe.Pointer(testMeth(2).Pointer()))
//
// to
//
//     var autotmp_1 uintptr = testMeth(1).Pointer()
//     var autotmp_2 uintptr = testMeth(2).Pointer()
//     check(unsafe.Pointer(autotmp_1), unsafe.Pointer(autotmp_2))
//
// However, that means autotmp_1 is the only reference to the int
// variable containing the value "1", but it's not a pointer type,
// so it was at risk of being garbage collected by the evaluation of
// testMeth(2).Pointer(), even though package unsafe's documentation
// says the original code was allowed.
//
// Now cmd/compile rewrites it to
//
//     var autotmp_1 unsafe.Pointer = unsafe.Pointer(testMeth(1).Pointer())
//     var autotmp_2 unsafe.Pointer = unsafe.Pointer(testMeth(2).Pointer())
//     check(autotmp_1, autotmp_2)
//
// to ensure the pointed-to variables are visible to the GC.

// X 0.0.1 — test/fixedbugs/issue15329.x
module main

import fmt
import reflect
import runtime
import unsafe

function main() {
    check(test_meth(1).pointer() as unsafe::Pointer, test_meth(2).pointer() as unsafe::Pointer)
    check(reflect::Value::pointer(test_meth(1)) as unsafe::Pointer, reflect::Value::pointer(test_meth(2)) as unsafe::Pointer)
    check(test_inter(1).pointer() as unsafe::Pointer, test_inter(2).pointer() as unsafe::Pointer)
    check(test_func(1)() as unsafe::Pointer, test_func(2)() as unsafe::Pointer)
}

function check(p: unsafe::Pointer, q: unsafe::Pointer) {
    let a = *(p as &integer)
    let b = *(q as &integer)
    if a != 1 or b != 2 {
        fmt::printf("got %v, %v; expected 1, 2\n", a, b)
    }
}

function test_meth(mutable x: integer) -> reflect::Value {
    runtime::gc()
    return reflect::value_of(&x)
}

export interface Pointerer {
    function pointer() -> uintptr
}

function test_inter(x: integer) -> Pointerer {
    return test_meth(x)
}

function test_func(x: integer) -> () -> uintptr {
    return test_meth(x).pointer
}
