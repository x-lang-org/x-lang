// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/mono.go
module types2

import cmd.compile.internal.syntax
import internal.types.errors as .

struct MonoGraph {
    vertices: [MonoVertex],
    edges: [MonoEdge],
    canon: {&TypeParam: &TypeParam},
    name_idx: {&TypeName: integer},
}

struct MonoVertex {
    weight: integer,
    pre: integer,
    len: integer,
    obj: &TypeName,
}

struct MonoEdge {
    dst: integer,
    src: integer,
    weight: integer,
    pos: syntax::Pos,
    typ: Type,
}

function (mutable check: &Checker).monomorph() {
    let mutable again = true
    while again {
        again = false
        for (i, edge) in check.mono.edges {
            let src = &check.mono.vertices[edge.src]
            let mutable dst = &check.mono.vertices[edge.dst]
            let w = src.weight + edge.weight
            if w <= dst.weight {
                continue
            }
            dst.pre = i
            dst.len = src.len + 1
            if dst.len == check.mono.vertices.length() {
                check.report_instance_loop(edge.dst)
                return
            }
            dst.weight = w
            again = true
        }
    }
}

function (mutable check: &Checker).report_instance_loop(mutable v: integer) {
    let mutable stack: [integer] = nil
    let mutable seen = ([boolean])::with_length(check.mono.vertices.length())
    while not seen[v] {
        stack = stack.appending(v)
        seen[v] = true
        v = check.mono.edges[check.mono.vertices[v].pre].src
    }
    while stack[0] != v {
        stack = stack[1..]
    }
    let mutable err = check.new_error(INVALID_INSTANCE_CYCLE)
    let obj0 = check.mono.vertices[v].obj
    err.addf(obj0, "instantiation cycle:")
    let qf = relative_to(check.pkg)
    for v in stack {
        let edge = check.mono.edges[check.mono.vertices[v].pre]
        let mutable obj = check.mono.vertices[edge.dst].obj
        when obj.object.type() is {
            _ => {
                panic("unexpected type")
            }
            &Named => {
                err.addf(at_pos(edge.pos), "%s implicitly parameterized by %s", obj.object.name(), type_string(edge.typ, qf))
            }
            &TypeParam => {
                err.addf(at_pos(edge.pos), "%s instantiated as %s", obj.object.name(), type_string(edge.typ, qf))
            }
        }
    }
    err.report()
}

// MonoGraph.record_canon records that tpar is the canonical type parameter
// corresponding to method type parameter mpar.
function (mutable w: &MonoGraph).record_canon(mpar: &TypeParam, tpar: &TypeParam) {
    if w.canon == nil {
        w.canon = ({&TypeParam: &TypeParam})::new()
    }
    w.canon[mpar] = tpar
}

// MonoGraph.record_instance records that the given type parameters were
// instantiated with the corresponding type arguments.
function (mutable w: &MonoGraph).record_instance(pkg: &Package, pos: syntax::Pos, tparams: [&TypeParam], targs: [Type], xlist: [syntax::Expr]) {
    for (i, tpar) in tparams {
        let mutable pos = pos
        if i < xlist.length() {
            pos = start_pos(xlist[i])
        }
        w.assign(pkg, pos, tpar, targs[i])
    }
}

// MonoGraph.assign records that tpar was instantiated as targ at pos.
function (mutable w: &MonoGraph).assign(pkg: &Package, pos: syntax::Pos, mutable tpar: &TypeParam, targ: Type) {
    if tpar.obj().object.pkg() != pkg {
        return
    }
    let flow = function(src: integer, typ: Type) {
        let mutable weight = 1
        if typ == targ {
            weight = 0
        }
        w.add_edge(w.type_param_vertex(tpar), src, weight, pos, targ)
    }
    let mutable do: (Type) -> unit = nil
    do = function(typ: Type) {
        when unalias(typ) is {
            _ => {
                panic("unexpected type")
            }
            &TypeParam as typ => {
                assert(typ.obj().object.pkg() == pkg)
                flow(w.type_param_vertex(typ), typ)
            }
            &Named as typ => {
                {
                    let src = w.local_named_vertex(pkg, typ.origin())
                    if src >= 0 {
                        flow(src, typ)
                    }
                }
                let mutable targs = typ.type_args()
                {
                    let mutable i = 0
                    while i < targs.len() {
                        do(targs.at(i))
                        i += 1
                    }
                }
            }
            &Array as typ => {
                do(typ.elem())
            }
            &Basic => {
            }
            &Chan as typ => {
                do(typ.elem())
            }
            &Map as typ => {
                do(typ.key())
                do(typ.elem())
            }
            &Pointer as typ => {
                do(typ.elem())
            }
            &Slice as typ => {
                do(typ.elem())
            }
            &Interface as typ => {
                {
                    let mutable i = 0
                    while i < typ.num_methods() {
                        do(typ.method(i).object.type())
                        i += 1
                    }
                }
            }
            &Signature as typ => {
                let tuple = function(mutable tup: &Tuple) {
                    {
                        let mutable i = 0
                        while i < tup.len() {
                            do(tup.at(i).object.type())
                            i += 1
                        }
                    }
                }
                tuple(typ.params())
                tuple(typ.results())
            }
            &Struct as typ => {
                {
                    let mutable i = 0
                    while i < typ.num_fields() {
                        do(typ.field(i).object.type())
                        i += 1
                    }
                }
            }
        }
    }
    do(targ)
}

// MonoGraph.local_named_vertex returns the index of the vertex representing
// named, or -1 if named doesn't need representation.
function (mutable w: &MonoGraph).local_named_vertex(mutable pkg: &Package, mutable named: &Named) -> integer {
    let mutable obj = named.obj()
    if obj.object.pkg() != pkg {
        return -1
    }
    let root = pkg.scope()
    if obj.object.parent() == root {
        return -1
    }
    {
        let (idx, ok) = w.name_idx[obj]
        if ok {
            return idx
        }
    }
    let mutable idx = -1
    {
        let mutable scope = obj.object.parent()
        while scope != root {
            for elem in scope.elems.values() {
                {
                    let (mutable elem, ok) = try_as<&TypeName>(elem)
                    if ok and not elem.is_alias() and cmp_pos(elem.object.pos(), obj.object.pos()) < 0 {
                        {
                            let (tpar, ok) = try_as<&TypeParam>(elem.object.type())
                            if ok {
                                if idx < 0 {
                                    idx = w.vertices.length()
                                    w.vertices = w.vertices.appending(MonoVertex { obj: obj })
                                }
                                w.add_edge(idx, w.type_param_vertex(tpar), 1, obj.object.pos(), tpar)
                            }
                        }
                    }
                }
            }
            scope = scope.parent()
        }
    }
    if w.name_idx == nil {
        w.name_idx = ({&TypeName: integer})::new()
    }
    w.name_idx[obj] = idx
    return idx
}

// MonoGraph.type_param_vertex returns the index of the vertex representing tpar.
function (mutable w: &MonoGraph).type_param_vertex(mutable tpar: &TypeParam) -> integer {
    {
        let (x, ok) = w.canon[tpar]
        if ok {
            tpar = x
        }
    }
    let obj = tpar.obj()
    {
        let (idx, ok) = w.name_idx[obj]
        if ok {
            return idx
        }
    }
    if w.name_idx == nil {
        w.name_idx = ({&TypeName: integer})::new()
    }
    let idx = w.vertices.length()
    w.vertices = w.vertices.appending(MonoVertex { obj: obj })
    w.name_idx[obj] = idx
    return idx
}

function (mutable w: &MonoGraph).add_edge(dst: integer, src: integer, weight: integer, pos: syntax::Pos, typ: Type) {
    w.edges = w.edges.appending(MonoEdge { dst: dst, src: src, weight: weight, pos: pos, typ: typ })
}
