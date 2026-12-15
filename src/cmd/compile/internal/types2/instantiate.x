// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements instantiation of generic types
// through substitution of type parameters by type arguments.

// X 0.0.2 — src/cmd/compile/internal/types2/instantiate.x
module types2

import cmd.compile.internal.syntax
import errors
import fmt
import internal.types.errors as .

// A genericType implements access to its type parameters.
interface GenericType extends Type {
    function type_params() -> &TypeParamList
}

// instantiate instantiates the type orig with the given type arguments targs.
// orig must be a generic *Alias, *Named, or *Signature type. If there is no error,
// the resulting Type is an instantiated type of the same kind (*Alias, *Named
// or *Signature, respectively).
// Methods attached to a *Named type are also instantiated, and associated with
// a new *Func that has the same position as the original method, but nil function
// scope.
// If ctxt is non-nil, it may be used to de-duplicate the instance against
// previous instances with the same identity. As a special case, generic
// *Signature origin types are only considered identical if they are pointer
// equivalent, so that instantiating distinct (but possibly identical)
// signatures will yield different instances. The use of a shared context does
// not guarantee that identical instances are deduplicated in all cases.
// If validate is set, Instantiate verifies that the type orig is in fact generic,
// that the number of type arguments and parameters match, and that the type arguments
// satisfy their respective type constraints.
// If verification fails, the resulting error may wrap an *ArgumentError indicating
// which type argument did not satisfy its type parameter constraint, and why.
// If validate is not set, Instantiate does not check if orig is generic, verify the
// type argument count, or check whether the type arguments satisfy their constraints.
// Instantiate is guaranteed to not return an error, but may panic. Specifically,
// for *Signature types, Instantiate will panic immediately if the type argument
// count is incorrect; for *Named types, a panic may occur later inside the
// *Named API.
export function instantiate(mutable ctxt: &Context, orig: Type, targs: [Type], validate: boolean) -> (Type, Error) {
    if ctxt == nil {
        ctxt = new_context()
    }
    let (orig_, ok) = try_as<GenericType>(orig)
    if not ok {
        panic(sprintf(nil, false, "cannot instantiate non-generic %s: expected *Named, *Alias, or *Signature", orig))
    }
    if targs.length() == 0 {
        panic(sprintf(nil, false, "cannot instantiate %s: empty type argument list", orig))
    }
    if validate {
        let tparams = orig_.type_params().list()
        if tparams.length() == 0 {
            return (nil, fmt::errorf("cannot instantiate non-generic %s: has no type parameters", orig))
        }
        if targs.length() != tparams.length() {
            return (nil, fmt::errorf("cannot instantiate %s: got %d type arguments but have %d type parameters", orig, targs.length(), tparams.length()))
        }
        {
            let (i, err) = (nil as &Checker).verify(nopos, tparams, targs, ctxt)
            if err != nil {
                return (nil, &ArgumentError { index: i, err: err })
            }
        }
    }
    let inst = (nil as &Checker).instance(nopos, orig_, targs, nil, ctxt)
    return (inst, nil)
}

// Checker.instance instantiates the given original (generic) function or type with the
// provided type arguments and returns the resulting instance. If an identical
// instance exists already in the given contexts, it returns that instance,
// otherwise it creates a new one. If there is an error (such as wrong number
// of type arguments), the result is Typ`INVALID`.
// If expanding is non-nil, it is the Named instance type currently being
// expanded. If ctxt is non-nil, it is the context associated with the current
// type-checking pass or call to Instantiate. At least one of expanding or ctxt
// must be non-nil.
// For Named types the resulting instance may be unexpanded.
// check may be nil (when not type-checking syntax); pos is used only if check is non-nil.
function (mutable check: &Checker).instance(pos: syntax::Pos, orig: GenericType, targs: [Type], expanding: &Named, ctxt: &Context) -> Type {
    let mutable res: Type = nil
    let mutable ctxts: [&Context] = nil
    if expanding != nil {
        ctxts = ctxts.appending(expanding.inst.ctxt)
    }
    if ctxt != nil {
        ctxts = ctxts.appending(ctxt)
    }
    assert(ctxts.length() > 0)
    let mutable hashes = ([string])::with_length(ctxts.length())
    for (i, ctxt) in ctxts {
        hashes[i] = ctxt.instance_hash(orig, targs)
    }
    let update_contexts = function(mutable res: Type) -> Type {
        {
            let mutable i = ctxts.length() - 1
            while i >= 0 {
                res = ctxts[i].update(hashes[i], orig, targs, res)
                i -= 1
            }
        }
        return res
    }
    for (i, ctxt) in ctxts {
        {
            let inst = ctxt.lookup(hashes[i], orig, targs)
            if inst != nil {
                return update_contexts(inst)
            }
        }
    }
    {
        let orig = orig
        when orig is {
            &Named as orig => {
                res = check.new_named_instance(pos, orig, targs, expanding)
            }
            &Alias as orig => {
                let mutable tparams = orig.type_params()
                if not check.validate_t_arg_len(pos, orig.obj_field.object.name(), tparams.len(), targs.length()) {
                    return typ[INVALID]
                }
                if tparams.len() == 0 {
                    return orig
                }
                res = check.new_alias_instance(pos, orig, targs, expanding, ctxt)
            }
            &Signature as orig => {
                assert(expanding == nil)
                assert(orig.recv_type_params() == nil)
                assert(orig.type_params() != nil)
                let mutable tparams = orig.type_params()
                if not check.validate_t_arg_len(pos, orig.string(), tparams.len(), targs.length()) {
                    return typ[INVALID]
                }
                if tparams.len() == 0 {
                    return orig
                }
                let mutable sig = assert_as<&Signature>(check.subst(pos, orig, make_subst_map(tparams.list(), targs), nil, ctxt))
                if sig == orig {
                    let mutable copy = *sig
                    sig = &copy
                }
                sig.tparams = nil
                res = sig
            }
            _ => {
                panic(fmt::sprintf("%v: cannot instantiate %v", pos, orig))
            }
        }
    }
    return update_contexts(res)
}

// Checker.validate_t_arg_len checks that the number of type arguments (got) matches the
// number of type parameters (want); if they don't match an error is reported.
// If validation fails and check is nil, validateTArgLen panics.
function (mutable check: &Checker).validate_t_arg_len(pos: syntax::Pos, name: string, want: integer, got: integer) -> boolean {
    let mutable qual: string = ""
    when {
        got < want => {
            qual = "not enough"
        }
        got > want => {
            qual = "too many"
        }
        _ => {
            return true
        }
    }
    let msg = check.sprintf("%s type arguments for type %s: have %d, want %d", qual, name, got, want)
    if check != nil {
        check.error(at_pos(pos), WRONG_TYPE_ARG_COUNT, msg)
        return false
    }
    panic(fmt::sprintf("%v: %s", pos, msg))
}

// check may be nil; pos is used only if check is non-nil.
function (mutable check: &Checker).verify(pos: syntax::Pos, tparams: [&TypeParam], targs: [Type], ctxt: &Context) -> (integer, Error) {
    let smap = make_subst_map(tparams, targs)
    for (i, tpar) in tparams {
        tpar.iface()
        let bound = check.subst(pos, tpar.bound, smap, nil, ctxt)
        let mutable cause: string = ""
        if not check.implements(targs[i], bound, true, &cause) {
            return (i, errors::new(cause))
        }
    }
    return (-1, nil)
}

// Checker.implements checks if V implements T. The receiver may be nil if implements
// is called through an exported API call such as AssignableTo. If constraint
// is set, T is a type constraint.
// If the provided cause is non-nil, it may be set to an error string
// explaining why V does not implement (or satisfy, for constraints) T.
function (mutable check: &Checker).implements(v: Type, t_1: Type, constraint: boolean, mutable cause: &string) -> boolean {
    let vu = v.underlying()
    let tu = t_1.underlying()
    if not is_valid(vu) or not is_valid(tu) {
        return true
    }
    {
        let (p, _) = try_as<&Pointer>(vu)
        if p != nil and not is_valid(p.base.underlying()) {
            return true
        }
    }
    let mutable verb = "implement"
    if constraint {
        verb = "satisfy"
    }
    let (mutable ti, _) = try_as<&Interface>(tu)
    if ti == nil {
        if cause != nil {
            let mutable detail: string = ""
            if is_interface_ptr(tu) {
                detail = check.interface_ptr_error(t_1)
            } else {
                detail = check.sprintf("%s is not an interface", t_1)
            }
            *cause = check.sprintf("%s does not %s %s (%s)", v, verb, t_1, detail)
        }
        return false
    }
    if ti.empty() {
        return true
    }
    let (mutable vi, _) = try_as<&Interface>(vu)
    if vi != nil and vi.type_set().is_empty() {
        return true
    }
    if ti.type_set().is_empty() {
        if cause != nil {
            *cause = check.sprintf("cannot %s %s (empty type set)", verb, t_1)
        }
        return false
    }
    if not check.has_all_methods(v, t_1, true, identical, cause) {
        if cause != nil {
            *cause = check.sprintf("%s does not %s %s %s", v, verb, t_1, *cause)
        }
        return false
    }
    let check_comparability = function() -> boolean {
        if not ti.is_comparable() {
            return true
        }
        if comparable_type(v, false, nil) == nil {
            return true
        }
        if constraint and comparable_type(v, true, nil) == nil {
            if check == nil or check.allow_version(go1_20) {
                return true
            }
            if cause != nil {
                *cause = check.sprintf("%s to %s comparable requires go1.20 or later", v, verb)
            }
            return false
        }
        if cause != nil {
            *cause = check.sprintf("%s does not %s comparable", v, verb)
        }
        return false
    }
    if not ti.type_set().has_terms() {
        return check_comparability()
    }
    if vi != nil {
        if not vi.type_set().subset_of(ti.type_set()) {
            if cause != nil {
                *cause = check.sprintf("%s does not %s %s", v, verb, t_1)
            }
            return false
        }
        return check_comparability()
    }
    let mutable alt: Type = nil
    if ti.type_set().is(function(mutable t: &Term_inner) -> boolean {
        if not t.includes(v) {
            if alt == nil and not t.tilde_field and identical(t.typ, t.typ.underlying()) {
                let mutable tt = *t
                tt.tilde_field = true
                if tt.includes(v) {
                    alt = t.typ
                }
            }
            return true
        }
        return false
    }) {
        if cause != nil {
            let mutable detail: string = ""
            when {
                alt != nil => {
                    detail = check.sprintf("possibly missing ~ for %s in %s", alt, t_1)
                }
                mentions(ti, v) => {
                    detail = check.sprintf("%s mentions %s, but %s is not in the type set of %s", t_1, v, v, t_1)
                }
                _ => {
                    detail = check.sprintf("%s missing in %s", v, ti.type_set().terms)
                }
            }
            *cause = check.sprintf("%s does not %s %s (%s)", v, verb, t_1, detail)
        }
        return false
    }
    return check_comparability()
}

// mentions reports whether type T "mentions" typ in an (embedded) element or term
// of T (whether typ is in the type set of T or not). For better error messages.
function mentions(t_1: Type, typ: Type) -> boolean {
    {
        let t_1 = t_1
        when t_1 is {
            &Interface as t_1 => {
                for e in t_1.embeddeds {
                    if mentions(e, typ) {
                        return true
                    }
                }
            }
            &Union as t_1 => {
                for t in t_1.terms {
                    if mentions(t.typ, typ) {
                        return true
                    }
                }
            }
            _ => {
                if identical(t_1, typ) {
                    return true
                }
            }
        }
    }
    return false
}
