// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/testinggoroutine/util.go
module testinggoroutine

import go.ast
import go.types
import slices

// local_function_decls returns a mapping from *types.Func to *ast.FuncDecl in files.
function local_function_decls(info: &types::Info, files: [&ast::File]) -> (&types::Func) -> &ast::FuncDecl {
    let mutable fn_decls: {&types::Func: &ast::FuncDecl} = nil
    return function(f: &types::Func) -> &ast::FuncDecl {
        if f != nil and fn_decls == nil {
            fn_decls = ({&types::Func: &ast::FuncDecl})::new()
            for file in files {
                for decl in file.decls {
                    {
                        let (fn_decl, ok) = try_as<&ast::FuncDecl>(decl)
                        if ok {
                            {
                                let (fn, ok) = try_as<&types::Func>(info.defs[fn_decl.name])
                                if ok {
                                    fn_decls[fn] = fn_decl
                                }
                            }
                        }
                    }
                }
            }
        }
        return fn_decls[f]
    }
}

// is_method_named returns true if f is a method defined
// in package with the path pkgPath with a name in names.
// (Unlike `analysis::is_method_named`, it ignores the receiver type name.)
function is_method_named(mutable f: &types::Func, pkg_path: string, names: [string]...) -> boolean {
    if f == nil {
        return false
    }
    if f.pkg() == nil or f.pkg().path() != pkg_path {
        return false
    }
    if f.signature().recv() == nil {
        return false
    }
    return slices::contains(names, f.object.name())
}

// func_lit_in_scope returns a FuncLit that id is at least initially assigned to.
// TODO: This is closely tied to id.Obj which is deprecated.
function func_lit_in_scope(id: &ast::Ident) -> &ast::FuncLit {
    if id.obj == nil {
        return nil
    }
    let mutable rhs: ast::Expr = nil
    when id.obj.decl is {
        &ast::AssignStmt as d => {
            for (i, x) in d.lhs {
                {
                    let (ident, is_ident) = try_as<&ast::Ident>(x)
                    if is_ident and ident.name == id.name and i < d.rhs.length() {
                        rhs = d.rhs[i]
                    }
                }
            }
        }
        &ast::ValueSpec as d => {
            for (i, n) in d.names {
                if n.name == id.name and i < d.values.length() {
                    rhs = d.values[i]
                }
            }
        }
    }
    let (lit, _) = try_as<&ast::FuncLit>(rhs)
    return lit
}
