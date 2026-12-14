// errorcheck -0 -m
//x:build !goexperiment.newinliner
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check go:noescape annotations.

// X 0.0.1 — test/fixedbugs/issue4099.x
module p

import unsafe as _

//x:linkname f1 main.F1
export extern function f1(_: [byte])

//x:linkname f2 main.F2
export extern function f2(_: [byte])

//x:linkname g main.G
export function g() {
    let buf1: [byte; 10] = ([byte; 10])::zero()
    f1(buf1[..])
    let buf2: [byte; 10] = ([byte; 10])::zero()
    f2(buf2[..])
}
