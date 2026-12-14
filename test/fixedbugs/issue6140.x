// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6140: compiler incorrectly rejects method values
// whose receiver has an unnamed interface type.

// X 0.0.1 — test/fixedbugs/issue6140.x
module p

export type T = &interface { private function m() -> integer }

let mutable x: T

let mutable y: interface { private function m() -> integer }

export interface I {
    function string() -> string
}

let mutable z: &struct { export i: I }
