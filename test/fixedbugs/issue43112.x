// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43112.x
module p

export interface Symbol {}

export interface Value {
    function string() -> string
}

export interface Object {
    function string() -> string
}

export struct Scope {
    outer: &Scope,
    elems: {string: Object},
}

function (mutable s: &Scope).findouter(name: string) -> (&Scope, Object) {
    return s.outer.findouter(name)
}

export function (mutable s: &Scope).resolve(name: string) -> Symbol {
    let mutable sym: Symbol = nil
    {
        let (_, obj) = s.findouter(name)
        if obj != nil {
            sym = assert_as<Symbol>(obj)
        }
    }
    return sym
}

export struct ScopeName {
    scope: &Scope,
}

export function (mutable n: &ScopeName).get(name: string) -> (Value, Error) {
    return (assert_as<Value>(n.scope.resolve(name)), nil)
}
