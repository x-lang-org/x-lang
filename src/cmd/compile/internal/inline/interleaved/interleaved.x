// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package interleaved implements the interleaved devirtualization and
// inlining pass.

// Translated from go1.27.5 src/cmd/compile/internal/inline/interleaved/interleaved.go
module interleaved

import cmd.compile.internal.base
import cmd.compile.internal.devirtualize
import cmd.compile.internal.inline
import cmd.compile.internal.inline.inlheur
import cmd.compile.internal.ir
import cmd.compile.internal.pgoir
import cmd.compile.internal.typecheck
import fmt

// devirtualize_and_inline_package interleaves devirtualization and inlining on
// all functions within pkg.
export function devirtualize_and_inline_package(pkg: &ir::Package, profile: &pgoir::Profile) {
    if base::flag.w > 1 {
        for fn in typecheck::target.funcs {
            let s = fmt::sprintf("\nbefore devirtualize-and-inline %v", fn.sym())
            ir::dump_list(s, fn.body)
        }
    }
    if profile != nil and base::debug.pgo_devirtualize > 0 {
        ir::visit_funcs_bottom_up(typecheck::target.funcs, function(list: [&ir::Func], recursive: boolean) {
            for fn in list {
                devirtualize::profile_guided(fn, profile)
            }
        })
        ir::cur_func = nil
    }
    if base::flag.lower_l != 0 {
        inlheur::setup_score_adjustments()
    }
    let mutable inl_profile: &pgoir::Profile = nil
    if base::debug.pgo_inline != 0 {
        inl_profile = profile
    }
    inline::can_inline_funcs(pkg.funcs, inl_profile)
    let mutable inl_state = ({&ir::Func: &InlClosureState})::new()
    let callee_use_counts = ({&ir::Func: integer})::new()
    let mutable state = devirtualize::State {}
    for fn in typecheck::target.funcs {
        let big_caller = base::flag.lower_l != 0 and inline::is_big_func(fn)
        if big_caller and base::flag.lower_m > 1 {
            fmt::printf("%v: function %v considered 'big'; reducing max cost of inlinees\n", ir::line(fn), fn)
        }
        let mutable s = &InlClosureState {
            big_caller: big_caller,
            profile: profile,
            fn: fn,
            call_sites: ({&ir::ParenExpr: boolean})::new(),
            use_counts: callee_use_counts,
        }
        s.parenthesize()
        inl_state[fn] = s
        for i in 0..<s.parens.length() {
            s.resolve(&state, i)
        }
    }
    ir::visit_funcs_bottom_up(typecheck::target.funcs, function(list: [&ir::Func], recursive: boolean) {
        let mutable any_inline_heuristics = false
        for fn in list {
            if base::flag.lower_l != 0 {
                if inlheur::enabled() and not fn.wrapper() {
                    inlheur::score_calls(fn)
                    any_inline_heuristics = true
                }
                if base::debug.dump_inl_func_props != "" and not fn.wrapper() {
                    inlheur::dump_func_props(fn, base::debug.dump_inl_func_props)
                }
            }
        }
        if any_inline_heuristics {
            defer inlheur::score_calls_cleanup()
        }
        let mutable done = false
        while not done {
            done = true
            for fn in list {
                let mutable s = inl_state[fn]
                ir::with_func(fn, function() {
                    let mutable l1 = s.parens.length()
                    let mutable l0 = 0
                    loop {
                        {
                            let mutable i = l0
                            while i < l1 {
                                let mutable paren = s.parens[i]
                                {
                                    let (orig_call, inlined_call) = s.edit(&state, i)
                                    if inlined_call != nil {
                                        paren.x = inlined_call
                                        ir::edit_children(inlined_call, s.mark)
                                        state.inlined_call(s.fn, orig_call, inlined_call)
                                        done = false
                                    }
                                }
                                i += 1
                            }
                        }
                        (l0, l1) = (l1, s.parens.length())
                        if l0 == l1 {
                            break
                        }
                        {
                            let mutable i = l0
                            while i < l1 {
                                s.resolve(&state, i)
                                i += 1
                            }
                        }
                    }
                })
            }
        }
    })
    ir::cur_func = nil
    if base::flag.lower_l != 0 {
        if base::debug.dump_inl_func_props != "" {
            inlheur::dump_func_props(nil, base::debug.dump_inl_func_props)
        }
        if inlheur::enabled() {
            inline::post_process_call_sites(inl_profile)
            inlheur::tear_down()
        }
    }
    for fn in typecheck::target.funcs {
        inl_state[fn].unparenthesize()
    }
}

// devirtualize_and_inline_func interleaves devirtualization and inlining
// on a single function.
export function devirtualize_and_inline_func(mutable fn: &ir::Func, profile: &pgoir::Profile) {
    ir::with_func(fn, function() {
        if base::flag.lower_l != 0 {
            if inlheur::enabled() and not fn.wrapper() {
                inlheur::score_calls(fn)
                defer inlheur::score_calls_cleanup()
            }
            if base::debug.dump_inl_func_props != "" and not fn.wrapper() {
                inlheur::dump_func_props(fn, base::debug.dump_inl_func_props)
            }
        }
        let big_caller = base::flag.lower_l != 0 and inline::is_big_func(fn)
        if big_caller and base::flag.lower_m > 1 {
            fmt::printf("%v: function %v considered 'big'; reducing max cost of inlinees\n", ir::line(fn), fn)
        }
        let mutable s = &InlClosureState {
            big_caller: big_caller,
            profile: profile,
            fn: fn,
            call_sites: ({&ir::ParenExpr: boolean})::new(),
            use_counts: ({&ir::Func: integer})::new(),
        }
        s.parenthesize()
        s.fixpoint()
        s.unparenthesize()
    })
}

struct CallSite {
    fn: &ir::Func,
    which_paren: integer,
}

struct InlClosureState {
    fn: &ir::Func,
    profile: &pgoir::Profile,
    call_sites: {&ir::ParenExpr: boolean},
    resolved: [&ir::Func],
    use_counts: {&ir::Func: integer},
    parens: [&ir::ParenExpr],
    big_caller: boolean,
}

// InlClosureState.resolve attempts to resolve a call to a potentially inlineable callee
// and updates use counts on the callees.  Returns the call site count
// for that callee.
function (mutable s: &InlClosureState).resolve(state: &devirtualize::State, i: integer) -> (&ir::Func, integer) {
    let p = s.parens[i]
    if i < s.resolved.length() {
        {
            let callee = s.resolved[i]
            if callee != nil {
                return (callee, s.use_counts[callee])
            }
        }
    }
    let n = p.x
    let (call, ok) = try_as<&ir::CallExpr>(n)
    if not ok {
        return (nil, -1)
    }
    devirtualize::static_call(state, call)
    {
        let callee = inline::inline_call_target(s.fn, call, s.profile)
        if callee != nil {
            while s.resolved.length() <= i {
                s.resolved = s.resolved.appending(nil)
            }
            s.resolved[i] = callee
            let c = s.use_counts[callee] + 1
            s.use_counts[callee] = c
            return (callee, c)
        }
    }
    return (nil, 0)
}

function (mutable s: &InlClosureState).edit(state: &devirtualize::State, i: integer) -> (&ir::CallExpr, &ir::InlinedCallExpr) {
    let n = s.parens[i].x
    let (call, ok) = try_as<&ir::CallExpr>(n)
    if not ok {
        return (nil, nil)
    }
    let (callee, count) = s.resolve(state, i)
    if count <= 0 {
        return (nil, nil)
    }
    {
        let inl_call = inline::try_inline_call(s.fn, call, s.big_caller, s.profile, count == 1 and callee.closure_parent != nil)
        if inl_call != nil {
            return (call, inl_call)
        }
    }
    return (nil, nil)
}

// Mark inserts parentheses, and is called repeatedly.
// These inserted parentheses mark the call sites where
// inlining will be attempted.
function (mutable s: &InlClosureState).mark(mutable n: ir::Node) -> ir::Node {
    let (mutable p, _) = try_as<&ir::ParenExpr>(n)
    if p != nil and s.call_sites[p] {
        return n
    }
    if p != nil {
        n = p.x
    }
    let ok = match(n)
    {
        let (t, ok) = try_as<&ir::TailCallStmt>(n)
        if ok {
            ir::edit_children(t.call, s.mark)
        } else {
            ir::edit_children(n, s.mark)
        }
    }
    if ok {
        if p == nil {
            p = ir::new_paren_expr(n.pos(), n)
            p.mini_expr.set_type(n.type())
            p.mini_expr.mini_node.set_typecheck(n.typecheck())
            s.call_sites[p] = true
        }
        s.parens = s.parens.appending(p)
        n = p
    } else if p != nil {
        n = p
    }
    return n
}

// InlClosureState.parenthesize applies s.mark to all the nodes within
// s.fn to mark calls and simplify rewriting them in place.
function (s: &InlClosureState).parenthesize() {
    ir::edit_children(s.fn, s.mark)
}

function (s: &InlClosureState).unparenthesize() {
    if s == nil {
        return
    }
    if s.parens.length() == 0 {
        return
    }
    let mutable unparen: (ir::Node) -> ir::Node = nil
    unparen = function(mutable n: ir::Node) -> ir::Node {
        {
            let (paren, ok) = try_as<&ir::ParenExpr>(n)
            if ok {
                n = paren.x
            }
        }
        ir::edit_children(n, unparen)
        return n
    }
    ir::edit_children(s.fn, unparen)
}

// InlClosureState.fixpoint repeatedly edits a function until it stabilizes, returning
// whether anything changed in any of the fixpoint iterations.
// It applies s.edit(n) to each node n within the parentheses in s.parens.
// If s.edit(n) returns nil, no change is made. Otherwise, the result
// replaces n in fn's body, and fixpoint iterates at least once more.
// After an iteration where all edit calls return nil, fixpoint
// returns.
function (mutable s: &InlClosureState).fixpoint() -> boolean {
    let mutable changed = false
    let mutable state = devirtualize::State {}
    ir::with_func(s.fn, function() {
        let mutable done = false
        while not done {
            done = true
            {
                let mutable i = 0
                while i < s.parens.length() {
                    let mutable paren = s.parens[i]
                    {
                        let (orig_call, inlined_call) = s.edit(&state, i)
                        if inlined_call != nil {
                            paren.x = inlined_call
                            ir::edit_children(inlined_call, s.mark)
                            state.inlined_call(s.fn, orig_call, inlined_call)
                            done = false
                            changed = true
                        }
                    }
                    i += 1
                }
            }
        }
    })
    return changed
}

function match(n: ir::Node) -> boolean {
    when n is {
        &ir::CallExpr => {
            return true
        }
        &ir::TailCallStmt as n => {
            n.call.no_inline = true
        }
    }
    return false
}
