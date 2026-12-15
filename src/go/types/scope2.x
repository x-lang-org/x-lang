// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements go/types-specific scope methods.
// These methods do not exist in types2.

// X 0.0.1 — src/go/types/scope2.x
module types

import go.token

// Scope.lookup_parent follows the parent chain of scopes starting with s until
// it finds a scope where Lookup(name) returns a non-nil object, and then
// returns that scope and object. If a valid position pos is provided,
// only objects that were declared at or before pos are considered.
// If no such scope and object exists, the result is (nil, nil).
// The results are guaranteed to be valid only if the type-checked
// AST has complete position information.
// Note that obj.Parent() may be different from the returned scope if the
// object was inserted into the scope and already had a parent at that
// time (see Insert). This can only happen for dot-imported objects
// whose parent is the scope of the package that exported them.
export function (mutable s: &Scope).lookup_parent(name: string, pos: token::Pos) -> (&Scope, Object) {
    while s != nil {
        {
            let obj = s.lookup(name)
            if obj != nil and (not pos.is_valid() or cmp_pos_inner(obj.scope_pos(), pos) <= 0) {
                return (s, obj)
            }
        }
        s = s.parent_field
    }
    return (nil, nil)
}

// Scope.pos and End describe the scope's source code extent [pos, end).
// The results are guaranteed to be valid only if the type-checked
// AST has complete position information. The extent is undefined
// for Universe and package scopes.
export function (s: &Scope).pos() -> token::Pos {
    return s.pos_field
}

export function (s: &Scope).end() -> token::Pos {
    return s.end_field
}

// Scope.contains reports whether pos is within the scope's extent.
// The result is guaranteed to be valid only if the type-checked
// AST has complete position information.
export function (s: &Scope).contains(pos: token::Pos) -> boolean {
    return cmp_pos_inner(s.pos_field, pos) <= 0 and cmp_pos_inner(pos, s.end_field) < 0
}

// Scope.innermost returns the innermost (child) scope containing
// pos. If pos is not within any scope, the result is nil.
// The result is also nil for the Universe scope.
// The result is guaranteed to be valid only if the type-checked
// AST has complete position information.
export function (mutable s: &Scope).innermost(pos: token::Pos) -> &Scope {
    if s.parent_field == universe {
        for s in s.children_field {
            {
                let inner = s.innermost(pos)
                if inner != nil {
                    return inner
                }
            }
        }
    }
    if s.contains(pos) {
        for s in s.children_field {
            if s.contains(pos) {
                return s.innermost(pos)
            }
        }
        return s
    }
    return nil
}
