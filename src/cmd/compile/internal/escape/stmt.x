// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/escape/stmt.go
module escape

import cmd.compile.internal.base
import cmd.compile.internal.ir
import fmt as fmt_pkg

// Escape.stmt evaluates a single Go statement.
function (mutable e: &Escape).stmt(n: ir::Node) {
    if n == nil {
        return
    }
    let lno = ir::set_pos(n)
    defer function() {
        base::pos = lno
    }()
    if base::flag.lower_m > 2 {
        fmt_pkg::printf("%v:[%d] %v stmt: %v\n", base::fmt_pos(base::pos), e.loop_depth, e.curfn, n)
    }
    e.stmts(n.init())
    when n.op() is {
        ir::OFALL | ir::OINLMARK => {
        }
        ir::OBREAK | ir::OCONTINUE | ir::OGOTO => {
        }
        ir::OBLOCK => {
            let n = assert_as<&ir::BlockStmt>(n)
            e.stmts(n.list)
        }
        ir::ODCL => {
            let n = assert_as<&ir::Decl>(n)
            if not ir::is_blank(n.x) {
                e.dcl(n.x)
            }
        }
        ir::OLABEL => {
            let mutable n = assert_as<&ir::LabelStmt>(n)
            if n.label.is_blank() {
                break
            }
            when e.labels[n.label] is {
                NONLOOPING => {
                    if base::flag.lower_m > 2 {
                        fmt_pkg::printf("%v:%v non-looping label\n", base::fmt_pos(base::pos), n)
                    }
                }
                LOOPING => {
                    if base::flag.lower_m > 2 {
                        fmt_pkg::printf("%v: %v looping label\n", base::fmt_pos(base::pos), n)
                    }
                    e.loop_depth += 1
                }
                _ => {
                    base::fatalf("label %v missing tag", n.label)
                }
            }
            e.labels.remove(n.label)
        }
        ir::OIF => {
            let n = assert_as<&ir::IfStmt>(n)
            e.discard(n.cond)
            e.block(n.body)
            e.block(n.else)
        }
        ir::OCHECKNIL => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.discard(n.x)
        }
        ir::OFOR => {
            let n = assert_as<&ir::ForStmt>(n)
            base::assert(not n.distinct_vars)
            e.loop_depth += 1
            e.discard(n.cond)
            e.stmt(n.post)
            e.block(n.body)
            e.loop_depth -= 1
        }
        ir::ORANGE => {
            let n = assert_as<&ir::RangeStmt>(n)
            base::assert(not n.distinct_vars)
            let mutable tmp = e.new_loc(nil, true)
            e.expr(tmp.as_hole(), n.x)
            e.loop_depth += 1
            let ks = e.addrs([n.key, n.value])
            if n.x.type().is_array() {
                e.batch.flow(ks[1].note(n, "range"), tmp)
            } else {
                e.batch.flow(ks[1].deref(n, "range-deref"), tmp)
            }
            e.reassigned(ks, n)
            e.block(n.body)
            e.loop_depth -= 1
        }
        ir::OSWITCH => {
            let n = assert_as<&ir::SwitchStmt>(n)
            {
                let (guard, ok) = try_as<&ir::TypeSwitchGuard>(n.tag)
                if ok {
                    let mutable ks: [Hole] = nil
                    if guard.tag != nil {
                        for cas in n.cases {
                            let mutable cv = cas.var
                            let k = e.dcl(cv)
                            if cv.type().has_pointers() {
                                ks = ks.appending(k.dot_type(cv.type(), cas, "switch case"))
                            }
                        }
                    }
                    e.expr(e.tee_hole(ks...), (assert_as<&ir::TypeSwitchGuard>(n.tag)).x)
                } else {
                    e.discard(n.tag)
                }
            }
            for cas in n.cases {
                e.discards(cas.list)
                e.block(cas.body)
            }
        }
        ir::OSELECT => {
            let n = assert_as<&ir::SelectStmt>(n)
            for cas in n.cases {
                e.stmt(cas.comm)
                e.block(cas.body)
            }
        }
        ir::ORECV => {
            let n = assert_as<&ir::UnaryExpr>(n)
            e.expr_skip_init(e.batch.discard_hole(), n)
        }
        ir::OSEND => {
            let n = assert_as<&ir::SendStmt>(n)
            e.discard(n.chan)
            e.assign_heap(n.value, "send", n)
        }
        ir::OAS => {
            let n = assert_as<&ir::AssignStmt>(n)
            e.assign_list([n.x], [n.y], "assign", n)
        }
        ir::OASOP => {
            let n = assert_as<&ir::AssignOpStmt>(n)
            e.assign_list([n.x], [n.y], "assign", n)
        }
        ir::OAS2 => {
            let n = assert_as<&ir::AssignListStmt>(n)
            e.assign_list(n.lhs, n.rhs, "assign-pair", n)
        }
        ir::OAS2_DOTTYPE => {
            let n = assert_as<&ir::AssignListStmt>(n)
            e.assign_list(n.lhs, n.rhs, "assign-pair-dot-type", n)
        }
        ir::OAS2_MAPR => {
            let n = assert_as<&ir::AssignListStmt>(n)
            e.assign_list(n.lhs, n.rhs, "assign-pair-mapr", n)
        }
        ir::OAS2_RECV | ir::OSELRECV2 => {
            let n = assert_as<&ir::AssignListStmt>(n)
            e.assign_list(n.lhs, n.rhs, "assign-pair-receive", n)
        }
        ir::OAS2_FUNC => {
            let n = assert_as<&ir::AssignListStmt>(n)
            e.stmts(n.rhs[0].init())
            let ks = e.addrs(n.lhs)
            e.call(ks, n.rhs[0])
            e.reassigned(ks, n)
        }
        ir::ORETURN => {
            let n = assert_as<&ir::ReturnStmt>(n)
            let results = e.curfn.type().results()
            let mutable dsts = ([ir::Node])::with_length(results.length())
            for (i, res) in results {
                dsts[i] = assert_as<&ir::Name>(res.nname)
            }
            e.assign_list(dsts, n.results, "return", n)
        }
        ir::OCALLFUNC | ir::OCALLMETH | ir::OCALLINTER | ir::OINLCALL | ir::OCLEAR | ir::OCLOSE | ir::OCOPY | ir::ODELETE | ir::OPANIC | ir::OPRINT | ir::OPRINTLN | ir::ORECOVER => {
            e.call(nil, n)
        }
        ir::OGO | ir::ODEFER => {
            let n = assert_as<&ir::GoDeferStmt>(n)
            e.go_defer_stmt(n)
        }
        ir::OTAILCALL => {
            let n = assert_as<&ir::TailCallStmt>(n)
            e.call(nil, n.call)
        }
        _ => {
            base::fatalf("unexpected stmt: %v", n)
        }
    }
}

function (mutable e: &Escape).stmts(l: ir::Nodes) {
    for n in l {
        e.stmt(n)
    }
}

// Escape.block is like stmts, but preserves loopDepth.
function (mutable e: &Escape).block(l: ir::Nodes) {
    let old = e.loop_depth
    e.stmts(l)
    e.loop_depth = old
}

function (mutable e: &Escape).dcl(mutable n: &ir::Name) -> Hole {
    if n.curfn != e.curfn or n.is_closure_var() {
        base::fatalf("bad declaration of %v", n)
    }
    let mutable loc = e.batch.old_loc(n)
    loc.loop_depth = e.loop_depth
    return loc.as_hole()
}
