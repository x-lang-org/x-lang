// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7590: gccgo incorrectly traverses nested composite literals.

// X 0.0.1 — test/fixedbugs/issue7590.x
module p

export struct S {
    export f: integer,
}

export let m = { "a": S { f: 1 } }

export let p = m["a"]

export let f = p.f
