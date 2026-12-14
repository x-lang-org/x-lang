// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure that literal value can be passed to struct
// blank field with expressions where candiscard(value)
// returns false, see #38905.

// X 0.0.1 — test/fixedbugs/issue38905.x
module p

struct T {
    _u: U,
}

type U = [struct { f: integer }; 10]

function f(x: integer) -> T {
    return T { _u: U { struct { f: integer } { f: 1 / x }, struct { f: integer } { f: 1 % x } } }
}

function g(p: &integer) -> T {
    return T { _u: U { struct { f: integer } { f: *p } } }
}

function h(s: [integer]) -> T {
    return T { _u: U { struct { f: integer } { f: s[0] } } }
}
