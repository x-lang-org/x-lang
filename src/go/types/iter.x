// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/iter.go
module types

import iter

// Interface.methods returns a go1.23 iterator over all the methods of an
// interface, ordered by Id.
// Example: for m := range t.Methods() { ... }
export function (mutable t: &Interface).methods() -> iter::Seq<&Func> {
    return function(yield: (&Func) -> boolean) {
        for i in 0..<t.num_methods() {
            if not yield(t.method(i)) {
                break
            }
        }
    }
}

// Interface.explicit_methods returns a go1.23 iterator over the explicit methods of
// an interface, ordered by Id.
// Example: for m := range t.ExplicitMethods() { ... }
export function (mutable t: &Interface).explicit_methods() -> iter::Seq<&Func> {
    return function(yield: (&Func) -> boolean) {
        for i in 0..<t.num_explicit_methods() {
            if not yield(t.explicit_method(i)) {
                break
            }
        }
    }
}

// Interface.embedded_types returns a go1.23 iterator over the types embedded within an interface.
// Example: for e := range t.EmbeddedTypes() { ... }
export function (mutable t: &Interface).embedded_types() -> iter::Seq<Type> {
    return function(yield: (Type) -> boolean) {
        for i in 0..<t.num_embeddeds() {
            if not yield(t.embedded_type(i)) {
                break
            }
        }
    }
}

// Named.methods returns a go1.23 iterator over the declared methods of a named type.
// Example: for m := range t.Methods() { ... }
export function (mutable t: &Named).methods() -> iter::Seq<&Func> {
    return function(yield: (&Func) -> boolean) {
        for i in 0..<t.num_methods() {
            if not yield(t.method(i)) {
                break
            }
        }
    }
}

// Scope.children returns a go1.23 iterator over the child scopes nested within scope s.
// Example: for child := range scope.Children() { ... }
export function (mutable s: &Scope).children() -> iter::Seq<&Scope> {
    return function(yield: (&Scope) -> boolean) {
        for i in 0..<s.num_children() {
            if not yield(s.child(i)) {
                break
            }
        }
    }
}

// Struct.fields returns a go1.23 iterator over the fields of a struct type.
// Example: for field := range s.Fields() { ... }
export function (mutable s: &Struct).fields() -> iter::Seq<&Var> {
    return function(yield: (&Var) -> boolean) {
        for i in 0..<s.num_fields() {
            if not yield(s.field(i)) {
                break
            }
        }
    }
}

// Tuple.variables returns a go1.23 iterator over the variables of a tuple type.
// Example: for v := range tuple.Variables() { ... }
export function (mutable t: &Tuple).variables() -> iter::Seq<&Var> {
    return function(yield: (&Var) -> boolean) {
        for i in 0..<t.len() {
            if not yield(t.at(i)) {
                break
            }
        }
    }
}

// MethodSet.methods returns a go1.23 iterator over the methods of a method set.
// Example: for method := range s.Methods() { ... }
export function (mutable s: &MethodSet).methods() -> iter::Seq<&Selection> {
    return function(yield: (&Selection) -> boolean) {
        for i in 0..<s.len() {
            if not yield(s.at(i)) {
                break
            }
        }
    }
}

// Union.terms returns a go1.23 iterator over the terms of a union.
// Example: for term := range union.Terms() { ... }
export function (mutable u: &Union).terms() -> iter::Seq<&Term> {
    return function(yield: (&Term) -> boolean) {
        for i in 0..<u.len() {
            if not yield(u.term(i)) {
                break
            }
        }
    }
}

// TypeParamList.type_params returns a go1.23 iterator over a list of type parameters.
// Example: for tparam := range l.TypeParams() { ... }
export function (mutable l: &TypeParamList).type_params() -> iter::Seq<&TypeParam> {
    return function(yield: (&TypeParam) -> boolean) {
        for i in 0..<l.len() {
            if not yield(l.at(i)) {
                break
            }
        }
    }
}

// TypeList.types returns a go1.23 iterator over the elements of a list of types.
// Example: for t := range l.Types() { ... }
export function (mutable l: &TypeList).types() -> iter::Seq<Type> {
    return function(yield: (Type) -> boolean) {
        for i in 0..<l.len() {
            if not yield(l.at(i)) {
                break
            }
        }
    }
}
