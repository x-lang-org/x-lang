// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/analyze_func_flags.go
module inlheur

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import fmt
import os

// FuncFlagsAnalyzer computes the "Flags" value for the FuncProps
// object we're computing. The main item of interest here is "nstate",
// which stores the disposition of a given ir Node with respect to the
// flags/properties we're trying to compute.
struct FuncFlagsAnalyzer {
    fn: &ir::Func,
    nstate: {ir::Node: Pstate},
    no_info: boolean,
}

// Pstate keeps track of the disposition of a given node and its
// children with respect to panic/exit calls.
type Pstate = integer

const PS_NO_INFO: Pstate = 0

const PS_CALLS_PANIC: Pstate = 1

const PS_MAY_RETURN: Pstate = 2

const PS_TOP: Pstate = 3

function make_func_flags_analyzer(fn: &ir::Func) -> &FuncFlagsAnalyzer {
    return &FuncFlagsAnalyzer { fn: fn, nstate: ({ir::Node: Pstate})::new() }
}

// FuncFlagsAnalyzer.set_results transfers func flag results to 'funcProps'.
function (mutable ffa: &FuncFlagsAnalyzer).set_results(mutable func_props: &FuncProps) {
    let mutable rv: FuncPropBits = 0
    if not ffa.no_info and ffa.state_for_list(ffa.fn.body) == PS_CALLS_PANIC {
        rv = FUNC_PROP_NEVER_RETURNS
    }
    if is_main_main(ffa.fn) {
        rv &= ~(FUNC_PROP_NEVER_RETURNS as FuncPropBits)
    }
    func_props.flags = rv
}

function (ffa: &FuncFlagsAnalyzer).get_state(n: ir::Node) -> Pstate {
    return ffa.nstate[n]
}

function (mutable ffa: &FuncFlagsAnalyzer).set_state(n: ir::Node, st: Pstate) {
    if st != PS_NO_INFO {
        ffa.nstate[n] = st
    }
}

function (mutable ffa: &FuncFlagsAnalyzer).update_state(n: ir::Node, st: Pstate) {
    if st == PS_NO_INFO {
        ffa.nstate.remove(n)
    } else {
        ffa.nstate[n] = st
    }
}

function (ffa: &FuncFlagsAnalyzer).panic_path_table() -> {ir::Node: Pstate} {
    return ffa.nstate
}

// block_combine merges together states as part of a linear sequence of
// statements, where 'pred' and 'succ' are analysis results for a pair
// of consecutive statements. Examples:
// case 1:             case 2:
// panic("foo")      if q { return x }        <-pred
// return x          panic("boo")             <-succ
// In case 1, since the pred state is "always panic" it doesn't matter
// what the succ state is, hence the state for the combination of the
// two blocks is "always panics". In case 2, because there is a path
// to return that avoids the panic in succ, the state for the
// combination of the two statements is "may return".
function block_combine(pred: Pstate, succ: Pstate) -> Pstate {
    when succ is {
        PS_TOP => {
            return pred
        }
        PS_MAY_RETURN => {
            if pred == PS_CALLS_PANIC {
                return PS_CALLS_PANIC
            }
            return PS_MAY_RETURN
        }
        PS_NO_INFO => {
            return pred
        }
        PS_CALLS_PANIC => {
            if pred == PS_MAY_RETURN {
                return PS_MAY_RETURN
            }
            return PS_CALLS_PANIC
        }
    }
    panic("should never execute")
}

// branch_combine combines two states at a control flow branch point where
// either p1 or p2 executes (as in an "if" statement).
function branch_combine(p1: Pstate, p2: Pstate) -> Pstate {
    if p1 == PS_CALLS_PANIC and p2 == PS_CALLS_PANIC {
        return PS_CALLS_PANIC
    }
    if p1 == PS_MAY_RETURN or p2 == PS_MAY_RETURN {
        return PS_MAY_RETURN
    }
    return PS_NO_INFO
}

// FuncFlagsAnalyzer.state_for_list walks through a list of statements and computes the
// state/disposition for the entire list as a whole, as well
// as updating disposition of intermediate nodes.
function (mutable ffa: &FuncFlagsAnalyzer).state_for_list(list: ir::Nodes) -> Pstate {
    let mutable st = PS_TOP
    {
        let mutable i = list.length() - 1
        while i >= 0 {
            let n = list[i]
            let psi = ffa.get_state(n)
            if DEBUG_TRACE & DEBUG_TRACE_FUNC_FLAGS != 0 {
                fmt::fprintf(os::stderr, "=-= %v: stateForList n=%s ps=%s\n", ir::line(n), n.op().string(), psi.string())
            }
            st = block_combine(psi, st)
            ffa.update_state(n, st)
            i -= 1
        }
    }
    if st == PS_TOP {
        st = PS_NO_INFO
    }
    return st
}

function is_main_main(mutable fn: &ir::Func) -> boolean {
    let s = fn.sym()
    return s.pkg.name == "main" and s.name == "main"
}

function is_well_known_func(s: &types::Sym, pkg: string, name: string) -> boolean {
    return s.pkg.path == pkg and s.name == name
}

// is_exit_call reports TRUE if the node itself is an unconditional
// call to os.Exit(), a panic, or a function that does likewise.
function is_exit_call(n: ir::Node) -> boolean {
    if n.op() != ir::OCALLFUNC {
        return false
    }
    let cx = assert_as<&ir::CallExpr>(n)
    let mutable name = ir::static_callee_name(cx.fun)
    if name == nil {
        return false
    }
    let s = name.sym()
    if is_well_known_func(s, "os", "Exit") or is_well_known_func(s, "runtime", "throw") {
        return true
    }
    {
        let func_props = props_for_func(name.func)
        if func_props != nil {
            if func_props.flags & FUNC_PROP_NEVER_RETURNS != 0 {
                return true
            }
        }
    }
    return name.func.never_returns()
}

// FuncFlagsAnalyzer.pessimize is called to record the fact that we saw something in the
// function that renders it entirely impossible to analyze.
function (mutable ffa: &FuncFlagsAnalyzer).pessimize() {
    ffa.no_info = true
}

// should_visit reports TRUE if this is an interesting node from the
// perspective of computing function flags. NB: due to the fact that
// ir.CallExpr implements the Stmt interface, we wind up visiting
// a lot of nodes that we don't really need to, but these can
// simply be screened out as part of the visit.
function should_visit(n: ir::Node) -> boolean {
    let (_, is_stmt) = try_as<ir::Stmt>(n)
    return n.op() != ir::ODCL and (is_stmt or n.op() == ir::OCALLFUNC or n.op() == ir::OPANIC)
}

// FuncFlagsAnalyzer.node_visit_post helps implement the propAnalyzer interface; when
// called on a given node, it decides the disposition of that node
// based on the state(s) of the node's children.
function (mutable ffa: &FuncFlagsAnalyzer).node_visit_post(n: ir::Node) {
    if DEBUG_TRACE & DEBUG_TRACE_FUNC_FLAGS != 0 {
        fmt::fprintf(os::stderr, "=+= nodevis %v %s should=%v\n", ir::line(n), n.op().string(), should_visit(n))
    }
    if not should_visit(n) {
        return
    }
    let mutable st: Pstate = 0
    when n.op() is {
        ir::OCALLFUNC => {
            if is_exit_call(n) {
                st = PS_CALLS_PANIC
            }
        }
        ir::OPANIC => {
            st = PS_CALLS_PANIC
        }
        ir::ORETURN => {
            st = PS_MAY_RETURN
        }
        ir::OBREAK | ir::OCONTINUE => {
            st = PS_MAY_RETURN
            let n = assert_as<&ir::BranchStmt>(n)
            if n.label != nil {
                ffa.pessimize()
            }
        }
        ir::OBLOCK => {
            let n = assert_as<&ir::BlockStmt>(n)
            st = ffa.state_for_list(n.list)
        }
        ir::OCASE => {
            {
                let (ccst, ok) = try_as<&ir::CaseClause>(n)
                if ok {
                    st = ffa.state_for_list(ccst.body)
                } else {
                    {
                        let (ccst, ok) = try_as<&ir::CommClause>(n)
                        if ok {
                            st = ffa.state_for_list(ccst.body)
                        } else {
                            panic("unexpected")
                        }
                    }
                }
            }
        }
        ir::OIF => {
            let n = assert_as<&ir::IfStmt>(n)
            st = branch_combine(ffa.state_for_list(n.body), ffa.state_for_list(n.else))
        }
        ir::OFOR => {
            let n = assert_as<&ir::ForStmt>(n)
            let bst = ffa.state_for_list(n.body)
            if n.cond == nil {
                st = bst
            } else {
                if bst == PS_MAY_RETURN {
                    st = PS_MAY_RETURN
                }
            }
        }
        ir::ORANGE => {
            let n = assert_as<&ir::RangeStmt>(n)
            if ffa.state_for_list(n.body) == PS_MAY_RETURN {
                st = PS_MAY_RETURN
            }
        }
        ir::OGOTO => {
            ffa.pessimize()
        }
        ir::OSELECT => {
            let n = assert_as<&ir::SelectStmt>(n)
            if n.cases.length() != 0 {
                st = PS_TOP
                for c in n.cases {
                    st = branch_combine(ffa.state_for_list(c.body), st)
                }
            }
        }
        ir::OSWITCH => {
            let n = assert_as<&ir::SwitchStmt>(n)
            if n.cases.length() != 0 {
                st = PS_TOP
                for c in n.cases {
                    st = branch_combine(ffa.state_for_list(c.body), st)
                }
            }
            let mutable st = PS_TOP
            let mutable fall = PS_NO_INFO
            {
                let mutable i = n.cases.length() - 1
                while i >= 0 {
                    let cas = n.cases[i]
                    let mutable cst = ffa.state_for_list(cas.body)
                    let mutable ends_in_fallthrough = false
                    if cas.body.length() != 0 {
                        ends_in_fallthrough = cas.body[0].op() == ir::OFALL
                    }
                    if ends_in_fallthrough {
                        cst = block_combine(cst, fall)
                    }
                    st = branch_combine(st, cst)
                    fall = cst
                    i -= 1
                }
            }
        }
        ir::OFALL => {
        }
        ir::ODCLFUNC | ir::ORECOVER | ir::OAS | ir::OAS2 | ir::OAS2_FUNC | ir::OASOP | ir::OPRINTLN | ir::OPRINT | ir::OLABEL | ir::OCALLINTER | ir::ODEFER | ir::OSEND | ir::ORECV | ir::OSELRECV2 | ir::OGO | ir::OAPPEND | ir::OAS2_DOTTYPE | ir::OAS2_MAPR | ir::OGETG | ir::ODELETE | ir::OINLMARK | ir::OAS2_RECV | ir::OMIN | ir::OMAX | ir::OMAKE | ir::OGETCALLERSP => {
        }
        ir::OTAILCALL | ir::OJUMPTABLE | ir::OTYPESW => {
            base::fatalf("unexpected op %s in func %s", n.op().string(), ir::func_name(ffa.fn))
        }
        _ => {
            base::fatalf("%v: unhandled op %s in func %v", ir::line(n), n.op().string(), ir::func_name(ffa.fn))
        }
    }
    if DEBUG_TRACE & DEBUG_TRACE_FUNC_FLAGS != 0 {
        fmt::fprintf(os::stderr, "=-= %v: visit n=%s returns %s\n", ir::line(n), n.op().string(), st.string())
    }
    ffa.set_state(n, st)
}

function (ffa: &FuncFlagsAnalyzer).node_visit_pre(n: ir::Node) {
}
