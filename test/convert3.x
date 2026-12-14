// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify allowed and disallowed conversions.
// Does not compile.

// X 0.0.1 — test/convert3.x
module main

let mutable c: Channel<integer>

let d1: Channel<integer> = c

let d2 = c as Channel<integer>

let mutable e: &[integer; 4]

let f1: [integer] = e[0..]

let f2 = e[0..] as [integer]

let g = nil as [integer]

export type H = [integer]

export type J = [integer]

let mutable h: H

let j1: J = h

let j2 = h as J
