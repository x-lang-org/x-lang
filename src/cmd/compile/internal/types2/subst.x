// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements type parameter substitution.

// Translated from go1.27.5 src/cmd/compile/internal/types2/subst.go
module types2

import cmd.compile.internal.syntax

type SubstMap = {&TypeParam: Type}

// make_subst_map creates a new substitution map mapping tpars[i] to targs[i].
// If targs[i] is nil, tpars[i] is not substituted.
function make_subst_map(tpars: [&TypeParam], targs: [Type]) -> SubstMap {
    assert(tpars.length() == targs.length())
    let mutable proj = SubstMap::with_capacity(tpars.length())
    for (i, tpar) in tpars {
        proj[tpar] = targs[i]
    }
    return proj
}

// make_rename_map is like makeSubstMap, but creates a map used to rename type
// parameters in from with the type parameters in to.
function make_rename_map(from: [&TypeParam], to: [&TypeParam]) -> SubstMap {
    assert(from.length() == to.length())
    let mutable proj = SubstMap::with_capacity(from.length())
    for (i, tpar) in from {
        proj[tpar] = to[i]
    }
    return proj
}

function (m: SubstMap).empty() -> boolean {
    return m.length() == 0
}

function (m: SubstMap).lookup(tpar: &TypeParam) -> Type {
    {
        let t = m[tpar]
        if t != nil {
            return t
        }
    }
    return tpar
}

// Checker.subst returns the type typ with its type parameters tpars replaced by the
// corresponding type arguments targs, recursively. subst doesn't modify the
// incoming type. If a substitution took place, the result type is different
// from the incoming type.
// If expanding is non-nil, it is the instance type currently being expanded.
// One of expanding or ctxt must be non-nil.
function (check: &Checker).subst(pos: syntax::Pos, typ: Type, smap: SubstMap, expanding: &Named, ctxt: &Context) -> Type {
    assert(expanding != nil or ctxt != nil)
    if smap.empty() {
        return typ
    }
    when typ is {
        &Basic => {
            return typ
        }
        &TypeParam as t => {
            return smap.lookup(t)
        }
    }
    let mutable subst = Subster { pos: pos, smap: smap, check: check, expanding: expanding, ctxt: ctxt }
    return subst.typ(typ)
}

struct Subster {
    pos: syntax::Pos,
    smap: SubstMap,
    check: &Checker,
    expanding: &Named,
    ctxt: &Context,
}

function (mutable subst: &Subster).typ(typ_1: Type) -> Type {
    when typ_1 is {
        nil => {
            panic("nil typ")
        }
        &Basic => {
        }
        &Alias as t => {
            let mutable orig = t.origin()
            let n = orig.type_params().len()
            if n == 0 {
                return t
            }
            if t.type_args().len() != n {
                return typ[INVALID]
            }
            {
                let targs = subst_list(t.type_args().list(), subst.typ)
                if targs != nil {
                    return subst.check.new_alias_instance(subst.pos, t.orig, targs, subst.expanding, subst.ctxt)
                }
            }
        }
        &Array as t => {
            let elem = subst.typ_or_nil(t.elem_field)
            if elem != t.elem_field {
                return &Array { len_field: t.len_field, elem_field: elem }
            }
        }
        &Slice as t => {
            let elem = subst.typ_or_nil(t.elem_field)
            if elem != t.elem_field {
                return &Slice { elem_field: elem }
            }
        }
        &Struct as t => {
            {
                let fields = subst_list(t.fields, subst.var_)
                if fields != nil {
                    let mutable s = &Struct { fields: fields, tags: t.tags }
                    s.mark_complete()
                    return s
                }
            }
        }
        &Pointer as t => {
            let base = subst.typ(t.base)
            if base != t.base {
                return &Pointer { base: base }
            }
        }
        &Tuple as t => {
            return subst.tuple(t)
        }
        &Signature as t => {
            let recv = t.recv_field
            let mutable tparams = t.tparams
            let mutable s = subst
            {
                let n = tparams.len()
                if n > 0 {
                    let (_, instantiating) = subst.smap[tparams.at(0)]
                    if DEBUG {
                        for tp in tparams.list() {
                            let (_, ok) = subst.smap[tp]
                            assert(ok == instantiating)
                        }
                    }
                    if not instantiating {
                        let mutable fresh = ([&TypeParam])::with_length(n)
                        let mutable smap = SubstMap::with_capacity(subst.smap.length() + n)
                        for (k, v) in subst.smap {
                            smap[k] = v
                        }
                        for (i, tp) in tparams.list() {
                            let tname = new_type_name(tp.obj().object.pos(), tp.obj().object.pkg(), tp.obj().object.name(), nil)
                            let mutable ftp = subst.check.new_type_param(tname, nil)
                            ftp.index_field = tp.index_field
                            fresh[i] = ftp
                            smap[tp] = ftp
                            if subst.check != nil {
                                subst.check.mono.record_canon(ftp, tp)
                            }
                        }
                        for (i, tp) in tparams.list() {
                            fresh[i].bound = subst.check.subst(subst.pos, tp.bound, smap, subst.expanding, subst.ctxt)
                        }
                        tparams = &TypeParamList { tparams: fresh }
                        s = &Subster { pos: subst.pos, smap: smap, check: subst.check, expanding: subst.expanding, ctxt: subst.ctxt }
                    }
                }
            }
            let params = s.tuple(t.params_field)
            let results = s.tuple(t.results_field)
            if params != t.params_field or results != t.results_field or tparams != t.tparams {
                return &Signature {
                    rparams: t.rparams,
                    tparams: tparams,
                    recv_field: recv,
                    recvold: t.recvold,
                    params_field: params,
                    results_field: results,
                    variadic_field: t.variadic_field,
                }
            }
        }
        &Union as t => {
            {
                let terms = subst_list(t.terms, subst.term)
                if terms != nil {
                    return &Union { terms: terms }
                }
            }
        }
        &Interface as t => {
            let mutable methods = subst_list(t.methods, subst.func_)
            let mutable embeddeds = subst_list(t.embeddeds, subst.typ)
            if methods != nil or embeddeds != nil {
                if methods == nil {
                    methods = t.methods
                }
                if embeddeds == nil {
                    embeddeds = t.embeddeds
                }
                let mutable iface = subst.check.new_interface()
                iface.embeddeds = embeddeds
                iface.embed_pos = t.embed_pos
                iface.implicit = t.implicit
                assert(t.complete)
                iface.complete = t.complete
                (iface.methods, _) = replace_recv_type(methods, t, iface)
                if subst.check == nil {
                    iface.type_set()
                }
                return iface
            }
        }
        &Map as t => {
            let key = subst.typ(t.key_field)
            let elem = subst.typ(t.elem_field)
            if key != t.key_field or elem != t.elem_field {
                return &Map { key_field: key, elem_field: elem }
            }
        }
        &Chan as t => {
            let elem = subst.typ(t.elem_field)
            if elem != t.elem_field {
                return &Chan { dir_field: t.dir_field, elem_field: elem }
            }
        }
        &Named as t => {
            let mutable orig = t.origin()
            let n = orig.type_params().len()
            if n == 0 {
                return t
            }
            if t.type_args().len() != n {
                return typ[INVALID]
            }
            {
                let targs = subst_list(t.type_args().list(), subst.typ)
                if targs != nil {
                    return subst.check.instance(subst.pos, orig, targs, subst.expanding, subst.ctxt)
                }
            }
        }
        &TypeParam as t => {
            return subst.smap.lookup(t)
        }
        _ => {
            panic("unreachable")
        }
    }
    return typ_1
}

// Subster.typ_or_nil is like typ but if the argument is nil it is replaced with Typ`INVALID`.
// A nil type may appear in pathological cases such as type T[P any] []func(_ T([]_))
// where an array/slice element is accessed before it is set up.
function (mutable subst: &Subster).typ_or_nil(typ_1: Type) -> Type {
    if typ_1 == nil {
        return typ[INVALID]
    }
    return subst.typ(typ_1)
}

function (mutable subst: &Subster).var_(v: &Var) -> &Var {
    if v != nil {
        {
            let typ = subst.typ(v.object.typ)
            if typ != v.object.typ {
                return clone_var(v, typ)
            }
        }
    }
    return v
}

function clone_var(mutable v: &Var, typ: Type) -> &Var {
    let mutable copy = *v
    copy.object.typ = typ
    copy.origin_field = v.origin()
    return &copy
}

function (subst: &Subster).tuple(t: &Tuple) -> &Tuple {
    if t != nil {
        {
            let vars = subst_list(t.vars, subst.var_)
            if vars != nil {
                return &Tuple { vars: vars }
            }
        }
    }
    return t
}

// subst_list applies subst to each element of the incoming slice.
// If at least one element changes, the result is a new slice with
// all the (possibly updated) elements of the incoming slice;
// otherwise the result it nil. The incoming slice is unchanged.
function subst_list<T: Comparable>(in: [T], subst: (T) -> T) -> [T] {
    let mutable out: [T] = nil
    for (i, t) in in {
        {
            let u = subst(t)
            if u != t {
                if out == nil {
                    out = ([T])::with_length(in.length())
                    out.copy_from(in)
                }
                out[i] = u
            }
        }
    }
    return out
}

function (mutable subst: &Subster).func_(f: &Func) -> &Func {
    if f != nil {
        {
            let typ = subst.typ(f.object.typ)
            if typ != f.object.typ {
                return clone_func(f, typ)
            }
        }
    }
    return f
}

function clone_func(mutable f: &Func, typ: Type) -> &Func {
    let mutable copy = *f
    copy.object.typ = typ
    copy.origin_field = f.origin()
    return &copy
}

function (mutable subst: &Subster).term(t: &Term) -> &Term {
    {
        let typ = subst.typ(t.typ)
        if typ != t.typ {
            return new_term(t.tilde_field, typ)
        }
    }
    return t
}

// replace_recv_type updates any function receivers that have type old to have
// type new. It does not modify the input slice; if modifications are required,
// the input slice and any affected signatures will be copied before mutating.
// The resulting out slice contains the updated functions, and copied reports
// if anything was modified.
function replace_recv_type(in: [&Func], old: Type, new: Type) -> ([&Func], boolean) {
    let mutable out: [&Func] = nil
    let mutable copied: boolean = false
    out = in
    for (i, method) in in {
        let mutable sig = method.signature()
        if sig.recv_field != nil and sig.recv_field.object.type() == old {
            if not copied {
                out = ([&Func])::with_length(in.length())
                out.copy_from(in)
                copied = true
            }
            let mutable newsig = *sig
            newsig.recv_field = clone_var(sig.recv_field, new)
            out[i] = clone_func(method, &newsig)
        }
    }
    return (out, copied)
}
