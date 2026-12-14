// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that various erroneous type switches are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/typeswitch2b.x
module main

function notused(x: any) {
    {
        let t = 0
        when x is {
            integer as t => {
                _ = t
            }
        }
    }
}
