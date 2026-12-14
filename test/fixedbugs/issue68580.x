// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68580.x
module main

export alias A<P> = struct { _p: P }

export type N<P> = A<P>

function f<P>(_: N<P>) {
}
