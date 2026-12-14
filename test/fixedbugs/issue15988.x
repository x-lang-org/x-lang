// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15988.x
module p

function f(mutable p: [integer], q: [integer]) {
    p = q.appending(5)
    sink = &p
}

let mutable sink: &[integer]
