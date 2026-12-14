// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54307.x
module p

function f<Int: integer, Uint: uint>() {
    _ = (-1) as Int as uint
    _ = ((0 as Uint) - 1) as uint
}

function g<StringValue: string>() {
    _ = ("" as StringValue)[100]
}
