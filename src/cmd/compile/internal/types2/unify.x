// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements type unification.
//
// Type unification attempts to make two types x and y structurally
// equivalent by determining the types for a given list of (bound)
// type parameters which may occur within x and y. If x and y are
// structurally different (say []T vs chan T), or conflicting
// types are determined for type parameters, unification fails.
// If unification succeeds, as a side-effect, the types of the
// bound type parameters may be determined.
//
// Unification typically requires multiple calls u.unify(x, y) to
// a given unifier u, with various combinations of types x and y.
// In each call, additional type parameter types may be determined
// as a side effect and recorded in u.
// If a call fails (returns false), unification fails.
//
// In the unification context, structural equivalence of two types
// ignores the difference between a defined type and its underlying
// type if one type is a defined type and the other one is not.
// It also ignores the difference between an (external, unbound)
// type parameter and its core type.
// If two types are not structurally equivalent, they cannot be Go
// identical types. On the other hand, if they are structurally
// equivalent, they may be Go identical or at least assignable, or
// they may be in the type set of a constraint.
// Whether they indeed are identical or assignable is determined
// upon instantiation and function argument passing.

// Translated from go1.27.5 src/cmd/compile/internal/types2/unify.go
module types2

import bytes
import fmt
import sort
import strings

// Upper limit for recursion depth. Used to catch infinite recursions
// due to implementation issues (e.g., see issues go.dev/issue/48619, go.dev/issue/48656).
const UNIFICATION_DEPTH_LIMIT = 50

// Whether to panic when unificationDepthLimit is reached.
// If disabled, a recursion depth overflow results in a (quiet)
// unification failure.
const PANIC_AT_UNIFICATION_DEPTH_LIMIT = true

// If enableCoreTypeUnification is set, unification will consider
// the core types, if any, of non-local (unbound) type parameters.
const ENABLE_CORE_TYPE_UNIFICATION = true

// If traceInference is set, unification will print a trace of its operation.
// Interpretation of trace:
// x ≡ y    attempt to unify types x and y
// p ➞ y    type parameter p is set to type y (p is inferred to be y)
// p ⇄ q    type parameters p and q match (p is inferred to be q and vice versa)
// x ≢ y    types x and y cannot be unified
// [p, q, ...] ➞ [x, y, ...]    mapping from type parameters to types
const TRACE_INFERENCE = false

// A unifier maintains a list of type parameters and
// corresponding types inferred for each type parameter.
// A unifier is created by calling newUnifier.
struct Unifier {
    check: &Checker,
    handles: {&TypeParam: &Type},
    depth: integer,
    enable_interface_inference: boolean,
}

// new_unifier returns a new unifier initialized with the given type parameter
// and corresponding type argument lists. The type argument list may be shorter
// than the type parameter list, and it may contain nil types. Matching type
// parameters and arguments must have the same index.
function new_unifier(check: &Checker, tparams: [&TypeParam], targs: [Type], enable_interface_inference: boolean) -> &Unifier {
    assert(tparams.length() >= targs.length())
    let mutable handles = ({&TypeParam: &Type})::with_capacity(tparams.length())
    for (i, x) in tparams {
        let mutable t: Type = nil
        if i < targs.length() {
            t = targs[i]
        }
        handles[x] = &t
    }
    return &Unifier { check: check, handles: handles, depth: 0, enable_interface_inference: enable_interface_inference }
}

// UnifyMode controls the behavior of the unifier.
type UnifyMode = uint

// If assign is set, we are unifying types involved in an assignment:
// they may match inexactly at the top, but element types must match
// exactly.
const ASSIGN: UnifyMode = 1

// If exact is set, types unify if they are identical (or can be
// made identical with suitable arguments for type parameters).
// Otherwise, a named type and a type literal unify if their
// underlying types unify, channel directions are ignored, and
// if there is an interface, the other type must implement the
// interface.
const EXACT: UnifyMode = 2

export function (m: UnifyMode).string() -> string {
    when m is {
        0 => {
            return "inexact"
        }
        ASSIGN => {
            return "assign"
        }
        EXACT => {
            return "exact"
        }
        (ASSIGN | EXACT) => {
            return "assign, exact"
        }
    }
    return fmt::sprintf("mode %d", m)
}

// Unifier.unify attempts to unify x and y and reports whether it succeeded.
// As a side-effect, types may be inferred for type parameters.
// The mode parameter controls how types are compared.
function (mutable u: &Unifier).unify(x: Type, y: Type, mode: UnifyMode) -> boolean {
    return u.nify(x, y, mode, nil)
}

function (u: &Unifier).tracef(format: string, args: [any]...) {
    fmt::println(strings::repeat(".  ", u.depth) + sprintf(nil, true, format, args...))
}

// Unifier.string returns a string representation of the current mapping
// from type parameters to types.
export function (mutable u: &Unifier).string() -> string {
    let mutable tparams = TypeParamsById::with_length(u.handles.length())
    let mutable i = 0
    for tpar in u.handles.keys() {
        tparams[i] = tpar
        i += 1
    }
    sort::sort(tparams)
    let mutable buf = bytes::Buffer {}
    let mutable w = new_type_writer(&buf, nil)
    w.byte('[')
    for (i, x) in tparams {
        if i > 0 {
            w.string(", ")
        }
        w.typ(x)
        w.string(": ")
        w.typ(u.at(x))
    }
    w.byte(']')
    return buf.string()
}

type TypeParamsById = [&TypeParam]

export function (s: TypeParamsById).len() -> integer {
    return s.length()
}

export function (s: TypeParamsById).less(i: integer, j: integer) -> boolean {
    return s[i].id < s[j].id
}

export function (mutable s: TypeParamsById).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

// Unifier.join unifies the given type parameters x and y.
// If both type parameters already have a type associated with them
// and they are not joined, join fails and returns false.
function (mutable u: &Unifier).join(x: &TypeParam, y: &TypeParam) -> boolean {
    if TRACE_INFERENCE {
        u.tracef("%s ⇄ %s", x, y)
    }
    {
        let hx = u.handles[x]
        let hy = u.handles[y]
        when {
            hx == hy => {
            }
            *hx != nil and *hy != nil => {
                return false
            }
            *hx != nil => {
                u.set_handle(y, hx)
            }
            _ => {
                u.set_handle(x, hy)
            }
        }
    }
    return true
}

// Unifier.as_bound_type_param returns x.(*TypeParam) if x is a type parameter recorded with u.
// Otherwise, the result is nil.
function (u: &Unifier).as_bound_type_param(x: Type) -> &TypeParam {
    {
        let (x, _) = try_as<&TypeParam>(unalias(x))
        if x != nil {
            {
                let (_, found) = u.handles[x]
                if found {
                    return x
                }
            }
        }
    }
    return nil
}

// Unifier.set_handle sets the handle for type parameter x
// (and all its joined type parameters) to h.
function (mutable u: &Unifier).set_handle(x: &TypeParam, h: &Type) {
    let hx = u.handles[x]
    assert(hx != nil)
    for (y, hy) in u.handles {
        if hy == hx {
            u.handles[y] = h
        }
    }
}

// Unifier.at returns the (possibly nil) type for type parameter x.
function (u: &Unifier).at(x: &TypeParam) -> Type {
    return *u.handles[x]
}

// Unifier.set sets the type t for type parameter x;
// t must not be nil.
function (mutable u: &Unifier).set(x: &TypeParam, t: Type) {
    assert(t != nil)
    if TRACE_INFERENCE {
        u.tracef("%s ➞ %s", x, t)
    }
    *u.handles[x] = t
}

// Unifier.unknowns returns the number of type parameters for which no type has been set yet.
function (u: &Unifier).unknowns() -> integer {
    let mutable n = 0
    for h in u.handles.values() {
        if *h == nil {
            n += 1
        }
    }
    return n
}

// Unifier.inferred returns the list of inferred types for the given type parameter list.
// The result is never nil and has the same length as tparams; result types that
// could not be inferred are nil. Corresponding type parameters and result types
// have identical indices.
function (mutable u: &Unifier).inferred(tparams: [&TypeParam]) -> [Type] {
    let mutable list = ([Type])::with_length(tparams.length())
    for (i, x) in tparams {
        list[i] = u.at(x)
    }
    return list
}

// as_interface returns the underlying type of x as an interface if
// it is a non-type parameter interface. Otherwise it returns nil.
function as_interface(x: Type) -> &Interface {
    let mutable i: &Interface = nil
    {
        let (_, ok) = try_as<&TypeParam>(unalias(x))
        if not ok {
            (i, _) = try_as<&Interface>(x.underlying())
        }
    }
    return i
}

// Unifier.nify implements the core unification algorithm which is an
// adapted version of Checker.identical. For changes to that
// code the corresponding changes should be made here.
// Must not be called directly from outside the unifier.
function (mutable u: &Unifier).nify(mutable x: Type, mutable y: Type, mode: UnifyMode, mutable p: &IfacePair) -> boolean {
    let result: boolean = false
    u.depth += 1
    if TRACE_INFERENCE {
        u.tracef("%s ≡ %s\t// %s", x, y, mode)
    }
    defer function() {
        if TRACE_INFERENCE and not result {
            u.tracef("%s ≢ %s", x, y)
        }
        u.depth -= 1
    }()
    if x == y or unalias(x) == unalias(y) {
        return true
    }
    if u.depth > UNIFICATION_DEPTH_LIMIT {
        if TRACE_INFERENCE {
            u.tracef("depth %d >= %d", u.depth, UNIFICATION_DEPTH_LIMIT)
        }
        if PANIC_AT_UNIFICATION_DEPTH_LIMIT {
            panic("unification reached recursion depth limit")
        }
        return false
    }
    if as_named(x) != nil or u.as_bound_type_param(y) != nil {
        if TRACE_INFERENCE {
            u.tracef("%s ≡ %s\t// swap", y, x)
        }
        (x, y) = (y, x)
    }
    {
        let mutable ny = as_named(y)
        if mode & EXACT == 0 and ny != nil and is_type_lit(x) and not (u.enable_interface_inference and is_interface(x)) {
            if TRACE_INFERENCE {
                u.tracef("%s ≡ under %s", x, ny)
            }
            y = ny.underlying()
            assert(not is_type_param(y))
            if x == y or unalias(x) == unalias(y) {
                return true
            }
        }
    }
    {
        let px = u.as_bound_type_param(x)
        let py = u.as_bound_type_param(y)
        when {
            px != nil and py != nil => {
                if u.join(px, py) {
                    return true
                }
                return u.nify(u.at(px), u.at(py), mode, p)
            }
            px != nil => {
                {
                    let x = u.at(px)
                    if x != nil {
                        if u.nify(x, y, mode, p) {
                            let mutable xi = as_interface(x)
                            let mutable yi = as_interface(y)
                            let xn = as_named(x) != nil
                            let yn = as_named(y) != nil
                            if xi != nil and yi != nil {
                                if xn and yn {
                                    return identical(x, y)
                                }
                                if xi.type_set().methods.length() != yi.type_set().methods.length() {
                                    return false
                                }
                            } else if xi != nil or yi != nil {
                                return false
                            }
                            if mode & EXACT == 0 {
                                when {
                                    xn => {
                                    }
                                    yn => {
                                        u.set(px, y)
                                    }
                                    _ => {
                                        {
                                            let (yc, _) = try_as<&Chan>(y.underlying())
                                            if yc != nil and yc.dir_field != SEND_RECV {
                                                u.set(px, y)
                                            }
                                        }
                                    }
                                }
                            }
                            return true
                        }
                        return false
                    }
                }
                u.set(px, y)
                return true
            }
        }
    }
    assert(x != y and unalias(x) != unalias(y))
    if u.enable_interface_inference and mode & EXACT == 0 {
        let mutable xi = as_interface(x)
        let mutable yi = as_interface(y)
        if xi != nil and yi != nil {
            let xset = xi.type_set()
            let yset = yi.type_set()
            if xset.comparable != yset.comparable {
                return false
            }
            if not xset.terms.equal(yset.terms) {
                return false
            }
            let q = &IfacePair { x: xi, y: yi, prev: p }
            while p != nil {
                if p.identical(q) {
                    return true
                }
                p = p.prev
            }
            let mutable xmethods = xset.methods
            let mutable ymethods = yset.methods
            if xmethods.length() > ymethods.length() {
                (xmethods, ymethods) = (ymethods, xmethods)
            }
            let mutable ymap = ({string: &Func})::with_capacity(ymethods.length())
            for ym in ymethods {
                ymap[ym.object.id()] = ym
            }
            for xm in xmethods {
                {
                    let ym = ymap[xm.object.id()]
                    if ym == nil or not u.nify(xm.object.typ, ym.object.typ, EXACT, p) {
                        return false
                    }
                }
            }
            return true
        }
        if yi != nil {
            xi = yi
            y = x
        }
        if xi != nil {
            let xmethods = xi.type_set().methods
            for xm in xmethods {
                let (obj, _, _) = lookup_field_or_method(y, false, xm.object.pkg_field, xm.object.name_field)
                let (mutable ym, _) = try_as<&Func>(obj)
                if ym == nil {
                    return false
                }
                u.check.obj_decl(ym)
                if ym.signature().type_params() != nil or not u.nify(xm.object.typ, ym.object.typ, EXACT, p) {
                    return false
                }
            }
            return true
        }
    }
    if is_type_param(y) {
        if TRACE_INFERENCE {
            u.tracef("%s ≡ %s\t// swap", y, x)
        }
        (x, y) = (y, x)
    }
    let mutable emode = mode
    if mode & ASSIGN != 0 {
        emode |= EXACT
    }
    let mutable xorig: Type = nil
    (xorig, x) = (x, unalias(x))
    let mutable yorig: Type = nil
    (yorig, y) = (y, unalias(y))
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
                    return (x.len_field < 0 or y.len_field < 0 or x.len_field == y.len_field) and u.nify(x.elem_field, y.elem_field, emode, p)
                }
            }
        }
        &Slice as x => {
            {
                let (y, ok) = try_as<&Slice>(y)
                if ok {
                    return u.nify(x.elem_field, y.elem_field, emode, p)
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
                            if f.embedded_field != g.embedded_field or x.tag(i) != y.tag(i) or not f.object.same_id(g.object.pkg_field, g.object.name_field, false) or not u.nify(f.object.typ, g.object.typ, emode, p) {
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
                    return u.nify(x.base, y.base, emode, p)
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
                                if not u.nify(v.object.typ, w.object.typ, mode, p) {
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
            {
                let (y, ok) = try_as<&Signature>(y)
                if ok {
                    return x.variadic_field == y.variadic_field and u.nify(x.params_field, y.params_field, emode, p) and u.nify(x.results_field, y.results_field, emode, p)
                }
            }
        }
        &Interface as x => {
            assert(not u.enable_interface_inference or mode & EXACT != 0)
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
                            if f.object.id() != g.object.id() or not u.nify(f.object.typ, g.object.typ, EXACT, q) {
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
                    return u.nify(x.key_field, y.key_field, emode, p) and u.nify(x.elem_field, y.elem_field, emode, p)
                }
            }
        }
        &Chan as x => {
            {
                let (y, ok) = try_as<&Chan>(y)
                if ok {
                    return (mode & EXACT == 0 or x.dir_field == y.dir_field) and u.nify(x.elem_field, y.elem_field, emode, p)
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
                        if not u.nify(xarg, yargs[i], mode, p) {
                            return false
                        }
                    }
                    return identical_origin(x, y)
                }
            }
        }
        &TypeParam as x => {
            if DEBUG {
                assert(u.as_bound_type_param(x) == nil)
            }
            if ENABLE_CORE_TYPE_UNIFICATION {
                {
                    let (cx, _) = common_under(x, nil)
                    if cx != nil {
                        if TRACE_INFERENCE {
                            u.tracef("core %s ≡ %s", xorig, yorig)
                        }
                        return u.nify(cx, yorig, ASSIGN, p)
                    }
                }
            }
        }
        nil => {
        }
        _ => {
            panic(sprintf(nil, true, "u.nify(%s, %s, %d)", xorig, yorig, mode))
        }
    }
    return false
}
