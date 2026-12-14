// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/analyze_func_returns.go
module inlheur

import cmd.compile.internal.ir
import fmt
import go.constant
import go.token
import os

// ResultsAnalyzer stores state information for the process of
// computing flags/properties for the return values of a specific Go
// function, as part of inline heuristics synthesis.
struct ResultsAnalyzer {
    fname: string,
    props: [ResultPropBits],
    values: [ResultVal],
    inline_max_budget: integer,
    name_finder: &NameFinder,
}

function (self_recv: ResultsAnalyzer).const_value(n: ir::Node) -> constant::Value {
    return self_recv.name_finder.const_value(n)
}

function (self_recv: ResultsAnalyzer).func_name(n: ir::Node) -> &ir::Name {
    return self_recv.name_finder.func_name(n)
}

function (self_recv: ResultsAnalyzer).is_allocated_mem(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_allocated_mem(n)
}

function (self_recv: ResultsAnalyzer).is_concrete_conv_iface(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_concrete_conv_iface(n)
}

function (self_recv: ResultsAnalyzer).is_nil(n: ir::Node) -> boolean {
    return self_recv.name_finder.is_nil(n)
}

function (self_recv: ResultsAnalyzer).reassigned(n: &ir::Name) -> boolean {
    return self_recv.name_finder.reassigned(n)
}

function (self_recv: ResultsAnalyzer).static_value(n: ir::Node) -> ir::Node {
    return self_recv.name_finder.static_value(n)
}

// ResultVal captures information about a specific result returned from
// the function we're analyzing; we are interested in cases where
// the func always returns the same constant, or always returns
// the same function, etc. This container stores info on a the specific
// scenarios we're looking for.
struct ResultVal {
    cval: constant::Value,
    fn: &ir::Name,
    fn_clo: boolean,
    top: boolean,
    derived: boolean,
}

// add_results_analyzer creates a new resultsAnalyzer helper object for
// the function fn, appends it to the analyzers list, and returns the
// new list. If the function in question doesn't have any returns (or
// any interesting returns) then the analyzer list is left as is, and
// the result flags in "fp" are updated accordingly.
function add_results_analyzer(fn: &ir::Func, mutable analyzers: [PropAnalyzer], mutable fp: &FuncProps, inline_max_budget: integer, nf: &NameFinder) -> [PropAnalyzer] {
    let (ra, props) = make_results_analyzer(fn, inline_max_budget, nf)
    if ra != nil {
        analyzers = analyzers.appending(ra)
    } else {
        fp.result_flags = props
    }
    return analyzers
}

// make_results_analyzer creates a new helper object to analyze results
// in function fn. If the function doesn't have any interesting
// results, a nil helper is returned along with a set of default
// result flags for the func.
function make_results_analyzer(mutable fn: &ir::Func, inline_max_budget: integer, nf: &NameFinder) -> (&ResultsAnalyzer, [ResultPropBits]) {
    let results = fn.type().results()
    if results.length() == 0 {
        return (nil, nil)
    }
    let props = ([ResultPropBits])::with_length(results.length())
    if fn.inl == nil {
        return (nil, props)
    }
    let mutable vals = ([ResultVal])::with_length(results.length())
    let mutable interesting_to_analyze = false
    for i in 0..<results.length() {
        let mutable rt = results[i].type
        if not rt.is_scalar() and not rt.has_nil() {
            continue
        }
        vals[i].top = true
        interesting_to_analyze = true
    }
    if not interesting_to_analyze {
        return (nil, props)
    }
    let ra = &ResultsAnalyzer { props: props, values: vals, inline_max_budget: inline_max_budget, name_finder: nf }
    return (ra, nil)
}

// ResultsAnalyzer.set_results transfers the calculated result properties for this
// function to 'funcProps'.
function (mutable ra: &ResultsAnalyzer).set_results(mutable func_props: &FuncProps) {
    for i in 0..<ra.values.length() {
        if ra.props[i] == RESULT_ALWAYS_SAME_FUNC and not ra.values[i].derived {
            let f = ra.values[i].fn.func
            if f.inl != nil and f.inl.cost <= ra.inline_max_budget as int32 {
                ra.props[i] = RESULT_ALWAYS_SAME_INLINABLE_FUNC
            }
        }
    }
    func_props.result_flags = ra.props
}

function (mutable ra: &ResultsAnalyzer).pessimize() {
    for i in 0..<ra.props.length() {
        ra.props[i] = RESULT_NO_INFO
    }
}

function (ra: &ResultsAnalyzer).node_visit_pre(n: ir::Node) {
}

function (mutable ra: &ResultsAnalyzer).node_visit_post(n: ir::Node) {
    if ra.values.length() == 0 {
        return
    }
    if n.op() != ir::ORETURN {
        return
    }
    if DEBUG_TRACE & DEBUG_TRACE_RESULTS != 0 {
        fmt::fprintf(os::stderr, "=+= returns nodevis %v %s\n", ir::line(n), n.op().string())
    }
    let rs = assert_as<&ir::ReturnStmt>(n)
    if rs.results.length() != ra.values.length() {
        ra.pessimize()
        return
    }
    for (i, r) in rs.results {
        ra.analyze_result(i, r)
    }
}

// ResultsAnalyzer.analyze_result examines the expression 'n' being returned as the
// 'ii'th argument in some return statement to see whether has
// interesting characteristics (for example, returns a constant), then
// applies a dataflow "meet" operation to combine this result with any
// previous result (for the given return slot) that we've already
// processed.
function (mutable ra: &ResultsAnalyzer).analyze_result(ii: integer, n: ir::Node) {
    let is_alloc_mem = ra.name_finder.is_allocated_mem(n)
    let is_conc_conv_itf = ra.name_finder.is_concrete_conv_iface(n)
    let const_val = ra.name_finder.const_value(n)
    let is_const = const_val != nil
    let is_nil = ra.name_finder.is_nil(n)
    let rfunc = ra.name_finder.func_name(n)
    let is_func = rfunc != nil
    let is_clo = rfunc != nil and rfunc.func.o_closure != nil
    let curp = ra.props[ii]
    let (dprops, is_derived_from_call) = ra.derive_return_flags_from_callee(n)
    let mutable newp = RESULT_NO_INFO
    let mutable newcval: constant::Value = nil
    let mutable newfunc: &ir::Name = nil
    if DEBUG_TRACE & DEBUG_TRACE_RESULTS != 0 {
        fmt::fprintf(os::stderr, "=-= %v: analyzeResult n=%s ismem=%v isconcconv=%v isconst=%v isnil=%v isfunc=%v isclo=%v\n", ir::line(n), n.op().string(), is_alloc_mem, is_conc_conv_itf, is_const, is_nil, is_func, is_clo)
    }
    if ra.values[ii].top {
        ra.values[ii].top = false
        when {
            is_alloc_mem => {
                newp = RESULT_IS_ALLOCATED_MEM
            }
            is_conc_conv_itf => {
                newp = RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE
            }
            is_func => {
                newp = RESULT_ALWAYS_SAME_FUNC
                newfunc = rfunc
            }
            is_const => {
                newp = RESULT_ALWAYS_SAME_CONSTANT
                newcval = const_val
            }
            is_nil => {
                newp = RESULT_ALWAYS_SAME_CONSTANT
                newcval = nil
            }
            is_derived_from_call => {
                newp = dprops
                ra.values[ii].derived = true
            }
        }
    } else {
        if not ra.values[ii].derived {
            when curp is {
                RESULT_IS_ALLOCATED_MEM => {
                    if is_alloc_mem {
                        newp = RESULT_IS_ALLOCATED_MEM
                    }
                }
                RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE => {
                    if is_conc_conv_itf {
                        newp = RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE
                    }
                }
                RESULT_ALWAYS_SAME_CONSTANT => {
                    if is_nil and ra.values[ii].cval == nil {
                        newp = RESULT_ALWAYS_SAME_CONSTANT
                        newcval = nil
                    } else if is_const and constant::compare(const_val, token::EQL, ra.values[ii].cval) {
                        newp = RESULT_ALWAYS_SAME_CONSTANT
                        newcval = const_val
                    }
                }
                RESULT_ALWAYS_SAME_FUNC => {
                    if is_func and is_same_func_name(rfunc, ra.values[ii].fn) {
                        newp = RESULT_ALWAYS_SAME_FUNC
                        newfunc = rfunc
                    }
                }
            }
        }
    }
    ra.values[ii].fn = newfunc
    ra.values[ii].fn_clo = is_clo
    ra.values[ii].cval = newcval
    ra.props[ii] = newp
    if DEBUG_TRACE & DEBUG_TRACE_RESULTS != 0 {
        fmt::fprintf(os::stderr, "=-= %v: analyzeResult newp=%s\n", ir::line(n), newp)
    }
}

// ResultsAnalyzer.derive_return_flags_from_callee tries to set properties for a given
// return result where we're returning call expression; return value
// is a return property value and a boolean indicating whether the
// prop is valid. Examples:
// func foo() int { return bar() }
// func bar() int { return 42 }
// func blix() int { return 43 }
// func two(y int) int {
// if y < 0 { return bar() } else { return blix() }
// }
// Since "foo" always returns the result of a call to "bar", we can
// set foo's return property to that of bar. In the case of "two", however,
// even though each return path returns a constant, we don't know
// whether the constants are identical, hence we need to be conservative.
function (mutable ra: &ResultsAnalyzer).derive_return_flags_from_callee(n: ir::Node) -> (ResultPropBits, boolean) {
    if n.op() != ir::OCALLFUNC {
        return (0, false)
    }
    let ce = assert_as<&ir::CallExpr>(n)
    if ce.fun.op() != ir::ONAME {
        return (0, false)
    }
    let called = ir::static_value(ce.fun)
    if called.op() != ir::ONAME {
        return (0, false)
    }
    let cname = ra.name_finder.func_name(called)
    if cname == nil {
        return (0, false)
    }
    let callee_props = props_for_func(cname.func)
    if callee_props == nil {
        return (0, false)
    }
    if callee_props.result_flags.length() != 1 {
        return (0, false)
    }
    return (callee_props.result_flags[0], true)
}
