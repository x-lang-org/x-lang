// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// We were picking up a special noalg type from typelinks.

// X 0.0.1 — test/fixedbugs/issue22605.x
module main

import reflect

function f(m: {string: integer}) -> integer {
    return m["a"]
}

function g(m: {[string; 8]: integer}) -> integer {
    let t = reflect::array_of(8, reflect::type_of(""))
    let a = reflect::new(t).elem()
    return m[assert_as<[string; 8]>(a.interface())]
}

function main() {
    let m = ({[string; 8]: integer})::new()
    g(m)
}
