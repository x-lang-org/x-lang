// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/signature.go
module types

import fmt
import go.ast
import go.token
import internal.types.errors as .
import path.filepath
import strings

// A Signature represents a (non-builtin) function or method type.
// The receiver is ignored when comparing signatures for identity.
export struct Signature {
    rparams: &TypeParamList,
    tparams: &TypeParamList,
    scope: &Scope,
    recv_field: &Var,
    recvold: &Var,
    params_field: &Tuple,
    results_field: &Tuple,
    variadic_field: boolean,
}

// sentinel value for detecting method expressions
let method_expr_sentinel = &Var {}

// new_signature returns a new function type for the given receiver, parameters,
// and results, either of which may be nil. If variadic is set, the function
// is variadic, it must have at least one parameter, and the last parameter
// must be of unnamed slice type.
// Deprecated: Use `new_signature_type` instead which allows for type parameters.
//go:fix inline
export function new_signature(recv: &Var, params: &Tuple, results: &Tuple, variadic: boolean) -> &Signature {
    return new_signature_type(recv, nil, nil, params, results, variadic)
}

// new_signature_type creates a new function type for the given receiver,
// receiver type parameters, type parameters, parameters, and results.
// If variadic is set, params must hold at least one parameter and the
// last parameter must be an unnamed slice or a type parameter whose
// type set has an unnamed slice as common underlying type.
// As a special case, to support append([byte], str...), for variadic
// signatures the last parameter may also be a string type, or a type
// parameter containing a mix of byte slices and string types in its
// type set. It may even be a named [byte] slice type resulting from
// instantiation of such a type parameter.
// If recvTypeParams is non-empty, recv must be non-nil.
export function new_signature_type(recv: &Var, recv_type_params: [&TypeParam], type_params: [&TypeParam], mutable params: &Tuple, results: &Tuple, variadic: boolean) -> &Signature {
    if variadic {
        let n = params.len()
        if n == 0 {
            panic("variadic function must have at least one parameter")
        }
        let last = params.at(n - 1).object.typ
        let mutable s_1: &Slice = nil
        for t in typeset(last) {
            if t == nil {
                break
            }
            let mutable s: &Slice = nil
            if is_string(t) {
                s = new_slice(universe_byte)
            } else {
                (s, _) = try_as<&Slice>(t.underlying())
            }
            if s_1 == nil {
                s_1 = s
            } else if s == nil or not identical(s_1, s) {
                s_1 = nil
                break
            }
        }
        if s_1 == nil {
            panic(fmt::sprintf("got %s, want variadic parameter of slice or string type", last))
        }
    }
    let mutable sig = &Signature { recv_field: recv, params_field: params, results_field: results, variadic_field: variadic }
    if recv_type_params.length() != 0 {
        if recv == nil {
            panic("function with receiver type parameters must have a receiver")
        }
        sig.rparams = bind_t_params(recv_type_params)
    }
    if type_params.length() != 0 {
        sig.tparams = bind_t_params(type_params)
    }
    return sig
}

// Signature.recv returns the receiver of signature s (if a method), or nil if a
// function. It is ignored when comparing signatures for identity.
// For an abstract method, Recv returns the enclosing interface either
// as a *`Named` or an *`Interface`. Due to embedding, an interface may
// contain methods whose receiver type is a different interface.
export function (s: &Signature).recv() -> &Var {
    return s.recv_field
}

// Signature.type_params returns the type parameters of signature s, or nil.
export function (s: &Signature).type_params() -> &TypeParamList {
    return s.tparams
}

// Signature.recv_type_params returns the receiver type parameters of signature s, or nil.
export function (s: &Signature).recv_type_params() -> &TypeParamList {
    return s.rparams
}

// Signature.params returns the parameters of signature s, or nil.
// See `new_signature_type` for details of variadic functions.
export function (s: &Signature).params() -> &Tuple {
    return s.params_field
}

// Signature.results returns the results of signature s, or nil.
export function (s: &Signature).results() -> &Tuple {
    return s.results_field
}

// Signature.variadic reports whether the signature s is variadic.
export function (s: &Signature).variadic() -> boolean {
    return s.variadic_field
}

export function (s: &Signature).underlying() -> Type {
    return s
}

export function (s: &Signature).string() -> string {
    return type_string(s, nil)
}

// Checker.func_type type-checks a function or method type.
function (mutable check: &Checker).func_type(mutable sig: &Signature, mutable recv_par: &ast::FieldList, mutable ftyp: &ast::FuncType) {
    check.open_scope(ftyp, "function")
    check.environment.scope.is_func = true
    check.record_scope(ftyp, check.environment.scope)
    sig.scope = check.environment.scope
    defer check.close_scope()
    let mutable recv: &Var = nil
    let mutable rparams: &TypeParamList = nil
    if recv_par != nil and recv_par.num_fields() > 0 {
        {
            let n = recv_par.list.length()
            if n > 1 {
                check.error(recv_par.list[n - 1], INVALID_RECV, "method has multiple receivers")
            }
        }
        let scope_pos = ftyp.pos()
        (recv, rparams) = check.collect_recv(recv_par.list[0], scope_pos)
    }
    if ftyp.type_params != nil {
        check.collect_type_params(&sig.tparams, ftyp.type_params)
    }
    let (pnames, params, variadic) = check.collect_params(PARAM_VAR, ftyp.params)
    let (rnames, results, _) = check.collect_params(RESULT_VAR, ftyp.results)
    let scope_pos = ftyp.end()
    if recv != nil and recv.object.name_field != "" {
        check.declare(check.environment.scope, recv_par.list[0].names[0], recv, scope_pos)
    }
    check.declare_params(pnames, params, scope_pos)
    check.declare_params(rnames, results, scope_pos)
    sig.recv_field = recv
    sig.rparams = rparams
    sig.params_field = new_tuple(params...)
    sig.results_field = new_tuple(results...)
    sig.variadic_field = variadic
}

// Checker.collect_recv extracts the method receiver and its type parameters (if any) from rparam.
// It declares the type parameters (but not the receiver) in the current scope, and
// returns the receiver variable and its type parameter list (if any).
function (mutable check: &Checker).collect_recv(mutable rparam: &ast::Field, scope_pos: token::Pos) -> (&Var, &TypeParamList) {
    let (rptr, rbase, rtparams) = check.unpack_recv(rparam.type, true)
    let mutable recv_type: Type = typ[INVALID]
    let mutable recv_t_params_list: &TypeParamList = nil
    if rtparams == nil {
        recv_type = check.var_type(rparam.type)
        let (mutable a, _) = try_as<&Alias>(unpointer(recv_type))
        while a != nil {
            let base_type = unpointer(a.from_rhs)
            {
                let (g, _) = try_as<GenericType>(base_type)
                if g != nil and g.type_params() != nil {
                    check.errorf(rbase, INVALID_RECV, "cannot define new methods on instantiated type %s", g)
                    recv_type = typ[INVALID]
                    break
                }
            }
            (a, _) = try_as<&Alias>(base_type)
        }
    } else {
        let mutable base_type: &Named = nil
        let mutable cause: string = ""
        {
            let t = check.generic_type(rbase, &cause)
            if is_valid(t) {
                when t is {
                    &Named as t => {
                        base_type = t
                    }
                    &Alias as t => {
                        if is_valid(t) {
                            check.errorf(rbase, INVALID_RECV, "cannot define new methods on generic alias type %s", t)
                        }
                    }
                    _ => {
                        panic("unreachable")
                    }
                }
            } else {
                if cause != "" {
                    check.errorf(rbase, INVALID_RECV, "%s", cause)
                }
            }
        }
        let mutable recv_t_params = ([&TypeParam])::with_length(rtparams.length())
        for (i, rparam) in rtparams {
            let tpar = check.declare_type_param(rparam, scope_pos)
            recv_t_params[i] = tpar
            check.record_use(rparam, tpar.obj_field)
            check.record_type_and_value(rparam, TYPEXPR, tpar, nil)
        }
        recv_t_params_list = bind_t_params(recv_t_params)
        if base_type != nil {
            let base_t_params = base_type.type_params().list()
            if recv_t_params.length() == base_t_params.length() {
                let smap = make_rename_map(base_t_params, recv_t_params)
                for (i, recv_t_par) in recv_t_params {
                    let base_t_par = base_t_params[i]
                    check.mono.record_canon(recv_t_par, base_t_par)
                    recv_t_par.bound = check.subst(recv_t_par.obj_field.object.pos_field, base_t_par.bound, smap, nil, check.context())
                }
            } else {
                let got = measure(recv_t_params.length(), "type parameter")
                check.errorf(rbase, BAD_RECV, "receiver declares %s, but receiver base type declares %d", got, base_t_params.length())
            }
            check.verify_versionf(rbase, go1_18, "type instantiation")
            let mutable targs = ([Type])::with_length(recv_t_params.length())
            for (i, targ) in recv_t_params {
                targs[i] = targ
            }
            recv_type = check.instance(rparam.type.pos(), base_type, targs, nil, check.context())
            check.record_instance(rbase, targs, recv_type)
            if rptr and is_valid(recv_type) {
                recv_type = new_pointer(recv_type)
            }
            check.record_parenthesized_recv_types(rparam.type, recv_type)
        }
    }
    let mutable rname: &ast::Ident = nil
    {
        let n = rparam.names.length()
        if n >= 1 {
            if n > 1 {
                check.error(rparam.names[n - 1], INVALID_RECV, "method has multiple receivers")
            }
            rname = rparam.names[0]
        }
    }
    let mutable recv: &Var = nil
    if rname != nil and rname.name != "" {
        recv = new_var_inner(RECV_VAR, rname.pos(), check.pkg, rname.name, recv_type)
    } else {
        recv = new_var_inner(RECV_VAR, rparam.pos(), check.pkg, "", recv_type)
        check.record_implicit(rparam, recv)
    }
    check.later(function() {
        check.valid_recv(rbase, recv)
    }).describef(recv, "validRecv(%s)", recv)
    return (recv, recv_t_params_list)
}

function unpointer(mutable t: Type) -> Type {
    loop {
        let (p, _) = try_as<&Pointer>(t)
        if p == nil {
            return t
        }
        t = p.base
    }
}

// Checker.record_parenthesized_recv_types records parenthesized intermediate receiver type
// expressions that all map to the same type, by recursively unpacking expr and
// recording the corresponding type for it. Example:
// expression  -->  type
// ----------------------
// (*(T[P]))        *T[P]
// *(T[P])         *T[P]
// (T[P])          T[P]
// T[P]           T[P]
function (mutable check: &Checker).record_parenthesized_recv_types(mutable expr: ast::Expr, mutable typ: Type) {
    loop {
        check.record_type_and_value(expr, TYPEXPR, typ, nil)
        when expr is {
            &ast::ParenExpr as e => {
                expr = e.x
            }
            &ast::StarExpr as e => {
                expr = e.x
                let (ptr, _) = try_as<&Pointer>(typ)
                if ptr == nil {
                    return
                }
                typ = ptr.base
            }
            _ => {
                return
            }
        }
    }
}

// Checker.collect_params collects (but does not declare) all parameter/result
// variables of list and returns the list of names and corresponding
// variables, and whether the (parameter) list is variadic.
// Anonymous parameters are recorded with nil names.
function (mutable check: &Checker).collect_params(kind: VarKind, list: &ast::FieldList) -> ([&ast::Ident], [&Var], boolean) {
    let mutable names: [&ast::Ident] = nil
    let mutable params: [&Var] = nil
    let mutable variadic: boolean = false
    if list == nil {
        return (names, params, variadic)
    }
    let mutable named: boolean = false
    let mutable anonymous: boolean = false
    for (i, field) in list.list {
        let mutable ftype = field.type
        {
            let (t, _) = try_as<&ast::Ellipsis>(ftype)
            if t != nil {
                ftype = t.elt
                if kind == PARAM_VAR and i == list.list.length() - 1 and field.names.length() <= 1 {
                    variadic = true
                } else {
                    check.soft_errorf(t, INVALID_SYNTAX_TREE, "invalid use of ...")
                }
            }
        }
        let typ = check.var_type(ftype)
        if field.names.length() > 0 {
            for name in field.names {
                if name.name == "" {
                    check.error(name, INVALID_SYNTAX_TREE, "anonymous parameter")
                }
                let par = new_var_inner(kind, name.pos(), check.pkg, name.name, typ)
                names = names.appending(name)
                params = params.appending(par)
            }
            named = true
        } else {
            let par = new_var_inner(kind, ftype.pos(), check.pkg, "", typ)
            check.record_implicit(field, par)
            names = names.appending(nil)
            params = params.appending(par)
            anonymous = true
        }
    }
    if named and anonymous {
        check.error(list, INVALID_SYNTAX_TREE, "list contains both named and anonymous parameters")
    }
    if variadic {
        let mutable last = params[params.length() - 1]
        last.object.typ = &Slice { elem_field: last.object.typ }
        check.record_type_and_value(list.list[list.list.length() - 1].type, TYPEXPR, last.object.typ, nil)
    }
    return (names, params, variadic)
}

// Checker.declare_params declares each named parameter in the current scope.
function (mutable check: &Checker).declare_params(names: [&ast::Ident], params: [&Var], scope_pos: token::Pos) {
    for (i, name) in names {
        if name != nil and name.name != "" {
            check.declare(check.environment.scope, name, params[i], scope_pos)
        }
    }
}

// Checker.valid_recv verifies that the receiver satisfies its respective spec requirements
// and reports an error otherwise.
function (mutable check: &Checker).valid_recv(pos: Positioner, recv: &Var) {
    let (rtyp, _) = deref(recv.object.typ)
    let atyp = unalias(rtyp)
    if not is_valid(atyp) {
        return
    }
    when atyp is {
        &Named as t => {
            if t.obj_field.object.pkg_field != check.pkg or is_c_go_type_obj(check.fset, t.obj_field) {
                check.errorf(pos, INVALID_RECV, "cannot define new methods on non-local type %s", rtyp)
                break
            }
            let mutable cause: string = ""
            when t.underlying() is {
                &Basic as u => {
                    if u.kind_field == UNSAFE_POINTER {
                        cause = "unsafe.Pointer"
                    }
                }
                &Pointer | &Interface => {
                    cause = "pointer or interface type"
                }
                &TypeParam => {
                    panic("unreachable")
                }
            }
            if cause != "" {
                check.errorf(pos, INVALID_RECV, "invalid receiver type %s (%s)", rtyp, cause)
            }
        }
        &Basic => {
            check.errorf(pos, INVALID_RECV, "cannot define new methods on non-local type %s", rtyp)
        }
        _ => {
            check.errorf(pos, INVALID_RECV, "invalid receiver type %s", recv.object.typ)
        }
    }
}

// is_c_go_type_obj reports whether the given type name was created by cgo.
function is_c_go_type_obj(mutable fset: &token::FileSet, obj: &TypeName) -> boolean {
    return strings::has_prefix(obj.object.name_field, "_Ctype_") or strings::has_prefix(filepath::base(fset.file(obj.object.pos_field).name()), "_cgo_")
}
