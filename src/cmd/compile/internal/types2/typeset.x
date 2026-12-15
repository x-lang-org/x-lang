// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/types2/typeset.x
module types2

import cmd.compile.internal.syntax
import internal.types.errors as .
import slices
import strings

// A _TypeSet represents the type set of an interface.
// Because of existing language restrictions, methods can be "factored out"
// from the terms. The actual type set is the intersection of the type set
// implied by the methods and the type set described by the terms and the
// comparable bit. To test whether a type is included in a type set
// ("implements" relation), the type must implement all methods _and_ be
// an element of the type set described by the terms and the comparable bit.
// If the term list describes the set of all types and comparable is true,
// only comparable types are meant; in all other cases comparable is false.
struct TypeSet {
    methods: [&Func],
    terms: Termlist,
    comparable: boolean,
}

// TypeSet.is_empty reports whether s is the empty set.
export function (s: &TypeSet).is_empty() -> boolean {
    return s.terms.is_empty()
}

// TypeSet.is_all reports whether s is the set of all types (corresponding to the empty interface).
export function (mutable s: &TypeSet).is_all() -> boolean {
    return s.is_method_set() and s.methods.length() == 0
}

// TypeSet.is_method_set reports whether the interface t is fully described by its method set.
export function (s: &TypeSet).is_method_set() -> boolean {
    return not s.comparable and s.terms.is_all()
}

// TypeSet.is_comparable reports whether each type in the set is comparable.
export function (mutable s: &TypeSet).is_comparable(seen: {Type: boolean}) -> boolean {
    if s.terms.is_all() {
        return s.comparable
    }
    return s.is(function(t: &Term_inner) -> boolean {
        return t != nil and comparable_type(t.typ, false, seen) == nil
    })
}

// TypeSet.num_methods returns the number of methods available.
export function (s: &TypeSet).num_methods() -> integer {
    return s.methods.length()
}

// TypeSet.method returns the i'th method of s for 0 <= i < s.NumMethods().
// The methods are ordered by their unique ID.
export function (s: &TypeSet).method(i: integer) -> &Func {
    return s.methods[i]
}

// TypeSet.lookup_method returns the index of and method with matching package and name, or (-1, nil).
export function (s: &TypeSet).lookup_method(pkg: &Package, name: string, fold_case: boolean) -> (integer, &Func) {
    return method_index(s.methods, pkg, name, fold_case)
}

export function (mutable s: &TypeSet).string() -> string {
    when {
        s.is_empty() => {
            return "∅"
        }
        s.is_all() => {
            return "𝓤"
        }
    }
    let has_methods = s.methods.length() > 0
    let has_terms = s.has_terms()
    let mutable buf = strings::Builder {}
    buf.write_byte('{')
    if s.comparable {
        buf.write_string("comparable")
        if has_methods or has_terms {
            buf.write_string("; ")
        }
    }
    for (i, m) in s.methods {
        if i > 0 {
            buf.write_string("; ")
        }
        buf.write_string(m.string())
    }
    if has_methods and has_terms {
        buf.write_string("; ")
    }
    if has_terms {
        buf.write_string(s.terms.string())
    }
    buf.write_string("}")
    return buf.string()
}

// TypeSet.has_terms reports whether s has specific type terms.
function (s: &TypeSet).has_terms() -> boolean {
    return not s.terms.is_empty() and not s.terms.is_all()
}

// TypeSet.subset_of reports whether s1 ⊆ s2.
function (s1: &TypeSet).subset_of(s2: &TypeSet) -> boolean {
    return s1.terms.subset_of(s2.terms)
}

// TypeSet.all reports whether f(t, u) is true for each (type/underlying type) pairs in s.
// If s has no specific terms, all calls f(nil, nil).
// In any case, all is guaranteed to call f at least once.
function (mutable s: &TypeSet).all(f: (Type, Type) -> boolean) -> boolean {
    if not s.has_terms() {
        return f(nil, nil)
    }
    for t in s.terms {
        assert(t.typ != nil)
        let mutable u = unalias(t.typ)
        if not t.tilde_field {
            u = u.underlying()
        }
        if DEBUG {
            assert(identical(u, u.underlying()))
        }
        if not f(t.typ, u) {
            return false
        }
    }
    return true
}

// TypeSet.is calls f with the specific type terms of s and reports whether
// all calls to f returned true. If there are no specific terms, is
// returns the result of f(nil).
function (mutable s: &TypeSet).is(f: (&Term_inner) -> boolean) -> boolean {
    if not s.has_terms() {
        return f(nil)
    }
    for t in s.terms {
        assert(t.typ != nil)
        if not f(t) {
            return false
        }
    }
    return true
}

// top_type_set may be used as type set for the empty interface.
let mutable top_type_set = TypeSet { terms: all_termlist }

// compute_interface_type_set may be called with check == nil.
function compute_interface_type_set(mutable check: &Checker, mutable pos: syntax::Pos, mutable ityp: &Interface) -> &TypeSet {
    if ityp.tset != nil {
        return ityp.tset
    }
    if not ityp.complete {
        return &top_type_set
    }
    if check != nil and check.conf.trace {
        if not pos.is_known() and ityp.methods.length() > 0 {
            pos = ityp.methods[0].object.pos_field
        }
        check.trace(pos, "-- type set for %s", ityp)
        check.indent += 1
        defer function() {
            check.indent -= 1
            check.trace(pos, "=> %s ", ityp.type_set())
        }()
    }
    ityp.tset = &TypeSet { terms: all_termlist }
    let mutable union_sets: {&Union: &TypeSet} = nil
    if check != nil {
        if check.union_type_sets == nil {
            check.union_type_sets = ({&Union: &TypeSet})::new()
        }
        union_sets = check.union_type_sets
    } else {
        union_sets = ({&Union: &TypeSet})::new()
    }
    let mutable seen: Objset = nil
    let mutable all_methods: [&Func] = nil
    let mutable mpos = ({&Func: syntax::Pos})::new()
    let add_method = function(pos: syntax::Pos, m: &Func, explicit: boolean) {
        {
            let other = seen.insert_inner(m)
            when {
                other == nil => {
                    all_methods = all_methods.appending(m)
                    mpos[m] = pos
                }
                explicit => {
                    if check != nil {
                        let mutable err = check.new_error(DUPLICATE_DECL)
                        err.addf(at_pos(pos), "duplicate method %s", m.object.name_field)
                        err.addf(at_pos(mpos[assert_as<&Func>(other)]), "other declaration of method %s", m.object.name_field)
                        err.report()
                    }
                }
                _ => {
                    if check != nil {
                        check.later(function() {
                            if (pos.is_known() and not check.allow_version(go1_14)) or not identical(m.object.typ, other.type()) {
                                let mutable err = check.new_error(DUPLICATE_DECL)
                                err.addf(at_pos(pos), "duplicate method %s", m.object.name_field)
                                err.addf(at_pos(mpos[assert_as<&Func>(other)]), "other declaration of method %s", m.object.name_field)
                                err.report()
                            }
                        }).describef(at_pos(pos), "duplicate method check for %s", m.object.name_field)
                    }
                }
            }
        }
    }
    for m in ityp.methods {
        add_method(m.object.pos_field, m, true)
    }
    let mutable all_terms = all_termlist
    let mutable all_comparable = false
    for (i, typ) in ityp.embeddeds {
        let mutable pos = syntax::Pos {}
        if ityp.embed_pos != nil {
            pos = (*ityp.embed_pos)[i]
        }
        let mutable comparable_val: boolean = false
        let mutable terms: Termlist = nil
        {
            let u = typ.underlying()
            when u is {
                &Interface as u => {
                    assert(not is_type_param(typ))
                    let tset = compute_interface_type_set(check, pos, u)
                    if pos.is_known() and check != nil and check.is_imported_constraint(typ) and not check.verify_versionf(at_pos(pos), go1_18, "embedding constraint interface %s", typ) {
                        continue
                    }
                    comparable_val = tset.comparable
                    for m in tset.methods {
                        add_method(pos, m, false)
                    }
                    terms = tset.terms
                }
                &Union as u => {
                    if pos.is_known() and check != nil and not check.verify_versionf(at_pos(pos), go1_18, "embedding interface element %s", u) {
                        continue
                    }
                    let tset = compute_union_type_set(check, union_sets, pos, u)
                    if tset == &invalid_type_set {
                        continue
                    }
                    assert(not tset.comparable)
                    assert(tset.methods.length() == 0)
                    terms = tset.terms
                }
                _ => {
                    if not is_valid(u) {
                        continue
                    }
                    if pos.is_known() and check != nil and not check.verify_versionf(at_pos(pos), go1_18, "embedding non-interface type %s", typ) {
                        continue
                    }
                    terms = Termlist { &Term_inner { tilde_field: false, typ: typ } }
                }
            }
        }
        (all_terms, all_comparable) = intersect_term_lists(all_terms, all_comparable, terms, comparable_val)
    }
    ityp.tset.comparable = all_comparable
    if all_methods.length() != 0 {
        sort_methods(all_methods)
        ityp.tset.methods = all_methods
    }
    ityp.tset.terms = all_terms
    return ityp.tset
}

// intersect_term_lists computes the intersection of two term lists and respective comparable bits.
// xcomp, ycomp are valid only if xterms.isAll() and yterms.isAll() respectively.
function intersect_term_lists(xterms: Termlist, xcomp: boolean, yterms: Termlist, ycomp: boolean) -> (Termlist, boolean) {
    let mutable terms = xterms.intersect(yterms)
    let mutable comp = xcomp or ycomp
    if comp and not terms.is_all() {
        let mutable i = 0
        for t in terms {
            assert(t.typ != nil)
            if comparable_type(t.typ, false, nil) == nil {
                terms[i] = t
                i += 1
            }
        }
        terms = terms[..<i]
        if not terms.is_all() {
            comp = false
        }
    }
    assert(not comp or terms.is_all())
    return (terms, comp)
}

function compare_func(mutable a: &Func, mutable b: &Func) -> integer {
    return a.object.cmp(&b.object)
}

function sort_methods(list: [&Func]) {
    slices::sort_func(list, compare_func)
}

function assert_sorted_methods(list: [&Func]) {
    if not DEBUG {
        panic("assertSortedMethods called outside debug mode")
    }
    if not slices::is_sorted_func(list, compare_func) {
        panic("methods not sorted")
    }
}

// invalid_type_set is a singleton type set to signal an invalid type set
// due to an error. It's also a valid empty type set, so consumers of
// type sets may choose to ignore it.
let mutable invalid_type_set: TypeSet

// compute_union_type_set may be called with check == nil.
// The result is &invalidTypeSet if the union overflows.
function compute_union_type_set(mutable check: &Checker, mutable union_sets: {&Union: &TypeSet}, pos: syntax::Pos, utyp: &Union) -> &TypeSet {
    {
        let (tset, _) = union_sets[utyp]
        if tset != nil {
            return tset
        }
    }
    union_sets[utyp] = &TypeSet {}
    let mutable all_terms: Termlist = nil
    for t in utyp.terms {
        let mutable terms: Termlist = nil
        let u = t.typ.underlying()
        {
            let (ui, _) = try_as<&Interface>(u)
            if ui != nil {
                assert(not is_type_param(t.typ))
                terms = compute_interface_type_set(check, pos, ui).terms
            } else if not is_valid(u) {
                continue
            } else {
                if t.tilde_field and not identical(t.typ, u) {
                    t = nil
                }
                terms = Termlist { t as &Term_inner }
            }
        }
        all_terms = all_terms.union(terms)
        if all_terms.length() > MAX_TERM_COUNT {
            if check != nil {
                check.errorf(at_pos(pos), INVALID_UNION, "cannot handle more than %d union terms (implementation limitation)", MAX_TERM_COUNT)
            }
            union_sets[utyp] = &invalid_type_set
            return union_sets[utyp]
        }
    }
    union_sets[utyp].terms = all_terms
    return union_sets[utyp]
}
