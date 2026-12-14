// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21770: gccgo incorrectly accepts "p.f = 0" where p is **struct

// X 0.0.1 — test/fixedbugs/issue21770.x
module p

export type PP = &&struct { f: integer }

function f() {
    let mutable p: &&struct { f: integer } = nil
    p.f = 0
    let mutable p2: PP = nil
    p2.f = 0
}
