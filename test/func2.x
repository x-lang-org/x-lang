// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test function signatures.
// Compiled but not run.

// X 0.0.1 — test/func2.x
module main

type T1 = integer

type T2 = integer

type T3 = integer

extern function f1(_: T1, _: T2, _: T3)

extern function f2(t1: boolean, t2: boolean, t3: boolean)

extern function f3(t1: T3, t2: T3, x: T3)

extern function f4(_: T1, _: &T3)

extern function (x: &T1).f5(y: [T2]) -> (T1, &T3)

extern function f6() -> (integer, &string)

extern function f7(_: &T2, _: T3)

extern function f8(os: integer) -> integer

function f9(os: integer) -> integer {
    return os
}

function f10(err: Error) -> Error {
    return err
}

function f11(t1: string) -> string {
    return t1
}
