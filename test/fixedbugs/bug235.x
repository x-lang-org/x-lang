// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// used to crash the compiler

// X 0.0.1 — test/fixedbugs/bug235.x
module bug235

export struct T {
    x: [byte; 4],
}

let mutable p: &T

let v = *p
