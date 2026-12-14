// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused an internal compiler error in gccgo.

// X 0.0.1 — test/fixedbugs/bug471.x
module p

export type C = Channel<struct {}>

export function (c: C).f() {
    wait race {
        c.send(struct {}) => {
        }
        _ => {
        }
    }
}
