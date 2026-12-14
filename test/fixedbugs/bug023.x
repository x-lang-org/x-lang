// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug023.x
module main

export interface Type {
    function type_name() -> string
}

export struct TInt {}

// TInt
export function (i: &TInt).type_name() -> string {
    return "int"
}

function main() {
    let mutable t: Type = nil
    t = nil
    _ = t
}
