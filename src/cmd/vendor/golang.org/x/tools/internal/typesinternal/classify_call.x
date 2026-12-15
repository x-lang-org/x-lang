// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/internal/typesinternal/classify_call.x
module typesinternal

import fmt
import go.ast
import go.types
import unsafe as _

// CallKind describes the function position of an `&ast::CallExpr`.
export type CallKind = integer

export const CALL_STATIC: CallKind = 0

export const CALL_INTERFACE: CallKind = 1

export const CALL_DYNAMIC: CallKind = 2

export const CALL_BUILTIN: CallKind = 3

export const CALL_CONVERSION: CallKind = 4

//x:linkname call_kind_names cmd/vendor/golang.org/x/tools/internal/typesinternal.callKindNames
let call_kind_names = ["CallStatic", "CallInterface", "CallDynamic", "CallBuiltin", "CallConversion"]

export function (k: CallKind).string() -> string {
    {
        let i = k as integer
        if i >= 0 and i < call_kind_names.length() {
            return call_kind_names[i]
        }
    }
    return fmt::sprintf("typeutil.CallKind(%d)", k)
}

//x:linkname classify_call cmd/vendor/golang.org/x/tools/internal/typesinternal.ClassifyCall
// classify_call classifies the function position of a call expression (`&ast::CallExpr`).
// It distinguishes among true function calls, calls to builtins, and type conversions,
// and further classifies function calls as static calls (where the function is known),
// dynamic interface calls, and other dynamic calls.
// For the declarations:
// func f() {}
// func g[T any]() {}
// var v func()
// var s []func()
// type I interface { M() }
// var i I
// ClassifyCall returns the following:
// f()           CallStatic
// g[int]()      CallStatic
// i.M()         CallInterface
// min(1, 2)     CallBuiltin
// v()           CallDynamic
// s[0]()        CallDynamic
// int(x)        CallConversion
// [byte]("")    CallConversion
export function classify_call(info: &types::Info, call: &ast::CallExpr) -> CallKind {
    if info.types == nil {
        panic("ClassifyCall: info.Types is nil")
    }
    let tv = info.types[call.fun]
    if tv.is_type() {
        return CALL_CONVERSION
    }
    if tv.is_builtin() {
        return CALL_BUILTIN
    }
    let obj = info.uses[used_ident(info, call.fun)]
    when obj is {
        &types::Func as obj => {
            if interface_method(obj) {
                return CALL_INTERFACE
            }
            return CALL_STATIC
        }
        _ => {
            return CALL_DYNAMIC
        }
    }
}

//x:linkname used_ident cmd/vendor/golang.org/x/tools/internal/typesinternal.UsedIdent
// used_ident returns the identifier such that info.Uses[UsedIdent(info, e)]
// is the `types::Object` used by e, if any.
// If e is one of various forms of reference:
// f, c, v, T           lexical reference
// pkg.X                qualified identifier
// f[T] or pkg.F[K,V]   instantiations of the above kinds
// expr.f               field or method value selector
// T.f                  method expression selector
// UsedIdent returns the identifier whose is associated value in [types.Info.Uses]
// is the object to which it refers.
// For the declarations:
// func F[T any] {...}
// type I interface { M() }
// var (
// x int
// s struct { f  int }
// a []int
// i I
// )
// UsedIdent returns the following:
// Expr          UsedIdent
// x             x
// s.f           f
// F[int]        F
// i.M           M
// I.M           M
// min           min
// int           int
// 1             nil
// a[0]          nil
// [byte]        nil
// Note: if e is an instantiated function or method, UsedIdent returns
// the corresponding generic function or method on the generic type.
export function used_ident(info: &types::Info, e: ast::Expr) -> &ast::Ident {
    return used_ident_inner(info, e)
}

//x:linkname used_ident_inner golang.org/x/tools/go/types/typeutil.usedIdent
extern function used_ident_inner(info: &types::Info, e: ast::Expr) -> &ast::Ident

//x:linkname interface_method golang.org/x/tools/go/types/typeutil.interfaceMethod
extern function interface_method(f: &types::Func) -> boolean
