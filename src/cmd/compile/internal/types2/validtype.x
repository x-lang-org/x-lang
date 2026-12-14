// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/validtype.go
module types2

import cmd.compile.internal.syntax

// Checker.valid_type verifies that the given type does not "expand" indefinitely
// producing a cycle in the type graph.
// (Cycles involving alias types, as in "type A = [10]A" are detected
// earlier, via the objDecl cycle detection mechanism.)
function (mutable check: &Checker).valid_type(typ: &Named) {
    check.valid_type0(nopos, typ, nil, nil)
}

// Checker.valid_type0 checks if the given type is valid. If typ is a type parameter
// its value is looked up in the type argument list of the instantiated
// (enclosing) type, if it exists. Otherwise the type parameter must be from
// an enclosing function and can be ignored.
// The nest list describes the stack (the "nest in memory") of types which
// contain (or embed in the case of interfaces) other types. For instance, a
// struct named S which contains a field of named type F contains (the memory
// of) F in S, leading to the nest S->F. If a type appears in its own nest
// (say S->F->S) we have an invalid recursive type. The path list is the full
// path of named types in a cycle, it is only needed for error reporting.
function (mutable check: &Checker).valid_type0(mutable pos: syntax::Pos, mutable typ_1: Type, mutable nest: [&Named], path: [&Named]) -> boolean {
    typ_1 = unalias(typ_1)
    if check.conf.trace {
        {
            let (t, _) = try_as<&Named>(typ_1)
            if t != nil and t.obj_field != nil {
                pos = t.obj_field.object.pos_field
            }
        }
        check.indent += 1
        check.trace(pos, "validType(%s) nest %v, path %v", typ_1, path_string(make_obj_list(nest)), path_string(make_obj_list(path)))
        defer function() {
            check.indent -= 1
        }()
    }
    when typ_1 is {
        nil => {
            if DEBUG {
                panic("validType0(nil)")
            }
        }
        &Array as t => {
            return check.valid_type0(pos, t.elem_field, nest, path)
        }
        &Struct as t => {
            for f in t.fields {
                if not check.valid_type0(pos, f.object.typ, nest, path) {
                    return false
                }
            }
        }
        &Union as t => {
            for t in t.terms {
                if not check.valid_type0(pos, t.typ, nest, path) {
                    return false
                }
            }
        }
        &Interface as t => {
            for etyp in t.embeddeds {
                if not check.valid_type0(pos, etyp, nest, path) {
                    return false
                }
            }
        }
        &Named as t => {
            for e in nest {
                if identical(e, t) {
                    assert(t.obj_field.object.pkg_field == check.pkg)
                    assert(t.origin().obj_field.object.pkg_field == check.pkg)
                    t.origin().from_rhs = typ[INVALID]
                    for (start, p) in path {
                        if identical(p, t) {
                            check.cycle_error(make_obj_list(path[start..]), 0)
                            return false
                        }
                    }
                    panic("cycle start not found")
                }
            }
            t.origin().unpack()
            if not check.valid_type0(pos, t.origin().rhs(), nest.appending(t), path.appending(t)) {
                return false
            }
        }
        &TypeParam as t => {
            {
                let d = nest.length() - 1
                if d >= 0 {
                    let mutable inst = nest[d]
                    for (i, tparam) in inst.type_params().list() {
                        if t == tparam and i < inst.type_args().len() {
                            let targ = inst.type_args().at(i)
                            let res = check.valid_type0(pos, targ, nest[..<d], path)
                            nest[d] = inst
                            return res
                        }
                    }
                }
            }
        }
    }
    return true
}

// make_obj_list returns the list of type name objects for the given
// list of named types.
function make_obj_list(tlist: [&Named]) -> [Object] {
    let mutable olist = ([Object])::with_length(tlist.length())
    for (i, t) in tlist {
        olist[i] = t.obj_field
    }
    return olist
}
