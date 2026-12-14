// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements type parameter inference.

// Translated from go1.27.5 src/cmd/compile/internal/types2/infer.go
module types2

import cmd.compile.internal.syntax
import fmt
import slices
import strings

// If enableReverseTypeInference is set, uninstantiated and
// partially instantiated generic functions may be assigned
// (incl. returned) to variables of function type and type
// inference will attempt to infer the missing type arguments.
// Available with go1.21.
const ENABLE_REVERSE_TYPE_INFERENCE = true

// Checker.infer attempts to infer the complete set of type arguments for generic function instantiation/call
// based on the given type parameters tparams, type arguments targs, function parameters params, and
// function arguments args, if any. There must be at least one type parameter, no more type arguments
// than type parameters, and params and args must match in number (incl. zero).
// If reverse is set, an error message's contents are reversed for a better error message for some
// errors related to reverse type inference (where the function call is synthetic).
// If successful, infer returns the complete list of given and inferred type arguments, one for each
// type parameter. Otherwise the result is nil. Errors are reported through the err parameter.
// Note: infer may fail (return nil) due to invalid args operands without reporting additional errors.
function (mutable check: &Checker).infer(pos: syntax::Pos, tparams: [&TypeParam], mutable targs: [Type], mutable params: &Tuple, args: [&Operand], reverse: boolean, mutable err: &Error_) -> [Type] {
    let mutable inferred: [Type] = nil
    if check.conf.error != nil {
        defer function() {
            assert(inferred == nil or (inferred.length() == tparams.length() and not slices::contains(inferred, nil)))
        }()
    }
    if TRACE_INFERENCE {
        check.dump("== infer : %s%s ➞ %s", tparams, params, targs)
        defer function() {
            check.dump("=> %s ➞ %s\n", tparams, inferred)
        }()
    }
    let n = tparams.length()
    assert(n > 0 and targs.length() <= n)
    assert(params.len() == args.length())
    if targs.length() == n and not slices::contains(targs, nil) {
        return targs
    }
    for arg in args {
        if not arg.is_valid() {
            return nil
        }
    }
    if targs.length() < n {
        let targs2 = ([Type])::with_length(n)
        targs2.copy_from(targs)
        targs = targs2
    }
    if params.len() > 0 {
        let smap = make_subst_map(tparams, targs)
        params = assert_as<&Tuple>(check.subst(nopos, params, smap, nil, check.context()))
    }
    let mutable u = new_unifier(check, tparams, targs, check.allow_version(go1_21))
    let errorf = function(tpar: Type, targ: Type, mutable arg: &Operand) {
        let targs = u.inferred(tparams)
        if targs[0] == nil {
            let mutable all_failed = true
            for targ in targs {
                if targ != nil {
                    all_failed = false
                    break
                }
            }
            if all_failed {
                err.addf(arg, "type %s of %s does not match %s (cannot infer %s)", targ, arg.expr, tpar, type_params_string(tparams))
                return
            }
        }
        let smap = make_subst_map(tparams, targs)
        let inferred = check.subst(arg.pos(), tpar, smap, nil, check.context())
        if inferred != tpar {
            if reverse {
                err.addf(arg, "inferred type %s for %s does not match type %s of %s", inferred, tpar, targ, arg.expr)
            } else {
                err.addf(arg, "type %s of %s does not match inferred type %s for %s", targ, arg.expr, inferred, tpar)
            }
        } else {
            err.addf(arg, "type %s of %s does not match %s", targ, arg.expr, tpar)
        }
    }
    let mutable untyped: [integer] = nil
    if TRACE_INFERENCE {
        u.tracef("== function parameters: %s", params)
        u.tracef("-- function arguments : %s", args)
    }
    for (i, arg) in args {
        if not arg.is_valid() {
            continue
        }
        let par = params.at(i)
        if is_parameterized(tparams, par.object.typ) or is_parameterized(tparams, arg.typ()) {
            if is_typed(arg.typ()) {
                if not u.unify(par.object.typ, arg.typ(), ASSIGN) {
                    errorf(par.object.typ, arg.typ(), arg)
                    return nil
                }
            } else {
                {
                    let (_, ok) = try_as<&TypeParam>(par.object.typ)
                    if ok and not arg.is_nil() {
                        untyped = untyped.appending(i)
                    }
                }
            }
        }
    }
    if TRACE_INFERENCE {
        let inferred = u.inferred(tparams)
        u.tracef("=> %s ➞ %s\n", tparams, inferred)
    }
    if TRACE_INFERENCE {
        u.tracef("== type parameters: %s", tparams)
    }
    {
        let mutable i = 0
        loop {
            let nn = u.unknowns()
            if TRACE_INFERENCE {
                if i > 0 {
                    fmt::println()
                }
                u.tracef("-- iteration %d", i)
            }
            for tpar in tparams {
                let tx = u.at(tpar)
                let (core, single) = core_term(tpar)
                if TRACE_INFERENCE {
                    u.tracef("-- type parameter %s = %s: core(%s) = %s, single = %v", tpar, tx, tpar, core, single)
                }
                if core != nil {
                    when {
                        tx != nil => {
                            if TRACE_INFERENCE {
                                u.tracef("-> unify type parameter %s (type %s) with constraint core type %s", tpar, tx, core.typ)
                            }
                            if not u.unify(tx, core.typ, 0) {
                                err.addf(pos, "%s (type %s) does not satisfy %s", tpar, tx, tpar.constraint())
                                return nil
                            }
                        }
                        single and not core.tilde_field => {
                            if TRACE_INFERENCE {
                                u.tracef("-> set type parameter %s to constraint's common underlying type %s", tpar, core.typ)
                            }
                            u.set(tpar, core.typ)
                        }
                    }
                }
                if tx != nil and not is_parameterized(tparams, tx) {
                    if TRACE_INFERENCE {
                        u.tracef("-> unify type parameter %s (type %s) methods with constraint methods", tpar, tx)
                    }
                    let mutable cause: string = ""
                    let constraint = tpar.iface()
                    if not check.has_all_methods(tx, constraint, true, function(x: Type, y: Type) -> boolean {
                        return u.unify(x, y, EXACT)
                    }, &cause) {
                        err.addf(pos, "%s (type %s) does not satisfy %s %s", tpar, tx, tpar.constraint(), cause)
                        return nil
                    }
                }
            }
            if u.unknowns() == nn {
                break
            }
            i += 1
        }
    }
    if TRACE_INFERENCE {
        let inferred = u.inferred(tparams)
        u.tracef("=> %s ➞ %s\n", tparams, inferred)
    }
    if TRACE_INFERENCE {
        u.tracef("== untyped arguments: %v", untyped)
    }
    let mutable max_untyped: {&TypeParam: Type} = nil
    for index in untyped {
        let tpar = assert_as<&TypeParam>(params.at(index).object.typ)
        if u.at(tpar) == nil {
            let mutable arg = args[index]
            if max_untyped == nil {
                max_untyped = ({&TypeParam: Type})::new()
            }
            let mutable max = max_untyped[tpar]
            if max == nil {
                max = arg.typ()
            } else {
                let m = max_type(max, arg.typ())
                if m == nil {
                    err.addf(arg, "mismatched types %s and %s (cannot infer %s)", max, arg.typ(), tpar)
                    return nil
                }
                max = m
            }
            max_untyped[tpar] = max
        }
    }
    for (tpar, typ) in max_untyped {
        let d = default(typ)
        assert(is_typed(d))
        u.set(tpar, d)
    }
    inferred = u.inferred(tparams)
    if DEBUG {
        for (i, targ) in targs {
            assert(targ == nil or inferred[i] == targ)
        }
    }
    kill_cycles(tparams, inferred)
    let mutable dirty: [integer] = nil
    for (i, typ) in inferred {
        if typ != nil and (i >= targs.length() or targs[i] == nil) {
            dirty = dirty.appending(i)
        }
    }
    while dirty.length() > 0 {
        if TRACE_INFERENCE {
            u.tracef("-- simplify %s ➞ %s", tparams, inferred)
        }
        let smap = make_subst_map(tparams, inferred)
        let mutable n = 0
        for index in dirty {
            let t0 = inferred[index]
            {
                let t1 = check.subst(nopos, t0, smap, nil, check.context())
                if t1 != t0 {
                    {
                        let (mutable sig, _) = try_as<&Signature>(t1)
                        if sig != nil and sig.type_params().len() > 0 and not is_parameterized(tparams, sig) {
                            sig.tparams = nil
                        }
                    }
                    inferred[index] = t1
                    dirty[n] = index
                    n += 1
                }
            }
        }
        dirty = dirty[..<n]
    }
    for (i, typ) in inferred {
        if typ == nil or is_parameterized(tparams, typ) {
            let obj = tparams[i].obj_field
            err.addf(pos, "cannot infer %s (declared at %v)", obj.object.name_field, obj.object.pos_field)
            return nil
        }
    }
    return inferred
}

// Checker.rename_t_params renames the type parameters in the given type such that each type
// parameter is given a new identity. renameTParams returns the new type parameters
// and updated type. If the result type is unchanged from the argument type, none
// of the type parameters in tparams occurred in the type.
// If typ is a generic function, type parameters held with typ are not changed and
// must be updated separately if desired.
// The positions is only used for debug traces.
function (mutable check: &Checker).rename_t_params(pos: syntax::Pos, tparams: [&TypeParam], typ: Type) -> ([&TypeParam], Type) {
    if tparams.length() == 0 {
        return (nil, typ)
    }
    let mutable tparams2 = ([&TypeParam])::with_length(tparams.length())
    for (i, tparam) in tparams {
        let tname = new_type_name(tparam.obj().object.pos(), tparam.obj().object.pkg(), tparam.obj().object.name(), nil)
        tparams2[i] = new_type_param(tname, nil)
        tparams2[i].index_field = tparam.index_field
    }
    let rename_map = make_rename_map(tparams, tparams2)
    for (i, tparam) in tparams {
        tparams2[i].bound = check.subst(pos, tparam.bound, rename_map, nil, check.context())
    }
    return (tparams2, check.subst(pos, typ, rename_map, nil, check.context()))
}

// type_params_string produces a string containing all the type parameter names
// in list suitable for human consumption.
function type_params_string(list: [&TypeParam]) -> string {
    let n = list.length()
    when n is {
        0 => {
            return ""
        }
        1 => {
            return list[0].obj_field.object.name_field
        }
        2 => {
            return list[0].obj_field.object.name_field + " and " + list[1].obj_field.object.name_field
        }
    }
    let mutable buf = strings::Builder {}
    for (i, tname) in list[..<n - 1] {
        if i > 0 {
            buf.write_string(", ")
        }
        buf.write_string(tname.obj_field.object.name_field)
    }
    buf.write_string(", and ")
    buf.write_string(list[n - 1].obj_field.object.name_field)
    return buf.string()
}

// is_parameterized reports whether typ contains any of the type parameters of tparams.
// If typ is a generic function, isParameterized ignores the type parameter declarations;
// it only considers the signature proper (incoming and result parameters).
function is_parameterized(tparams: [&TypeParam], typ: Type) -> boolean {
    let mutable w = TpWalker { tparams: tparams, seen: ({Type: boolean})::new() }
    return w.is_parameterized(typ)
}

struct TpWalker {
    tparams: [&TypeParam],
    seen: {Type: boolean},
}

function (mutable w: &TpWalker).is_parameterized(typ: Type) -> boolean {
    let res: boolean = false
    {
        let (x, ok) = w.seen[typ]
        if ok {
            return x
        }
    }
    w.seen[typ] = false
    defer function() {
        w.seen[typ] = res
    }()
    when typ is {
        &Basic => {
        }
        &Alias as t => {
            return w.is_parameterized(unalias(t))
        }
        &Array as t => {
            return w.is_parameterized(t.elem_field)
        }
        &Slice as t => {
            return w.is_parameterized(t.elem_field)
        }
        &Struct as t => {
            return w.var_list(t.fields)
        }
        &Pointer as t => {
            return w.is_parameterized(t.base)
        }
        &Tuple as t => {
            return t != nil and w.var_list(t.vars)
        }
        &Signature as t => {
            return (t.params_field != nil and w.var_list(t.params_field.vars)) or (t.results_field != nil and w.var_list(t.results_field.vars))
        }
        &Interface as t => {
            let mutable tset = t.type_set()
            for m in tset.methods {
                if w.is_parameterized(m.object.typ) {
                    return true
                }
            }
            return tset.is(function(t: &Term_inner) -> boolean {
                return t != nil and w.is_parameterized(t.typ)
            })
        }
        &Map as t => {
            return w.is_parameterized(t.key_field) or w.is_parameterized(t.elem_field)
        }
        &Chan as t => {
            return w.is_parameterized(t.elem_field)
        }
        &Named as t => {
            for t in t.type_args().list() {
                if w.is_parameterized(t) {
                    return true
                }
            }
        }
        &TypeParam as t => {
            return slices::index(w.tparams, t) >= 0
        }
        _ => {
            panic(fmt::sprintf("unexpected %T", typ))
        }
    }
    return false
}

function (mutable w: &TpWalker).var_list(list: [&Var]) -> boolean {
    for v in list {
        if w.is_parameterized(v.object.typ) {
            return true
        }
    }
    return false
}

// If the type parameter has a single specific type S, coreTerm returns (S, true).
// Otherwise, if tpar has a core type T, it returns a term corresponding to that
// core type and false. In that case, if any term of tpar has a tilde, the core
// term has a tilde. In all other cases coreTerm returns (nil, false).
function core_term(mutable tpar: &TypeParam) -> (&Term_inner, boolean) {
    let mutable n = 0
    let mutable single: &Term_inner = nil
    let mutable tilde: boolean = false
    tpar.is(function(t: &Term_inner) -> boolean {
        if t == nil {
            assert(n == 0)
            return false
        }
        n += 1
        single = t
        if t.tilde_field {
            tilde = true
        }
        return true
    })
    if n == 1 {
        if DEBUG {
            let (u, _) = common_under(tpar, nil)
            assert(single.typ.underlying() == u)
        }
        return (single, true)
    }
    {
        let (typ, _) = common_under(tpar, nil)
        if typ != nil {
            return (&Term_inner { tilde_field: tilde, typ: typ }, false)
        }
    }
    return (nil, false)
}

// kill_cycles walks through the given type parameters and looks for cycles
// created by type parameters whose inferred types refer back to that type
// parameter, either directly or indirectly. If such a cycle is detected,
// it is killed by setting the corresponding inferred type to nil.
// TODO(gri) Determine if we can simply abort inference as soon as we have
// found a single cycle.
function kill_cycles(tparams: [&TypeParam], inferred: [Type]) {
    let mutable w = CycleFinder { tparams: tparams, inferred: inferred, seen: ({Type: boolean})::new() }
    for t in tparams {
        w.typ(t)
    }
}

struct CycleFinder {
    tparams: [&TypeParam],
    inferred: [Type],
    seen: {Type: boolean},
}

function (mutable w: &CycleFinder).typ(mutable typ: Type) {
    typ = unalias(typ)
    if w.seen[typ] {
        {
            let (tpar, _) = try_as<&TypeParam>(typ)
            if tpar != nil {
                {
                    let i = slices::index(w.tparams, tpar)
                    if i >= 0 {
                        w.inferred[i] = nil
                    }
                }
            }
        }
        return
    }
    w.seen[typ] = true
    defer w.seen.remove(typ)
    when typ is {
        &Basic => {
        }
        &Array as t => {
            w.typ(t.elem_field)
        }
        &Slice as t => {
            w.typ(t.elem_field)
        }
        &Struct as t => {
            w.var_list(t.fields)
        }
        &Pointer as t => {
            w.typ(t.base)
        }
        &Signature as t => {
            if t.params_field != nil {
                w.var_list(t.params_field.vars)
            }
            if t.results_field != nil {
                w.var_list(t.results_field.vars)
            }
        }
        &Union as t => {
            for t in t.terms {
                w.typ(t.typ)
            }
        }
        &Interface as t => {
            for m in t.methods {
                w.typ(m.object.typ)
            }
            for t in t.embeddeds {
                w.typ(t)
            }
        }
        &Map as t => {
            w.typ(t.key_field)
            w.typ(t.elem_field)
        }
        &Chan as t => {
            w.typ(t.elem_field)
        }
        &Named as t => {
            for tpar in t.type_args().list() {
                w.typ(tpar)
            }
        }
        &TypeParam as t => {
            {
                let i = slices::index(w.tparams, t)
                if i >= 0 and w.inferred[i] != nil {
                    w.typ(w.inferred[i])
                }
            }
        }
        _ => {
            panic(fmt::sprintf("unexpected %T", typ))
        }
    }
}

function (mutable w: &CycleFinder).var_list(list: [&Var]) {
    for v in list {
        w.typ(v.object.typ)
    }
}
