// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue10441.x
module p

function bar() {
    let mutable f = function() {
    }
    foo(&f)
}

//x:noinline
function foo(f: &() -> unit) -> () -> unit {
    return *f
}
