// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/interface/embed3.dir/embed0.x
module p

export interface I1 {
    function foo(_: integer)
}

export interface I2 {
    private function foo(_: integer)
}

export type M1 = integer

function (M1).foo() {
}

export type M2 = integer

function (M2).foo(_: integer) {
}
