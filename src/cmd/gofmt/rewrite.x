// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/gofmt/rewrite.go
module main

import fmt
import go.ast
import go.parser
import go.token
import os
import reflect
import strings
import unicode
import unicode.utf8

function init_rewrite() {
    if *rewrite_rule == "" {
        rewrite = nil
        return
    }
    let f = strings::split(*rewrite_rule, "->")
    if f.length() != 2 {
        fmt::fprintf(os::stderr, "rewrite rule must be of the form 'pattern -> replacement'\n")
        os::exit(2)
    }
    let pattern = parse_expr(f[0], "pattern")
    let replace = parse_expr(f[1], "replacement")
    rewrite = function(fset: &token::FileSet, p: &ast::File) -> &ast::File {
        return rewrite_file(fset, pattern, replace, p)
    }
}

// parse_expr parses s as an expression.
// It might make sense to expand this to allow statement patterns,
// but there are problems with preserving formatting and also
// with what a wildcard for a statement looks like.
function parse_expr(s: string, what: string) -> ast::Expr {
    let (x, err) = parser::parse_expr(s)
    if err != nil {
        fmt::fprintf(os::stderr, "parsing %s %s at %s\n", what, s, err)
        os::exit(2)
    }
    return x
}

// rewrite_file applies the rewrite rule 'pattern -> replace' to an entire file.
function rewrite_file(file_set: &token::FileSet, pattern: ast::Expr, replace: ast::Expr, p: &ast::File) -> &ast::File {
    let cmap = ast::new_comment_map(file_set, p, p.comments)
    let m = ({string: reflect::Value})::new()
    let pat = reflect::value_of(pattern)
    let repl = reflect::value_of(replace)
    let mutable rewrite_val: (reflect::Value) -> reflect::Value = nil
    rewrite_val = function(mutable val: reflect::Value) -> reflect::Value {
        if not val.is_valid() {
            return reflect::Value {}
        }
        val = apply(rewrite_val, val)
        m.clear()
        if match(m, pat, val) {
            val = subst(m, repl, reflect::value_of((assert_as<ast::Node>(val.interface())).pos()))
        }
        return val
    }
    let mutable r = assert_as<&ast::File>(apply(rewrite_val, reflect::value_of(p)).interface())
    r.comments = cmap.filter(r).comments()
    return r
}

// set is a wrapper for x.Set(y); it protects the caller from panics if x cannot be changed to y.
function set(x: reflect::Value, y: reflect::Value) {
    if not x.can_set() or not y.is_valid() {
        return
    }
    defer function() {
        {
            let x = recover()
            if x != nil {
                {
                    let (s, ok) = try_as<string>(x)
                    if ok and (strings::contains(s, "type mismatch") or strings::contains(s, "not assignable")) {
                        return
                    }
                }
                panic(x)
            }
        }
    }()
    x.set(y)
}

let object_ptr_nil = reflect::value_of(nil as &ast::Object)

let scope_ptr_nil = reflect::value_of(nil as &ast::Scope)

let ident_type = reflect::type_for<&ast::Ident>()

let object_ptr_type = reflect::type_for<&ast::Object>()

let position_type = reflect::type_for<token::Pos>()

let call_expr_type = reflect::type_for<&ast::CallExpr>()

let scope_ptr_type = reflect::type_for<&ast::Scope>()

// apply replaces each AST field x in val with f(x), returning val.
// To avoid extra conversions, f operates on the reflect.Value form.
function apply(f: (reflect::Value) -> reflect::Value, val: reflect::Value) -> reflect::Value {
    if not val.is_valid() {
        return reflect::Value {}
    }
    if val.type() == object_ptr_type {
        return object_ptr_nil
    }
    if val.type() == scope_ptr_type {
        return scope_ptr_nil
    }
    {
        let v = reflect::indirect(val)
        when v.kind() is {
            reflect::SLICE => {
                {
                    let mutable i = 0
                    while i < v.len() {
                        let e = v.index(i)
                        set(e, f(e))
                        i += 1
                    }
                }
            }
            reflect::STRUCT => {
                {
                    let mutable i = 0
                    while i < v.num_field() {
                        let e = v.field(i)
                        set(e, f(e))
                        i += 1
                    }
                }
            }
            reflect::INTERFACE => {
                let e = v.elem()
                set(v, f(e))
            }
        }
    }
    return val
}

function is_wildcard(s: string) -> boolean {
    let (rune_val, size) = utf8::decode_rune_in_string(s)
    return size == s.length() and unicode::is_lower(rune_val)
}

// match reports whether pattern matches val,
// recording wildcard submatches in m.
// If m == nil, match checks whether pattern == val.
function match(mutable m: {string: reflect::Value}, pattern: reflect::Value, val: reflect::Value) -> boolean {
    if m != nil and pattern.is_valid() and pattern.type() == ident_type {
        let name = (assert_as<&ast::Ident>(pattern.interface())).name
        if is_wildcard(name) and val.is_valid() {
            {
                let (_, ok) = try_as<ast::Expr>(val.interface())
                if ok and not val.is_nil() {
                    {
                        let (old, ok) = m[name]
                        if ok {
                            return match(nil, old, val)
                        }
                    }
                    m[name] = val
                    return true
                }
            }
        }
    }
    if not pattern.is_valid() or not val.is_valid() {
        return not pattern.is_valid() and not val.is_valid()
    }
    if pattern.type() != val.type() {
        return false
    }
    when pattern.type() is {
        ident_type => {
            let p = assert_as<&ast::Ident>(pattern.interface())
            let v = assert_as<&ast::Ident>(val.interface())
            return (p == nil and v == nil) or (p != nil and v != nil and p.name == v.name)
        }
        object_ptr_type | position_type => {
            return true
        }
        call_expr_type => {
            let p = assert_as<&ast::CallExpr>(pattern.interface())
            let v = assert_as<&ast::CallExpr>(val.interface())
            if p.ellipsis.is_valid() != v.ellipsis.is_valid() {
                return false
            }
        }
    }
    let p = reflect::indirect(pattern)
    let v = reflect::indirect(val)
    if not p.is_valid() or not v.is_valid() {
        return not p.is_valid() and not v.is_valid()
    }
    when p.kind() is {
        reflect::SLICE => {
            if p.len() != v.len() {
                return false
            }
            {
                let mutable i = 0
                while i < p.len() {
                    if not match(m, p.index(i), v.index(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        reflect::STRUCT => {
            {
                let mutable i = 0
                while i < p.num_field() {
                    if not match(m, p.field(i), v.field(i)) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        reflect::INTERFACE => {
            return match(m, p.elem(), v.elem())
        }
    }
    return p.interface() == v.interface()
}

// subst returns a copy of pattern with values from m substituted in place
// of wildcards and pos used as the position of tokens from the pattern.
// if m == nil, subst returns a copy of pattern and doesn't change the line
// number information.
function subst(m: {string: reflect::Value}, pattern: reflect::Value, pos: reflect::Value) -> reflect::Value {
    if not pattern.is_valid() {
        return reflect::Value {}
    }
    if m != nil and pattern.type() == ident_type {
        let name = (assert_as<&ast::Ident>(pattern.interface())).name
        if is_wildcard(name) {
            {
                let (old, ok) = m[name]
                if ok {
                    return subst(nil, old, reflect::Value {})
                }
            }
        }
    }
    if pos.is_valid() and pattern.type() == position_type {
        {
            let old = assert_as<token::Pos>(pattern.interface())
            if not old.is_valid() {
                return pattern
            }
        }
        return pos
    }
    {
        let p = pattern
        when p.kind() is {
            reflect::SLICE => {
                if p.is_nil() {
                    return reflect::zero(p.type())
                }
                let v = reflect::make_slice(p.type(), p.len(), p.len())
                {
                    let mutable i = 0
                    while i < p.len() {
                        v.index(i).set(subst(m, p.index(i), pos))
                        i += 1
                    }
                }
                return v
            }
            reflect::STRUCT => {
                let v = reflect::new(p.type()).elem()
                {
                    let mutable i = 0
                    while i < p.num_field() {
                        v.field(i).set(subst(m, p.field(i), pos))
                        i += 1
                    }
                }
                return v
            }
            reflect::POINTER => {
                let v = reflect::new(p.type()).elem()
                {
                    let elem = p.elem()
                    if elem.is_valid() {
                        v.set(subst(m, elem, pos).addr())
                    }
                }
                return v
            }
            reflect::INTERFACE => {
                let v = reflect::new(p.type()).elem()
                {
                    let elem = p.elem()
                    if elem.is_valid() {
                        v.set(subst(m, elem, pos))
                    }
                }
                return v
            }
        }
    }
    return pattern
}
