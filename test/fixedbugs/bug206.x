// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug206.x
module main

import go.ast

function g(list: [ast::Expr]) {
    let n = list.length() - 1
    println(list[n].pos())
}

// f is the same as g except that the expression assigned to n is inlined.
function f(list: [ast::Expr]) {
    println(list[list.length() - 1].pos())
}

function main() {
    let list: [ast::Expr] = [&ast::Ident {}]
    g(list)
    f(list)
}
