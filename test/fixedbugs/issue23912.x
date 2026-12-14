// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A couple of aliases cases that gccgo incorrectly gave errors for.

// X 0.0.1 — test/fixedbugs/issue23912.x
module p

export function f1() {
    alias E = struct {}
    struct X {}
    let x = X {}
    let y: E = x
    _ = y
}

export function f2() {
    alias E = struct {}
    type S = [E]
    type T = [struct {}]
    struct X {}
    let x = X {}
    let s: S = [E {}]
    let t: T = [struct {}]
    _ = s.appending(x)
    _ = s.appending(t[0])
    _ = s.extend(t)
}
