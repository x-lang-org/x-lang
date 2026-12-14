// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23504.x
module p

function f() {
    let b: boolean = false
    let b2 = (b or (b and not b)) and not b
    let b3 = b2 or b
    while (b3 or b2) and not b2 and b {
    }
}
