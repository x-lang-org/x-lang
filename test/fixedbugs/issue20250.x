// errorcheck -0 -live -l
//x:build !goexperiment.cgocheck2
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20250: liveness differed with concurrent compilation
// due to propagation of addrtaken to outer variables for
// closure variables.

// X 0.0.1 — test/fixedbugs/issue20250.x
module p

export struct T {
    s: [string; 2],
}

function f(a: T) {
    let mutable e: any = nil
    function() {
        e = a.s
    }()
    _ = e
}
