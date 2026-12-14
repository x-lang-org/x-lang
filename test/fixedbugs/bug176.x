// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug176.x
module main

let mutable x: integer

let a = [1]

let b = ([integer; 1]) { 1 }

let c = { x: 1 }
