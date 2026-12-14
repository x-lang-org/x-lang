// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that initialization loops are caught
// and that the errors print correctly.

// X 0.0.1 — test/initloop.x
module main

let x: integer = a

let a: integer = b

let b: integer = c

let c: integer = a
