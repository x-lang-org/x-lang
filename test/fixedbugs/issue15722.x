// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Checks to make sure that the compiler can catch a specific invalid
// method type expression. NB: gccgo and gc have slightly different
// error messages, hence the generic test for 'method' and not something
// more specific.

// X 0.0.1 — test/fixedbugs/issue15722.x
module issue15722

export type T = integer

export type P = &T

function (T).t() {
}

function _(p: P) {
    p.t(p)
}
