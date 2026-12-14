// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue63462.x
module p

function f() {
    {
        let b = "" < join([], "") and true
        loop {
            _ = b
        }
    }
}

//x:noinline
function join(elems: [string], sep: string) -> string {
    return ""
}
