// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements various field and method lookup functions.

// Translated from go1.27.5 src/cmd/compile/internal/types2/lookup.go
module types2

import bytes
import strings

// lookup_selection selects the field or method whose ID is Id(pkg,
// name), on a value of type T. If addressable is set, T is the type
// of an addressable variable (this matters only for method lookups).
// T must not be nil.
// If the selection is valid:
// - `Selection.obj` returns the field (`Var`) or method (`Func`);
// - `Selection.indirect` reports whether there were any pointer
// indirections on the path to the field or method.
// - `Selection.index` returns the index sequence, defined below.
// The last index entry is the field or method index in the (possibly
// embedded) type where the entry was found, either:
// 1. the list of declared methods of a named type; or
// 2. the list of all methods (method set) of an interface type; or
// 3. the list of fields of a struct type.
// The earlier index entries are the indices of the embedded struct
// fields traversed to get to the found entry, starting at depth 0.
// See also `lookup_field_or_method`, which returns the components separately.
export function lookup_selection(t: Type, addressable: boolean, pkg: &Package, name: string) -> (Selection, boolean) {
    let (obj, index, indirect) = lookup_field_or_method(t, addressable, pkg, name)
    let mutable kind: SelectionKind = 0
    when obj is {
        nil => {
            return (Selection {}, false)
        }
        &Func => {
            kind = METHOD_VAL
        }
        &Var => {
            kind = FIELD_VAL
        }
        _ => {
            panic(obj)
        }
    }
    return (Selection { kind_field: kind, recv_field: t, obj_field: obj, index_field: index, indirect_field: indirect }, true)
}

// lookup_field_or_method looks up a field or method with given package and name
// in T and returns the corresponding *Var or *Func, an index sequence, and a
// bool indicating if there were any pointer indirections on the path to the
// field or method. If addressable is set, T is the type of an addressable
// variable (only matters for method lookups). T must not be nil.
// The last index entry is the field or method index in the (possibly embedded)
// type where the entry was found, either:
// 1. the list of declared methods of a named type; or
// 2. the list of all methods (method set) of an interface type; or
// 3. the list of fields of a struct type.
// The earlier index entries are the indices of the embedded struct fields
// traversed to get to the found entry, starting at depth 0.
// If no entry is found, a nil object is returned. In this case, the returned
// index and indirect values have the following meaning:
// - If index != nil, the index sequence points to an ambiguous entry
// (the same name appeared more than once at the same embedding level).
// - If indirect is set, a method with a pointer receiver type was found
// but there was no pointer on the path from the actual receiver type to
// the method's formal receiver base type, nor was the receiver addressable.
// See also `lookup_selection`, which returns the result as a `Selection`.
export function lookup_field_or_method(t: Type, addressable: boolean, pkg: &Package, name: string) -> (Object, [integer], boolean) {
    if t == nil {
        panic("LookupFieldOrMethod on nil type")
    }
    return lookup_field_or_method_inner(t, addressable, pkg, name, false)
}

// lookup_field_or_method_inner is like LookupFieldOrMethod but with the additional foldCase parameter
// (see Object.sameId for the meaning of foldCase).
function lookup_field_or_method_inner(t_1: Type, addressable: boolean, pkg: &Package, name: string, fold_case: boolean) -> (Object, [integer], boolean) {
    let mutable obj: Object = nil
    let mutable index: [integer] = nil
    let mutable indirect: boolean = false
    {
        let mutable t = as_named(t_1)
        if t != nil {
            {
                let (p, _) = try_as<&Pointer>(t.underlying())
                if p != nil {
                    (obj, index, indirect) = lookup_field_or_method_impl(p, false, pkg, name, fold_case)
                    {
                        let (_, ok) = try_as<&Func>(obj)
                        if ok {
                            return (nil, nil, false)
                        }
                    }
                    return (obj, index, indirect)
                }
            }
        }
    }
    (obj, index, indirect) = lookup_field_or_method_impl(t_1, addressable, pkg, name, fold_case)
    // If we didn't find anything and if we have a type parameter with a common underlying
    // type, see if there is a matching field (but not a method, those need to be declared
    // explicitly in the constraint). If the constraint is a named pointer type (see above),
    // we are ok here because only fields are accepted as results.
    const ENABLE_T_PARAM_FIELD_LOOKUP = false
    if ENABLE_T_PARAM_FIELD_LOOKUP and obj == nil and is_type_param(t_1) {
        {
            let (t, _) = common_under(t_1, nil)
            if t != nil {
                (obj, index, indirect) = lookup_field_or_method_impl(t, addressable, pkg, name, fold_case)
                {
                    let (_, ok) = try_as<&Var>(obj)
                    if not ok {
                        (obj, index, indirect) = (nil, nil, false)
                    }
                }
            }
        }
    }
    return (obj, index, indirect)
}

// lookup_field_or_method_impl is the implementation of lookupFieldOrMethod.
// Notably, in contrast to lookupFieldOrMethod, it won't find struct fields
// in base types of defined (*Named) pointer types T. For instance, given
// the declaration:
// type T *struct{f int}
// lookupFieldOrMethodImpl won't find the field f in the defined (*Named) type T
// (methods on T are not permitted in the first place).
// Thus, lookupFieldOrMethodImpl should only be called by lookupFieldOrMethod
// and missingMethod (the latter doesn't care about struct fields).
// The resulting object may not be fully type-checked.
function lookup_field_or_method_impl(t: Type, addressable: boolean, pkg: &Package, name: string, fold_case: boolean) -> (Object, [integer], boolean) {
    let mutable obj: Object = nil
    let mutable index: [integer] = nil
    let mutable indirect: boolean = false
    if name == "_" {
        return (obj, index, indirect)
    }
    let (typ, is_ptr) = deref(t)
    if is_ptr {
        {
            let (_, ok) = try_as<&Interface>(typ.underlying())
            if ok {
                return (obj, index, indirect)
            }
        }
    }
    let mutable current: [EmbeddedType] = [EmbeddedType { typ: typ, index: nil, indirect: is_ptr, multiples: false }]
    let mutable seen = InstanceLookup {}
    while current.length() > 0 {
        let mutable next: [EmbeddedType] = nil
        for e in current {
            let typ = e.typ
            {
                let mutable named = as_named(typ)
                if named != nil {
                    {
                        let alt = seen.lookup(named)
                        if alt != nil {
                            continue
                        }
                    }
                    seen.add(named)
                    {
                        let (i, m) = named.lookup_method(pkg, name, fold_case)
                        if m != nil {
                            index = concat(e.index, i)
                            if obj != nil or e.multiples {
                                return (nil, index, false)
                            }
                            obj = m
                            indirect = e.indirect
                            continue
                        }
                    }
                }
            }
            when typ.underlying() is {
                &Struct as t => {
                    for (i, f) in t.fields {
                        if f.object.same_id(pkg, name, fold_case) {
                            assert(f.object.typ != nil)
                            index = concat(e.index, i)
                            if obj != nil or e.multiples {
                                return (nil, index, false)
                            }
                            obj = f
                            indirect = e.indirect
                            continue
                        }
                        if obj == nil and f.embedded_field {
                            let (typ, is_ptr) = deref(f.object.typ)
                            next = next.appending(EmbeddedType { typ: typ, index: concat(e.index, i), indirect: e.indirect or is_ptr, multiples: e.multiples })
                        }
                    }
                }
                &Interface as t => {
                    {
                        let (i, m) = t.type_set().lookup_method(pkg, name, fold_case)
                        if m != nil {
                            assert(m.object.typ != nil)
                            index = concat(e.index, i)
                            if obj != nil or e.multiples {
                                return (nil, index, false)
                            }
                            obj = m
                            indirect = e.indirect
                        }
                    }
                }
            }
        }
        if obj != nil {
            {
                let (mutable f, _) = try_as<&Func>(obj)
                if f != nil {
                    if f.has_ptr_recv() and not indirect and not addressable {
                        return (nil, nil, true)
                    }
                }
            }
            return (obj, index, indirect)
        }
        current = consolidate_multiples(next)
    }
    return (nil, nil, false)
}

// EmbeddedType represents an embedded type
struct EmbeddedType {
    typ: Type,
    index: [integer],
    indirect: boolean,
    multiples: boolean,
}

// consolidate_multiples collects multiple list entries with the same type
// into a single entry marked as containing multiples. The result is the
// consolidated list.
function consolidate_multiples(mutable list: [EmbeddedType]) -> [EmbeddedType] {
    if list.length() <= 1 {
        return list
    }
    let mutable n = 0
    let mutable prev = ({Type: integer})::new()
    for e in list {
        {
            let (i, found) = lookup_type(prev, e.typ)
            if found {
                list[i].multiples = true
            } else {
                prev[e.typ] = n
                list[n] = e
                n += 1
            }
        }
    }
    return list[..<n]
}

function lookup_type(m: {Type: integer}, typ: Type) -> (integer, boolean) {
    {
        let (i, found) = m[typ]
        if found {
            return (i, true)
        }
    }
    for (t, i) in m {
        if identical(t, typ) {
            return (i, true)
        }
    }
    return (0, false)
}

struct InstanceLookup {
    buf: [&Named; 3],
    m: {&Named: [&Named]},
}

function (l: &InstanceLookup).lookup(mutable inst: &Named) -> &Named {
    for t in l.buf {
        if t != nil and identical(inst, t) {
            return t
        }
    }
    for t in l.m[inst.origin()] {
        if identical(inst, t) {
            return t
        }
    }
    return nil
}

function (mutable l: &InstanceLookup).add(mutable inst: &Named) {
    for (i, t) in l.buf {
        if t == nil {
            l.buf[i] = inst
            return
        }
    }
    if l.m == nil {
        l.m = ({&Named: [&Named]})::new()
    }
    let insts = l.m[inst.origin()]
    l.m[inst.origin()] = insts.appending(inst)
}

// missing_method returns (nil, false) if V implements T, otherwise it
// returns a missing method required by T and whether it is missing or
// just has the wrong type: either a pointer receiver or wrong signature.
// For non-interface types V, or if static is set, V implements T if all
// methods of T are present in V. Otherwise (V is an interface and static
// is not set), MissingMethod only checks that methods of T which are also
// present in V have matching types (e.g., for a type assertion x.(T) where
// x is of interface type V).
export function missing_method(v: Type, t: &Interface, static: boolean) -> (&Func, boolean) {
    return (nil as &Checker).missing_method(v, t, static, identical, nil)
}

// Checker.missing_method is like MissingMethod but accepts a *Checker as receiver,
// a comparator equivalent for type comparison, and a *string for error causes.
// The receiver may be nil if missingMethod is invoked through an exported
// API call (such as MissingMethod), i.e., when all methods have been type-
// checked.
// The underlying type of T must be an interface; T (rather than its under-
// lying type) is used for better error messages (reported through *cause).
// The comparator is used to compare signatures.
// If a method is missing and cause is not nil, *cause describes the error.
function (mutable check: &Checker).missing_method(v: Type, t: Type, static: boolean, equivalent: (Type, Type) -> boolean, mutable cause: &string) -> (&Func, boolean) {
    let methods = (assert_as<&Interface>(t.underlying())).type_set().methods
    if methods.length() == 0 {
        return (nil, false)
    }
    const OK = 0
    const NOT_FOUND = 1
    const WRONG_NAME = 2
    const UNEXPORTED = 3
    const WRONG_SIG = 4
    const AMBIG_SEL = 5
    const PTR_RECV = 6
    const FIELD = 7
    const NOINTERFACE = 8
    let mutable state = OK
    let mutable m: &Func = nil
    let mutable f: &Func = nil
    {
        let (mutable u, _) = try_as<&Interface>(v.underlying())
        if u != nil {
            let mutable tset = u.type_set()
            for _range_v in methods {
                m = _range_v
                (_, f) = tset.lookup_method(m.object.pkg_field, m.object.name_field, false)
                if f == nil {
                    if not static {
                        continue
                    }
                    state = NOT_FOUND
                    break
                }
                if not equivalent(f.object.typ, m.object.typ) {
                    state = WRONG_SIG
                    break
                }
            }
        } else {
            for _range_v in methods {
                m = _range_v
                let (mutable obj, index, indirect) = lookup_field_or_method_impl(v, false, m.object.pkg_field, m.object.name_field, false)
                if obj == nil {
                    when {
                        index != nil => {
                            state = AMBIG_SEL
                        }
                        indirect => {
                            state = PTR_RECV
                        }
                        _ => {
                            state = NOT_FOUND
                            (obj, _, _) = lookup_field_or_method_impl(v, false, m.object.pkg_field, m.object.name_field, true)
                            (f, _) = try_as<&Func>(obj)
                            if f != nil {
                                state = WRONG_NAME
                                if f.object.name_field == m.object.name_field {
                                    state = UNEXPORTED
                                }
                            }
                        }
                    }
                    break
                }
                (f, _) = try_as<&Func>(obj)
                if f == nil {
                    state = FIELD
                    break
                }
                if check != nil {
                    check.obj_decl(f)
                }
                if f.nointerface {
                    state = NOINTERFACE
                    break
                }
                if not equivalent(f.object.typ, m.object.typ) {
                    state = WRONG_SIG
                    break
                }
            }
        }
    }
    if state == OK {
        return (nil, false)
    }
    if cause != nil {
        if f != nil {
            if check != nil {
                check.obj_decl(f)
            }
        }
        when state is {
            NOT_FOUND => {
                when {
                    is_interface_ptr(v) => {
                        *cause = "(" + check.interface_ptr_error(v) + ")"
                    }
                    is_interface_ptr(t) => {
                        *cause = "(" + check.interface_ptr_error(t) + ")"
                    }
                    _ => {
                        *cause = check.sprintf("(missing method %s)", m.object.name())
                    }
                }
            }
            WRONG_NAME => {
                let fs = check.func_string(f, false)
                let ms = check.func_string(m, false)
                *cause = check.sprintf("(missing method %s)\n\t\thave %s\n\t\twant %s", m.object.name(), fs, ms)
            }
            UNEXPORTED => {
                *cause = check.sprintf("(unexported method %s)", m.object.name())
            }
            WRONG_SIG => {
                let mutable fs = check.func_string(f, false)
                let mutable ms = check.func_string(m, false)
                if fs == ms {
                    (fs, ms) = (check.func_string(f, true), check.func_string(m, true))
                }
                if fs == ms {
                    *cause = check.sprintf("(wrong type for method %s)", m.object.name())
                    break
                }
                *cause = check.sprintf("(wrong type for method %s)\n\t\thave %s\n\t\twant %s", m.object.name(), fs, ms)
            }
            AMBIG_SEL => {
                *cause = check.sprintf("(ambiguous selector %s.%s)", v, m.object.name())
            }
            PTR_RECV => {
                *cause = check.sprintf("(method %s has pointer receiver)", m.object.name())
            }
            FIELD => {
                *cause = check.sprintf("(%s.%s is a field, not a method)", v, m.object.name())
            }
            NOINTERFACE => {
                *cause = check.sprintf("(%s method is marked 'nointerface')", m.object.name())
            }
            _ => {
                panic("unreachable")
            }
        }
    }
    return (m, state == WRONG_SIG or state == PTR_RECV)
}

// Checker.has_all_methods is similar to checkMissingMethod but instead reports whether all methods are present.
// If V is not a valid type, or if it is a struct containing embedded fields with invalid types, the
// result is true because it is not possible to say with certainty whether a method is missing or not
// (an embedded field may have the method in question).
// If the result is false and cause is not nil, *cause describes the error.
// Use hasAllMethods to avoid follow-on errors due to incorrect types.
function (mutable check: &Checker).has_all_methods(v: Type, t: Type, static: boolean, equivalent: (Type, Type) -> boolean, cause: &string) -> boolean {
    if not is_valid(v) {
        return true
    }
    let (m, _) = check.missing_method(v, t, static, equivalent, cause)
    return m == nil or has_invalid_embedded_fields(v, nil)
}

// has_invalid_embedded_fields reports whether T is a struct (or a pointer to a struct) that contains
// (directly or indirectly) embedded fields with invalid types.
function has_invalid_embedded_fields(t: Type, mutable seen: {&Struct: boolean}) -> boolean {
    {
        let (s, _) = try_as<&Struct>(deref_struct_ptr(t).underlying())
        if s != nil and not seen[s] {
            if seen == nil {
                seen = ({&Struct: boolean})::new()
            }
            seen[s] = true
            for f in s.fields {
                if f.embedded_field and (not is_valid(f.object.typ) or has_invalid_embedded_fields(f.object.typ, seen)) {
                    return true
                }
            }
        }
    }
    return false
}

function is_interface_ptr(t: Type) -> boolean {
    let (p, _) = try_as<&Pointer>(t.underlying())
    return p != nil and is_interface(p.base)
}

// check may be nil.
function (mutable check: &Checker).interface_ptr_error(t: Type) -> string {
    assert(is_interface_ptr(t))
    {
        let (p, _) = try_as<&Pointer>(t.underlying())
        if is_type_param(p.base) {
            return check.sprintf("type %s is pointer to type parameter, not type parameter", t)
        }
    }
    return check.sprintf("type %s is pointer to interface, not interface", t)
}

// Checker.func_string returns a string of the form name + signature for f.
// check may be nil.
function (check: &Checker).func_string(f: &Func, pkg_info: boolean) -> string {
    let mutable buf = bytes::new_buffer_string(f.object.name_field)
    let mutable qf: Qualifier = nil
    if check != nil and not pkg_info {
        qf = check.qualifier
    }
    let mutable w = new_type_writer(buf, qf)
    w.pkg_info = pkg_info
    w.param_names = false
    w.signature(assert_as<&Signature>(f.object.typ))
    return buf.string()
}

// Checker.assertable_to reports whether a value of type V can be asserted to have type T.
// The receiver may be nil if assertableTo is invoked through an exported API call
// (such as AssertableTo), i.e., when all methods have been type-checked.
// The underlying type of V must be an interface.
// If the result is false and cause is not nil, *cause describes the error.
// TODO(gri) replace calls to this function with calls to newAssertableTo.
function (mutable check: &Checker).assertable_to(v: Type, t: Type, cause: &string) -> boolean {
    if is_interface(t) {
        return true
    }
    return check.has_all_methods(t, v, false, identical, cause)
}

// Checker.new_assertable_to reports whether a value of type V can be asserted to have type T.
// It also implements behavior for interfaces that currently are only permitted
// in constraint position (we have not yet defined that behavior in the spec).
// The underlying type of V must be an interface.
// If the result is false and cause is not nil, *cause is set to the error cause.
function (mutable check: &Checker).new_assertable_to(v: Type, t: Type, cause: &string) -> boolean {
    if is_interface(t) {
        return true
    }
    return check.implements(t, v, false, cause)
}

// deref dereferences typ if it is a *Pointer (but not a *Named type
// with an underlying pointer type!) and returns its base and true.
// Otherwise it returns (typ, false).
function deref(typ_1: Type) -> (Type, boolean) {
    {
        let (p, _) = try_as<&Pointer>(unalias(typ_1))
        if p != nil {
            if p.base == nil {
                if DEBUG {
                    panic("pointer with nil base type (possibly due to an invalid cyclic declaration)")
                }
                return (typ[INVALID], true)
            }
            return (p.base, true)
        }
    }
    return (typ_1, false)
}

// deref_struct_ptr dereferences typ if it is a (named or unnamed) pointer to a
// (named or unnamed) struct and returns its base. Otherwise it returns typ.
function deref_struct_ptr(typ: Type) -> Type {
    {
        let (p, _) = try_as<&Pointer>(typ.underlying())
        if p != nil {
            {
                let (_, ok) = try_as<&Struct>(p.base.underlying())
                if ok {
                    return p.base
                }
            }
        }
    }
    return typ
}

// concat returns the result of concatenating list and i.
// The result does not share its underlying array with list.
function concat(list: [integer], i: integer) -> [integer] {
    let mutable t: [integer] = nil
    t = t.extend(list)
    return t.appending(i)
}

// method_index returns the index of and method with matching package and name, or (-1, nil).
// See Object.sameId for the meaning of foldCase.
function method_index(methods: [&Func], pkg: &Package, name: string, fold_case: boolean) -> (integer, &Func) {
    if name != "_" {
        for (i, m) in methods {
            if m.object.same_id(pkg, name, fold_case) {
                return (i, m)
            }
        }
    }
    return (-1, nil)
}

// Given a (possibly pointer to a) struct type and field index sequence,
// fieldPath returns the dot-separated concatenated field names for the
// given index sequence (e.g. "a.b.c").
// Use for error reporting etc. where speed is not important.
function field_path(mutable typ: Type, index: [integer]) -> string {
    let mutable names: [string] = nil
    for i in index {
        let (mutable u, ok) = try_as<&Struct>(deref_struct_ptr(typ).underlying())
        if not ok {
            break
        }
        let fld = u.field(i)
        names = names.appending(fld.object.name_field)
        typ = fld.object.typ
    }
    return strings::join(names, ".")
}
