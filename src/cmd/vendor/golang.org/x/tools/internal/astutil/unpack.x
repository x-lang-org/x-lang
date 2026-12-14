// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/unpack.go
module astutil

import go.ast
import "golang.org/x/tools/internal/typeparams"

// unpack_recv unpacks a receiver type expression, reporting whether it is a
// pointer receiver, along with the type name identifier and any receiver type
// parameter identifiers.
// Copied (with modifications) from go/types.
export function unpack_recv(mutable rtyp: ast::Expr) -> (boolean, &ast::Ident, [&ast::Ident]) {
    let mutable ptr: boolean = false
    let mutable rname: &ast::Ident = nil
    let mutable tparams: [&ast::Ident] = nil
    label 'l:
    loop {
        when rtyp is {
            &ast::ParenExpr as t => {
                rtyp = t.x
            }
            &ast::StarExpr as t => {
                ptr = true
                rtyp = t.x
            }
            _ => {
                break 'l
            }
        }
    }
    when rtyp is {
        &ast::IndexExpr | &ast::IndexListExpr => {
            let mutable indices: [ast::Expr] = nil
            (rtyp, _, indices, _) = typeparams::unpack_index_expr(rtyp)
            for arg in indices {
                let mutable par: &ast::Ident = nil
                when arg is {
                    &ast::Ident as arg => {
                        par = arg
                    }
                    _ => {
                    }
                }
                if par == nil {
                    par = &ast::Ident { name_pos: arg.pos(), name: "_" }
                }
                tparams = tparams.appending(par)
            }
        }
    }
    {
        let (name, _) = try_as<&ast::Ident>(rtyp)
        if name != nil {
            rname = name
        }
    }
    return (ptr, rname, tparams)
}
