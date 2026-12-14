// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43701.x
module p

function f() {
    let st = struct { s: string, i: int16 } {}
    _ = function() {
        let mutable m: {int16: integer} = nil
        m[st.i] = 0
    }
}
