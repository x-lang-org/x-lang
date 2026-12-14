// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/zerovalue.go
module typesinternal

import fmt
import go.ast
import go.token
import go.types
import strings

// zero_string returns the string representation of the zero value for any type t.
// The boolean result indicates whether the type is or contains an invalid type
// or a non-basic (constraint) interface type.
// Even for invalid input types, ZeroString may return a partially correct
// string representation. The caller should use the returned isValid boolean
// to determine the validity of the expression.
// When assigning to a wider type (such as 'any'), it's the caller's
// responsibility to handle any necessary type conversions.
// This string can be used on the right-hand side of an assignment where the
// left-hand side has that explicit type.
// References to named types are qualified by an appropriate (optional)
// qualifier function.
// Exception: This does not apply to tuples. Their string representation is
// informational only and cannot be used in an assignment.
// See `zero_expr` for a variant that returns an `ast::Expr`.
export function zero_string(t: types::Type, qual: types::Qualifier) -> (string, boolean) {
    {
        let t = t
        when t is {
            &types::Basic as t => {
                when {
                    t.info() & types::IS_BOOLEAN != 0 => {
                        return ("false", true)
                    }
                    t.info() & types::IS_NUMERIC != 0 => {
                        return ("0", true)
                    }
                    t.info() & types::IS_STRING != 0 => {
                        return ("\"\"", true)
                    }
                    t.kind() == types::UNSAFE_POINTER => {
                        return ("nil", true)
                    }
                    t.kind() == types::UNTYPED_NIL => {
                        return ("nil", true)
                    }
                    t.kind() == types::INVALID => {
                        return ("invalid", false)
                    }
                    _ => {
                        panic(fmt::sprintf("ZeroString for unexpected type %v", t))
                    }
                }
            }
            &types::Pointer | &types::Slice | &types::Chan | &types::Map | &types::Signature => {
                return ("nil", true)
            }
            &types::Interface as t => {
                if not t.is_method_set() {
                    return ("invalid", false)
                }
                return ("nil", true)
            }
            &types::Named as t => {
                {
                    let under = t.underlying()
                    when under is {
                        &types::Struct | &types::Array => {
                            return (types::type_string(t, qual) + "{}", true)
                        }
                        _ => {
                            return zero_string(under, qual)
                        }
                    }
                }
            }
            &types::Alias as t => {
                when t.underlying() is {
                    &types::Struct | &types::Array => {
                        return (types::type_string(t, qual) + "{}", true)
                    }
                    _ => {
                        return zero_string(types::unalias(t), qual)
                    }
                }
            }
            &types::Array | &types::Struct as t => {
                return (types::type_string(t, qual) + "{}", true)
            }
            &types::TypeParam as t => {
                return ("*new(" + types::type_string(t, qual) + ")", true)
            }
            &types::Tuple as t => {
                let mutable is_valid = true
                let mutable components = ([string])::with_length(t.len())
                {
                    let mutable i = 0
                    while i < t.len() {
                        let (comp, ok) = zero_string(t.at(i).type(), qual)
                        components[i] = comp
                        is_valid = is_valid and ok
                        i += 1
                    }
                }
                return ("(" + strings::join(components, ", ") + ")", is_valid)
            }
            &types::Union as t => {
                panic(fmt::sprintf("invalid type for a variable: %v", t))
            }
            _ => {
                panic(t)
            }
        }
    }
}

// zero_expr returns the ast.Expr representation of the zero value for any type t.
// The boolean result indicates whether the type is or contains an invalid type
// or a non-basic (constraint) interface type.
// Even for invalid input types, ZeroExpr may return a partially correct ast.Expr
// representation. The caller should use the returned isValid boolean to determine
// the validity of the expression.
// This function is designed for types suitable for variables and should not be
// used with Tuple or Union types.References to named types are qualified by an
// appropriate (optional) qualifier function.
// See `zero_string` for a variant that returns a string.
export function zero_expr(t: types::Type, qual: types::Qualifier) -> (ast::Expr, boolean) {
    {
        let t = t
        when t is {
            &types::Basic as t => {
                when {
                    t.info() & types::IS_BOOLEAN != 0 => {
                        return (&ast::Ident { name: "false" }, true)
                    }
                    t.info() & types::IS_NUMERIC != 0 => {
                        return (&ast::BasicLit { kind: token::INT, value: "0" }, true)
                    }
                    t.info() & types::IS_STRING != 0 => {
                        return (&ast::BasicLit { kind: token::STRING, value: "\"\"" }, true)
                    }
                    t.kind() == types::UNSAFE_POINTER => {
                        return (ast::new_ident("nil"), true)
                    }
                    t.kind() == types::UNTYPED_NIL => {
                        return (ast::new_ident("nil"), true)
                    }
                    t.kind() == types::INVALID => {
                        return (&ast::BasicLit { kind: token::STRING, value: "\"invalid\"" }, false)
                    }
                    _ => {
                        panic(fmt::sprintf("ZeroExpr for unexpected type %v", t))
                    }
                }
            }
            &types::Pointer | &types::Slice | &types::Chan | &types::Map | &types::Signature => {
                return (ast::new_ident("nil"), true)
            }
            &types::Interface as t => {
                if not t.is_method_set() {
                    return (&ast::BasicLit { kind: token::STRING, value: "\"invalid\"" }, false)
                }
                return (ast::new_ident("nil"), true)
            }
            &types::Named as t => {
                {
                    let under = t.underlying()
                    when under is {
                        &types::Struct | &types::Array => {
                            return (&ast::CompositeLit { type: type_expr(t, qual) }, true)
                        }
                        _ => {
                            return zero_expr(under, qual)
                        }
                    }
                }
            }
            &types::Alias as t => {
                when t.underlying() is {
                    &types::Struct | &types::Array => {
                        return (&ast::CompositeLit { type: type_expr(t, qual) }, true)
                    }
                    _ => {
                        return zero_expr(types::unalias(t), qual)
                    }
                }
            }
            &types::Array | &types::Struct as t => {
                return (&ast::CompositeLit { type: type_expr(t, qual) }, true)
            }
            &types::TypeParam as t => {
                return (&ast::StarExpr { x: &ast::CallExpr { fun: ast::new_ident("new"), args: [ast::new_ident(t.obj().name())] } }, true)
            }
            &types::Tuple as t => {
                panic(fmt::sprintf("invalid type for a variable: %v", t))
            }
            &types::Union as t => {
                panic(fmt::sprintf("invalid type for a variable: %v", t))
            }
            _ => {
                panic(t)
            }
        }
    }
}

// type_expr returns syntax for the specified type. References to named types
// are qualified by an appropriate (optional) qualifier function.
// It may panic for types such as Tuple or Union.
// See also https://go.dev/issues/75604, which will provide a robust
// Type-to-valid-Go-syntax formatter.
export function type_expr(t: types::Type, qual: types::Qualifier) -> ast::Expr {
    when t is {
        &types::Basic as t => {
            when t.kind() is {
                types::UNSAFE_POINTER => {
                    return &ast::SelectorExpr { x: ast::new_ident(qual(types::new_package("unsafe", "unsafe"))), sel: ast::new_ident("Pointer") }
                }
                _ => {
                    return ast::new_ident(t.name())
                }
            }
        }
        &types::Pointer as t => {
            return &ast::UnaryExpr { op: token::MUL, x: type_expr(t.elem(), qual) }
        }
        &types::Array as t => {
            return &ast::ArrayType { len: &ast::BasicLit { kind: token::INT, value: fmt::sprintf("%d", t.len()) }, elt: type_expr(t.elem(), qual) }
        }
        &types::Slice as t => {
            return &ast::ArrayType { elt: type_expr(t.elem(), qual) }
        }
        &types::Map as t => {
            return &ast::MapType { key: type_expr(t.key(), qual), value: type_expr(t.elem(), qual) }
        }
        &types::Chan as t => {
            let mutable dir = t.dir() as ast::ChanDir
            if t.dir() == types::SEND_RECV {
                dir = ast::SEND | ast::RECV
            }
            return &ast::ChanType { dir: dir, value: type_expr(t.elem(), qual) }
        }
        &types::Signature as t => {
            let mutable params: [&ast::Field] = nil
            for v in t.params().variables() {
                params = params.appending(&ast::Field { type: type_expr(v.type(), qual), names: [&ast::Ident { name: v.name() }] })
            }
            if t.variadic() {
                let mutable last = params[params.length() - 1]
                last.type = &ast::Ellipsis { elt: (assert_as<&ast::ArrayType>(last.type)).elt }
            }
            let mutable returns: [&ast::Field] = nil
            for v in t.results().variables() {
                returns = returns.appending(&ast::Field { type: type_expr(v.type(), qual) })
            }
            return &ast::FuncType { params: &ast::FieldList { list: params }, results: &ast::FieldList { list: returns } }
        }
        &types::TypeParam as t => {
            let pkg_name = qual(t.obj().pkg())
            if pkg_name == "" or t.obj().pkg() == nil {
                return ast::new_ident(t.obj().name())
            }
            return &ast::SelectorExpr { x: ast::new_ident(pkg_name), sel: ast::new_ident(t.obj().name()) }
        }
        NamedOrAlias as t => {
            let mutable expr: ast::Expr = ast::new_ident(t.obj().name())
            {
                let pkg_name = qual(t.obj().pkg())
                if pkg_name != "." and pkg_name != "" {
                    expr = &ast::SelectorExpr { x: ast::new_ident(pkg_name), sel: assert_as<&ast::Ident>(expr) }
                }
            }
            {
                let (has_type_args, ok) = try_as<interface { function type_args() -> &types::TypeList }>(t)
                if ok {
                    {
                        let mutable type_args = has_type_args.type_args()
                        if type_args != nil and type_args.len() > 0 {
                            let mutable indices: [ast::Expr] = nil
                            for t0 in type_args.types() {
                                indices = indices.appending(type_expr(t0, qual))
                            }
                            expr = &ast::IndexListExpr { x: expr, indices: indices }
                        }
                    }
                }
            }
            return expr
        }
        &types::Struct as t => {
            return ast::new_ident(t.string())
        }
        &types::Interface as t => {
            return ast::new_ident(t.string())
        }
        &types::Union as t => {
            if t.len() == 0 {
                panic("Union type should have at least one term")
            }
            let mutable union: ast::Expr = nil
            for i in 0..<t.len() {
                let mutable term = t.term(i)
                let mutable term_expr = type_expr(term.type(), qual)
                if term.tilde() {
                    term_expr = &ast::UnaryExpr { op: token::TILDE, x: term_expr }
                }
                if i == 0 {
                    union = term_expr
                } else {
                    union = &ast::BinaryExpr { x: union, op: token::OR, y: term_expr }
                }
            }
            return union
        }
        &types::Tuple => {
            panic("invalid input type types.Tuple")
        }
        _ => {
            panic("unreachable")
        }
    }
}
