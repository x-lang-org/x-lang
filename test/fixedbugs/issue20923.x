// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20923: gccgo failed to compile parenthesized select case expressions.

// X 0.0.1 — test/fixedbugs/issue20923.x
module p

export function f(c: Channel<boolean>) {
    wait race {
        c.receive() => {
        }
        _ = c.receive() => {
        }
        (_, _) = c.receive() => {
        }
        c.send(true) => {
        }
        _ => {
        }
    }
}
