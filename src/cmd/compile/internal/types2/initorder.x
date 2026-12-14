// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/initorder.go
module types2

import cmp
import container.heap
import fmt
import internal.types.errors as .
import slices
import sort

// Checker.init_order computes the Info.InitOrder for package variables.
function (mutable check: &Checker).init_order() {
    check.info.init_order = check.info.init_order[..<0]
    let mutable pq = dependency_graph(check.obj_map) as NodeQueue
    heap::init(&pq)
    const DEBUG = false
    if DEBUG {
        fmt::printf("Computing initialization order for %s\n\n", check.pkg)
        fmt::println("Object dependency graph:")
        for (obj, d) in check.obj_map {
            {
                let (obj, _) = try_as<Dependency>(obj)
                if obj != nil {
                    if d.deps.length() > 0 {
                        fmt::printf("\t%s depends on\n", obj.name())
                        for dep in d.deps.keys() {
                            fmt::printf("\t\t%s\n", dep.name())
                        }
                    } else {
                        fmt::printf("\t%s has no dependencies\n", obj.name())
                    }
                }
            }
        }
        fmt::println()
        fmt::println("Transposed object dependency graph (functions eliminated):")
        for n in pq {
            fmt::printf("\t%s depends on %d nodes\n", n.obj.name(), n.ndeps)
            for p in n.pred.keys() {
                fmt::printf("\t\t%s is dependent\n", p.obj.name())
            }
        }
        fmt::println()
        fmt::println("Processing nodes:")
    }
    let mutable emitted = ({&DeclInfo: boolean})::new()
    while pq.length() > 0 {
        let n = assert_as<&GraphNode>(heap::pop(&pq))
        if DEBUG {
            fmt::printf("\t%s (src pos %d) depends on %d nodes now\n", n.obj.name(), n.obj.order(), n.ndeps)
        }
        if n.ndeps > 0 {
            let cycle = find_path(check.obj_map, n.obj, n.obj, ({Object: boolean})::new())
            if cycle != nil {
                check.report_cycle(cycle)
            }
        }
        for p in n.pred.keys() {
            p.ndeps -= 1
            heap::fix(&pq, p.index)
        }
        let (v, _) = try_as<&Var>(n.obj)
        let mutable info = check.obj_map[v]
        if v == nil or not info.has_initializer() {
            continue
        }
        if emitted[info] {
            continue
        }
        emitted[info] = true
        let mutable info_lhs = info.lhs
        if info_lhs == nil {
            info_lhs = [v]
        }
        let init = &Initializer { lhs: info_lhs, rhs: info.init }
        check.info.init_order = check.info.init_order.appending(init)
    }
    if DEBUG {
        fmt::println()
        fmt::println("Initialization order:")
        for init in check.info.init_order {
            fmt::printf("\t%s\n", init)
        }
        fmt::println()
    }
}

// find_path returns the (reversed) list of objects []Object{to, ... from}
// such that there is a path of object dependencies from 'from' to 'to'.
// If there is no such path, the result is nil.
function find_path(obj_map: {Object: &DeclInfo}, from: Object, to: Object, mutable seen: {Object: boolean}) -> [Object] {
    if seen[from] {
        return nil
    }
    seen[from] = true
    let mutable deps: [Object] = nil
    for d in obj_map[from].deps.keys() {
        deps = deps.appending(d)
    }
    sort::slice(deps, function(i: integer, j: integer) -> boolean {
        return deps[i].order() < deps[j].order()
    })
    for d in deps {
        if d == to {
            return [d]
        }
        {
            let p = find_path(obj_map, d, to, seen)
            if p != nil {
                return p.appending(d)
            }
        }
    }
    return nil
}

// Checker.report_cycle reports an error for the given cycle.
function (mutable check: &Checker).report_cycle(cycle: [Object]) {
    let mutable obj = cycle[0]
    if cycle.length() == 1 {
        check.errorf(obj, INVALID_INIT_CYCLE, "initialization cycle: %s refers to itself", obj.name())
        return
    }
    let mutable err = check.new_error(INVALID_INIT_CYCLE)
    err.addf(obj, "initialization cycle for %s", obj.name())
    {
        let mutable j = cycle.length() - 1
        while j >= 0 {
            let next = cycle[j]
            err.addf(obj, "%s refers to %s", obj.name(), next.name())
            obj = next
            j -= 1
        }
    }
    err.report()
}

// A dependency is an object that may be a dependency in an initialization
// expression. Only constants, variables, and functions can be dependencies.
// Constants are here because constant expression cycles are reported during
// initialization order computation.
interface Dependency extends Object {
    private function is_dependency()
}

// A graphNode represents a node in the object dependency graph.
// Each node p in n.pred represents an edge p->n, and each node
// s in n.succ represents an edge n->s; with a->b indicating that
// a depends on b.
struct GraphNode {
    obj: Dependency,
    pred: NodeSet,
    succ: NodeSet,
    index: integer,
    ndeps: integer,
}

// GraphNode.cost returns the cost of removing this node, which involves copying each
// predecessor to each successor (and vice-versa).
function (n: &GraphNode).cost() -> integer {
    return n.pred.length() * n.succ.length()
}

type NodeSet = {&GraphNode: boolean}

function (mutable s: &NodeSet).add(p: &GraphNode) {
    if *s == nil {
        *s = NodeSet::new()
    }
    (*s)[p] = true
}

// dependency_graph computes the object dependency graph from the given objMap,
// with any function nodes removed. The resulting graph contains only constants
// and variables.
function dependency_graph(obj_map: {Object: &DeclInfo}) -> [&GraphNode] {
    let mutable m = ({Dependency: &GraphNode})::new()
    for obj in obj_map.keys() {
        {
            let (obj, _) = try_as<Dependency>(obj)
            if obj != nil {
                m[obj] = &GraphNode { obj: obj }
            }
        }
    }
    for (obj, n) in m {
        for d in obj_map[obj].deps.keys() {
            {
                let (d, _) = try_as<Dependency>(d)
                if d != nil {
                    let mutable d = m[d]
                    n.succ.add(d)
                    d.pred.add(n)
                }
            }
        }
    }
    let mutable g: [&GraphNode] = nil
    let mutable func_g: [&GraphNode] = nil
    for n in m.values() {
        {
            let (_, ok) = try_as<&Func>(n.obj)
            if ok {
                func_g = func_g.appending(n)
            } else {
                g = g.appending(n)
            }
        }
    }
    slices::sort_func(func_g, function(mutable a: &GraphNode, mutable b: &GraphNode) -> integer {
        return cmp::compare(a.cost(), b.cost())
    })
    for n in func_g {
        for p in n.pred.keys() {
            if p != n {
                for s in n.succ.keys() {
                    if s != n {
                        p.succ.add(s)
                        s.pred.add(p)
                    }
                }
                p.succ.remove(n)
            }
        }
        for s in n.succ.keys() {
            s.pred.remove(n)
        }
    }
    for (i, n) in g {
        n.index = i
        n.ndeps = n.succ.length()
    }
    return g
}

// NodeQueue implements the container/heap interface;
// a nodeQueue may be used as a priority queue.
type NodeQueue = [&GraphNode]

export function (a: NodeQueue).len() -> integer {
    return a.length()
}

export function (mutable a: NodeQueue).swap(i: integer, j: integer) {
    let mutable x = a[i]
    let mutable y = a[j]
    (a[i], a[j]) = (y, x)
    (x.index, y.index) = (j, i)
}

export function (a: NodeQueue).less(i: integer, j: integer) -> boolean {
    let x = a[i]
    let y = a[j]
    let (_, x_const) = try_as<&Const>(x.obj)
    let (_, y_const) = try_as<&Const>(y.obj)
    if x_const != y_const {
        return x_const
    }
    return x.ndeps < y.ndeps or (x.ndeps == y.ndeps and x.obj.order() < y.obj.order())
}

export function (a: &NodeQueue).push(x: any) {
    panic("unreachable")
}

export function (mutable a: &NodeQueue).pop() -> any {
    let n = (*a).length()
    let mutable x = (*a)[n - 1]
    x.index = -1
    *a = (*a)[..<n - 1]
    return x
}
