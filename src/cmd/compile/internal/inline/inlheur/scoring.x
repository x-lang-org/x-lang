// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/scoring.go
module inlheur

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.pgoir
import cmd.compile.internal.types
import cmp
import fmt
import os
import slices
import strconv
import strings

// These constants enumerate the set of possible ways/scenarios
// in which we'll adjust the score of a given callsite.
type ScoreAdjustTyp = uint

// Category 1 adjustments (see above)
const PANIC_PATH_ADJ: ScoreAdjustTyp = 1

const INIT_FUNC_ADJ: ScoreAdjustTyp = 2

const IN_LOOP_ADJ: ScoreAdjustTyp = 4

// Category 2 adjustments (see above).
const PASS_CONST_TO_IF_ADJ: ScoreAdjustTyp = 8

const PASS_CONST_TO_NESTED_IF_ADJ: ScoreAdjustTyp = 16

const PASS_CONCRETE_TO_ITF_CALL_ADJ: ScoreAdjustTyp = 32

const PASS_CONCRETE_TO_NESTED_ITF_CALL_ADJ: ScoreAdjustTyp = 64

const PASS_FUNC_TO_IND_CALL_ADJ: ScoreAdjustTyp = 128

const PASS_FUNC_TO_NESTED_IND_CALL_ADJ: ScoreAdjustTyp = 256

const PASS_INLINABLE_FUNC_TO_IND_CALL_ADJ: ScoreAdjustTyp = 512

const PASS_INLINABLE_FUNC_TO_NESTED_IND_CALL_ADJ: ScoreAdjustTyp = 1024

// Category 3 adjustments.
const RETURN_FEEDS_CONST_TO_IF_ADJ: ScoreAdjustTyp = 2048

const RETURN_FEEDS_FUNC_TO_IND_CALL_ADJ: ScoreAdjustTyp = 4096

const RETURN_FEEDS_INLINABLE_FUNC_TO_IND_CALL_ADJ: ScoreAdjustTyp = 8192

const RETURN_FEEDS_CONCRETE_TO_INTERFACE_CALL_ADJ: ScoreAdjustTyp = 16384

const SENTINEL_SCORE_ADJ: ScoreAdjustTyp = 32768

let mutable adj_values = {
    PANIC_PATH_ADJ: 40,
    INIT_FUNC_ADJ: 20,
    IN_LOOP_ADJ: -5,
    PASS_CONST_TO_IF_ADJ: -20,
    PASS_CONST_TO_NESTED_IF_ADJ: -15,
    PASS_CONCRETE_TO_ITF_CALL_ADJ: -30,
    PASS_CONCRETE_TO_NESTED_ITF_CALL_ADJ: -25,
    PASS_FUNC_TO_IND_CALL_ADJ: -25,
    PASS_FUNC_TO_NESTED_IND_CALL_ADJ: -20,
    PASS_INLINABLE_FUNC_TO_IND_CALL_ADJ: -45,
    PASS_INLINABLE_FUNC_TO_NESTED_IND_CALL_ADJ: -40,
    RETURN_FEEDS_CONST_TO_IF_ADJ: -15,
    RETURN_FEEDS_FUNC_TO_IND_CALL_ADJ: -25,
    RETURN_FEEDS_INLINABLE_FUNC_TO_IND_CALL_ADJ: -40,
    RETURN_FEEDS_CONCRETE_TO_INTERFACE_CALL_ADJ: -25,
}

// setup_score_adjustments interprets the value of the -d=inlscoreadj
// debugging option, if set. The value of this flag is expected to be
// a series of "/"-separated clauses of the form adj1:value1. Example:
// -d=inlscoreadj=inLoopAdj=0/passConstToIfAdj=-99
export function setup_score_adjustments() {
    if base::debug.inl_score_adj == "" {
        return
    }
    {
        let err = parse_score_adj(base::debug.inl_score_adj)
        if err != nil {
            base::fatalf("malformed -d=inlscoreadj argument %q: %v", base::debug.inl_score_adj, err)
        }
    }
}

function adj_string_to_val(s: string) -> (ScoreAdjustTyp, boolean) {
    {
        let mutable adj = 1 as ScoreAdjustTyp
        while adj < SENTINEL_SCORE_ADJ {
            if adj.string() == s {
                return (adj, true)
            }
            adj <<= 1
        }
    }
    return (0, false)
}

function parse_score_adj(val: string) -> Error {
    let clauses = strings::split(val, "/")
    if clauses.length() == 0 {
        return fmt::errorf("no clauses")
    }
    for clause in clauses {
        let elems = strings::split(clause, ":")
        if elems.length() < 2 {
            return fmt::errorf("clause %q: expected colon", clause)
        }
        if elems.length() != 2 {
            return fmt::errorf("clause %q has %d elements, wanted 2", clause, elems.length())
        }
        let (adj, ok) = adj_string_to_val(elems[0])
        if not ok {
            return fmt::errorf("clause %q: unknown adjustment", clause)
        }
        let (val, err) = strconv::atoi(elems[1])
        if err != nil {
            return fmt::errorf("clause %q: malformed value: %v", clause, err)
        }
        adj_values[adj] = val
    }
    return nil
}

function adj_value(x: ScoreAdjustTyp) -> integer {
    {
        let (val, ok) = adj_values[x]
        if ok {
            return val
        } else {
            panic("internal error unregistered adjustment type")
        }
    }
}

let may_must_adj: [struct { may: ScoreAdjustTyp, must: ScoreAdjustTyp }; 4] = [struct { may: ScoreAdjustTyp, must: ScoreAdjustTyp } { may: PASS_CONST_TO_NESTED_IF_ADJ, must: PASS_CONST_TO_IF_ADJ }, struct { may: ScoreAdjustTyp, must: ScoreAdjustTyp } { may: PASS_CONCRETE_TO_NESTED_ITF_CALL_ADJ, must: PASS_CONCRETE_TO_ITF_CALL_ADJ }, struct { may: ScoreAdjustTyp, must: ScoreAdjustTyp } { may: PASS_FUNC_TO_NESTED_IND_CALL_ADJ, must: PASS_FUNC_TO_NESTED_IND_CALL_ADJ }, struct { may: ScoreAdjustTyp, must: ScoreAdjustTyp } { may: PASS_INLINABLE_FUNC_TO_NESTED_IND_CALL_ADJ, must: PASS_INLINABLE_FUNC_TO_IND_CALL_ADJ }]

function is_may(x: ScoreAdjustTyp) -> boolean {
    return may_to_must(x) != 0
}

function is_must(x: ScoreAdjustTyp) -> boolean {
    return must_to_may(x) != 0
}

function may_to_must(x: ScoreAdjustTyp) -> ScoreAdjustTyp {
    for v in may_must_adj {
        if x == v.may {
            return v.must
        }
    }
    return 0
}

function must_to_may(x: ScoreAdjustTyp) -> ScoreAdjustTyp {
    for v in may_must_adj {
        if x == v.must {
            return v.may
        }
    }
    return 0
}

// CallSite.compute_call_site_score takes a given call site whose ir node is
// 'call' and callee function is 'callee' and with previously computed
// call site properties 'csflags', then computes a score for the
// callsite that combines the size cost of the callee with heuristics
// based on previously computed argument and function properties,
// then stores the score and the adjustment mask in the appropriate
// fields in 'cs'
function (mutable cs: &CallSite).compute_call_site_score(csa: &CallSiteAnalyzer, callee_props: &FuncProps) {
    let mutable callee = cs.callee
    let csflags = cs.flags
    let mutable call = cs.call
    let mutable score = callee.inl.cost as integer
    let mutable tmask: ScoreAdjustTyp = 0
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= scoring call to %s at %s , initial=%d\n", callee.sym().name, fmt_full_pos(call.mini_expr.mini_node.pos()), score)
    }
    if csflags & CALL_SITE_ON_PANIC_PATH != 0 {
        (score, tmask) = adjust_score(PANIC_PATH_ADJ, score, tmask)
    }
    if csflags & CALL_SITE_IN_INIT_FUNC != 0 {
        (score, tmask) = adjust_score(INIT_FUNC_ADJ, score, tmask)
    }
    if csflags & CALL_SITE_IN_LOOP != 0 {
        (score, tmask) = adjust_score(IN_LOOP_ADJ, score, tmask)
    }
    if callee_props == nil {
        (cs.score, cs.score_mask) = (score, tmask)
        return
    }
    let mutable callee_recvr_parms = callee.type().recv_params()
    for idx in 0..<call.args.length() {
        if callee_recvr_parms[idx].sym == nil or callee_recvr_parms[idx].sym.is_blank() {
            continue
        }
        let arg = call.args[idx]
        let pflag = callee_props.param_flags[idx]
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= arg %d of %d: val %v flags=%s\n", idx, call.args.length(), arg, pflag.string())
        }
        if cs.arg_props.length() == 0 {
            continue
        }
        let arg_props = cs.arg_props[idx]
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= arg %d props %s value %v\n", idx, arg_props.string(), arg)
        }
        if arg_props & ACTUAL_EXPR_CONSTANT != 0 {
            if pflag & PARAM_MAY_FEED_IF_OR_SWITCH != 0 {
                (score, tmask) = adjust_score(PASS_CONST_TO_NESTED_IF_ADJ, score, tmask)
            }
            if pflag & PARAM_FEEDS_IF_OR_SWITCH != 0 {
                (score, tmask) = adjust_score(PASS_CONST_TO_IF_ADJ, score, tmask)
            }
        }
        if arg_props & ACTUAL_EXPR_IS_CONCRETE_CONV_IFACE != 0 {
            if pflag & PARAM_MAY_FEED_INTERFACE_METHOD_CALL != 0 {
                (score, tmask) = adjust_score(PASS_CONCRETE_TO_NESTED_ITF_CALL_ADJ, score, tmask)
            }
            if pflag & PARAM_FEEDS_INTERFACE_METHOD_CALL != 0 {
                (score, tmask) = adjust_score(PASS_CONCRETE_TO_ITF_CALL_ADJ, score, tmask)
            }
        }
        if arg_props & (ACTUAL_EXPR_IS_FUNC | ACTUAL_EXPR_IS_INLINABLE_FUNC) != 0 {
            let mutable mayadj = PASS_FUNC_TO_NESTED_IND_CALL_ADJ
            let mutable mustadj = PASS_FUNC_TO_IND_CALL_ADJ
            if arg_props & ACTUAL_EXPR_IS_INLINABLE_FUNC != 0 {
                mayadj = PASS_INLINABLE_FUNC_TO_NESTED_IND_CALL_ADJ
                mustadj = PASS_INLINABLE_FUNC_TO_IND_CALL_ADJ
            }
            if pflag & PARAM_MAY_FEED_INDIRECT_CALL != 0 {
                (score, tmask) = adjust_score(mayadj, score, tmask)
            }
            if pflag & PARAM_FEEDS_INDIRECT_CALL != 0 {
                (score, tmask) = adjust_score(mustadj, score, tmask)
            }
        }
    }
    (cs.score, cs.score_mask) = (score, tmask)
}

function adjust_score(typ: ScoreAdjustTyp, mutable score: integer, mutable mask: ScoreAdjustTyp) -> (integer, ScoreAdjustTyp) {
    if is_must(typ) {
        if mask & typ != 0 {
            return (score, mask)
        }
        let may = must_to_may(typ)
        if mask & may != 0 {
            score -= adj_value(may)
            mask &= ~may
        }
    } else if is_may(typ) {
        let must = may_to_must(typ)
        if mask & (must | typ) != 0 {
            return (score, mask)
        }
    }
    if mask & typ == 0 {
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= applying adj %d for %s\n", adj_value(typ), typ.string())
        }
        score += adj_value(typ)
        mask |= typ
    }
    return (score, mask)
}

let mutable result_flag_to_positive_adj: {ResultPropBits: ScoreAdjustTyp} = nil

let mutable param_flag_to_positive_adj: {ParamPropBits: ScoreAdjustTyp} = nil

function setup_flag_to_adj_maps() {
    result_flag_to_positive_adj = {
        RESULT_IS_ALLOCATED_MEM: RETURN_FEEDS_CONCRETE_TO_INTERFACE_CALL_ADJ,
        RESULT_ALWAYS_SAME_FUNC: RETURN_FEEDS_FUNC_TO_IND_CALL_ADJ,
        RESULT_ALWAYS_SAME_CONSTANT: RETURN_FEEDS_CONST_TO_IF_ADJ,
    }
    param_flag_to_positive_adj = {
        PARAM_MAY_FEED_INTERFACE_METHOD_CALL: PASS_CONCRETE_TO_NESTED_ITF_CALL_ADJ,
        PARAM_FEEDS_INTERFACE_METHOD_CALL: PASS_CONCRETE_TO_ITF_CALL_ADJ,
        PARAM_MAY_FEED_INDIRECT_CALL: PASS_INLINABLE_FUNC_TO_NESTED_IND_CALL_ADJ,
        PARAM_FEEDS_INDIRECT_CALL: PASS_INLINABLE_FUNC_TO_IND_CALL_ADJ,
    }
}

// largest_negative_score_adjustment tries to estimate the largest possible
// negative score adjustment that could be applied to a call of the
// function with the specified props. Example:
// func foo() {                  func bar(x int, p *int) int {
// ...                          if x < 0 { *p = x }
// }                               return 99
// }
// Function 'foo' above on the left has no interesting properties,
// thus as a result the most we'll adjust any call to is the value for
// "call in loop". If the calculated cost of the function is 150, and
// the in-loop adjustment is 5 (for example), then there is not much
// point treating it as inlinable. On the other hand "bar" has a param
// property (parameter "x" feeds unmodified to an "if" statement) and
// a return property (always returns same constant) meaning that a
// given call _could_ be rescored down as much as -35 points-- thus if
// the size of "bar" is 100 (for example) then there is at least a
// chance that scoring will enable inlining.
export function largest_negative_score_adjustment(fn: &ir::Func, props: &FuncProps) -> integer {
    if result_flag_to_positive_adj == nil {
        setup_flag_to_adj_maps()
    }
    let mutable tmask: ScoreAdjustTyp = 0
    let mutable score = adj_values[IN_LOOP_ADJ]
    for pf in props.param_flags {
        {
            let (adj, ok) = param_flag_to_positive_adj[pf]
            if ok {
                (score, tmask) = adjust_score(adj, score, tmask)
            }
        }
    }
    for rf in props.result_flags {
        {
            let (adj, ok) = result_flag_to_positive_adj[rf]
            if ok {
                (score, tmask) = adjust_score(adj, score, tmask)
            }
        }
    }
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= largestScore(%v) is %d\n", fn, score)
    }
    return score
}

// call_site_tab contains entries for each call in the function
// currently being processed by InlineCalls; this variable will either
// be set to 'cstabCache' below (for non-inlinable routines) or to the
// local 'cstab' entry in the fnInlHeur object for inlinable routines.
// NOTE: this assumes that inlining operations are happening in a serial,
// single-threaded fashion,f which is true today but probably won't hold
// in the future (for example, we might want to score the callsites
// in multiple functions in parallel); if the inliner evolves in this
// direction we'll need to come up with a different approach here.
let mutable call_site_tab: CallSiteTab = nil

// score_calls_cache caches a call site table and call site list between
// invocations of ScoreCalls so that we can reuse previously allocated
// storage.
let mutable score_calls_cache = ScoreCallsCacheType {}

struct ScoreCallsCacheType {
    tab: CallSiteTab,
    csl: [&CallSite],
}

// score_calls assigns numeric scores to each of the callsites in
// function 'fn'; the lower the score, the more helpful we think it
// will be to inline.
// Unlike a lot of the other inline heuristics machinery, callsite
// scoring can't be done as part of the CanInline call for a function,
// due to fact that we may be working on a non-trivial SCC. So for
// example with this SCC:
// func foo(x int) {           func bar(x int, f func()) {
// if x != 0 {                  f()
// bar(x, func(){})           foo(x-1)
// }                         }
// }
// We don't want to perform scoring for the 'foo' call in "bar" until
// after foo has been analyzed, but it's conceivable that CanInline
// might visit bar before foo for this SCC.
export function score_calls(fn: &ir::Func) {
    if fn.body.length() == 0 {
        return
    }
    enable_debug_trace_if_env()
    let name_finder = new_name_finder(fn)
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= ScoreCalls(%v)\n", ir::func_name(fn))
    }
    let mutable cstab: CallSiteTab = nil
    {
        let (func_inl_heur, ok) = fpmap[fn]
        if ok {
            cstab = func_inl_heur.cstab
        } else {
            if score_calls_cache.tab.length() != 0 {
                panic("missing call to ScoreCallsCleanup")
            }
            if score_calls_cache.tab == nil {
                score_calls_cache.tab = CallSiteTab::new()
            }
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= building cstab for non-inl func %s\n", ir::func_name(fn))
            }
            cstab = compute_call_site_table(fn, fn.body, score_calls_cache.tab, nil, 0, name_finder)
        }
    }
    let mutable csa = make_call_site_analyzer(fn)
    const DO_CALL_RESULTS = true
    csa.score_calls_region(fn, fn.body, cstab, DO_CALL_RESULTS, nil)
    disable_debug_trace()
}

// CallSiteAnalyzer.score_calls_region assigns numeric scores to each of the callsites in
// region 'region' within function 'fn'. This can be called on
// an entire function, or with 'region' set to a chunk of
// code corresponding to an inlined call.
function (mutable csa: &CallSiteAnalyzer).score_calls_region(fn: &ir::Func, region: ir::Nodes, cstab: CallSiteTab, do_call_results: boolean, mutable ic: &ir::InlinedCallExpr) {
    if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
        fmt::fprintf(os::stderr, "=-= scoreCallsRegion(%v, %s) len(cstab)=%d\n", ir::func_name(fn), region[0].op().string(), cstab.length())
    }
    let mutable csl = score_calls_cache.csl[..<0]
    for cs in cstab.values() {
        csl = csl.appending(cs)
    }
    score_calls_cache.csl = csl[..<0]
    slices::sort_func(csl, function(a: &CallSite, b: &CallSite) -> integer {
        return cmp::compare(a.id, b.id)
    })
    let mutable result_name_tab: {&ir::Name: ResultPropAndCS} = nil
    for cs in csl {
        let mutable cprops: &FuncProps = nil
        let mutable fihcprops = false
        let mutable desercprops = false
        {
            let (func_inl_heur, ok) = fpmap[cs.callee]
            if ok {
                cprops = func_inl_heur.props
                fihcprops = true
            } else if cs.callee.inl != nil {
                cprops = deserialize_from_string(cs.callee.inl.properties)
                desercprops = true
            } else {
                if base::debug.dump_inl_func_props != "" {
                    fmt::fprintf(os::stderr, "=-= *** unable to score call to %s from %s\n", cs.callee.sym().name, fmt_full_pos(cs.call.mini_expr.mini_node.pos()))
                    panic("should never happen")
                } else {
                    continue
                }
            }
        }
        cs.compute_call_site_score(csa, cprops)
        if do_call_results {
            if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
                fmt::fprintf(os::stderr, "=-= examineCallResults at %s: flags=%d score=%d funcInlHeur=%v deser=%v\n", fmt_full_pos(cs.call.mini_expr.mini_node.pos()), cs.flags, cs.score, fihcprops, desercprops)
            }
            result_name_tab = csa.examine_call_results(cs, result_name_tab)
        }
        if DEBUG_TRACE & DEBUG_TRACE_SCORING != 0 {
            fmt::fprintf(os::stderr, "=-= scoring call at %s: flags=%d score=%d funcInlHeur=%v deser=%v\n", fmt_full_pos(cs.call.mini_expr.mini_node.pos()), cs.flags, cs.score, fihcprops, desercprops)
        }
    }
    if result_name_tab != nil {
        csa.rescore_based_on_call_result_uses(fn, result_name_tab, cstab)
    }
    disable_debug_trace()
    if ic != nil and call_site_tab != nil {
        {
            let err = call_site_tab.merge(cstab)
            if err != nil {
                base::fatalf_at(ic.mini_expr.mini_node.pos(), "%v", err)
            }
        }
    } else {
        call_site_tab = cstab
    }
}

// score_calls_cleanup resets the state of the callsite cache
// once ScoreCalls is done with a function.
export function score_calls_cleanup() {
    if base::debug.dump_inl_call_site_scores != 0 {
        if all_call_sites == nil {
            all_call_sites = CallSiteTab::new()
        }
        for (call, cs) in call_site_tab {
            all_call_sites[call] = cs
        }
    }
    score_calls_cache.tab.clear()
}

// get_call_site_score returns the previously calculated score for call
// within fn.
export function get_call_site_score(fn: &ir::Func, call: &ir::CallExpr) -> (integer, boolean) {
    {
        let (func_inl_heur, ok) = fpmap[fn]
        if ok {
            {
                let (cs, ok) = func_inl_heur.cstab[call]
                if ok {
                    return (cs.score, true)
                }
            }
        }
    }
    {
        let (cs, ok) = call_site_tab[call]
        if ok {
            return (cs.score, true)
        }
    }
    return (0, false)
}

// budget_expansion returns the amount to relax/expand the base
// inlining budget when the new inliner is turned on; the inliner
// will add the returned value to the hairiness budget.
// Background: with the new inliner, the score for a given callsite
// can be adjusted down by some amount due to heuristics, however we
// won't know whether this is going to happen until much later after
// the CanInline call. This function returns the amount to relax the
// budget initially (to allow for a large score adjustment); later on
// in RevisitInlinability we'll look at each individual function to
// demote it if needed.
export function budget_expansion(max_budget: int32) -> int32 {
    if base::debug.inl_budget_slack != 0 {
        return base::debug.inl_budget_slack as int32
    }
    return max_budget
}

let mutable all_call_sites: CallSiteTab = nil

// dump_inl_call_site_scores is invoked by the inliner if the debug flag
// "-d=dumpinlcallsitescores" is set; it dumps out a human-readable
// summary of all (potentially) inlinable callsites in the package,
// along with info on call site scoring and the adjustments made to a
// given score. Here profile is the PGO profile in use (may be
// nil), budgetCallback is a callback that can be invoked to find out
// the original pre-adjustment hairiness limit for the function, and
// inlineHotMaxBudget is the constant of the same name used in the
// inliner. Sample output lines:
// Score  Adjustment  Status  Callee  CallerPos ScoreFlags
// 115    40          DEMOTED cmd/compile/internal/abi.(*ABIParamAssignment).Offset     expand_calls.go:1679:14|6       panicPathAdj
// 76     -5n         PROMOTED runtime.persistentalloc   mcheckmark.go:48:45|3   inLoopAdj
// 201    0           --- PGO  unicode.DecodeRuneInString        utf8.go:312:30|1
// 7      -5          --- PGO  internal/abi.Name.DataChecked     type.go:625:22|0        inLoopAdj
// In the dump above, "Score" is the final score calculated for the
// callsite, "Adjustment" is the amount added to or subtracted from
// the original hairiness estimate to form the score. "Status" shows
// whether anything changed with the site -- did the adjustment bump
// it down just below the threshold ("PROMOTED") or instead bump it
// above the threshold ("DEMOTED"); this will be blank ("---") if no
// threshold was crossed as a result of the heuristics. Note that
// "Status" also shows whether PGO was involved. "Callee" is the name
// of the function called, "CallerPos" is the position of the
// callsite, and "ScoreFlags" is a digest of the specific properties
// we used to make adjustments to callsite score via heuristics.
export function dump_inl_call_site_scores(profile: &pgoir::Profile, budget_callback: (&ir::Func, &pgoir::Profile) -> (int32, boolean)) {
    let mutable indirectly_due_to_promotion: (&CallSite) -> boolean = nil
    indirectly_due_to_promotion = function(cs: &CallSite) -> boolean {
        let (bud, _) = budget_callback(cs.callee, profile)
        let hairyval = cs.callee.inl.cost
        let score = cs.score as int32
        if hairyval > bud and score <= bud {
            return true
        }
        if cs.parent != nil {
            return indirectly_due_to_promotion(cs.parent)
        }
        return false
    }
    let genstatus = function(cs: &CallSite) -> string {
        let hairyval = cs.callee.inl.cost
        let (bud, is_pgo) = budget_callback(cs.callee, profile)
        let score = cs.score as int32
        let mutable st = "---"
        let mutable expinl = false
        when {
            hairyval <= bud and score <= bud => {
                expinl = true
            }
            hairyval > bud and score > bud => {
            }
            hairyval > bud and score <= bud => {
                st = "PROMOTED"
                expinl = true
            }
            hairyval <= bud and score > bud => {
                st = "DEMOTED"
            }
        }
        let inlined = cs.aux & CS_AUX_INLINED != 0
        let mutable indprom = false
        if cs.parent != nil {
            indprom = indirectly_due_to_promotion(cs.parent)
        }
        if inlined and indprom {
            st += "|INDPROM"
        }
        if inlined and not expinl {
            st += "|[NI?]"
        } else if not inlined and expinl {
            st += "|[IN?]"
        }
        if is_pgo {
            st += "|PGO"
        }
        return st
    }
    if base::debug.dump_inl_call_site_scores != 0 {
        let mutable sl: [&CallSite] = nil
        for cs in all_call_sites.values() {
            sl = sl.appending(cs)
        }
        slices::sort_func(sl, function(a: &CallSite, b: &CallSite) -> integer {
            if a.score != b.score {
                return cmp::compare(a.score, b.score)
            }
            let fni = ir::pkg_func_name(a.callee)
            let fnj = ir::pkg_func_name(b.callee)
            if fni != fnj {
                return cmp::compare(fni, fnj)
            }
            let ecsi = encode_call_site_key(a)
            let ecsj = encode_call_site_key(b)
            return cmp::compare(ecsi, ecsj)
        })
        let mkname = function(mutable fn: &ir::Func) -> string {
            let mutable n: string = ""
            if fn == nil or fn.nname == nil {
                return "<nil>"
            }
            if fn.sym().pkg == types::local_pkg {
                n = "·" + fn.sym().name
            } else {
                n = ir::pkg_func_name(fn)
            }
            if n.length() <= 64 {
                return n
            }
            return n[..<32] + "..." + n[n.length() - 32..<n.length()]
        }
        if sl.length() != 0 {
            fmt::fprintf(os::stdout, "# scores for package %s\n", types::local_pkg.path)
            fmt::fprintf(os::stdout, "# Score  Adjustment  Status  Callee  CallerPos Flags ScoreFlags\n")
        }
        for cs in sl {
            let hairyval = cs.callee.inl.cost
            let adj = (cs.score as int32) - hairyval
            let nm = mkname(cs.callee)
            let ecc = encode_call_site_key(cs)
            fmt::fprintf(os::stdout, "%d  %d\t%s\t%s\t%s\t%s\n", cs.score, adj, genstatus(cs), nm, ecc, cs.score_mask.string())
        }
    }
}
