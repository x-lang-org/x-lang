// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18655.x
module p

export struct T {}

export alias A = T

export alias B = T

function (T).m() {
}

function (T).m() {
}

function (A).m() {
}

function (A).m() {
}

function (B).m() {
}

function (B).m() {
}

function (&T).m() {
}

function (&A).m() {
}

function (&B).m() {
}
