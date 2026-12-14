// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements printing of expressions.

// Translated from go1.27.5 src/go/types/exprstring.go
module types

import bytes
import fmt
import go.ast

// expr_string returns the (possibly shortened) string representation for x.
// Shortened representations are suitable for user interfaces but may not
// necessarily follow Go syntax.
export function expr_string(x: ast::Expr) -> string {
    let mutable buf = bytes::Buffer {}
    write_expr(&buf, x)
    return buf.string()
}

// write_expr writes the (possibly shortened) string representation for x to buf.
// Shortened representations are suitable for user interfaces but may not
// necessarily follow Go syntax.
export function write_expr(mutable buf: &bytes::Buffer, x: ast::Expr) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(buf, "(ast: %T)", x)
            }
            &ast::Ident as x => {
                buf.write_string(x.name)
            }
            &ast::Ellipsis as x => {
                buf.write_string("...")
                if x.elt != nil {
                    write_expr(buf, x.elt)
                }
            }
            &ast::BasicLit as x => {
                buf.write_string(x.value)
            }
            &ast::FuncLit as x => {
                buf.write_byte('(')
                write_expr(buf, x.type)
                buf.write_string(" literal)")
            }
            &ast::CompositeLit as x => {
                write_expr(buf, x.type)
                buf.write_byte('{')
                if x.elts.length() > 0 {
                    buf.write_string("…")
                }
                buf.write_byte('}')
            }
            &ast::ParenExpr as x => {
                buf.write_byte('(')
                write_expr(buf, x.x)
                buf.write_byte(')')
            }
            &ast::SelectorExpr as x => {
                write_expr(buf, x.x)
                buf.write_byte('.')
                buf.write_string(x.sel.name)
            }
            &ast::IndexExpr | &ast::IndexListExpr as x => {
                let ix = unpack_indexed_expr(x)
                write_expr(buf, ix.x)
                buf.write_byte('[')
                write_expr_list(buf, ix.indices)
                buf.write_byte(']')
            }
            &ast::SliceExpr as x => {
                write_expr(buf, x.x)
                buf.write_byte('[')
                if x.low != nil {
                    write_expr(buf, x.low)
                }
                buf.write_byte(':')
                if x.high != nil {
                    write_expr(buf, x.high)
                }
                if x.slice3 {
                    buf.write_byte(':')
                    if x.max != nil {
                        write_expr(buf, x.max)
                    }
                }
                buf.write_byte(']')
            }
            &ast::TypeAssertExpr as x => {
                write_expr(buf, x.x)
                buf.write_string(".(")
                write_expr(buf, x.type)
                buf.write_byte(')')
            }
            &ast::CallExpr as x => {
                write_expr(buf, x.fun)
                buf.write_byte('(')
                write_expr_list(buf, x.args)
                if has_dots(x) {
                    buf.write_string("...")
                }
                buf.write_byte(')')
            }
            &ast::StarExpr as x => {
                buf.write_byte('*')
                write_expr(buf, x.x)
            }
            &ast::UnaryExpr as x => {
                buf.write_string(x.op.string())
                write_expr(buf, x.x)
            }
            &ast::BinaryExpr as x => {
                write_expr(buf, x.x)
                buf.write_byte(' ')
                buf.write_string(x.op.string())
                buf.write_byte(' ')
                write_expr(buf, x.y)
            }
            &ast::ArrayType as x => {
                buf.write_byte('[')
                if x.len != nil {
                    write_expr(buf, x.len)
                }
                buf.write_byte(']')
                write_expr(buf, x.elt)
            }
            &ast::StructType as x => {
                buf.write_string("struct{")
                write_field_list(buf, x.fields.list, "; ", false)
                buf.write_byte('}')
            }
            &ast::FuncType as x => {
                buf.write_string("func")
                write_sig_expr(buf, x)
            }
            &ast::InterfaceType as x => {
                buf.write_string("interface{")
                write_field_list(buf, x.methods.list, "; ", true)
                buf.write_byte('}')
            }
            &ast::MapType as x => {
                buf.write_string("map[")
                write_expr(buf, x.key)
                buf.write_byte(']')
                write_expr(buf, x.value)
            }
            &ast::ChanType as x => {
                let mutable s: string = ""
                when x.dir is {
                    ast::SEND => {
                        s = "chan<- "
                    }
                    ast::RECV => {
                        s = "<-chan "
                    }
                    _ => {
                        s = "chan "
                    }
                }
                buf.write_string(s)
                write_expr(buf, x.value)
            }
        }
    }
}

function write_sig_expr(mutable buf: &bytes::Buffer, sig: &ast::FuncType) {
    buf.write_byte('(')
    write_field_list(buf, sig.params.list, ", ", false)
    buf.write_byte(')')
    let mutable res = sig.results
    let n = res.num_fields()
    if n == 0 {
        return
    }
    buf.write_byte(' ')
    if n == 1 and res.list[0].names.length() == 0 {
        write_expr(buf, res.list[0].type)
        return
    }
    buf.write_byte('(')
    write_field_list(buf, res.list, ", ", false)
    buf.write_byte(')')
}

function write_field_list(mutable buf: &bytes::Buffer, list: [&ast::Field], sep: string, iface: boolean) {
    for (i, f) in list {
        if i > 0 {
            buf.write_string(sep)
        }
        write_ident_list(buf, f.names)
        {
            let (sig, _) = try_as<&ast::FuncType>(f.type)
            if sig != nil and iface {
                write_sig_expr(buf, sig)
                continue
            }
        }
        if f.names.length() > 0 {
            buf.write_byte(' ')
        }
        write_expr(buf, f.type)
    }
}

function write_ident_list(mutable buf: &bytes::Buffer, list: [&ast::Ident]) {
    for (i, x) in list {
        if i > 0 {
            buf.write_string(", ")
        }
        buf.write_string(x.name)
    }
}

function write_expr_list(mutable buf: &bytes::Buffer, list: [ast::Expr]) {
    for (i, x) in list {
        if i > 0 {
            buf.write_string(", ")
        }
        write_expr(buf, x)
    }
}
