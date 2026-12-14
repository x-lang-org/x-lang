// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements export filtering of an AST.

// Translated from go1.27.5 src/go/doc/exports.go
module doc

import go.ast
import go.token

// filter_ident_list removes unexported names from list in place
// and returns the resulting list.
function filter_ident_list(mutable list: [&ast::Ident]) -> [&ast::Ident] {
    let mutable j = 0
    for x in list {
        if token::is_exported(x.name) {
            list[j] = x
            j += 1
        }
    }
    return list[0..<j]
}

let underscore = ast::new_ident("_")

function filter_composite_lit(mutable lit: &ast::CompositeLit, filter: Filter, export_item: boolean) {
    let n = lit.elts.length()
    lit.elts = filter_expr_list(lit.elts, filter, export_item)
    if lit.elts.length() < n {
        lit.incomplete = true
    }
}

function filter_expr_list(mutable list: [ast::Expr], filter: Filter, export_item: boolean) -> [ast::Expr] {
    let mutable j = 0
    for exp in list {
        when exp is {
            &ast::CompositeLit as x => {
                filter_composite_lit(x, filter, export_item)
            }
            &ast::KeyValueExpr as x => {
                {
                    let (x, ok) = try_as<&ast::Ident>(x.key)
                    if ok and not filter(x.name) {
                        continue
                    }
                }
                {
                    let (x, ok) = try_as<&ast::CompositeLit>(x.value)
                    if ok {
                        filter_composite_lit(x, filter, export_item)
                    }
                }
            }
        }
        list[j] = exp
        j += 1
    }
    return list[0..<j]
}

// update_ident_list replaces all unexported identifiers with underscore
// and reports whether at least one exported name exists.
function update_ident_list(mutable list: [&ast::Ident]) -> boolean {
    let mutable has_exported: boolean = false
    for (i, x) in list {
        if token::is_exported(x.name) {
            has_exported = true
        } else {
            list[i] = underscore
        }
    }
    return has_exported
}

// has_exported_name reports whether list contains any exported names.
function has_exported_name(list: [&ast::Ident]) -> boolean {
    for x in list {
        if x.is_exported() {
            return true
        }
    }
    return false
}

// remove_anonymous_field removes anonymous fields named name from an interface.
function remove_anonymous_field(name: string, mutable ityp: &ast::InterfaceType) {
    let mutable list = ityp.methods.list
    let mutable j = 0
    for field in list {
        let mutable keep_field = true
        {
            let n = field.names.length()
            if n == 0 {
                {
                    let (fname, _) = base_type_name(field.type)
                    if fname == name {
                        keep_field = false
                    }
                }
            }
        }
        if keep_field {
            list[j] = field
            j += 1
        }
    }
    if j < list.length() {
        ityp.incomplete = true
    }
    ityp.methods.list = list[0..<j]
}

// Reader.filter_field_list removes unexported fields (field names) from the field list
// in place and reports whether fields were removed. Anonymous fields are
// recorded with the parent type. filterType is called with the types of
// all remaining fields.
function (mutable r: &Reader).filter_field_list(parent: &NamedType, mutable fields: &ast::FieldList, ityp: &ast::InterfaceType) -> boolean {
    let mutable removed_fields: boolean = false
    if fields == nil {
        return removed_fields
    }
    let mutable list = fields.list
    let mutable j = 0
    for field in list {
        let mutable keep_field = false
        {
            let n = field.names.length()
            if n == 0 {
                let fname = r.record_anonymous_field(parent, field.type)
                if fname != "" {
                    if token::is_exported(fname) {
                        keep_field = true
                    } else if ityp != nil and predeclared_types[fname] {
                        keep_field = true
                        r.remember(fname, ityp)
                    }
                } else {
                    keep_field = ityp != nil
                }
            } else {
                field.names = filter_ident_list(field.names)
                if field.names.length() < n {
                    removed_fields = true
                }
                if field.names.length() > 0 {
                    keep_field = true
                }
            }
        }
        if keep_field {
            r.filter_type(nil, field.type)
            list[j] = field
            j += 1
        }
    }
    if j < list.length() {
        removed_fields = true
    }
    fields.list = list[0..<j]
    return removed_fields
}

// Reader.filter_param_list applies filterType to each parameter type in fields.
function (mutable r: &Reader).filter_param_list(fields: &ast::FieldList) {
    if fields != nil {
        for f in fields.list {
            r.filter_type(nil, f.type)
        }
    }
}

// Reader.filter_type strips any unexported struct fields or method types from typ
// in place. If fields (or methods) have been removed, the corresponding
// struct or interface type has the Incomplete field set to true.
function (mutable r: &Reader).filter_type(parent: &NamedType, typ: ast::Expr) {
    when typ is {
        &ast::Ident => {
        }
        &ast::ParenExpr as t => {
            r.filter_type(nil, t.x)
        }
        &ast::StarExpr as t => {
            r.filter_type(nil, t.x)
        }
        &ast::UnaryExpr as t => {
            if t.op == token::TILDE {
                r.filter_type(nil, t.x)
            }
        }
        &ast::BinaryExpr as t => {
            if t.op == token::OR {
                r.filter_type(nil, t.x)
                r.filter_type(nil, t.y)
            }
        }
        &ast::ArrayType as t => {
            r.filter_type(nil, t.elt)
        }
        &ast::StructType as t => {
            if r.filter_field_list(parent, t.fields, nil) {
                t.incomplete = true
            }
        }
        &ast::FuncType as t => {
            r.filter_param_list(t.type_params)
            r.filter_param_list(t.params)
            r.filter_param_list(t.results)
        }
        &ast::InterfaceType as t => {
            if r.filter_field_list(parent, t.methods, t) {
                t.incomplete = true
            }
        }
        &ast::MapType as t => {
            r.filter_type(nil, t.key)
            r.filter_type(nil, t.value)
        }
        &ast::ChanType as t => {
            r.filter_type(nil, t.value)
        }
    }
}

function (mutable r: &Reader).filter_spec(spec: ast::Spec) -> boolean {
    when spec is {
        &ast::ImportSpec => {
            return true
        }
        &ast::ValueSpec as s => {
            s.values = filter_expr_list(s.values, token::is_exported, true)
            if s.values.length() > 0 or (s.type == nil and s.values.length() == 0) {
                if update_ident_list(s.names) {
                    r.filter_type(nil, s.type)
                    return true
                }
            } else {
                s.names = filter_ident_list(s.names)
                if s.names.length() > 0 {
                    r.filter_type(nil, s.type)
                    return true
                }
            }
        }
        &ast::TypeSpec as s => {
            {
                let name = s.name.name
                if token::is_exported(name) {
                    r.filter_type(r.lookup_type(s.name.name), s.type)
                    return true
                } else if is_predeclared(name) {
                    if r.shadowed_predecl == nil {
                        r.shadowed_predecl = ({string: boolean})::new()
                    }
                    r.shadowed_predecl[name] = true
                }
            }
        }
    }
    return false
}

// copy_const_type returns a copy of typ with position pos.
// typ must be a valid constant type.
// In practice, only (possibly qualified) identifiers are possible.
function copy_const_type(typ: ast::Expr, pos: token::Pos) -> ast::Expr {
    when typ is {
        &ast::Ident as typ => {
            return &ast::Ident { name: typ.name, name_pos: pos }
        }
        &ast::SelectorExpr as typ => {
            {
                let (id, ok) = try_as<&ast::Ident>(typ.x)
                if ok {
                    return &ast::SelectorExpr { sel: ast::new_ident(typ.sel.name), x: &ast::Ident { name: id.name, name_pos: pos } }
                }
            }
        }
    }
    return nil
}

function (mutable r: &Reader).filter_spec_list(mutable list: [ast::Spec], tok: token::Token) -> [ast::Spec] {
    if tok == token::CONST {
        let mutable prev_type: ast::Expr = nil
        for spec in list {
            let mutable spec = assert_as<&ast::ValueSpec>(spec)
            if spec.type == nil and spec.values.length() == 0 and prev_type != nil {
                spec.type = copy_const_type(prev_type, spec.pos())
            }
            if has_exported_name(spec.names) {
                prev_type = nil
            } else {
                prev_type = spec.type
            }
        }
    }
    let mutable j = 0
    for s in list {
        if r.filter_spec(s) {
            list[j] = s
            j += 1
        }
    }
    return list[0..<j]
}

function (mutable r: &Reader).filter_decl(decl: ast::Decl) -> boolean {
    when decl is {
        &ast::GenDecl as d => {
            d.specs = r.filter_spec_list(d.specs, d.tok)
            return d.specs.length() > 0
        }
        &ast::FuncDecl as d => {
            return token::is_exported(d.name.name)
        }
    }
    return false
}

// Reader.file_exports removes unexported declarations from src in place.
function (mutable r: &Reader).file_exports(mutable src: &ast::File) {
    let mutable j = 0
    for d in src.decls {
        if r.filter_decl(d) {
            src.decls[j] = d
            j += 1
        }
    }
    src.decls = src.decls[0..<j]
}
