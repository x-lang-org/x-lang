// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49378.x
module p

function f(mutable i: integer) {
    let s1 = struct { s: struct { s: struct { i: integer } } } {}
    let mutable s2 = struct { a: struct { i: integer }, b: integer } {}
    let s3 = struct { a: struct { i: integer }, b: integer } {}
    function() {
        i = 1 + 2 * i + s3.a.i + function() -> integer {
            (s2.a, s2.b) = (s3.a, s3.b)
            return 0
        }() + function(_: &integer) -> integer {
            return s1.s.s.i
        }(&integer::zero())
    }()
}
