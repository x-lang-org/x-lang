// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/assign.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir

// Escape.addr evaluates an addressable expression n and returns a hole
// that represents storing into the represented location.
function (mutable e: &Escape).addr(n: ir::Node) -> Hole {
    if n == nil or ir::is_blank(n) {
        return e.batch.discard_hole()
    }
    let mutable k = e.batch.heap_hole()
    when n.op() is {
        ir::ONAME => {
            let n = assert_as<&ir::Name>(n)
            if n.class == ir::PEXTERN {
                break
            }
            k = e.batch.old_loc(n).as_hole()
        }
        ir::OLINKSYMOFFSET => {
            break
        }
        ir::ODOT => {
            let n = assert_as<&ir::SelectorExpr>(n)
            k = e.addr(n.x)
        }
        ir::OINDEX => {
            let n = assert_as<&ir::IndexExpr>(n)
            e.discard(n.index)
            if n.x.type().is_array() {
                k = e.addr(n.x)
            } else {
                e.mutate(n.x)
            }
        }
        ir::ODEREF => {
            let n = assert_as<&ir::StarExpr>(n)
            e.mutate(n.x)
        }
        ir::ODOTPTR => {
            let n = assert_as<&ir::SelectorExpr>(n)
            e.mutate(n.x)
        }
        ir::OINDEXMAP => {
            let n = assert_as<&ir::IndexExpr>(n)
            e.discard(n.x)
            e.assign_heap(n.index, "key of map put", n)
        }
        _ => {
            base::fatalf("unexpected addr: %v", n)
        }
    }
    return k
}

function (mutable e: &Escape).mutate(n: ir::Node) {
    e.expr(e.batch.mutator_hole(), n)
}

function (mutable e: &Escape).addrs(l: ir::Nodes) -> [Hole] {
    let mutable ks: [Hole] = nil
    for n in l {
        ks = ks.appending(e.addr(n))
    }
    return ks
}

function (mutable e: &Escape).assign_heap(src: ir::Node, why: string, where: ir::Node) {
    e.expr(e.batch.heap_hole().note(where, why), src)
}

// Escape.assign_list evaluates the assignment dsts... = srcs....
function (mutable e: &Escape).assign_list(dsts: [ir::Node], srcs: [ir::Node], why: string, where: ir::Node) {
    let ks = e.addrs(dsts)
    for (i, k) in ks {
        let mutable src: ir::Node = nil
        if i < srcs.length() {
            src = srcs[i]
        }
        {
            let dst = dsts[i]
            if dst != nil {
                if dst.op() == ir::ODOTPTR and ir::is_reflect_header_data_field(dst) {
                    e.unsafe_value(e.batch.heap_hole().note(where, why), src)
                    continue
                }
                if src != nil and is_self_assign(dst, src) {
                    if base::flag.lower_m != 0 {
                        base::warnf_at(where.pos(), "%v ignoring self-assignment in %v", e.curfn, where)
                    }
                    k = e.batch.discard_hole()
                }
            }
        }
        e.expr(k.note(where, why), src)
    }
    e.reassigned(ks, where)
}

// Escape.reassigned marks the locations associated with the given holes as
// reassigned, unless the location represents a variable declared and
// assigned exactly once by where.
function (e: &Escape).reassigned(ks: [Hole], where: ir::Node) {
    {
        let (mutable as, ok) = try_as<&ir::AssignStmt>(where)
        if ok and as.mini_stmt.mini_node.op() == ir::OAS and as.y == nil {
            {
                let (mutable dst, ok) = try_as<&ir::Name>(as.x)
                if ok and dst.mini_expr.mini_node.op() == ir::ONAME and dst.defn == nil {
                    return
                }
            }
        }
    }
    for k in ks {
        let mutable loc = k.dst
        {
            let (n, ok) = try_as<&ir::Name>(loc.n)
            if ok and n.defn == where and where.op() != ir::ORANGE {
                continue
            }
        }
        loc.reassigned = true
    }
}
