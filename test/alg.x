// build
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file tests that required algs are generated,
// even when similar types have been marked elsewhere
// as not needing algs. See CLs 19769 and 19770.

// X 0.0.1 — test/alg.x
module main

import fmt

//x:noinline
function f(m: {[string; 8]: integer}) -> integer {
    let k: [string; 8] = ([string; 8])::zero()
    return m[k]
}

//x:noinline
function g(m: {[any; 8]: integer}) -> integer {
    let k: [any; 8] = ([any; 8])::zero()
    return m[k]
}

//x:noinline
function h(m: {[string; 2]: integer}) -> integer {
    let k: [string; 2] = ([string; 2])::zero()
    return m[k]
}

export type T = {string: any}

function v(x: [string]...) -> string {
    return x[0] + x[1]
}

function main() {
    fmt::println(f(({[string; 8]: integer})::new()), g(({[any; 8]: integer})::new()), h(({[string; 2]: integer})::new()), v("a", "b"))
}
