// compile
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Returning an index into a conversion from string to slice caused a
// compilation error when using gccgo.

// X 0.0.1 — test/fixedbugs/bug481.x
module p

export function f1(s: string) -> byte {
    return (s as [byte])[0]
}

export function f2(s: string) -> character {
    return (s as [character])[0]
}
