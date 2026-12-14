// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/graph.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.types
import fmt

// A location represents an abstract location that stores a Go
// variable.
struct Location {
    n: ir::Node,
    curfn: &ir::Func,
    edges: [Edge],
    loop_depth: integer,
    result_index: integer,
    derefs: integer,
    walkgen: uint32,
    dst: &Location,
    dst_edge_idx: integer,
    queued_walk_all: boolean,
    queued_walk_one: uint32,
    attrs: LocAttr,
    param_esc: Leaks,
    captured: boolean,
    reassigned: boolean,
    addrtaken: boolean,
    param: boolean,
    param_out: boolean,
}

type LocAttr = uint8

// ATTR_ESCAPES indicates whether the represented variable's address
// escapes; that is, whether the variable must be heap allocated.
const ATTR_ESCAPES: LocAttr = 1

// ATTR_PERSISTS indicates whether the represented expression's
// address outlives the statement; that is, whether its storage
// cannot be immediately reused.
const ATTR_PERSISTS: LocAttr = 2

// ATTR_MUTATES indicates whether pointers that are reachable from
// this location may have their addressed memory mutated. This is
// used to detect string->[byte] conversions that can be safely
// optimized away.
const ATTR_MUTATES: LocAttr = 4

// ATTR_CALLS indicates whether closures that are reachable from this
// location may be called without tracking their results. This is
// used to better optimize indirect closure calls.
const ATTR_CALLS: LocAttr = 8

function (l: &Location).has_attr(attr: LocAttr) -> boolean {
    return l.attrs & attr != 0
}

// An edge represents an assignment edge between two Go variables.
struct Edge {
    src: &Location,
    derefs: integer,
    notes: &Note,
}

function (l: &Location).as_hole() -> Hole {
    return Hole { dst: l }
}

// leak records that parameter l leaks to sink.
function (mutable l: &Location).leak_to(mutable sink: &Location, derefs: integer) {
    if not sink.has_attr(ATTR_ESCAPES) and sink.is_name(ir::PPARAMOUT) and sink.curfn == l.curfn {
        let ri = sink.result_index - 1
        if ri < NUM_ESC_RESULTS {
            l.param_esc.add_result(ri, derefs)
            return
        }
    }
    l.param_esc.add_heap(derefs)
}

function (l: &Location).is_name(c: ir::Class) -> boolean {
    return l.n != nil and l.n.op() == ir::ONAME and (assert_as<&ir::Name>(l.n)).class == c
}

// A hole represents a context for evaluation of a Go
// expression. E.g., when evaluating p in "x = **p", we'd have a hole
// with dst==x and derefs==2.
struct Hole {
    dst: &Location,
    derefs: integer,
    notes: &Note,
    addrtaken: boolean,
}

struct Note {
    next: &Note,
    where: ir::Node,
    why: string,
}

function (mutable k: Hole).note(where: ir::Node, why: string) -> Hole {
    if where == nil or why == "" {
        base::fatalf("note: missing where/why")
    }
    if base::flag.lower_m >= 2 or logopt::enabled() {
        k.notes = &Note { next: k.notes, where: where, why: why }
    }
    return k
}

function (mutable k: Hole).shift(delta: integer) -> Hole {
    k.derefs += delta
    if k.derefs < -1 {
        base::fatalf("derefs underflow: %v", k.derefs)
    }
    k.addrtaken = delta < 0
    return k
}

function (k: Hole).deref(where: ir::Node, why: string) -> Hole {
    return k.shift(1).note(where, why)
}

function (k: Hole).addr(where: ir::Node, why: string) -> Hole {
    return k.shift(-1).note(where, why)
}

function (mutable k: Hole).dot_type(mutable t: &types::Type, where: ir::Node, why: string) -> Hole {
    if not t.is_interface() and not types::is_direct_iface(t) {
        k = k.shift(1)
    }
    return k.note(where, why)
}

function (mutable b: &Batch).flow(k: Hole, mutable src: &Location) {
    if k.addrtaken {
        src.addrtaken = true
    }
    let mutable dst = k.dst
    if dst == &b.blank_loc {
        return
    }
    if dst == src and k.derefs >= 0 {
        return
    }
    if dst.has_attr(ATTR_ESCAPES) and k.derefs < 0 {
        if base::flag.lower_m >= 2 or logopt::enabled() {
            let pos = base::fmt_pos(src.n.pos())
            if base::flag.lower_m >= 2 {
                fmt::printf("%s: %v escapes to heap in %v:\n", pos, src.n, ir::func_name(src.curfn))
            }
            let explanation = b.explain_flow(pos, dst, src, k.derefs, k.notes, [])
            if logopt::enabled() {
                let e_curfn: &ir::Func = nil
                logopt::log_opt(src.n.pos(), "escapes", "escape", ir::func_name(e_curfn), fmt::sprintf("%v escapes to heap", src.n), explanation)
            }
        }
        src.attrs |= ATTR_ESCAPES | ATTR_PERSISTS | ATTR_MUTATES | ATTR_CALLS
        return
    }
    dst.edges = dst.edges.appending(Edge { src: src, derefs: k.derefs, notes: k.notes })
}

function (mutable b: &Batch).heap_hole() -> Hole {
    return b.heap_loc.as_hole()
}

function (mutable b: &Batch).mutator_hole() -> Hole {
    return b.mutator_loc.as_hole()
}

function (mutable b: &Batch).callee_hole() -> Hole {
    return b.callee_loc.as_hole()
}

function (mutable b: &Batch).discard_hole() -> Hole {
    return b.blank_loc.as_hole()
}

function (b: &Batch).old_loc(mutable n: &ir::Name) -> &Location {
    if n.canonical().opt == nil {
        base::fatalf_at(n.mini_expr.mini_node.pos(), "%v has no location", n)
    }
    return assert_as<&Location>(n.canonical().opt)
}

function (mutable e: &Escape).new_loc(n: ir::Node, persists: boolean) -> &Location {
    if e.curfn == nil {
        base::fatalf("e.curfn isn't set")
    }
    if n != nil and n.type() != nil and n.type().not_in_heap() {
        base::errorf_at(n.pos(), 0, "%v is incomplete (or unallocatable); stack allocation disallowed", n.type())
    }
    if n != nil and n.op() == ir::ONAME {
        {
            let canon = (assert_as<&ir::Name>(n)).canonical()
            if n != canon {
                base::fatalf_at(n.pos(), "newLoc on non-canonical %v (canonical is %v)", n, canon)
            }
        }
    }
    let mutable loc = &Location { n: n, curfn: e.curfn, loop_depth: e.loop_depth }
    if loc.is_name(ir::PPARAM) {
        loc.param = true
    } else if loc.is_name(ir::PPARAMOUT) {
        loc.param_out = true
    }
    if persists {
        loc.attrs |= ATTR_PERSISTS
    }
    e.batch.all_locs = e.batch.all_locs.appending(loc)
    if n != nil {
        if n.op() == ir::ONAME {
            let mutable n = assert_as<&ir::Name>(n)
            if n.class == ir::PPARAM and n.curfn == nil {
            } else if n.curfn != e.curfn {
                base::fatalf_at(n.mini_expr.mini_node.pos(), "curfn mismatch: %v != %v for %v", n.curfn, e.curfn, n)
            }
            if n.opt != nil {
                base::fatalf_at(n.mini_expr.mini_node.pos(), "%v already has a location", n)
            }
            n.opt = loc
        }
    }
    return loc
}

// Escape.tee_hole returns a new hole that flows into each hole of ks,
// similar to the Unix tee(1) command.
function (mutable e: &Escape).tee_hole(ks: [Hole]...) -> Hole {
    if ks.length() == 0 {
        return e.batch.discard_hole()
    }
    if ks.length() == 1 {
        return ks[0]
    }
    let mutable loc = e.new_loc(nil, false)
    for k in ks {
        if k.derefs < 0 {
            base::fatalf("teeHole: negative derefs")
        }
        e.batch.flow(k, loc)
    }
    return loc.as_hole()
}

// Escape.later returns a new hole that flows into k, but some time later.
// Its main effect is to prevent immediate reuse of temporary
// variables introduced during Order.
function (mutable e: &Escape).later(k: Hole) -> Hole {
    let mutable loc = e.new_loc(nil, true)
    e.batch.flow(k, loc)
    return loc.as_hole()
}

// fmt is called from node printing to print information about escape analysis results.
export function fmt(n: ir::Node) -> string {
    let mutable text = ""
    when n.esc() is {
        ir::ESC_UNKNOWN => {
            break
        }
        ir::ESC_HEAP => {
            text = "esc(h)"
        }
        ir::ESC_NONE => {
            text = "esc(no)"
        }
        ir::ESC_NEVER => {
            text = "esc(N)"
        }
        _ => {
            text = fmt::sprintf("esc(%d)", n.esc())
        }
    }
    if n.op() == ir::ONAME {
        let n = assert_as<&ir::Name>(n)
        {
            let (loc, ok) = try_as<&Location>(n.opt)
            if ok and loc.loop_depth != 0 {
                if text != "" {
                    text += " "
                }
                text += fmt::sprintf("ld(%d)", loc.loop_depth)
            }
        }
    }
    return text
}
