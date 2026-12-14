// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/filter.go
module doc

import go.ast

export type Filter = (string) -> boolean

function match_fields(fields: &ast::FieldList, f: Filter) -> boolean {
    if fields != nil {
        for field in fields.list {
            for name in field.names {
                if f(name.name) {
                    return true
                }
            }
        }
    }
    return false
}

function match_decl(d: &ast::GenDecl, f: Filter) -> boolean {
    for d in d.specs {
        when d is {
            &ast::ValueSpec as v => {
                for name in v.names {
                    if f(name.name) {
                        return true
                    }
                }
            }
            &ast::TypeSpec as v => {
                if f(v.name.name) {
                    return true
                }
                when v.type is {
                    &ast::StructType as t => {
                        if match_fields(t.fields, f) {
                            return true
                        }
                    }
                    &ast::InterfaceType as t => {
                        if match_fields(t.methods, f) {
                            return true
                        }
                    }
                }
            }
        }
    }
    return false
}

function filter_values(mutable a: [&Value], f: Filter) -> [&Value] {
    let mutable w = 0
    for vd in a {
        if match_decl(vd.decl, f) {
            a[w] = vd
            w += 1
        }
    }
    return a[0..<w]
}

function filter_funcs(mutable a: [&Func], f: Filter) -> [&Func] {
    let mutable w = 0
    for fd in a {
        if f(fd.name) {
            a[w] = fd
            w += 1
        }
    }
    return a[0..<w]
}

function filter_types(mutable a: [&Type], f: Filter) -> [&Type] {
    let mutable w = 0
    for td in a {
        let mutable n = 0
        if match_decl(td.decl, f) {
            n = 1
        } else {
            td.consts = filter_values(td.consts, f)
            td.vars = filter_values(td.vars, f)
            td.funcs = filter_funcs(td.funcs, f)
            td.methods = filter_funcs(td.methods, f)
            n += td.consts.length() + td.vars.length() + td.funcs.length() + td.methods.length()
        }
        if n > 0 {
            a[w] = td
            w += 1
        }
    }
    return a[0..<w]
}

// Package.filter eliminates documentation for names that don't pass through the filter f.
// TODO(gri): Recognize "Type.Method" as a name.
export function (mutable p: &Package).filter(f: Filter) {
    p.consts = filter_values(p.consts, f)
    p.vars = filter_values(p.vars, f)
    p.types = filter_types(p.types, f)
    p.funcs = filter_funcs(p.funcs, f)
    p.doc = ""
}
