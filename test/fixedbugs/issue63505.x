// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue63505.x
module main

struct Explainer_inner {
    m: {string: string},
}

function init() {
    register_explainer(new_explainer())
}

export interface Explainer {
    function name() -> string
    function map() -> {string: string}
}

export function (e: Explainer_inner).name() -> string {
    return "HelloWorldExplainer"
}

export function (e: Explainer_inner).map() -> {string: string} {
    return e.m
}

//x:noinline
function new_explainer() -> Explainer_inner {
    let mutable m = ({string: string})::new()
    m["Hello"] = "World!"
    return Explainer_inner { m: m }
}

let explainers = ({string: Explainer})::new()

export function register_explainer(e: Explainer) {
    explainers[e.name()] = e
}

function main() {
}
