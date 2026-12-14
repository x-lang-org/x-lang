// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/compiler_internal.go
module types2

import cmd.compile.internal.syntax
import fmt

// Signature.rename_result takes an array of (result) fields and an index, and if the indexed field
// does not have a name and if the result in the signature also does not have a name,
// then the signature and field are renamed to
// fmt.Sprintf("#rv%d", i+1)
// the newly named object is inserted into the signature's scope,
// and the object and new field name are returned.
// The intended use for RenameResult is to allow rangefunc to assign results within a closure.
// This is a hack, as narrowly targeted as possible to discourage abuse.
export function (mutable s: &Signature).rename_result(results: [&syntax::Field], i: integer) -> (&Var, &syntax::Name) {
    let mutable a = results[i]
    let mutable obj = s.results().at(i)
    if not (obj.object.name_field == "" or (obj.object.name_field == "_" and a.name == nil) or a.name.value == "_") {
        panic("Cannot change an existing name")
    }
    let pos = a.node.pos()
    let typ = a.type.get_type_info().type
    let name = fmt::sprintf("#rv%d", i + 1)
    obj.object.name_field = name
    s.scope.insert(obj)
    obj.object.set_scope_pos(pos)
    let mutable tv = syntax::TypeAndValue { type: typ }
    tv.expr_flags.set_is_value()
    let mutable n = syntax::new_name(pos, obj.object.name())
    n.expr.type_and_value.set_type_info(tv)
    a.name = n
    return (obj, n)
}

// Scope.comment returns the scope comment, for debugging purposes.
export function (s: &Scope).comment() -> string {
    return s.comment_field
}
