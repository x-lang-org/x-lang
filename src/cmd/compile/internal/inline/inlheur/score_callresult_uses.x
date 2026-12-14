// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/score_callresult_uses.go
module inlheur

import cmd.compile.internal.ir
import fmt
import os

struct ResultPropAndCS {
    defcs: &CallSite,
    props: ResultPropBits,
}

struct ResultUseAnalyzer {
    result_name_tab: {&ir::Name: ResultPropAndCS},
    fn: &ir::Func,
    cstab: CallSiteTab,
    cond_level_tracker: &CondLevelTracker,
}

function (self_recv: ResultUseAnalyzer).post(n: ir::Node) {
    self_recv.cond_level_tracker.post(n)
}

function (self_recv: ResultUseAnalyzer).pre(n: ir::Node) {
    self_recv.cond_level_tracker.pre(n)
}

// CallSiteAnalyzer.rescore_based_on_call_result_uses examines how call results are used,
// and tries to update the scores of calls based on how their results
// are used in the function.
function (csa: &CallSiteAnalyzer).rescore_based_on_call_result_uses(fn: &ir::Func, result_name_tab: {&ir::Name: ResultPropAndCS}, cstab: CallSiteTab) {
    enable_debug_trace_if_env()
    let mutable rua = &ResultUseAnalyzer { result_name_tab: result_name_tab, fn: fn, cstab: cstab, cond_level_tracker: &CondLevelTracker {} }
    let mutable do_node: (ir::Node) -> boolean = nil
    do_node = function(n: ir::Node) -> boolean {
        rua.node_visit_pre(n)
        ir::do_children(n, do_node)
        rua.node_visit_post(n)
        return false
    }
    do_node(fn)
    disable_debug_trace()
}

function (mutable csa: &CallSiteAnalyzer).examine_call_results(cs: &CallSite, mutable result_name_tab: {&ir::Name: ResultPropAndCS}) -> {&ir::Name: ResultPropAndCS} {
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= examining call results for %q\n", encode_call_site_key(cs))
    }
    let (names, auto_temps, props) = names_defined(cs)
    if names.length() == 0 {
        return result_name_tab
    }
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= %d names defined\n", names.length())
    }
    // For each returned value, if the value has interesting
    // properties (ex: always returns the same constant), and the name
    // in question is never redefined, then make an entry in the
    // result table for it.
    const INTERESTING = RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE | RESULT_ALWAYS_SAME_CONSTANT | RESULT_ALWAYS_SAME_INLINABLE_FUNC | RESULT_ALWAYS_SAME_FUNC
    for (idx, n) in names {
        let rprop = props.result_flags[idx]
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= props for ret %d %q: %s\n", idx, n.sym().name, rprop.string())
        }
        if rprop & INTERESTING == 0 {
            continue
        }
        if csa.name_finder.reassigned(n) {
            continue
        }
        if result_name_tab == nil {
            result_name_tab = ({&ir::Name: ResultPropAndCS})::new()
        } else {
            {
                let (_, ok) = result_name_tab[n]
                if ok {
                    panic("should never happen")
                }
            }
        }
        let entry = ResultPropAndCS { defcs: cs, props: rprop }
        result_name_tab[n] = entry
        if auto_temps[idx] != nil {
            result_name_tab[auto_temps[idx]] = entry
        }
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= add resultNameTab table entry n=%v autotemp=%v props=%s\n", n, auto_temps[idx], rprop.string())
        }
    }
    return result_name_tab
}

// names_defined returns a list of ir.Name's corresponding to locals
// that receive the results from the call at site 'cs', plus the
// properties object for the called function. If a given result
// isn't cleanly assigned to a newly defined local, the
// slot for that result in the returned list will be nil. Example:
// call                             returned name list
// x := foo()                       [ x ]
// z, y := bar()                    [ nil, nil ]
// _, q := baz()                    [ nil, q ]
// In the case of a multi-return call, such as "x, y := foo()",
// the pattern we see from the front end will be a call op
// assigning to auto-temps, and then an assignment of the auto-temps
// to the user-level variables. In such cases we return
// first the user-level variable (in the first func result)
// and then the auto-temp name in the second result.
function names_defined(cs: &CallSite) -> ([&ir::Name], [&ir::Name], &FuncProps) {
    if cs.assign == nil {
        return (nil, nil, nil)
    }
    let (func_inl_heur, mutable ok) = fpmap[cs.callee]
    if not ok {
        return (nil, nil, nil)
    }
    if func_inl_heur.props.result_flags.length() == 0 {
        return (nil, nil, nil)
    }
    if func_inl_heur.props.result_flags.length() == 1 {
        let (asgn, mutable ok) = try_as<&ir::AssignStmt>(cs.assign)
        if not ok {
            return (nil, nil, nil)
        }
        let mutable aname: &ir::Name = nil
        (aname, ok) = try_as<&ir::Name>(asgn.x)
        if not ok {
            return (nil, nil, nil)
        }
        return ([aname], [nil], func_inl_heur.props)
    }
    let mutable asgn: &ir::AssignListStmt = nil
    (asgn, ok) = try_as<&ir::AssignListStmt>(cs.assign)
    if not ok or not asgn.def {
        return (nil, nil, nil)
    }
    let mutable user_vars = ([&ir::Name])::with_length(func_inl_heur.props.result_flags.length())
    let mutable auto_temps = ([&ir::Name])::with_length(func_inl_heur.props.result_flags.length())
    for (idx, x) in asgn.lhs {
        {
            let (n, ok) = try_as<&ir::Name>(x)
            if ok {
                user_vars[idx] = n
                let mutable r = asgn.rhs[idx]
                if r.op() == ir::OCONVNOP {
                    r = (assert_as<&ir::ConvExpr>(r)).x
                }
                if ir::is_auto_tmp(r) {
                    auto_temps[idx] = assert_as<&ir::Name>(r)
                }
                if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                    fmt::fprintf(os::stderr, "=-= multi-ret namedef uv=%v at=%v\n", x, auto_temps[idx])
                }
            } else {
                return (nil, nil, nil)
            }
        }
    }
    return (user_vars, auto_temps, func_inl_heur.props)
}

function (mutable rua: &ResultUseAnalyzer).node_visit_post(n: ir::Node) {
    rua.cond_level_tracker.post(n)
}

function (mutable rua: &ResultUseAnalyzer).node_visit_pre(n: ir::Node) {
    rua.cond_level_tracker.pre(n)
    when n.op() is {
        ir::OCALLINTER => {
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= rescore examine iface call %v:\n", n)
            }
            rua.call_target_check_results(n)
        }
        ir::OCALLFUNC => {
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= rescore examine call %v:\n", n)
            }
            rua.call_target_check_results(n)
        }
        ir::OIF => {
            let ifst = assert_as<&ir::IfStmt>(n)
            rua.fold_check_results(ifst.cond)
        }
        ir::OSWITCH => {
            let swst = assert_as<&ir::SwitchStmt>(n)
            if swst.tag != nil {
                rua.fold_check_results(swst.tag)
            }
        }
    }
}

// ResultUseAnalyzer.call_target_check_results examines a given call to see whether the
// callee expression is potentially an inlinable function returned
// from a potentially inlinable call. Examples:
// Scenario 1: named intermediate
// fn1 := foo()         conc := bar()
// fn1("blah")          conc.MyMethod()
// Scenario 2: returned func or concrete object feeds directly to call
// foo()("blah")        bar().MyMethod()
// In the second case although at the source level the result of the
// direct call feeds right into the method call or indirect call,
// we're relying on the front end having inserted an auto-temp to
// capture the value.
function (mutable rua: &ResultUseAnalyzer).call_target_check_results(call: ir::Node) {
    let ce = assert_as<&ir::CallExpr>(call)
    let rname = rua.get_call_result_name(ce)
    if rname == nil {
        return
    }
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= staticvalue returns %v:\n", rname)
    }
    if rname.class != ir::PAUTO {
        return
    }
    when call.op() is {
        ir::OCALLINTER => {
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= in %s checking %v for cci prop:\n", rua.fn.sym().name, rname)
            }
            {
                let mutable cs = rua.return_has_prop(rname, RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE)
                if cs != nil {
                    let adj = RETURN_FEEDS_CONCRETE_TO_INTERFACE_CALL_ADJ
                    (cs.score, cs.score_mask) = adjust_score(adj, cs.score, cs.score_mask)
                }
            }
        }
        ir::OCALLFUNC => {
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= in %s checking %v for samefunc props:\n", rua.fn.sym().name, rname)
                let (v, ok) = rua.result_name_tab[rname]
                if not ok {
                    fmt::fprintf(os::stderr, "=-= no entry for %v in rt\n", rname)
                } else {
                    fmt::fprintf(os::stderr, "=-= props for %v: %q\n", rname, v.props.string())
                }
            }
            {
                let mutable cs = rua.return_has_prop(rname, RESULT_ALWAYS_SAME_INLINABLE_FUNC)
                if cs != nil {
                    let adj = RETURN_FEEDS_INLINABLE_FUNC_TO_IND_CALL_ADJ
                    (cs.score, cs.score_mask) = adjust_score(adj, cs.score, cs.score_mask)
                } else {
                    {
                        let mutable cs = rua.return_has_prop(rname, RESULT_ALWAYS_SAME_FUNC)
                        if cs != nil {
                            let adj = RETURN_FEEDS_FUNC_TO_IND_CALL_ADJ
                            (cs.score, cs.score_mask) = adjust_score(adj, cs.score, cs.score_mask)
                        }
                    }
                }
            }
        }
    }
}

// ResultUseAnalyzer.fold_check_results examines the specified if/switch condition 'cond'
// to see if it refers to locals defined by a (potentially inlinable)
// function call at call site C, and if so, whether 'cond' contains
// only combinations of simple references to all of the names in
// 'names' with selected constants + operators. If these criteria are
// met, then we adjust the score for call site C to reflect the
// fact that inlining will enable deadcode and/or constant propagation.
// Note: for this heuristic to kick in, the names in question have to
// be all from the same callsite. Examples:
// q, r := baz()	    x, y := foo()
// switch q+r {		a, b, c := bar()
// ...			    if x && y && a && b && c {
// }					   ...
// }
// For the call to "baz" above we apply a score adjustment, but not
// for the calls to "foo" or "bar".
function (rua: &ResultUseAnalyzer).fold_check_results(cond: ir::Node) {
    let names_used = collect_names_used(cond)
    if names_used.length() == 0 {
        return
    }
    let mutable cs: &CallSite = nil
    for n in names_used {
        let (rpcs, found) = rua.result_name_tab[n]
        if not found {
            return
        }
        if cs != nil and rpcs.defcs != cs {
            return
        }
        cs = rpcs.defcs
        if rpcs.props & RESULT_ALWAYS_SAME_CONSTANT == 0 {
            return
        }
    }
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        let nls = function(nl: [&ir::Name]) -> string {
            let mutable r = ""
            for n in nl {
                r += " " + n.sym().name
            }
            return r
        }
        fmt::fprintf(os::stderr, "=-= calling ShouldFoldIfNameConstant on names={%s} cond=%v\n", nls(names_used), cond)
    }
    if not should_fold_if_name_constant(cond, names_used) {
        return
    }
    let adj = RETURN_FEEDS_CONST_TO_IF_ADJ
    (cs.score, cs.score_mask) = adjust_score(adj, cs.score, cs.score_mask)
}

function collect_names_used(expr: ir::Node) -> [&ir::Name] {
    let mutable res: [&ir::Name] = []
    ir::visit(expr, function(n: ir::Node) {
        if n.op() != ir::ONAME {
            return
        }
        let nn = assert_as<&ir::Name>(n)
        if nn.class != ir::PAUTO {
            return
        }
        res = res.appending(nn)
    })
    return res
}

function (rua: &ResultUseAnalyzer).return_has_prop(name: &ir::Name, prop: ResultPropBits) -> &CallSite {
    let (v, ok) = rua.result_name_tab[name]
    if not ok {
        return nil
    }
    if v.props & prop == 0 {
        return nil
    }
    return v.defcs
}

function (rua: &ResultUseAnalyzer).get_call_result_name(ce: &ir::CallExpr) -> &ir::Name {
    let mutable call_targ: ir::Node = nil
    {
        let (sel, ok) = try_as<&ir::SelectorExpr>(ce.fun)
        if ok {
            call_targ = sel.x
        } else {
            {
                let (ctarg, ok) = try_as<&ir::Name>(ce.fun)
                if ok {
                    call_targ = ctarg
                } else {
                    return nil
                }
            }
        }
    }
    let r = ir::static_value(call_targ)
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= staticname on %v returns %v:\n", call_targ, r)
    }
    if r.op() == ir::OCALLFUNC {
        let ce = assert_as<&ir::CallExpr>(r)
        let (cs, ok) = rua.cstab[ce]
        if not ok {
            return nil
        }
        let (names, _, _) = names_defined(cs)
        if names.length() == 0 {
            return nil
        }
        return names[0]
    } else if r.op() == ir::ONAME {
        return assert_as<&ir::Name>(r)
    }
    return nil
}
