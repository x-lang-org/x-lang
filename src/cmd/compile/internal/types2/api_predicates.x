// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements exported type predicates.

// Translated from go1.27.5 src/cmd/compile/internal/types2/api_predicates.go
module types2

// assertable_to reports whether a value of type V can be asserted to have type T.
// The behavior of AssertableTo is unspecified in three cases:
// - if T is Typ`INVALID`
// - if V is a generalized interface; i.e., an interface that may only be used
// as a type constraint in Go code
// - if T is an uninstantiated generic type
export function assertable_to(v: &Interface, t: Type) -> boolean {
    if not is_valid(t.underlying()) {
        return false
    }
    return (nil as &Checker).new_assertable_to(v, t, nil)
}

// assignable_to reports whether a value of type V is assignable to a variable
// of type T.
// The behavior of AssignableTo is unspecified if V or T is Typ`INVALID` or an
// uninstantiated generic type.
export function assignable_to(v: Type, t: Type) -> boolean {
    let mutable x = Operand { mode_: VALUE, typ_: v }
    let (ok, _) = x.assignable_to(nil, t, nil)
    return ok
}

// convertible_to reports whether a value of type V is convertible to a value of
// type T.
// The behavior of ConvertibleTo is unspecified if V or T is Typ`INVALID` or an
// uninstantiated generic type.
export function convertible_to(v: Type, t: Type) -> boolean {
    let mutable x = Operand { mode_: VALUE, typ_: v }
    return x.convertible_to(nil, t, nil)
}

// implements reports whether type V implements interface T.
// The behavior of Implements is unspecified if V is Typ`INVALID` or an uninstantiated
// generic type.
export function implements(v: Type, mutable t: &Interface) -> boolean {
    if t.empty() {
        return true
    }
    if not is_valid(v.underlying()) {
        return false
    }
    return (nil as &Checker).implements(v, t, false, nil)
}

// satisfies reports whether type V satisfies the constraint T.
// The behavior of Satisfies is unspecified if V is Typ`INVALID` or an uninstantiated
// generic type.
export function satisfies(v: Type, t: &Interface) -> boolean {
    return (nil as &Checker).implements(v, t, true, nil)
}

// identical reports whether x and y are identical types.
// Receivers of `Signature` types are ignored.
// Predicates such as `identical`, `implements`, and
// `satisfies` assume that both operands belong to a
// consistent collection of symbols (`Object` values).
// For example, two `Named` types can be identical only if their
// `Named.obj` methods return the same `TypeName` symbol.
// A collection of symbols is consistent if, for each logical
// package whose path is P, the creation of those symbols
// involved at most one call to [NewPackage](P, ...).
// To ensure consistency, use a single `Importer` for
// all loaded packages and their dependencies.
// For more information, see https://github.com/golang/go/issues/57497.
export function identical(x: Type, y: Type) -> boolean {
    let mutable c = Comparer {}
    return c.identical(x, y, nil)
}

// identical_ignore_tags reports whether x and y are identical types if tags are ignored.
// Receivers of `Signature` types are ignored.
export function identical_ignore_tags(x: Type, y: Type) -> boolean {
    let mutable c = Comparer {}
    c.ignore_tags = true
    return c.identical(x, y, nil)
}
