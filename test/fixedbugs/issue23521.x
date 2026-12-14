// errorcheck -0 -m
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 23521: improve early DCE for if without explicit else.

// X 0.0.1 — test/fixedbugs/issue23521.x
module p

//x:noinline
function nonleaf() {
}

const TRUTH = true

function f() -> integer {
    if TRUTH {
        return 0
    }
    nonleaf()
    loop {
        panic("")
    }
}

function g() -> integer {
    return f()
}

function f2() -> integer {
    if not TRUTH {
        nonleaf()
    } else {
        return 0
    }
    panic("")
}

function g2() -> integer {
    return f2()
}
