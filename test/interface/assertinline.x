// errorcheck -0 -d=typeassert
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/interface/assertinline.x
module p

function assertptr(x: any) -> &integer {
    return assert_as<&integer>(x)
}

function assertptr2(x: any) -> (&integer, boolean) {
    let (z, ok) = try_as<&integer>(x)
    return (z, ok)
}

function assertfunc(x: any) -> () -> unit {
    return assert_as<() -> unit>(x)
}

function assertfunc2(x: any) -> (() -> unit, boolean) {
    let (z, ok) = try_as<() -> unit>(x)
    return (z, ok)
}

function assertstruct(x: any) -> struct { int: &integer } {
    return assert_as<struct { int: &integer }>(x)
}

function assertstruct2(x: any) -> (struct { int: &integer }, boolean) {
    let (z, ok) = try_as<struct { int: &integer }>(x)
    return (z, ok)
}

function assertbig(x: any) -> complex64 {
    return assert_as<complex64>(x)
}

function assertbig2(x: any) -> (complex64, boolean) {
    let (z, ok) = try_as<complex64>(x)
    return (z, ok)
}

function assertbig2ok(x: any) -> (complex64, boolean) {
    let (_, ok) = try_as<complex64>(x)
    return (0, ok)
}

function assertslice(x: any) -> [integer] {
    return assert_as<[integer]>(x)
}

function assertslice2(x: any) -> ([integer], boolean) {
    let (z, ok) = try_as<[integer]>(x)
    return (z, ok)
}

function assertslice2ok(x: any) -> ([integer], boolean) {
    let (_, ok) = try_as<[integer]>(x)
    return (nil, ok)
}

export interface I {
    private function foo()
}

function assert_inter(x: any) -> I {
    return assert_as<I>(x)
}

function assert_inter2(x: any) -> (I, boolean) {
    let (z, ok) = try_as<I>(x)
    return (z, ok)
}
