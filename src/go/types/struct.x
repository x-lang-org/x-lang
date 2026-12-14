// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/struct.go
module types

import go.ast
import go.token
import internal.types.errors as .
import strconv

// A Struct represents a struct type.
export struct Struct {
    fields_field: [&Var],
    tags: [string],
}

// new_struct returns a new struct with the given fields and corresponding field tags.
// If a field with index i has a tag, tags[i] must be that tag, but tags.length() may be
// only as long as required to hold the tag with the largest index i. Consequently,
// if no field has a tag, tags may be nil.
export function new_struct(fields: [&Var], tags: [string]) -> &Struct {
    let mutable fset: Objset = nil
    for f in fields {
        if f.object.name_field != "_" and fset.insert(f) != nil {
            panic("multiple fields with the same name")
        }
    }
    if tags.length() > fields.length() {
        panic("more tags than fields")
    }
    let mutable s = &Struct { fields_field: fields, tags: tags }
    s.mark_complete()
    return s
}

// Struct.num_fields returns the number of fields in the struct (including blank and embedded fields).
export function (s: &Struct).num_fields() -> integer {
    return s.fields_field.length()
}

// Struct.field returns the i'th field for 0 <= i < NumFields().
export function (s: &Struct).field(i: integer) -> &Var {
    return s.fields_field[i]
}

// Struct.tag returns the i'th field tag for 0 <= i < NumFields().
export function (s: &Struct).tag(i: integer) -> string {
    if i < s.tags.length() {
        return s.tags[i]
    }
    return ""
}

export function (t: &Struct).underlying() -> Type {
    return t
}

export function (t: &Struct).string() -> string {
    return type_string(t, nil)
}

function (mutable s: &Struct).mark_complete() {
    if s.fields_field == nil {
        s.fields_field = ([&Var])::with_length(0)
    }
}

function (mutable check: &Checker).struct_type(mutable styp: &Struct, e: &ast::StructType) {
    let list = e.fields
    if list == nil {
        styp.mark_complete()
        return
    }
    let mutable fields: [&Var] = nil
    let mutable tags: [string] = nil
    let mutable fset: Objset = nil
    let mutable typ_1: Type = nil
    let mutable tag: string = ""
    let add = function(mutable ident: &ast::Ident, embedded: boolean) {
        if tag != "" and tags == nil {
            tags = ([string])::with_length(fields.length())
        }
        if tags != nil {
            tags = tags.appending(tag)
        }
        let pos = ident.pos()
        let name = ident.name
        let fld = new_field(pos, check.pkg, name, typ_1, embedded)
        if name == "_" or check.declare_in_set(&fset, pos, fld) {
            fields = fields.appending(fld)
            check.record_def(ident, fld)
        }
    }
    let add_invalid = function(ident: &ast::Ident) {
        typ_1 = typ[INVALID]
        tag = ""
        add(ident, true)
    }
    for f in list.list {
        typ_1 = check.var_type(f.type)
        tag = check.tag(f.tag)
        if f.names.length() > 0 {
            for name in f.names {
                add(name, false)
            }
        } else {
            let pos = f.type.pos()
            let mutable name = embedded_field_ident(f.type)
            if name == nil {
                check.errorf(f.type, INVALID_SYNTAX_TREE, "embedded field type %s has no name", f.type)
                name = ast::new_ident("_")
                name.name_pos = pos
                add_invalid(name)
                continue
            }
            add(name, true)
            let embedded_typ = typ_1
            let embedded_pos = f.type
            check.later(function() {
                let (t, is_ptr) = deref(embedded_typ)
                when t.underlying() is {
                    &Basic as u => {
                        if not is_valid(t) {
                            return
                        }
                        if u.kind_field == UNSAFE_POINTER {
                            check.error(embedded_pos, INVALID_PTR_EMBED, "embedded field type cannot be unsafe.Pointer")
                        }
                    }
                    &Pointer => {
                        check.error(embedded_pos, INVALID_PTR_EMBED, "embedded field type cannot be a pointer")
                    }
                    &Interface => {
                        if is_type_param(t) {
                            check.error(embedded_pos, MISPLACED_TYPE_PARAM, "embedded field type cannot be a (pointer to a) type parameter")
                            break
                        }
                        if is_ptr {
                            check.error(embedded_pos, INVALID_PTR_EMBED, "embedded field type cannot be a pointer to an interface")
                        }
                    }
                }
            }).describef(embedded_pos, "check embedded type %s", embedded_typ)
        }
    }
    styp.fields_field = fields
    styp.tags = tags
    styp.mark_complete()
}

function embedded_field_ident(e: ast::Expr) -> &ast::Ident {
    when e is {
        &ast::Ident as e => {
            return e
        }
        &ast::StarExpr as e => {
            {
                let (_, ok) = try_as<&ast::StarExpr>(e.x)
                if not ok {
                    return embedded_field_ident(e.x)
                }
            }
        }
        &ast::SelectorExpr as e => {
            return e.sel
        }
        &ast::IndexExpr as e => {
            return embedded_field_ident(e.x)
        }
        &ast::IndexListExpr as e => {
            return embedded_field_ident(e.x)
        }
    }
    return nil
}

function (mutable check: &Checker).declare_in_set(mutable oset: &Objset, pos: token::Pos, obj: Object) -> boolean {
    {
        let alt = oset.insert(obj)
        if alt != nil {
            let mutable err = check.new_error(DUPLICATE_DECL)
            err.addf(pos as AtPos, "%s redeclared", obj.name())
            err.add_alt_decl(alt)
            err.report()
            return false
        }
    }
    return true
}

function (mutable check: &Checker).tag(t: &ast::BasicLit) -> string {
    if t != nil {
        if t.kind == token::STRING {
            {
                let (val, err) = strconv::unquote(t.value)
                if err == nil {
                    return val
                }
            }
        }
        check.errorf(t, INVALID_SYNTAX_TREE, "incorrect tag syntax: %q", t.value)
    }
    return ""
}
