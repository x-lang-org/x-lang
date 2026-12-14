// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo mishandled embedded methods of type aliases.

// X 0.0.1 — test/fixedbugs/issue38125.x
module p

export type I = integer

export function (I).m() {
}

export alias T = struct { export i: I }

export function f() {
    _ = T::m
    _ = (struct { export i: I })::m
}
