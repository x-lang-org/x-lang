// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements Selections.

// Translated from go1.27.5 src/cmd/compile/internal/types2/selection.go
module types2

import bytes
import fmt

// SelectionKind describes the kind of a selector expression x.f
// (excluding qualified identifiers).
// If x is a struct or *struct, a selector expression x.f may denote a
// sequence of selection operations x.a.b.c.f. The SelectionKind
// describes the kind of the final (explicit) operation; all the
// previous (implicit) operations are always field selections.
// Each element of Indices specifies an implicit field (a, b, c)
// by its index in the struct type of the field selection operand.
// For a FieldVal operation, the final selection refers to the field
// specified by Selection.Obj.
// For a MethodVal operation, the final selection refers to a method.
// If the "pointerness" of the method's declared receiver does not
// match that of the effective receiver after implicit field
// selection, then an & or * operation is implicitly applied to the
// receiver variable or value.
// So, x.f denotes (&x.a.b.c).f when f requires a pointer receiver but
// x.a.b.c is a non-pointer variable; and it denotes (*x.a.b.c).f when
// f requires a non-pointer receiver but x.a.b.c is a pointer value.
// All pointer indirections, whether due to implicit or explicit field
// selections or * operations inserted for "pointerness", panic if
// applied to a nil pointer, so a method call x.f() may panic even
// before the function call.
// By contrast, a MethodExpr operation T.f is essentially equivalent
// to a function literal of the form:
// func(x T, args) (results) { return x.f(args) }
// Consequently, any implicit field selections and * operations
// inserted for "pointerness" are not evaluated until the function is
// called, so a T.f or (*T).f expression never panics.
export type SelectionKind = integer

export const FIELD_VAL: SelectionKind = 0

export const METHOD_VAL: SelectionKind = 1

export const METHOD_EXPR: SelectionKind = 2

// A Selection describes a selector expression x.f.
// For the declarations:
// type T struct{ x int; E }
// type E struct{}
// func (e E) m() {}
// var p *T
// the following relations exist:
// Selector    Kind          Recv    Obj    Type       Index     Indirect
// p.x         FieldVal      T       x      int        {0}       true
// p.m         MethodVal     *T      m      func()     {1, 0}    true
// T.m         MethodExpr    T       m      func(T)    {1, 0}    false
export struct Selection {
    kind_field: SelectionKind,
    recv_field: Type,
    obj_field: Object,
    index_field: [integer],
    indirect_field: boolean,
}

// Selection.kind returns the selection kind.
export function (s: &Selection).kind() -> SelectionKind {
    return s.kind_field
}

// Selection.recv returns the type of x in x.f.
export function (s: &Selection).recv() -> Type {
    return s.recv_field
}

// Selection.obj returns the object denoted by x.f; a *Var for
// a field selection, and a *Func in all other cases.
export function (s: &Selection).obj() -> Object {
    return s.obj_field
}

// Selection.type returns the type of x.f, which may be different from the type of f.
// See Selection for more information.
export function (s: &Selection).type() -> Type {
    when s.kind_field is {
        METHOD_VAL => {
            let mutable sig = *assert_as<&Signature>((assert_as<&Func>(s.obj_field)).object.typ)
            let mutable recv = *sig.recv_field
            recv.object.typ = s.recv_field
            sig.recv_field = &recv
            return &sig
        }
        METHOD_EXPR => {
            let mutable sig = *assert_as<&Signature>((assert_as<&Func>(s.obj_field)).object.typ)
            let mutable arg0 = *sig.recv_field
            sig.recvold = sig.recv_field
            sig.recv_field = nil
            arg0.object.typ = s.recv_field
            let mutable params: [&Var] = nil
            if sig.params_field != nil {
                params = sig.params_field.vars
            }
            sig.params_field = new_tuple([&arg0].extend(params)...)
            return &sig
        }
    }
    return s.obj_field.type()
}

// Selection.index describes the path from x to f in x.f.
// The last index entry is the field or method index of the type declaring f;
// either:
// 1. the list of declared methods of a named type; or
// 2. the list of methods of an interface type; or
// 3. the list of fields of a struct type.
// The earlier index entries are the indices of the embedded fields implicitly
// traversed to get from (the type of) x to f, starting at embedding depth 0.
export function (s: &Selection).index() -> [integer] {
    return s.index_field
}

// Selection.indirect reports whether any pointer indirection was required to get from
// x to f in x.f.
// Beware: Indirect spuriously returns true (Go issue #8353) for a
// MethodVal selection in which the receiver argument and parameter
// both have type *T so there is no indirection.
// Unfortunately, a fix is too risky.
export function (s: &Selection).indirect() -> boolean {
    return s.indirect_field
}

export function (s: &Selection).string() -> string {
    return selection_string(s, nil)
}

// selection_string returns the string form of s.
// The Qualifier controls the printing of
// package-level objects, and may be nil.
// Examples:
// "field (T) f int"
// "method (T) f(X) Y"
// "method expr (T) f(X) Y"
export function selection_string(mutable s: &Selection, qf: Qualifier) -> string {
    let mutable k: string = ""
    when s.kind_field is {
        FIELD_VAL => {
            k = "field "
        }
        METHOD_VAL => {
            k = "method "
        }
        METHOD_EXPR => {
            k = "method expr "
        }
        _ => {
            panic("unreachable")
        }
    }
    let mutable buf = bytes::Buffer {}
    buf.write_string(k)
    buf.write_byte('(')
    write_type(&buf, s.recv(), qf)
    fmt::fprintf(&buf, ") %s", s.obj_field.name())
    {
        let t = s.type()
        if s.kind_field == FIELD_VAL {
            buf.write_byte(' ')
            write_type(&buf, t, qf)
        } else {
            write_signature(&buf, assert_as<&Signature>(t), qf)
        }
    }
    return buf.string()
}
