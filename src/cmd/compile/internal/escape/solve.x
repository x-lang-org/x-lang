// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/solve.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.internal.src
import fmt as fmt_pkg
import math.bits
import strings

// Batch.walk_all computes the minimal dereferences between all pairs of
// locations.
function (mutable b: &Batch).walk_all() {
    let mutable todo = new_queue(b.all_locs.length() + 3)
    let enqueue = function(mutable loc: &Location) {
        if not loc.queued_walk_all {
            loc.queued_walk_all = true
            if loc.has_attr(ATTR_ESCAPES) {
                todo.push_front(loc)
            } else {
                todo.push_back(loc)
            }
        }
    }
    for loc in b.all_locs {
        todo.push_front(loc)
        loc.queued_walk_all = true
    }
    todo.push_front(&b.mutator_loc)
    todo.push_front(&b.callee_loc)
    todo.push_front(&b.heap_loc)
    b.mutator_loc.queued_walk_all = true
    b.callee_loc.queued_walk_all = true
    b.heap_loc.queued_walk_all = true
    let mutable walkgen: uint32 = 0
    while todo.len() > 0 {
        let mutable root = todo.pop_front()
        root.queued_walk_all = false
        walkgen += 1
        b.walk_one(root, walkgen, enqueue)
    }
}

// Batch.walk_one computes the minimal number of dereferences from root to
// all other locations.
function (mutable b: &Batch).walk_one(mutable root: &Location, walkgen: uint32, enqueue: (&Location) -> unit) {
    root.walkgen = walkgen
    root.derefs = 0
    root.dst = nil
    if root.has_attr(ATTR_CALLS) {
        {
            let (clo, ok) = try_as<&ir::ClosureExpr>(root.n)
            if ok {
                {
                    let mutable fn = clo.func
                    if b.in_mutual_batch(fn.nname) and not fn.closure_results_lost() {
                        fn.set_closure_results_lost(true)
                        for result in fn.type().results() {
                            enqueue(b.old_loc(assert_as<&ir::Name>(result.nname)))
                        }
                    }
                }
            }
        }
    }
    let mutable todo = new_queue(1)
    todo.push_front(root)
    while todo.len() > 0 {
        let mutable l = todo.pop_front()
        l.queued_walk_one = 0
        let mutable derefs = l.derefs
        let mutable new_attrs: LocAttr = 0
        let address_of = derefs < 0
        if address_of {
            derefs = 0
            if b.outlives(root, l) {
                if not l.has_attr(ATTR_ESCAPES) and (logopt::enabled() or base::flag.lower_m >= 2) {
                    if base::flag.lower_m >= 2 {
                        fmt_pkg::printf("%s: %v escapes to heap in %v:\n", base::fmt_pos(l.n.pos()), l.n, ir::func_name(l.curfn))
                    }
                    let explanation = b.explain_path(root, l)
                    if logopt::enabled() {
                        let e_curfn: &ir::Func = nil
                        logopt::log_opt(l.n.pos(), "escape", "escape", ir::func_name(e_curfn), fmt_pkg::sprintf("%v escapes to heap", l.n), explanation)
                    }
                }
                new_attrs |= ATTR_ESCAPES | ATTR_PERSISTS | ATTR_MUTATES | ATTR_CALLS
            } else if root.has_attr(ATTR_PERSISTS) {
                new_attrs |= ATTR_PERSISTS
            }
        }
        if derefs == 0 {
            new_attrs |= root.attrs & (ATTR_MUTATES | ATTR_CALLS)
        }
        if l.param {
            if b.outlives(root, l) {
                if not l.has_attr(ATTR_ESCAPES) and (logopt::enabled() or base::flag.lower_m >= 2) {
                    if base::flag.lower_m >= 2 {
                        fmt_pkg::printf("%s: parameter %v leaks to %s for %v with derefs=%d:\n", base::fmt_pos(l.n.pos()), l.n, b.explain_loc(root), ir::func_name(l.curfn), derefs)
                    }
                    let explanation = b.explain_path(root, l)
                    if logopt::enabled() {
                        let e_curfn: &ir::Func = nil
                        logopt::log_opt(l.n.pos(), "leak", "escape", ir::func_name(e_curfn), fmt_pkg::sprintf("parameter %v leaks to %s with derefs=%d", l.n, b.explain_loc(root), derefs), explanation)
                    }
                }
                l.leak_to(root, derefs)
            }
            if root.has_attr(ATTR_MUTATES) {
                l.param_esc.add_mutator(derefs)
            }
            if root.has_attr(ATTR_CALLS) {
                l.param_esc.add_callee(derefs)
            }
        }
        if new_attrs & ~l.attrs != 0 {
            l.attrs |= new_attrs
            enqueue(l)
            if l.attrs & ATTR_ESCAPES != 0 {
                continue
            }
        }
        for (i, edge) in l.edges {
            if edge.src.has_attr(ATTR_ESCAPES) {
                continue
            }
            let d = derefs + edge.derefs
            if edge.src.walkgen != walkgen or edge.src.derefs > d {
                edge.src.walkgen = walkgen
                edge.src.derefs = d
                edge.src.dst = l
                edge.src.dst_edge_idx = i
                if edge.src.queued_walk_one != walkgen {
                    edge.src.queued_walk_one = walkgen
                    todo.push_back(edge.src)
                }
            }
        }
    }
}

// Batch.explain_path prints an explanation of how src flows to the walk root.
function (mutable b: &Batch).explain_path(root: &Location, mutable src: &Location) -> [&logopt::LoggedOpt] {
    let mutable visited = ({&Location: boolean})::new()
    let pos = base::fmt_pos(src.n.pos())
    let mutable explanation: [&logopt::LoggedOpt] = nil
    loop {
        if visited[src] {
            if base::flag.lower_m >= 2 {
                fmt_pkg::printf("%s:   warning: truncated explanation due to assignment cycle; see golang.org/issue/35518\n", pos)
            }
            break
        }
        visited[src] = true
        let mutable dst = src.dst
        let edge = &dst.edges[src.dst_edge_idx]
        if edge.src != src {
            base::fatalf("path inconsistency: %v != %v", edge.src, src)
        }
        explanation = b.explain_flow(pos, dst, src, edge.derefs, edge.notes, explanation)
        if dst == root {
            break
        }
        src = dst
    }
    return explanation
}

function (mutable b: &Batch).explain_flow(pos: string, dst: &Location, srcloc: &Location, derefs: integer, notes: &Note, mutable explanation: [&logopt::LoggedOpt]) -> [&logopt::LoggedOpt] {
    let mutable ops = "&"
    if derefs >= 0 {
        ops = strings::repeat("*", derefs)
    }
    let print = base::flag.lower_m >= 2
    let flow = fmt_pkg::sprintf("   flow: %s ← %s%v:", b.explain_loc(dst), ops, b.explain_loc(srcloc))
    if print {
        fmt_pkg::printf("%s:%s\n", pos, flow)
    }
    if logopt::enabled() {
        let mutable epos = src::XPos {}
        if notes != nil {
            epos = notes.where.pos()
        } else if srcloc != nil and srcloc.n != nil {
            epos = srcloc.n.pos()
        }
        let e_curfn: &ir::Func = nil
        explanation = explanation.appending(logopt::new_logged_opt(epos, epos, "escflow", "escape", ir::func_name(e_curfn), flow))
    }
    {
        let mutable note = notes
        while note != nil {
            if print {
                fmt_pkg::printf("%s:     from %v (%v) at %s\n", pos, note.where, note.why, base::fmt_pos(note.where.pos()))
            }
            if logopt::enabled() {
                let e_curfn: &ir::Func = nil
                let note_pos = note.where.pos()
                explanation = explanation.appending(logopt::new_logged_opt(note_pos, note_pos, "escflow", "escape", ir::func_name(e_curfn), fmt_pkg::sprintf("     from %v (%v)", note.where, note.why)))
            }
            note = note.next
        }
    }
    return explanation
}

function (mutable b: &Batch).explain_loc(l: &Location) -> string {
    if l == &b.heap_loc {
        return "{heap}"
    }
    if l.n == nil {
        return "{temp}"
    }
    if l.n.op() == ir::ONAME {
        return fmt_pkg::sprintf("%v", l.n)
    }
    return fmt_pkg::sprintf("{storage for %v}", l.n)
}

// Batch.outlives reports whether values stored in l may survive beyond
// other's lifetime if stack allocated.
function (mutable b: &Batch).outlives(mutable l: &Location, other: &Location) -> boolean {
    if l.has_attr(ATTR_ESCAPES) {
        return true
    }
    if l == &b.mutator_loc or l == &b.callee_loc {
        return false
    }
    if l.param_out {
        if ir::contains_closure(other.curfn, l.curfn) and not l.curfn.closure_results_lost() {
            return false
        }
        return true
    }
    if l.curfn == other.curfn and l.loop_depth < other.loop_depth {
        return true
    }
    if ir::contains_closure(l.curfn, other.curfn) {
        return true
    }
    return false
}

// Queue implements a queue of locations for use in WalkAll and WalkOne.
// It supports pushing to front & back, and popping from front.
// TODO(thepudds): does cmd/compile have a deque or similar somewhere?
struct Queue {
    locs: [&Location],
    head: integer,
    tail: integer,
    elems: integer,
}

function new_queue(mutable capacity: integer) -> &Queue {
    capacity = max(capacity, 2)
    capacity = 1 << bits::len64((capacity - 1) as uint64)
    return &Queue { locs: ([&Location])::with_length(capacity) }
}

// Queue.push_front adds an element to the front of the queue.
function (mutable q: &Queue).push_front(loc: &Location) {
    if q.elems == q.locs.length() {
        q.grow()
    }
    q.head = q.wrap(q.head - 1)
    q.locs[q.head] = loc
    q.elems += 1
}

// Queue.push_back adds an element to the back of the queue.
function (mutable q: &Queue).push_back(loc: &Location) {
    if q.elems == q.locs.length() {
        q.grow()
    }
    q.locs[q.tail] = loc
    q.tail = q.wrap(q.tail + 1)
    q.elems += 1
}

// Queue.pop_front removes the front of the queue.
function (mutable q: &Queue).pop_front() -> &Location {
    if q.elems == 0 {
        return nil
    }
    let loc = q.locs[q.head]
    q.head = q.wrap(q.head + 1)
    q.elems -= 1
    return loc
}

// Queue.grow doubles the capacity.
function (mutable q: &Queue).grow() {
    let mutable new_locs = ([&Location])::with_length(q.locs.length() * 2)
    for i in 0..<q.elems {
        new_locs[i] = q.locs[q.wrap(q.head + i)]
    }
    q.locs = new_locs
    q.head = 0
    q.tail = q.elems
}

function (q: &Queue).len() -> integer {
    return q.elems
}

function (q: &Queue).wrap(i: integer) -> integer {
    return i & (q.locs.length() - 1)
}
