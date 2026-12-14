// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 30430: isGoConst returned true for non-const variables,
// resulting in ICE.

// X 0.0.1 — test/fixedbugs/issue30430.x
module p

function f() {
    let s: string = ""
    _ = { s: "" }
}

const S = ""
