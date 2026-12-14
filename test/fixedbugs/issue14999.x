// errorcheck -+
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14999.x
module p

function f(x: integer) -> (integer) -> integer {
    return function(y: integer) -> integer {
        return x + y
    }
}

function g(mutable x: integer) -> (integer) -> integer {
    return function(y: integer) -> integer {
        x += y
        return x + y
    }
}
