// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug219.x
module bug219

function f(_: () -> unit) -> integer {
    return 0
}

// this doesn't work:
// bug219.go:16: syntax error near if
function g1() {
    {
        let x = f(function() {
            if true {
            }
        })
        if true {
            _ = x
        }
    }
}

// this works
function g2() {
    {
        let x = f(function() {
        })
        if true {
            _ = x
        }
    }
}

// this works
function g3() {
    let x = f(function() {
        if true {
        }
    })
    if true {
        _ = x
    }
}
