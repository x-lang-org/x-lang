// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/analyze_func_params.go
module inlheur

import cmd.compile.internal.ir
import fmt
import os
import go.constant

// ParamsAnalyzer holds state information for the phase that computes
// flags for a Go functions parameters, for use in inline heuristics.
// Note that the params slice below includes entries for blanks.
struct ParamsAnalyzer {
    fname: string,
    values: [ParamPropBits],
    params: [&ir::Name],
    top: [boolean],
    cond_level_tracker: &CondLevelTracker,
    name_finder: &NameFinder,
}

function (self_recv: ParamsAnalyzer).const_value(n: ir::Node) -> constant::Value {
    return self_recv.name_finder.const_value(n)
}

function (self_recv: ParamsAnalyzer).func_name(n: ir::Node) -> &ir::Name {
    return self_recv.name_finder.func_name(n)
}

function (self_recv: ParamsAnalyzer).is_allocated_mem(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_allocated_mem(n)
}

function (self_recv: ParamsAnalyzer).is_concrete_conv_iface(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_concrete_conv_iface(n)
}

function (self_recv: ParamsAnalyzer).is_nil(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_nil(n)
}

function (self_recv: ParamsAnalyzer).post(n: ir::Node) {
    self_recv.cond_level_tracker.post(n)
}

function (self_recv: ParamsAnalyzer).pre(n: ir::Node) {
    self_recv.cond_level_tracker.pre(n)
}

function (self_recv: ParamsAnalyzer).reassigned(n: &ir::Name) -> boolean {
    return self_recv.name_finder.reassigned(n)
}

function (self_recv: ParamsAnalyzer).static_value(n: ir::Node) -> ir::Node {
    return self_recv.name_finder.static_value(n)
}

// get_params returns an *ir.Name slice containing all params for the
// function (plus rcvr as well if applicable).
function get_params(mutable fn: &ir::Func) -> [&ir::Name] {
    let mutable sig = fn.type()
    let num_params = sig.num_recvs() + sig.num_params()
    return fn.dcl[..<num_params]
}

// add_params_analyzer creates a new paramsAnalyzer helper object for
// the function fn, appends it to the analyzers list, and returns the
// new list. If the function in question doesn't have any interesting
// parameters then the analyzer list is returned unchanged, and the
// params flags in "fp" are updated accordingly.
function add_params_analyzer(fn: &ir::Func, mutable analyzers: [PropAnalyzer], mutable fp: &FuncProps, nf: &NameFinder) -> [PropAnalyzer] {
    let (pa, props) = make_params_analyzer(fn, nf)
    if pa != nil {
        analyzers = analyzers.appending(pa)
    } else {
        fp.param_flags = props
    }
    return analyzers
}

// make_params_analyzer creates a new helper object to analyze parameters
// of function fn. If the function doesn't have any interesting
// params, a nil helper is returned along with a set of default param
// flags for the func.
function make_params_analyzer(mutable fn: &ir::Func, nf: &NameFinder) -> (&ParamsAnalyzer, [ParamPropBits]) {
    let mutable params = get_params(fn)
    if params.length() == 0 {
        return (nil, nil)
    }
    let vals = ([ParamPropBits])::with_length(params.length())
    if fn.inl == nil {
        return (nil, vals)
    }
    let mutable top = ([boolean])::with_length(params.length())
    let mutable interesting_to_analyze = false
    for (i, pn) in params {
        if pn == nil {
            continue
        }
        let mutable pt = pn.mini_expr.type()
        if not pt.is_scalar() and not pt.has_nil() {
            continue
        }
        if ir::reassigned(pn) {
            continue
        }
        top[i] = true
        interesting_to_analyze = true
    }
    if not interesting_to_analyze {
        return (nil, vals)
    }
    if DEBUG_TRACE & DEBUG_TRACE_PARAMS != 0 {
        fmt::fprintf(os::stderr, "=-= param analysis of func %v:\n", fn.sym().name)
        for i in 0..<vals.length() {
            let mutable n = "_"
            if params[i] != nil {
                n = params[i].sym().string()
            }
            fmt::fprintf(os::stderr, "=-=  %d: %q %s top=%v\n", i, n, vals[i].string(), top[i])
        }
    }
    let pa = &ParamsAnalyzer {
        fname: fn.sym().name,
        values: vals,
        params: params,
        top: top,
        cond_level_tracker: &CondLevelTracker {},
        name_finder: nf,
    }
    return (pa, nil)
}

function (pa: &ParamsAnalyzer).set_results(mutable func_props: &FuncProps) {
    func_props.param_flags = pa.values
}

function (pa: &ParamsAnalyzer).find_param_idx(n: &ir::Name) -> integer {
    if n == nil {
        panic("bad")
    }
    for i in 0..<pa.params.length() {
        if pa.params[i] == n {
            return i
        }
    }
    return -1
}

type TestfType = (ir::Node, &ir::Name, integer) -> (boolean, boolean)

// ParamsAnalyzer.check_params invokes function 'testf' on the specified expression 'x'
// for each parameter. If the result is TRUE, it OR's either 'flag' or 'mayflag'
// into the flags for that param, depending on whether we are in a conditional context.
function (mutable pa: &ParamsAnalyzer).check_params(x: ir::Node, flag: ParamPropBits, mayflag: ParamPropBits, testf: TestfType) {
    for (idx, p) in pa.params {
        if not pa.top[idx] and pa.values[idx] == PARAM_NO_INFO {
            continue
        }
        let (result, may) = testf(x, p, idx)
        if DEBUG_TRACE & DEBUG_TRACE_PARAMS != 0 {
            fmt::fprintf(os::stderr, "=-= test expr %v param %s result=%v flag=%s\n", x, p.sym().name, result, flag.string())
        }
        if result {
            let mutable v = flag
            if pa.cond_level_tracker.cond_level != 0 or may {
                v = mayflag
            }
            pa.values[idx] |= v
            pa.top[idx] = false
        }
    }
}

// ParamsAnalyzer.fold_check_params checks expression 'x' (an 'if' condition or
// 'switch' stmt expr) to see if the expr would fold away if a
// specific parameter had a constant value.
function (mutable pa: &ParamsAnalyzer).fold_check_params(x: ir::Node) {
    pa.check_params(x, PARAM_FEEDS_IF_OR_SWITCH, PARAM_MAY_FEED_IF_OR_SWITCH, function(x: ir::Node, p: &ir::Name, idx: integer) -> (boolean, boolean) {
        return (should_fold_if_name_constant(x, [p]), false)
    })
}

// ParamsAnalyzer.call_check_params examines the target of call expression 'ce' to see
// if it is making a call to the value passed in for some parameter.
function (mutable pa: &ParamsAnalyzer).call_check_params(mutable ce: &ir::CallExpr) {
    when ce.mini_expr.mini_node.op() is {
        ir::OCALLINTER => {
            if ce.mini_expr.mini_node.op() != ir::OCALLINTER {
                return
            }
            let sel = assert_as<&ir::SelectorExpr>(ce.fun)
            let r = pa.name_finder.static_value(sel.x)
            if r.op() != ir::ONAME {
                return
            }
            let name = assert_as<&ir::Name>(r)
            if name.class != ir::PPARAM {
                return
            }
            pa.check_params(r, PARAM_FEEDS_INTERFACE_METHOD_CALL, PARAM_MAY_FEED_INTERFACE_METHOD_CALL, function(x: ir::Node, p: &ir::Name, idx: integer) -> (boolean, boolean) {
                let name = assert_as<&ir::Name>(x)
                return (name == p, false)
            })
        }
        ir::OCALLFUNC => {
            if ce.fun.op() != ir::ONAME {
                return
            }
            let called = ir::static_value(ce.fun)
            if called.op() != ir::ONAME {
                return
            }
            let name = assert_as<&ir::Name>(called)
            if name.class == ir::PPARAM {
                pa.check_params(called, PARAM_FEEDS_INDIRECT_CALL, PARAM_MAY_FEED_INDIRECT_CALL, function(x: ir::Node, p: &ir::Name, idx: integer) -> (boolean, boolean) {
                    let name = assert_as<&ir::Name>(x)
                    return (name == p, false)
                })
            } else {
                let cname = pa.name_finder.func_name(called)
                if cname != nil {
                    pa.derive_flags_from_callee(ce, cname.func)
                }
            }
        }
    }
}

// ParamsAnalyzer.derive_flags_from_callee tries to derive flags for the current
// function based on a call this function makes to some other
// function. Example:
// /* Simple */                /* Derived from callee */
// func foo(f func(int)) {     func foo(f func(int)) {
// f(2)                        bar(32, f)
// }                           }
// func bar(x int, f func()) {
// f(x)
// }
// Here we can set the "param feeds indirect call" flag for
// foo's param 'f' since we know that bar has that flag set for
// its second param, and we're passing that param a function.
function (mutable pa: &ParamsAnalyzer).derive_flags_from_callee(ce: &ir::CallExpr, mutable callee: &ir::Func) {
    let mutable callee_props = props_for_func(callee)
    if callee_props == nil {
        return
    }
    if DEBUG_TRACE & DEBUG_TRACE_PARAMS != 0 {
        fmt::fprintf(os::stderr, "=-= callee props for %v:\n%s", callee.sym().name, callee_props.string())
    }
    let must: [ParamPropBits] = [PARAM_FEEDS_INTERFACE_METHOD_CALL, PARAM_FEEDS_INDIRECT_CALL, PARAM_FEEDS_IF_OR_SWITCH]
    let may: [ParamPropBits] = [PARAM_MAY_FEED_INTERFACE_METHOD_CALL, PARAM_MAY_FEED_INDIRECT_CALL, PARAM_MAY_FEED_IF_OR_SWITCH]
    for (pidx, arg) in ce.args {
        let pflag = callee_props.param_flags[pidx]
        if pflag == 0 {
            continue
        }
        let r = pa.name_finder.static_value(arg)
        if r.op() != ir::ONAME {
            return
        }
        let name = assert_as<&ir::Name>(r)
        if name.class != ir::PPARAM {
            return
        }
        let caller_param_idx = pa.find_param_idx(name)
        if caller_param_idx == -1 {
            return
        }
        if pa.params[caller_param_idx] == nil {
            panic("something went wrong")
        }
        if not pa.top[caller_param_idx] and pa.values[caller_param_idx] == PARAM_NO_INFO {
            continue
        }
        if DEBUG_TRACE & DEBUG_TRACE_PARAMS != 0 {
            fmt::fprintf(os::stderr, "=-= pflag for arg %d is %s\n", pidx, pflag.string())
        }
        for i in 0..<must.length() {
            let mayv = may[i]
            let mustv = must[i]
            if pflag & mustv != 0 and pa.cond_level_tracker.cond_level == 0 {
                pa.values[caller_param_idx] |= mustv
            } else if pflag & (mustv | mayv) != 0 {
                pa.values[caller_param_idx] |= mayv
            }
        }
        pa.top[caller_param_idx] = false
    }
}

function (mutable pa: &ParamsAnalyzer).node_visit_post(n: ir::Node) {
    if pa.values.length() == 0 {
        return
    }
    pa.cond_level_tracker.post(n)
    when n.op() is {
        ir::OCALLFUNC => {
            let ce = assert_as<&ir::CallExpr>(n)
            pa.call_check_params(ce)
        }
        ir::OCALLINTER => {
            let ce = assert_as<&ir::CallExpr>(n)
            pa.call_check_params(ce)
        }
        ir::OIF => {
            let ifst = assert_as<&ir::IfStmt>(n)
            pa.fold_check_params(ifst.cond)
        }
        ir::OSWITCH => {
            let swst = assert_as<&ir::SwitchStmt>(n)
            if swst.tag != nil {
                pa.fold_check_params(swst.tag)
            }
        }
    }
}

function (mutable pa: &ParamsAnalyzer).node_visit_pre(n: ir::Node) {
    if pa.values.length() == 0 {
        return
    }
    pa.cond_level_tracker.pre(n)
}

// CondLevelTracker helps keeps track very roughly of "level of conditional
// nesting", e.g. how many "if" statements you have to go through to
// get to the point where a given stmt executes. Example:
// cond nesting level
// func foo() {
// G = 1                   0
// if x < 10 {             0
// if y < 10 {            1
// G = 0                 2
// }
// }
// }
// The intent here is to provide some sort of very abstract relative
// hotness metric, e.g. "G = 1" above is expected to be executed more
// often than "G = 0" (in the aggregate, across large numbers of
// functions).
struct CondLevelTracker {
    cond_level: integer,
}

function (mutable c: &CondLevelTracker).pre(n: ir::Node) {
    when n.op() is {
        ir::OIF | ir::OSWITCH => {
            c.cond_level += 1
        }
        ir::OFOR | ir::ORANGE => {
            c.cond_level -= 1
        }
    }
}

function (mutable c: &CondLevelTracker).post(n: ir::Node) {
    when n.op() is {
        ir::OFOR | ir::ORANGE => {
            c.cond_level += 1
        }
        ir::OIF => {
            c.cond_level -= 1
        }
        ir::OSWITCH => {
            c.cond_level -= 1
        }
    }
}
