// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug350.x
module main

export type T = integer

function (T).m() {
}

function (T).m() {
}

function (&T).p() {
}

function (&T).p() {
}
