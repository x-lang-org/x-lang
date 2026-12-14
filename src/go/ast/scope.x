// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements scopes and the objects they contain.

// Translated from go1.27.5 src/go/ast/scope.go
module ast

import fmt
import go.token
import strings

// A Scope maintains the set of named language entities declared
// in the scope and a link to the immediately surrounding (outer)
// scope.
// Deprecated: use the type checker [go/types] instead; see `Object`.
export struct Scope {
    export outer: &Scope,
    export objects: {string: &Object},
}

// new_scope creates a new scope nested in the outer scope.
export function new_scope(outer: &Scope) -> &Scope {
    const N = 4
    return &Scope { outer: outer, objects: ({string: &Object})::with_capacity(N) }
}

// Scope.lookup returns the object with the given name if it is
// found in scope s, otherwise it returns nil. Outer scopes
// are ignored.
export function (s: &Scope).lookup(name: string) -> &Object {
    return s.objects[name]
}

// Scope.insert attempts to insert a named object obj into the scope s.
// If the scope already contains an object alt with the same name,
// Insert leaves the scope unchanged and returns alt. Otherwise
// it inserts obj and returns nil.
export function (mutable s: &Scope).insert(obj: &Object) -> &Object {
    let mutable alt: &Object = nil
    {
        alt = s.objects[obj.name]
        if alt == nil {
            s.objects[obj.name] = obj
        }
    }
    return alt
}

// Debugging support
export function (s: &Scope).string() -> string {
    let mutable buf = strings::Builder {}
    fmt::fprintf(&buf, "scope %p {", s)
    if s != nil and s.objects.length() > 0 {
        fmt::fprintln(&buf)
        for obj in s.objects.values() {
            fmt::fprintf(&buf, "\t%s %s\n", obj.kind, obj.name)
        }
    }
    fmt::fprintf(&buf, "}\n")
    return buf.string()
}

// An Object describes a named language entity such as a package,
// constant, type, variable, function (incl. methods), or label.
// The Data fields contains object-specific data:
// Kind    Data type         Data value
// Pkg     *Scope            package scope
// Con     int               iota for the respective declaration
// Deprecated: The relationship between Idents and Objects cannot be
// correctly computed without type information. For example, the
// expression T{K: 0} may denote a struct, map, slice, or array
// literal, depending on the type of T. If T is a struct, then K
// refers to a field of T, whereas for the other types it refers to a
// value in the environment.
// New programs should set the [go/parser.SkipObjectResolution] parser
// flag to disable syntactic object resolution (which also saves CPU
// and memory), and instead use the type checker [go/types] if object
// resolution is desired. See the Defs, Uses, and Implicits fields of
// the [go/types.Info] struct for details.
export struct Object {
    export kind: ObjKind,
    export name: string,
    export decl: any,
    export data: any,
    export type: any,
}

// new_obj creates a new object of a given kind and name.
export function new_obj(kind: ObjKind, name: string) -> &Object {
    return &Object { kind: kind, name: name }
}

// Object.pos computes the source position of the declaration of an object name.
// The result may be an invalid position if it cannot be computed
// (obj.Decl may be nil or not correct).
export function (obj: &Object).pos() -> token::Pos {
    let name = obj.name
    when obj.decl is {
        &Field as d => {
            for n in d.names {
                if n.name == name {
                    return n.pos()
                }
            }
        }
        &ImportSpec as d => {
            if d.name != nil and d.name.name == name {
                return d.name.pos()
            }
            return d.path.pos()
        }
        &ValueSpec as d => {
            for n in d.names {
                if n.name == name {
                    return n.pos()
                }
            }
        }
        &TypeSpec as d => {
            if d.name.name == name {
                return d.name.pos()
            }
        }
        &FuncDecl as d => {
            if d.name.name == name {
                return d.name.pos()
            }
        }
        &LabeledStmt as d => {
            if d.label.name == name {
                return d.label.pos()
            }
        }
        &AssignStmt as d => {
            for x in d.lhs {
                {
                    let (mutable ident, is_ident) = try_as<&Ident>(x)
                    if is_ident and ident.name == name {
                        return ident.pos()
                    }
                }
            }
        }
        &Scope => {
        }
    }
    return token::NO_POS
}

// ObjKind describes what an `Object` represents.
export type ObjKind = integer

export const BAD: ObjKind = 0

export const PKG: ObjKind = 1

export const CON: ObjKind = 2

export const TYP: ObjKind = 3

export const VAR: ObjKind = 4

export const FUN: ObjKind = 5

export const LBL: ObjKind = 6

let obj_kind_strings = ([string; 7]) { "bad", "package", "const", "type", "var", "func", "label" }

export function (kind: ObjKind).string() -> string {
    return obj_kind_strings[kind]
}
