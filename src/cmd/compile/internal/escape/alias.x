// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/alias.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.internal.src
import fmt
import maps
import path.filepath

struct AliasAnalysis {
    fn: &ir::Func,
    candidate_slices: {&ir::Name: CandidateSlice},
    no_alias_appends: [&ir::CallExpr],
    loops: [[CandidateAppend]],
    processed: {ir::Node: integer},
    double_check: boolean,
}

// CandidateSlice tracks information about a declared slice
// that might be unaliased.
struct CandidateSlice {
    loop_depth: integer,
}

// CandidateAppend tracks information about an OAPPEND that
// might be using an unaliased slice.
struct CandidateAppend {
    s: &ir::Name,
    call: &ir::CallExpr,
}

// aliasAnalysis looks for specific patterns of slice usage and proves
// that certain appends are operating on non-aliased slices.
// This allows us to emit calls to free the backing arrays for certain
// non-aliased slices at runtime when we know the memory is logically dead.
// The analysis is conservative, giving up on any operation we do not
// explicitly understand.
function (mutable aa: &AliasAnalysis).analyze(mutable fn: &ir::Func) {
    aa.fn = fn
    aa.candidate_slices = ({&ir::Name: CandidateSlice})::new()
    aa.double_check = base::debug.escape_alias_check > 0
    aa.processed = ({ir::Node: integer})::new()
    if base::debug.escape_alias >= 2 {
        aa.diag(fn.mini_node.pos(), fn, "====== starting func", "======")
    }
    ir::do_children(fn, aa.visit)
    for call in aa.no_alias_appends {
        if base::debug.escape_alias >= 1 {
            base::warnf_at(call.mini_expr.mini_node.pos(), "alias analysis: append using non-aliased slice: %v in func %v", call, fn)
        }
        if base::debug.free_append > 0 {
            call.append_no_alias = true
        }
    }
    if aa.double_check {
        double_check_processed(fn, aa.processed)
    }
}

function (mutable aa: &AliasAnalysis).visit(n: ir::Node) -> boolean {
    if n == nil {
        return false
    }
    if base::debug.escape_alias >= 3 {
        fmt::printf("%-25s alias analysis: visiting node: %12s  %-18T  %v\n", fmt_pos_short(n.pos()) + ":", n.op().string(), n, n)
    }
    aa.count_processed(n)
    when n.op() is {
        ir::ODCL => {
            let mutable decl = assert_as<&ir::Decl>(n)
            if decl.x != nil and decl.x.mini_expr.type().is_slice() and decl.x.class == ir::PAUTO {
                let s = decl.x
                {
                    let (_, ok) = aa.candidate_slices[s]
                    if ok {
                        base::fatalf_at(n.pos(), "candidate slice already tracked as candidate: %v", s)
                    }
                }
                if base::debug.escape_alias >= 2 {
                    aa.diag(n.pos(), s, "adding candidate slice", "(loop depth: %d)", aa.loops.length())
                }
                aa.candidate_slices[s] = CandidateSlice { loop_depth: aa.loops.length() }
            }
            aa.count_processed(decl.x)
            return false
        }
        ir::ONAME => {
            if n.type().is_slice() {
                let name = assert_as<&ir::Name>(n)
                let (_, ok) = aa.candidate_slices[name]
                if ok {
                    aa.candidate_slices.remove(name)
                    if base::debug.escape_alias >= 2 {
                        aa.diag(n.pos(), name, "removing candidate slice", "")
                    }
                }
            }
            return false
        }
        ir::OAS2 => {
            let n = assert_as<&ir::AssignListStmt>(n)
            aa.analyze_assign(n, n.lhs, n.rhs)
            return false
        }
        ir::OAS => {
            let assign = assert_as<&ir::AssignStmt>(n)
            aa.analyze_assign(n, [assign.x], [assign.y])
            return false
        }
        ir::OFOR | ir::ORANGE => {
            aa.visit_list(n.init())
            if n.op() == ir::ORANGE {
                aa.visit((assert_as<&ir::RangeStmt>(n)).x)
            }
            aa.loops = aa.loops.appending(nil)
            when n.op() is {
                ir::OFOR => {
                    let forstmt = assert_as<&ir::ForStmt>(n)
                    aa.visit(forstmt.cond)
                    aa.visit_list(forstmt.body)
                    aa.visit(forstmt.post)
                }
                ir::ORANGE => {
                    let rangestmt = assert_as<&ir::RangeStmt>(n)
                    aa.visit(rangestmt.key)
                    aa.visit(rangestmt.value)
                    aa.visit_list(rangestmt.body)
                }
                _ => {
                    base::fatalf("loop not OFOR or ORANGE: %v", n)
                }
            }
            let mutable candidate_appends: [CandidateAppend] = nil
            (candidate_appends, aa.loops) = (aa.loops[aa.loops.length() - 1], aa.loops[..<aa.loops.length() - 1])
            for a in candidate_appends {
                {
                    let (cs, ok) = aa.candidate_slices[a.s]
                    if ok {
                        if cs.loop_depth == aa.loops.length() {
                            if base::debug.escape_alias >= 2 {
                                aa.diag(n.pos(), a.s, "proved non-aliased append", "(completed loop, decl at depth: %d)", cs.loop_depth)
                            }
                            aa.no_alias_appends = aa.no_alias_appends.appending(a.call)
                        } else if cs.loop_depth < aa.loops.length() {
                            if base::debug.escape_alias >= 2 {
                                aa.diag(n.pos(), a.s, "cannot prove non-aliased append", "(completed loop, decl at depth: %d)", cs.loop_depth)
                            }
                        } else {
                            panic("impossible: candidate slice loopDepth > current loop depth")
                        }
                    }
                }
            }
            return false
        }
        ir::OLEN | ir::OCAP => {
            let mutable n = assert_as<&ir::UnaryExpr>(n)
            if n.x.op() == ir::ONAME {
                aa.visit_list(n.mini_expr.init())
                aa.count_processed(n.x)
            } else {
                ir::do_children(n, aa.visit)
            }
            return false
        }
        ir::OCLOSURE => {
            let closure = assert_as<&ir::ClosureExpr>(n)
            if base::debug.escape_alias >= 2 {
                aa.diag(n.pos(), closure.func, "clearing all in-progress slices due to OCLOSURE", "(was %d in-progress slices)", aa.candidate_slices.length())
            }
            aa.candidate_slices.clear()
            return ir::do_children(n, aa.visit)
        }
        ir::OLABEL | ir::OGOTO => {
            if base::debug.escape_alias >= 2 {
                aa.diag(n.pos(), n, "clearing all in-progress slices due to label or goto", "(was %d in-progress slices)", aa.candidate_slices.length())
            }
            aa.candidate_slices.clear()
            return false
        }
        _ => {
            return ir::do_children(n, aa.visit)
        }
    }
}

function (mutable aa: &AliasAnalysis).visit_list(nodes: [ir::Node]) {
    for n in nodes {
        aa.visit(n)
    }
}

// AliasAnalysis.analyze_assign evaluates the assignment dsts... = srcs...
// assign is an *ir.AssignStmt or *ir.AssignListStmt.
function (mutable aa: &AliasAnalysis).analyze_assign(assign: ir::Node, dsts: [ir::Node], srcs: [ir::Node]) {
    aa.visit_list(assign.init())
    for i in 0..<dsts.length() {
        let dst = dsts[i]
        let src = srcs[i]
        if dst.op() != ir::ONAME or not dst.type().is_slice() {
            aa.visit(dst)
            aa.visit(src)
            continue
        }
        if src == nil {
            aa.count_processed(dst)
            continue
        }
        if base::debug.escape_alias >= 4 {
            let mutable srcfn = ""
            if src.op() == ir::ONAME {
                srcfn = fmt::sprintf("%v.", src.name().curfn)
            }
            aa.diag(assign.pos(), assign, "visiting slice assignment", "%v.%v = %s%v (%s %T = %s %T)", dst.name().curfn, dst, srcfn, src, dst.op().string(), dst, src.op().string(), src)
        }
        when src.op() is {
            ir::OMAKESLICE | ir::OSLICELIT => {
                let name = assert_as<&ir::Name>(dst)
                if name.class == ir::PAUTO {
                    if base::debug.escape_alias > 1 {
                        aa.diag(assign.pos(), assign, "assignment from make or slice literal", "")
                    }
                    aa.visit(src)
                    aa.count_processed(name)
                    continue
                }
            }
            ir::OAPPEND => {
                let s = assert_as<&ir::Name>(dst)
                let call = assert_as<&ir::CallExpr>(src)
                if call.args[0] == s {
                    aa.visit_list(call.args[1..])
                    aa.count_processed(s, call, s)
                    let (cs, ok) = aa.candidate_slices[s]
                    if ok {
                        if cs.loop_depth == aa.loops.length() {
                            if base::debug.escape_alias >= 2 {
                                aa.diag(assign.pos(), assign, "proved non-aliased append", "(loop depth: %d, equals decl depth)", aa.loops.length())
                            }
                            aa.no_alias_appends = aa.no_alias_appends.appending(call)
                        } else if cs.loop_depth < aa.loops.length() {
                            aa.loops[cs.loop_depth] = aa.loops[cs.loop_depth].appending(CandidateAppend { s: s, call: call })
                        } else {
                            panic("impossible: candidate slice loopDepth > current loop depth")
                        }
                    }
                    continue
                }
            }
        }
        aa.visit(dst)
        aa.visit(src)
    }
}

function (mutable aa: &AliasAnalysis).count_processed(nodes: [ir::Node]...) {
    if aa.double_check {
        for n in nodes {
            aa.processed[n] += 1
        }
    }
}

function (aa: &AliasAnalysis).diag(pos: src::XPos, n: ir::Node, what: string, format: string, args: [any]...) {
    fmt::printf("%-25s alias analysis: %-30s  %-20s  %s\n", fmt_pos_short(pos) + ":", what + ":", fmt::sprintf("%v", n), fmt::sprintf(format, args...))
}

// double_check_processed does a sanity check for missed nodes in our visit.
function double_check_processed(mutable fn: &ir::Func, processed: {ir::Node: integer}) {
    let mutable observed = ({ir::Node: integer})::new()
    let mutable walk: (ir::Node) -> boolean = nil
    walk = function(n: ir::Node) -> boolean {
        observed[n] += 1
        return ir::do_children(n, walk)
    }
    ir::do_children(fn, walk)
    if not maps::equal(processed, observed) {
        for (n, observed_count) in observed {
            let (processed_count, ok) = processed[n]
            if processed_count != observed_count or not ok {
                base::warnf_at(n.pos(), "alias analysis: mismatch for %T: %v: processed %d times, observed %d times", n, n, processed_count, observed_count)
            }
        }
        base::fatalf_at(fn.mini_node.pos(), "alias analysis: mismatch in visited nodes")
    }
}

function fmt_pos_short(xpos: src::XPos) -> string {
    let pos = base::ctxt.pos_table.pos(xpos)
    let short_line = filepath::base(pos.abs_filename()) + ":" + pos.line_number()
    return short_line
}
