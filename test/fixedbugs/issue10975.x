// errorcheck -lang=go1.17
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10975: Returning an invalid interface would cause
// `internal compiler error: getinarg: not a func`.

// X 0.0.1 — test/fixedbugs/issue10975.x
module main

export interface I = integer

export function new() -> I {
    return struct {}
}
