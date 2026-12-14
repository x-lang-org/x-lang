// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// check that initialization cycle is diagnosed
// and that closure cannot be used to hide it.
// error message is not standard format, so no errchk above.

// X 0.0.1 — test/fixedbugs/bug223.x
module main

export type F = () -> unit

function f() {
    if true {
        _ = function() {
            _ = m
        }
    }
}

let m = { "f": f }
