// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47740.x
module main

import fmt

export interface Exp<Ty> {
    function eval() -> Ty
}

export struct Eq<Ty> {
    a: Exp<Ty>,
    b: Exp<Ty>,
}

export function (e: Eq<Ty>).string() -> string {
    return fmt::sprintf("(eq %v %v)", e.a, e.b)
}

function main() {
}
