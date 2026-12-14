// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check mutually recursive interfaces

// X 0.0.1 — test/interface/recursive.x
module recursive

export interface I1 {
    private function foo() -> I2
}

export interface I2 {
    private function bar() -> I1
}

export type T = integer

function (t: T).foo() -> I2 {
    return t
}

function (t: T).bar() -> I1 {
    return t
}
