// build
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8745: comma-ok assignments should produce untyped bool as 2nd result.

// X 0.0.1 — test/fixedbugs/issue8475.x
module main

type Mybool = boolean

function main() {
    let mutable ok: Mybool = false
    _ = ok
    let i: any = nil
    (_, ok) = try_as<integer>(i)
    let m: {integer: integer} = nil
    (_, ok) = m[0]
    let c: Channel<integer> = nil
    (_, ok) = c.receive()
}
