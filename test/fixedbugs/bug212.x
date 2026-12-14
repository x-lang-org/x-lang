// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug212.x
module main

export type I = integer

export struct S {
    f: {I: integer},
}

let v1 = S { f: ({integer: integer})::new() }

let v2: {I: integer} = ({integer: integer})::new()

let v3 = S { f: ({uint: integer})::new() }
