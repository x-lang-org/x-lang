// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 7366: generates a temporary with ideal type
// during comparison of small structs.

// X 0.0.1 — test/fixedbugs/issue7366.x
module main

export struct T {
    data: [byte; 10],
}

function main() {
    let a = T {}
    let b = T {}
    if a == b {
    }
}
