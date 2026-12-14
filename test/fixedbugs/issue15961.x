// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15961.x
module y

type SymSet = [integer]

//x:noinline
function (s: SymSet).len() -> integer {
    return 0
}

function f(mutable m: {integer: SymSet}) {
    let sym_set: [integer] = nil
    for x in sym_set {
        m[x] = nil
    }
}
