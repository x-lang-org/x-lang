// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18640.x
module p

alias A = B

struct B {
    a: &A,
}

struct C {
    d: &D,
}

alias D = C
