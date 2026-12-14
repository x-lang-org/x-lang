//errorcheck -0 -race -m -m
//x:build (linux && amd64) || (linux && ppc64le) || (darwin && amd64) || (freebsd && amd64) || (netbsd && amd64) || (windows && amd64)
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24651a.x
module main

//x:norace
export function foo(x: integer) -> integer {
    return x * (x + 1) * (x + 2)
}

export function bar(x: integer) -> integer {
    return x * (x + 1) * (x + 2)
}

let x = 5

//x:noinline Provide a clean, constant reason for not inlining main
function main() {
    println("Foo(", x, ")=", foo(x))
    println("Bar(", x, ")=", bar(x))
}
