// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements commonly used type predicates.

// Translated from go1.27.5 src/cmd/compile/internal/types2/predicates.go
module types2

import slices
import unicode

// is_valid reports whether t is a valid type.
function is_valid(t: Type) -> boolean {
    return unalias(t) != typ[INVALID]
}

function is_boolean(t: Type) -> boolean {
    return is_basic(t, IS_BOOLEAN)
}

function is_integer(t: Type) -> boolean {
    return is_basic(t, IS_INTEGER)
}

function is_unsigned(t: Type) -> boolean {
    return is_basic(t, IS_UNSIGNED)
}

function is_float(t: Type) -> boolean {
    return is_basic(t, IS_FLOAT)
}

function is_complex(t: Type) -> boolean {
    return is_basic(t, IS_COMPLEX)
}

function is_numeric(t: Type) -> boolean {
    return is_basic(t, IS_NUMERIC)
}

function is_string(t: Type) -> boolean {
    return is_basic(t, IS_STRING)
}

function is_integer_or_float(t: Type) -> boolean {
    return is_basic(t, IS_INTEGER | IS_FLOAT)
}

function is_const_type(t: Type) -> boolean {
    return is_basic(t, IS_CONST_TYPE)
}

// is_basic reports whether t.Underlying() is a basic type with the specified info.
// If t is a type parameter the result is false; i.e.,
// isBasic does not look inside a type parameter.
function is_basic(t: Type, info: BasicInfo) -> boolean {
    let (u, _) = try_as<&Basic>(t.underlying())
    return u != nil and u.info_field & info != 0
}

function all_boolean(t: Type) -> boolean {
    return all_basic(t, IS_BOOLEAN)
}

function all_integer(t: Type) -> boolean {
    return all_basic(t, IS_INTEGER)
}

function all_unsigned(t: Type) -> boolean {
    return all_basic(t, IS_UNSIGNED)
}

function all_numeric(t: Type) -> boolean {
    return all_basic(t, IS_NUMERIC)
}

function all_string(t: Type) -> boolean {
    return all_basic(t, IS_STRING)
}

function all_ordered(t: Type) -> boolean {
    return all_basic(t, IS_ORDERED)
}

function all_numeric_or_string(t: Type) -> boolean {
    return all_basic(t, IS_NUMERIC | IS_STRING)
}

// all_basic reports whether t.Underlying() is a basic type with the specified info.
// If t is a type parameter, the result is true if isBasic(t, info) is true
// for all specific types of the type parameter's type set.
function all_basic(t: Type, info: BasicInfo) -> boolean {
    {
        let (mutable tpar, _) = try_as<&TypeParam>(unalias(t))
        if tpar != nil {
            return tpar.is(function(t: &Term_inner) -> boolean {
                return t != nil and is_basic(t.typ, info)
            })
        }
    }
    return is_basic(t, info)
}

// has_name reports whether t has a name. This includes
// predeclared types, defined types, and type parameters.
// hasName may be called with types that are not fully set up.
function has_name(t: Type) -> boolean {
    when unalias(t) is {
        &Basic | &Named | &TypeParam => {
            return true
        }
    }
    return false
}

// is_type_lit reports whether t is a type literal.
// This includes all non-defined types, but also basic types.
// isTypeLit may be called with types that are not fully set up.
function is_type_lit(t: Type) -> boolean {
    when unalias(t) is {
        &Named | &TypeParam => {
            return false
        }
    }
    return true
}

// is_typed reports whether t is typed; i.e., not an untyped
// constant or boolean.
// Safe to call from types that are not fully set up.
function is_typed(t: Type) -> boolean {
    let (b, _) = try_as<&Basic>(t)
    return b == nil or b.info_field & IS_UNTYPED == 0
}

// isUntyped(t) is the same as !isTyped(t).
// Safe to call from types that are not fully set up.
function is_untyped(t: Type) -> boolean {
    return not is_typed(t)
}

// is_untyped_numeric reports whether t is an untyped numeric type.
// Safe to call from types that are not fully set up.
function is_untyped_numeric(t: Type) -> boolean {
    let (b, _) = try_as<&Basic>(t)
    return b != nil and b.info_field & IS_UNTYPED != 0 and b.info_field & IS_NUMERIC != 0
}

// is_interface reports whether t is an interface type.
export function is_interface(t: Type) -> boolean {
    let (_, ok) = try_as<&Interface>(t.underlying())
    return ok
}

// is_non_type_param_interface reports whether t is an interface type but not a type parameter.
function is_non_type_param_interface(t: Type) -> boolean {
    return not is_type_param(t) and is_interface(t)
}

// is_type_param reports whether t is a type parameter.
function is_type_param(t: Type) -> boolean {
    let (_, ok) = try_as<&TypeParam>(unalias(t))
    return ok
}

// has_empty_typeset reports whether t is a type parameter with an empty type set.
// The function does not force the computation of the type set and so is safe to
// use anywhere, but it may report a false negative if the type set has not been
// computed yet.
function has_empty_typeset(t: Type) -> boolean {
    {
        let (tpar, _) = try_as<&TypeParam>(unalias(t))
        if tpar != nil and tpar.bound != nil {
            let (mutable iface, _) = try_as<&Interface>(safe_underlying(tpar.bound))
            return iface != nil and iface.tset != nil and iface.tset.is_empty()
        }
    }
    return false
}

// is_generic reports whether a type is a generic, uninstantiated type
// (generic signatures are not included).
// TODO(gri) should we include signatures or assert that they are not present?
function is_generic(t: Type) -> boolean {
    {
        let (alias, _) = try_as<&Alias>(t)
        if alias != nil and alias.tparams != nil and alias.targs == nil {
            return true
        }
    }
    let mutable named = as_named(t)
    return named != nil and named.obj_field != nil and named.inst == nil and named.type_params().len() > 0
}

// comparable_val reports whether values of type T are comparable.
export function comparable_val(t: Type) -> boolean {
    return comparable_type(t, true, nil) == nil
}

// If T is comparable, comparableType returns nil.
// Otherwise it returns a type error explaining why T is not comparable.
// If dynamic is set, non-type parameter interfaces are always comparable.
function comparable_type(t: Type, dynamic: boolean, mutable seen: {Type: boolean}) -> &TypeError {
    if seen[t] {
        return nil
    }
    if seen == nil {
        seen = ({Type: boolean})::new()
    }
    seen[t] = true
    when t.underlying() is {
        &Basic as t => {
            if t.kind_field == UNTYPED_NIL {
                return type_errorf("")
            }
        }
        &Pointer | &Chan => {
        }
        &Struct as t => {
            for f in t.fields {
                if comparable_type(f.object.typ, dynamic, seen) != nil {
                    return type_errorf("struct containing %s cannot be compared", f.object.typ)
                }
            }
        }
        &Array as t => {
            if comparable_type(t.elem_field, dynamic, seen) != nil {
                return type_errorf("%s cannot be compared", t)
            }
        }
        &Interface as t => {
            if (dynamic and not is_type_param(t)) or t.type_set().is_comparable(seen) {
                return nil
            }
            let mutable cause: string = ""
            if t.type_set().is_empty() {
                cause = "empty type set"
            } else {
                cause = "incomparable types in type set"
            }
            return type_errorf(cause)
        }
        _ => {
            return type_errorf("")
        }
    }
    return nil
}

// has_nil reports whether type t includes the nil value.
function has_nil(t: Type) -> boolean {
    when t.underlying() is {
        &Basic as u => {
            return u.kind_field == UNSAFE_POINTER
        }
        &Slice | &Pointer | &Signature | &Map | &Chan => {
            return true
        }
        &Interface => {
            return not is_type_param(t) or under_is(t, function(u: Type) -> boolean {
                return u != nil and has_nil(u)
            })
        }
    }
    return false
}

// same_pkg reports whether packages a and b are the same.
function same_pkg(a: &Package, b: &Package) -> boolean {
    if a == nil or b == nil {
        return a == b
    }
    return a.path_field == b.path_field
}

// An ifacePair is a node in a stack of interface type pairs compared for identity.
struct IfacePair {
    x: &Interface,
    y: &Interface,
    prev: &IfacePair,
}

function (p: &IfacePair).identical(q: &IfacePair) -> boolean {
    return (p.x == q.x and p.y == q.y) or (p.x == q.y and p.y == q.x)
}

// A comparer is used to compare types.
struct Comparer {
    ignore_tags: boolean,
    ignore_invalids: boolean,
}

// For changes to this code the corresponding changes should be made to unifier.nify.
function (mutable c: &Comparer).identical(mutable x: Type, mutable y: Type, mutable p: &IfacePair) -> boolean {
    x = unalias(x)
    y = unalias(y)
    if x == y {
        return true
    }
    if c.ignore_invalids and (not is_valid(x) or not is_valid(y)) {
        return true
    }
    when x is {
        &Basic as x => {
            {
                let (y, ok) = try_as<&Basic>(y)
                if ok {
                    return x.kind_field == y.kind_field
                }
            }
        }
        &Array as x => {
            {
                let (y, ok) = try_as<&Array>(y)
                if ok {
                    return (x.len_field < 0 or y.len_field < 0 or x.len_field == y.len_field) and c.identical(x.elem_field, y.elem_field, p)
                }
            }
        }
        &Slice as x => {
            {
                let (y, ok) = try_as<&Slice>(y)
                if ok {
                    return c.identical(x.elem_field, y.elem_field, p)
                }
            }
        }
        &Struct as x => {
            {
                let (mutable y, ok) = try_as<&Struct>(y)
                if ok {
                    if x.num_fields() == y.num_fields() {
                        for (i, f) in x.fields {
                            let g = y.fields[i]
                            if f.embedded_field != g.embedded_field or (not c.ignore_tags and x.tag(i) != y.tag(i)) or not f.object.same_id(g.object.pkg_field, g.object.name_field, false) or not c.identical(f.object.typ, g.object.typ, p) {
                                return false
                            }
                        }
                        return true
                    }
                }
            }
        }
        &Pointer as x => {
            {
                let (y, ok) = try_as<&Pointer>(y)
                if ok {
                    return c.identical(x.base, y.base, p)
                }
            }
        }
        &Tuple as x => {
            {
                let (mutable y, ok) = try_as<&Tuple>(y)
                if ok {
                    if x.len() == y.len() {
                        if x != nil {
                            for (i, v) in x.vars {
                                let w = y.vars[i]
                                if not c.identical(v.object.typ, w.object.typ, p) {
                                    return false
                                }
                            }
                        }
                        return true
                    }
                }
            }
        }
        &Signature as x => {
            let (mutable y, _) = try_as<&Signature>(y)
            if y == nil {
                return false
            }
            if x.type_params().len() != y.type_params().len() {
                return false
            }
            let mutable yparams = y.params_field
            let mutable yresults = y.results_field
            if x.type_params().len() > 0 {
                let xtparams = x.type_params().list()
                let ytparams = y.type_params().list()
                let mutable targs: [Type] = nil
                for i in 0..<xtparams.length() {
                    targs = targs.appending(x.type_params().at(i))
                }
                let smap = make_subst_map(ytparams, targs)
                let mutable check: &Checker = nil
                let ctxt = new_context()
                for (i, xtparam) in xtparams {
                    let ybound = check.subst(nopos, ytparams[i].bound, smap, nil, ctxt)
                    if not c.identical(xtparam.bound, ybound, p) {
                        return false
                    }
                }
                yparams = assert_as<&Tuple>(check.subst(nopos, y.params_field, smap, nil, ctxt))
                yresults = assert_as<&Tuple>(check.subst(nopos, y.results_field, smap, nil, ctxt))
            }
            return x.variadic_field == y.variadic_field and c.identical(x.params_field, yparams, p) and c.identical(x.results_field, yresults, p)
        }
        &Union as x => {
            {
                let (y, _) = try_as<&Union>(y)
                if y != nil {
                    let union_sets = ({&Union: &TypeSet})::new()
                    let xset = compute_union_type_set(nil, union_sets, nopos, x)
                    let yset = compute_union_type_set(nil, union_sets, nopos, y)
                    return xset.terms.equal(yset.terms)
                }
            }
        }
        &Interface as x => {
            {
                let (mutable y, ok) = try_as<&Interface>(y)
                if ok {
                    let xset = x.type_set()
                    let yset = y.type_set()
                    if xset.comparable != yset.comparable {
                        return false
                    }
                    if not xset.terms.equal(yset.terms) {
                        return false
                    }
                    let a = xset.methods
                    let b = yset.methods
                    if a.length() == b.length() {
                        let q = &IfacePair { x: x, y: y, prev: p }
                        while p != nil {
                            if p.identical(q) {
                                return true
                            }
                            p = p.prev
                        }
                        if DEBUG {
                            assert_sorted_methods(a)
                            assert_sorted_methods(b)
                        }
                        for (i, f) in a {
                            let mutable g = b[i]
                            if f.object.id() != g.object.id() or not c.identical(f.object.typ, g.object.typ, q) {
                                return false
                            }
                        }
                        return true
                    }
                }
            }
        }
        &Map as x => {
            {
                let (y, ok) = try_as<&Map>(y)
                if ok {
                    return c.identical(x.key_field, y.key_field, p) and c.identical(x.elem_field, y.elem_field, p)
                }
            }
        }
        &Chan as x => {
            {
                let (y, ok) = try_as<&Chan>(y)
                if ok {
                    return x.dir_field == y.dir_field and c.identical(x.elem_field, y.elem_field, p)
                }
            }
        }
        &Named as x => {
            {
                let mutable y = as_named(y)
                if y != nil {
                    let xargs = x.type_args().list()
                    let yargs = y.type_args().list()
                    if xargs.length() != yargs.length() {
                        return false
                    }
                    for (i, xarg) in xargs {
                        if not identical(xarg, yargs[i]) {
                            return false
                        }
                    }
                    return identical_origin(x, y)
                }
            }
        }
        &TypeParam => {
        }
        nil => {
        }
        _ => {
            panic("unreachable")
        }
    }
    return false
}

// identical_origin reports whether x and y originated in the same declaration.
function identical_origin(mutable x: &Named, mutable y: &Named) -> boolean {
    return x.origin().obj_field == y.origin().obj_field
}

// identical_instance reports if two type instantiations are identical.
// Instantiations are identical if their origin and type arguments are
// identical.
function identical_instance(xorig: Type, xargs: [Type], yorig: Type, yargs: [Type]) -> boolean {
    if not slices::equal_func(xargs, yargs, identical) {
        return false
    }
    return identical(xorig, yorig)
}

// default returns the default "typed" type for an "untyped" type;
// it returns the incoming type for all other types. The default type
// for untyped nil is untyped nil.
export function default(t: Type) -> Type {
    {
        let (t, _) = try_as<&Basic>(t)
        if t != nil {
            when t.kind_field is {
                UNTYPED_BOOL => {
                    return typ[BOOL]
                }
                UNTYPED_INT => {
                    return typ[INT]
                }
                UNTYPED_RUNE => {
                    return universe_rune
                }
                UNTYPED_FLOAT => {
                    return typ[FLOAT64]
                }
                UNTYPED_COMPLEX => {
                    return typ[COMPLEX128]
                }
                UNTYPED_STRING => {
                    return typ[STRING]
                }
            }
        }
    }
    return t
}

// max_type returns the "largest" type that encompasses both x and y.
// If x and y are different untyped numeric types, the result is the type of x or y
// that appears later in this list: integer, character, floating-point, complex.
// Otherwise, if x != y, the result is nil.
function max_type(x: Type, y: Type) -> Type {
    if x == y {
        return x
    }
    if is_untyped_numeric(x) and is_untyped_numeric(y) {
        if (assert_as<&Basic>(x)).kind_field > (assert_as<&Basic>(y)).kind_field {
            return x
        }
        return y
    }
    return nil
}

// clone makes a "flat copy" of *p and returns a pointer to the copy.
function clone<P: &T, T>(p: P) -> P {
    let mutable c = *p
    return &c
}

// is_valid_name reports whether s is a valid Go identifier.
function is_valid_name(s: string) -> boolean {
    for (i, ch) in s {
        if not (unicode::is_letter(ch) or ch == '_' or (i > 0 and unicode::is_digit(ch))) {
            return false
        }
    }
    return true
}
