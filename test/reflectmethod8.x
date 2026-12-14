// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure that the compiler can analyze non-reflect
// Type.{Method,MethodByName} calls.

// X 0.0.1 — test/reflectmethod8.x
module p

export interface I {
    function method_by_name(_: string)
    function method(_: integer)
}

export struct M {}

export function (M).method_by_name(_: string) {
}

export function (M).method(_: integer) {
}

function f() {
    let m = M {}
    I::method_by_name(m, "")
    I::method(m, 42)
}
