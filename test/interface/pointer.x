// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that interface{M()} = *interface{M()} produces a compiler error.
// Does not compile.

// X 0.0.1 — test/interface/pointer.x
module main

export interface Inst {
    function next() -> &Inst
}

export struct Regexp {
    code: [Inst],
    start: Inst,
}

export struct Start {
    foo: &Inst,
}

export function (start: &Start).next() -> &Inst {
    return nil
}

export function add_inst(_: Inst) -> &Inst {
    print("ok in addinst\n")
    return nil
}

function main() {
    print("call addinst\n")
    add_inst(&Start {})
    print("return from  addinst\n")
    &Start {}
}
