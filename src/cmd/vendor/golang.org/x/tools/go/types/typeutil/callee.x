// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/types/typeutil/callee.x
module typeutil

import go.ast
import go.types
import unsafe as _

//x:linkname callee cmd/vendor/golang.org/x/tools/go/types/typeutil.Callee
// callee returns the named target of a function call, if any:
// a function, method, builtin, or variable.
// It returns nil for a T(x) conversion.
// Functions and methods may potentially have type parameters.
// Note: for calls of instantiated functions and methods, Callee returns
// the corresponding generic function or method on the generic type.
export function callee(info: &types::Info, call: &ast::CallExpr) -> types::Object {
    let obj = info.uses[used_ident(info, call.fun)]
    if obj == nil {
        return nil
    }
    {
        let (_, ok) = try_as<&types::TypeName>(obj)
        if ok {
            return nil
        }
    }
    return obj
}

//x:linkname static_callee cmd/vendor/golang.org/x/tools/go/types/typeutil.StaticCallee
// static_callee returns the target (function or method) of a static function
// call, if any. It returns nil for calls to builtins.
// Note: for calls of instantiated functions and methods, StaticCallee returns
// the corresponding generic function or method on the generic type.
export function static_callee(info: &types::Info, call: &ast::CallExpr) -> &types::Func {
    let obj = info.uses[used_ident(info, call.fun)]
    let (fn, _) = try_as<&types::Func>(obj)
    if fn == nil or interface_method(fn) {
        return nil
    }
    return fn
}

// used_ident is the implementation of [internal/typesinternal.UsedIdent].
// It returns the identifier associated with e.
// See typesinternal.UsedIdent for a fuller description.
// This function should live in typesinternal, but cannot because it would
// create an import cycle.
//x:linkname used_ident golang.org/x/tools/go/types/typeutil.usedIdent
function used_ident(info: &types::Info, mutable e: ast::Expr) -> &ast::Ident {
    if info.types == nil or info.uses == nil {
        panic("one of info.Types or info.Uses is nil; both must be populated")
    }
    when ast::unparen(e) is {
        &ast::IndexExpr as d => {
            if info.types[d.index].is_type() {
                e = d.x
            }
        }
        &ast::IndexListExpr as d => {
            e = d.x
        }
    }
    when ast::unparen(e) is {
        &ast::Ident as e => {
            return e
        }
        &ast::SelectorExpr as e => {
            return e.sel
        }
    }
    return nil
}

// interface_method reports whether its argument is a method of an interface.
// This function should live in typesinternal, but cannot because it would create an import cycle.
//x:linkname interface_method golang.org/x/tools/go/types/typeutil.interfaceMethod
function interface_method(mutable f: &types::Func) -> boolean {
    let mutable recv = f.signature().recv()
    return recv != nil and types::is_interface(recv.type())
}
