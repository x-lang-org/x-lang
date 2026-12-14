// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/escape.go
module escape

import fmt
import go.constant
import go.token
import internal.goexperiment
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// A batch holds escape analysis state that's shared across an entire
// batch of functions being analyzed at once.
struct Batch {
    all_locs: [&Location],
    closures: [Closure],
    reassign_oracles: {&ir::Func: &ir::ReassignOracle},
    heap_loc: Location,
    mutator_loc: Location,
    callee_loc: Location,
    blank_loc: Location,
}

// A closure holds a closure expression and its spill hole (i.e.,
// where the hole representing storing into its closure record).
struct Closure {
    k: Hole,
    clo: &ir::ClosureExpr,
}

// An escape holds state specific to a single function being analyzed
// within a batch.
struct Escape {
    batch: &Batch,
    curfn: &ir::Func,
    labels: {&types::Sym: LabelState},
    loop_depth: integer,
}

function (self_recv: Escape).callee_hole() -> Hole {
    return self_recv.batch.callee_hole()
}

function (self_recv: Escape).discard_hole() -> Hole {
    return self_recv.batch.discard_hole()
}

function (self_recv: Escape).explain_flow(pos: string, dst: &Location, srcloc: &Location, derefs: integer, notes: &Note, explanation: [&logopt::LoggedOpt]) -> [&logopt::LoggedOpt] {
    return self_recv.batch.explain_flow(pos, dst, srcloc, derefs, notes, explanation)
}

function (self_recv: Escape).explain_loc(l: &Location) -> string {
    return self_recv.batch.explain_loc(l)
}

function (self_recv: Escape).explain_path(root: &Location, src: &Location) -> [&logopt::LoggedOpt] {
    return self_recv.batch.explain_path(root, src)
}

function (self_recv: Escape).finish(fns: [&ir::Func]) {
    self_recv.batch.finish(fns)
}

function (self_recv: Escape).flow(k: Hole, src: &Location) {
    self_recv.batch.flow(k, src)
}

function (self_recv: Escape).flow_closure(k: Hole, clo: &ir::ClosureExpr) {
    self_recv.batch.flow_closure(k, clo)
}

function (self_recv: Escape).heap_hole() -> Hole {
    return self_recv.batch.heap_hole()
}

function (self_recv: Escape).in_mutual_batch(fn: &ir::Name) -> boolean {
    return self_recv.batch.in_mutual_batch(fn)
}

function (self_recv: Escape).init_func(fn: &ir::Func) {
    self_recv.batch.init_func(fn)
}

function (self_recv: Escape).mutator_hole() -> Hole {
    return self_recv.batch.mutator_hole()
}

function (self_recv: Escape).old_loc(n: &ir::Name) -> &Location {
    return self_recv.batch.old_loc(n)
}

function (self_recv: Escape).outlives(l: &Location, other: &Location) -> boolean {
    return self_recv.batch.outlives(l, other)
}

function (self_recv: Escape).param_tag(fn: &ir::Func, narg: integer, f: &types::Field) -> string {
    return self_recv.batch.param_tag(fn, narg, f)
}

function (self_recv: Escape).reassign_oracle(fn: &ir::Func) -> &ir::ReassignOracle {
    return self_recv.batch.reassign_oracle(fn)
}

function (self_recv: Escape).report_leaks(pos: src::XPos, name: string, esc: Leaks, sig: &types::Type) {
    self_recv.batch.report_leaks(pos, name, esc, sig)
}

function (self_recv: Escape).rewrite_with_literals(n: ir::Node, fn: &ir::Func) {
    self_recv.batch.rewrite_with_literals(n, fn)
}

function (self_recv: Escape).walk_all() {
    self_recv.batch.walk_all()
}

function (self_recv: Escape).walk_func(fn: &ir::Func) {
    self_recv.batch.walk_func(fn)
}

function (self_recv: Escape).walk_one(root: &Location, walkgen: uint32, enqueue: (&Location) -> unit) {
    self_recv.batch.walk_one(root, walkgen, enqueue)
}

function (self_recv: Escape).with(fn: &ir::Func) -> &Escape {
    return self_recv.batch.with(fn)
}

export function funcs(all: [&ir::Func]) {
    let reassign_oracles = ({&ir::Func: &ir::ReassignOracle})::new()
    ir::visit_funcs_bottom_up(all, function(list: [&ir::Func], recursive: boolean) {
        batch(list, reassign_oracles)
    })
}

// batch performs escape analysis on a minimal batch of
// functions.
export function batch(fns: [&ir::Func], reassign_oracles: {&ir::Func: &ir::ReassignOracle}) {
    let mutable b = Batch {}
    b.heap_loc.attrs = ATTR_ESCAPES | ATTR_PERSISTS | ATTR_MUTATES | ATTR_CALLS
    b.mutator_loc.attrs = ATTR_MUTATES
    b.callee_loc.attrs = ATTR_CALLS
    b.reassign_oracles = reassign_oracles
    for fn in fns {
        if base::flag.w > 1 {
            let s = fmt::sprintf("\nbefore escape %v", fn)
            ir::dump(s, fn)
        }
        b.init_func(fn)
    }
    for fn in fns {
        if not fn.is_closure() {
            b.walk_func(fn)
        }
    }
    for closure in b.closures {
        b.flow_closure(closure.k, closure.clo)
    }
    b.closures = nil
    for loc in b.all_locs {
        b.rewrite_with_literals(loc.n, loc.curfn)
        {
            let why = heap_alloc_reason(loc.n)
            if why != "" {
                b.flow(b.heap_hole().addr(loc.n, why), loc)
            }
        }
    }
    b.walk_all()
    b.finish(fns)
}

function (b: &Batch).with(fn: &ir::Func) -> &Escape {
    return &Escape { batch: b, curfn: fn, loop_depth: 1 }
}

function (mutable b: &Batch).init_func(mutable fn: &ir::Func) {
    let mutable e = b.with(fn)
    if fn.mini_node.esc() != ESC_FUNC_UNKNOWN {
        base::fatalf("unexpected node: %v", fn)
    }
    fn.mini_node.set_esc(ESC_FUNC_PLANNED)
    if base::flag.lower_m > 3 {
        ir::dump("escAnalyze", fn)
    }
    for n in fn.dcl {
        e.new_loc(n, true)
    }
    if fn.o_closure == nil {
        for n in fn.closure_vars {
            e.new_loc(n.canonical(), true)
        }
    }
    for (i, f) in fn.type().results() {
        e.batch.old_loc(assert_as<&ir::Name>(f.nname)).result_index = 1 + i
    }
}

function (mutable b: &Batch).walk_func(mutable fn: &ir::Func) {
    let mutable e = b.with(fn)
    fn.mini_node.set_esc(ESC_FUNC_STARTED)
    ir::visit(fn, function(n: ir::Node) {
        when n.op() is {
            ir::OLABEL => {
                let mutable n = assert_as<&ir::LabelStmt>(n)
                if n.label.is_blank() {
                    break
                }
                if e.labels == nil {
                    e.labels = ({&types::Sym: LabelState})::new()
                }
                e.labels[n.label] = NONLOOPING
            }
            ir::OGOTO => {
                let n = assert_as<&ir::BranchStmt>(n)
                if e.labels[n.label] == NONLOOPING {
                    e.labels[n.label] = LOOPING
                }
            }
        }
    })
    e.block(fn.body)
    if e.labels.length() != 0 {
        base::fatalf_at(fn.mini_node.pos(), "leftover labels after walkFunc")
    }
}

function (mutable b: &Batch).flow_closure(k: Hole, clo: &ir::ClosureExpr) {
    for cv in clo.func.closure_vars {
        let mutable n = cv.canonical()
        let loc = b.old_loc(cv)
        if not loc.captured {
            base::fatalf_at(cv.mini_expr.mini_node.pos(), "closure variable never captured: %v", cv)
        }
        n.set_byval(not loc.addrtaken and not loc.reassigned and n.mini_expr.type().size() <= 128)
        if not n.byval() {
            n.set_addrtaken(true)
            if n.sym().name == typecheck::LOCAL_DICT_NAME {
                base::fatalf_at(n.mini_expr.mini_node.pos(), "dictionary variable not captured by value")
            }
        }
        if base::flag.lower_m > 1 {
            let mutable how = "ref"
            if n.byval() {
                how = "value"
            }
            base::warnf_at(n.mini_expr.mini_node.pos(), "%v capturing by %s: %v (addr=%v assign=%v width=%d)", n.curfn, how, n, loc.addrtaken, loc.reassigned, n.mini_expr.type().size())
        }
        let mutable k = k
        if not cv.byval() {
            k = k.addr(cv, "reference")
        }
        b.flow(k.note(cv, "captured by a closure"), loc)
    }
}

function (mutable b: &Batch).finish(fns: [&ir::Func]) {
    for fn in fns {
        fn.mini_node.set_esc(ESC_FUNC_TAGGED)
        for (i, param) in fn.type().recv_params() {
            param.note = b.param_tag(fn, 1 + i, param)
        }
    }
    for loc in b.all_locs {
        let n = loc.n
        if n == nil {
            continue
        }
        if n.op() == ir::ONAME {
            let mutable n = assert_as<&ir::Name>(n)
            n.opt = nil
        }
        let go_defer_wrapper = n.op() == ir::OCLOSURE and (assert_as<&ir::ClosureExpr>(n)).func.wrapper()
        if loc.has_attr(ATTR_ESCAPES) {
            if n.op() == ir::ONAME {
                if base::flag.compiling_runtime {
                    base::errorf_at(n.pos(), 0, "%v escapes to heap, not allowed in runtime", n)
                }
                if base::flag.lower_m != 0 {
                    base::warnf_at(n.pos(), "moved to heap: %v", n)
                }
            } else {
                if base::flag.lower_m != 0 and not go_defer_wrapper {
                    if n.op() == ir::OAPPEND {
                        base::warnf_at(n.pos(), "append escapes to heap")
                    } else {
                        base::warnf_at(n.pos(), "%v escapes to heap", n)
                    }
                }
                if logopt::enabled() {
                    let e_curfn: &ir::Func = nil
                    logopt::log_opt(n.pos(), "escape", "escape", ir::func_name(e_curfn))
                }
            }
            n.set_esc(ir::ESC_HEAP)
        } else {
            if base::flag.lower_m != 0 and n.op() != ir::ONAME and not go_defer_wrapper {
                if n.op() == ir::OAPPEND {
                    base::warnf_at(n.pos(), "append does not escape")
                } else {
                    base::warnf_at(n.pos(), "%v does not escape", n)
                }
            }
            n.set_esc(ir::ESC_NONE)
            if not loc.has_attr(ATTR_PERSISTS) {
                when n.op() is {
                    ir::OCLOSURE => {
                        let mutable n = assert_as<&ir::ClosureExpr>(n)
                        n.mini_expr.set_transient(true)
                    }
                    ir::OMETHVALUE => {
                        let mutable n = assert_as<&ir::SelectorExpr>(n)
                        n.mini_expr.set_transient(true)
                    }
                    ir::OSLICELIT => {
                        let mutable n = assert_as<&ir::CompLitExpr>(n)
                        n.mini_expr.set_transient(true)
                    }
                }
            }
        }
        if base::debug.zero_copy != 0 {
            {
                let (mutable n, ok) = try_as<&ir::ConvExpr>(n)
                if ok and n.mini_expr.mini_node.op() == ir::OSTR2_BYTES and not loc.has_attr(ATTR_MUTATES) {
                    if base::flag.lower_m >= 1 {
                        base::warnf_at(n.mini_expr.mini_node.pos(), "zero-copy string->[]byte conversion")
                    }
                    n.set_op(ir::OSTR2_BYTESTMP)
                }
            }
        }
    }
    if goexperiment::RUNTIME_FREEGC {
        for fn in fns {
            let mutable a = AliasAnalysis {}
            a.analyze(fn)
        }
    }
    for fn in fns {
        if ir::match_ast_dump(fn, "escape") {
            ir::ast_dump(fn, "escape, " + ir::func_name(fn))
        }
    }
}

// Batch.in_mutual_batch reports whether function fn is in the batch of
// mutually recursive functions being analyzed. When this is true,
// fn has not yet been analyzed, so its parameters and results
// should be incorporated directly into the flow graph instead of
// relying on its escape analysis tagging.
function (b: &Batch).in_mutual_batch(mutable fn: &ir::Name) -> boolean {
    if fn.defn != nil and fn.defn.esc() < ESC_FUNC_TAGGED {
        if fn.defn.esc() == ESC_FUNC_UNKNOWN {
            base::fatalf_at(fn.mini_expr.mini_node.pos(), "graph inconsistency: %v", fn)
        }
        return true
    }
    return false
}

const ESC_FUNC_UNKNOWN = 0

const ESC_FUNC_PLANNED = 1

const ESC_FUNC_STARTED = 2

const ESC_FUNC_TAGGED = 3

// Mark labels that have no backjumps to them as not increasing e.loopdepth.
type LabelState = integer

const LOOPING: LabelState = 1

const NONLOOPING: LabelState = 2

function (mutable b: &Batch).param_tag(mutable fn: &ir::Func, narg: integer, mutable f: &types::Field) -> string {
    let name = function() -> string {
        if f.nname != nil {
            return f.nname.sym().name
        }
        return fmt::sprintf("arg#%d", narg)
    }
    let diagnose = base::flag.lower_m != 0 and not (fn.wrapper() or fn.dupok())
    if fn.body.length() == 0 {
        fn.pragma |= ir::UINTPTR_KEEP_ALIVE
        if f.type.is_uintptr() {
            if diagnose {
                base::warnf_at(f.pos, "assuming %v is unsafe uintptr", name())
            }
            return ""
        }
        if not f.type.has_pointers() {
            return ""
        }
        let mutable esc: Leaks = Leaks::zero()
        if fn.pragma & ir::NOESCAPE != 0 {
            if diagnose and f.sym != nil {
                base::warnf_at(f.pos, "%v does not escape", name())
            }
            esc.add_mutator(0)
            esc.add_callee(0)
        } else {
            if diagnose and f.sym != nil {
                base::warnf_at(f.pos, "leaking param: %v", name())
            }
            esc.add_heap(0)
        }
        return esc.encode()
    }
    if fn.pragma & ir::UINTPTR_ESCAPES != 0 {
        if f.type.is_uintptr() {
            if diagnose {
                base::warnf_at(f.pos, "marking %v as escaping uintptr", name())
            }
            return ""
        }
        if f.is_ddd() and f.type.elem().is_uintptr() {
            if diagnose {
                base::warnf_at(f.pos, "marking %v as escaping ...uintptr", name())
            }
            return ""
        }
    }
    if not f.type.has_pointers() {
        return ""
    }
    if f.sym == nil or f.sym.is_blank() {
        let esc: Leaks = Leaks::zero()
        return esc.encode()
    }
    let n = assert_as<&ir::Name>(f.nname)
    let mutable loc = b.old_loc(n)
    let mutable esc = loc.param_esc
    esc.optimize()
    if diagnose and not loc.has_attr(ATTR_ESCAPES) {
        b.report_leaks(f.pos, name(), esc, fn.type())
    }
    return esc.encode()
}

function (b: &Batch).report_leaks(pos: src::XPos, name: string, esc: Leaks, mutable sig: &types::Type) {
    let mutable warned = false
    {
        let x = esc.heap()
        if x >= 0 {
            if x == 0 {
                base::warnf_at(pos, "leaking param: %v", name)
            } else {
                base::warnf_at(pos, "leaking param content: %v", name)
            }
            warned = true
        }
    }
    {
        let mutable i = 0
        while i < NUM_ESC_RESULTS {
            {
                let x = esc.result(i)
                if x >= 0 {
                    let res = sig.result(i).nname.sym().name
                    base::warnf_at(pos, "leaking param: %v to result %v level=%d", name, res, x)
                    warned = true
                }
            }
            i += 1
        }
    }
    if base::debug.escape_mutations_calls <= 0 {
        if not warned {
            base::warnf_at(pos, "%v does not escape", name)
        }
        return
    }
    {
        let x = esc.mutator()
        if x >= 0 {
            base::warnf_at(pos, "mutates param: %v derefs=%v", name, x)
            warned = true
        }
    }
    {
        let x = esc.callee()
        if x >= 0 {
            base::warnf_at(pos, "calls param: %v derefs=%v", name, x)
            warned = true
        }
    }
    if not warned {
        base::warnf_at(pos, "%v does not escape, mutate, or call", name)
    }
}

// Batch.rewrite_with_literals attempts to replace certain non-constant expressions
// within n with a literal if possible.
function (mutable b: &Batch).rewrite_with_literals(n: ir::Node, fn: &ir::Func) {
    if n == nil or fn == nil {
        return
    }
    let assign_temp = function(pos: src::XPos, n: ir::Node, mutable init: &ir::Nodes) {
        let tmp = typecheck::temp_at(pos, fn, n.type())
        init.append(typecheck::stmt(ir::new_decl(pos, ir::ODCL, tmp)))
        init.append(typecheck::stmt(ir::new_assign_stmt(pos, tmp, n)))
    }
    when n.op() is {
        ir::OMAKESLICE => {
            let mutable n = assert_as<&ir::MakeExpr>(n)
            let mutable r = &n.cap
            if n.cap == nil {
                r = &n.len
            }
            if (*r).op() != ir::OLITERAL {
                let mutable ro = b.reassign_oracle(fn)
                if ro == nil {
                    base::fatalf("no ReassignOracle for function %v with closure parent %v", fn, fn.closure_parent)
                }
                let s = ro.static_value(*r)
                when s.op() is {
                    ir::OLITERAL => {
                        let (mutable lit, ok) = try_as<&ir::BasicLit>(s)
                        if not ok or lit.val().kind() != constant::INT {
                            base::fatalf("unexpected BasicLit Kind")
                        }
                        if constant::compare(lit.val(), token::GEQ, constant::make_int64(0)) {
                            if not base::literal_alloc_hash.match_pos(n.mini_expr.mini_node.pos(), nil) {
                                return
                            }
                            assign_temp(n.mini_expr.mini_node.pos(), *r, n.mini_expr.ptr_init())
                            *r = ir::new_basic_lit(n.mini_expr.mini_node.pos(), (*r).type(), lit.val())
                        }
                    }
                    ir::OLEN => {
                        let x = ro.static_value((assert_as<&ir::UnaryExpr>(s)).x)
                        if x.op() == ir::OSLICELIT {
                            let x = assert_as<&ir::CompLitExpr>(x)
                            assign_temp(n.mini_expr.mini_node.pos(), *r, n.mini_expr.ptr_init())
                            *r = ir::new_basic_lit(n.mini_expr.mini_node.pos(), types::types[types::TINT], constant::make_int64(x.len))
                        }
                    }
                }
            }
        }
        ir::OCONVIFACE => {
            let mutable conv = assert_as<&ir::ConvExpr>(n)
            if conv.x.op() != ir::OLITERAL and not conv.x.type().is_interface() {
                let mutable ro = b.reassign_oracle(fn)
                if ro == nil {
                    base::fatalf("no ReassignOracle for function %v with closure parent %v", fn, fn.closure_parent)
                }
                let v = ro.static_value(conv.x)
                if v != nil and v.op() == ir::OLITERAL and ir::valid_type_for_const(conv.x.type(), v.val()) {
                    if not base::literal_alloc_hash.match_pos(n.pos(), nil) {
                        return
                    }
                    if base::debug.escape_debug >= 3 {
                        base::warnf_at(n.pos(), "rewriting OCONVIFACE value from %v (%v) to %v (%v)", conv.x, conv.x.type(), v, v.type())
                    }
                    assign_temp(conv.mini_expr.mini_node.pos(), conv.x, conv.mini_expr.ptr_init())
                    let mutable v = assert_as<&ir::BasicLit>(v)
                    conv.x = ir::new_basic_lit(conv.mini_expr.mini_node.pos(), conv.x.type(), v.val())
                    typecheck::expr(conv)
                }
            }
        }
    }
}

// Batch.reassign_oracle returns an initialized *ir.ReassignOracle for fn.
// If fn is a closure, it returns the ReassignOracle for the ultimate parent.
// A new ReassignOracle is initialized lazily if needed, and the result
// is cached to reduce duplicative work of preparing a ReassignOracle.
function (mutable b: &Batch).reassign_oracle(fn: &ir::Func) -> &ir::ReassignOracle {
    {
        let (ro, ok) = b.reassign_oracles[fn]
        if ok {
            return ro
        }
    }
    let mutable f = fn
    while f.closure_parent != nil and not f.closure_parent.is_package_init() {
        f = f.closure_parent
    }
    if f != fn {
        let ro = b.reassign_oracles[f]
        if ro != nil {
            b.reassign_oracles[fn] = ro
            return ro
        }
    }
    let mutable ro = &ir::ReassignOracle {}
    ro.init(f)
    b.reassign_oracles[fn] = ro
    if f != fn {
        b.reassign_oracles[f] = ro
    }
    return ro
}
