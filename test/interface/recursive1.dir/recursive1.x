// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Mutually recursive type definitions imported and used by recursive1.go.

// X 0.0.1 — test/interface/recursive1.dir/recursive1.x
module p

export interface I1 {
    function f() -> I2
}

export interface I2 extends I1 {}
