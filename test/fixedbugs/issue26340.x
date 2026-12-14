// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo did not permit omitting the type of a composite literal
// element when one of the middle omitted types was a pointer type.

// X 0.0.1 — test/fixedbugs/issue26340.x
module p

export type S = [T]

export struct T {
    x: integer,
}
