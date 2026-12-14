// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for issue 471. This file shouldn't compile.

// X 0.0.1 — test/fixedbugs/bug238.x
module main

const A: &integer = 1

const B: [integer; 2] = 2

const C: {integer: integer} = 3

const D: Channel<integer> = 4

const E: () -> unit = 5

const F: struct {} = 6

const G: any = 7

const H: boolean = false

const I: integer = 2

const J: float = 5
