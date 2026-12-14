// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 4785: used to fail to compile

// X 0.0.1 — test/fixedbugs/issue4785.x
module main

function t(x: any, y: any) -> any {
    return assert_as<float>(x) > assert_as<float>(y)
}

function main() {
    let v = t(1.0, 2.0)
    if v != false {
        panic("bad comparison")
    }
}
