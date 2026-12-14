// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46720.x
module p

function f() {
    let nonce = ([byte])::with_length(24)
    g(nonce as &[byte; 24])
}

//x:noinline
function g(_: &[byte; 24]) {
}
