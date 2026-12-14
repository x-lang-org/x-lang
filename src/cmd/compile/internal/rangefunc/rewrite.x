// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package rangefunc rewrites range-over-func to code that doesn't use range-over-funcs.
// Rewriting the construct in the front end, before noder, means the functions generated during
// the rewrite are available in a noder-generated representation for inlining by the back end.
// 
// # Theory of Operation
// 
// The basic idea is to rewrite
// 
// for x := range f {
// ...
// }
// 
// into
// 
// f(func(x T) bool {
// ...
// })
// 
// But it's not usually that easy.
// 
// # Range variables
// 
// For a range not using :=, the assigned variables cannot be function parameters
// in the generated body function. Instead, we allocate fake parameters and
// start the body with an assignment. For example:
// 
// for expr1, expr2 = range f {
// ...
// }
// 
// becomes
// 
// f(func(#p1 T1, #p2 T2) bool {
// expr1, expr2 = #p1, #p2
// ...
// })
// 
// (All the generated variables have a # at the start to signal that they
// are internal variables when looking at the generated code in a
// debugger. Because variables have all been resolved to the specific
// objects they represent, there is no danger of using plain "p1" and
// colliding with a Go variable named "p1"; the # is just nice to have,
// not for correctness.)
// 
// It can also happen that there are fewer range variables than function
// arguments, in which case we end up with something like
// 
// f(func(x T1, _ T2) bool {
// ...
// })
// 
// or
// 
// f(func(#p1 T1, #p2 T2, _ T3) bool {
// expr1, expr2 = #p1, #p2
// ...
// })
// 
// # Return
// 
// If the body contains a "break", that break turns into "return false",
// to tell f to stop. And if the body contains a "continue", that turns
// into "return true", to tell f to proceed with the next value.
// Those are the easy cases.
// 
// If the body contains a return or a break/continue/goto L, then we need
// to rewrite that into code that breaks out of the loop and then
// triggers that control flow. In general we rewrite
// 
// for x := range f {
// ...
// }
// 
// into
// 
// {
// var #next int
// f(func(x T1) bool {
// ...
// return true
// })
// ... check #next ...
// }
// 
// The variable #next is an integer code that says what to do when f
// returns. Each difficult statement sets #next and then returns false to
// stop f.
// 
// A plain "return" rewrites to {#next = -1; return false}.
// The return false breaks the loop. Then when f returns, the "check
// #next" section includes
// 
// if #next == -1 { return }
// 
// which causes the return we want.
// 
// Return with arguments is more involved, and has to deal with
// corner cases involving panic, defer, and recover.  The results
// of the enclosing function or closure are rewritten to give them
// names if they don't have them already, and the names are assigned
// at the return site.
// 
// func foo() (#rv1 A, #rv2 B) {
// 
// {
// var (
// #next int
// )
// f(func(x T1) bool {
// ...
// {
// // return a, b
// #rv1, #rv2 = a, b
// #next = -1
// return false
// }
// ...
// return true
// })
// if #next == -1 { return }
// }
// 
// # Checking
// 
// To permit checking that an iterator is well-behaved -- that is, that
// it does not call the loop body again after it has returned false or
// after the entire loop has exited (it might retain a copy of the body
// function, or pass it to another goroutine) -- each generated loop has
// its own #stateK variable that is used to check for permitted call
// patterns to the yield function for a loop body.
// 
// The state values are:
// 
// abi.RF_DONE = 0      // body of loop has exited in a non-panic way
// abi.RF_READY = 1     // body of loop has not exited yet, is not running
// abi.RF_PANIC = 2     // body of loop is either currently running, or has panicked
// abi.RF_EXHAUSTED = 3 // iterator function call, e.g. f(func(x t){...}), returned so the sequence is "exhausted".
// 
// abi.RF_MISSING_PANIC = 4 // used to report errors.
// 
// The value of #stateK transitions
// (1) before calling the iterator function,
// 
// var #stateN = abi.RF_READY
// 
// (2) after the iterator function call returns,
// 
// if #stateN == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #stateN = abi.RF_EXHAUSTED
// 
// (3) at the beginning of the iteration of the loop body,
// 
// if #stateN != abi.RF_READY { #stateN = abi.RF_PANIC ; runtime.panicrangestate(#stateN) }
// #stateN = abi.RF_PANIC
// // This is slightly rearranged below for better code generation.
// 
// (4) when loop iteration continues,
// 
// #stateN = abi.RF_READY
// [return true]
// 
// (5) when control flow exits the loop body.
// 
// #stateN = abi.RF_DONE
// [return false]
// 
// For example:
// 
// for x := range f {
// ...
// if ... { break }
// ...
// }
// 
// becomes
// 
// {
// var #state1 = abi.RF_READY
// f(func(x T1) bool {
// if #state1 != abi.RF_READY { #state1 = abi.RF_PANIC; runtime.panicrangestate(#state1) }
// #state1 = abi.RF_PANIC
// ...
// if ... { #state1 = abi.RF_DONE ; return false }
// ...
// #state1 = abi.RF_READY
// return true
// })
// if #state1 == abi.RF_PANIC {
// // the code for the loop body did not return normally
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state1 = abi.RF_EXHAUSTED
// }
// 
// # Nested Loops
// 
// So far we've only considered a single loop. If a function contains a
// sequence of loops, each can be translated individually. But loops can
// be nested. It would work to translate the innermost loop and then
// translate the loop around it, and so on, except that there'd be a lot
// of rewriting of rewritten code and the overall traversals could end up
// taking time quadratic in the depth of the nesting. To avoid all that,
// we use a single rewriting pass that handles a top-most range-over-func
// loop and all the range-over-func loops it contains at the same time.
// 
// If we need to return from inside a doubly-nested loop, the rewrites
// above stay the same, but the check after the inner loop only says
// 
// if #next < 0 { return false }
// 
// to stop the outer loop so it can do the actual return. That is,
// 
// for range f {
// for range g {
// ...
// return a, b
// ...
// }
// }
// 
// becomes
// 
// {
// var (
// #next int
// )
// var #state1 = abi.RF_READY
// f(func() bool {
// if #state1 != abi.RF_READY { #state1 = abi.RF_PANIC; runtime.panicrangestate(#state1) }
// #state1 = abi.RF_PANIC
// var #state2 = abi.RF_READY
// g(func() bool {
// if #state2 != abi.RF_READY { #state2 = abi.RF_PANIC; runtime.panicrangestate(#state2) }
// ...
// {
// // return a, b
// #rv1, #rv2 = a, b
// #next = -1
// #state2 = abi.RF_DONE
// return false
// }
// ...
// #state2 = abi.RF_READY
// return true
// })
// if #state2 == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state2 = abi.RF_EXHAUSTED
// if #next < 0 {
// #state1 = abi.RF_DONE
// return false
// }
// #state1 = abi.RF_READY
// return true
// })
// if #state1 == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state1 = abi.RF_EXHAUSTED
// if #next == -1 {
// return
// }
// }
// 
// # Labeled break/continue of range-over-func loops
// 
// For a labeled break or continue of an outer range-over-func, we
// use positive #next values.
// 
// Any such labeled break or continue
// really means "do N breaks" or "do N breaks and 1 continue".
// 
// The positive #next value tells which level of loop N to target
// with a break or continue, where perLoopStep*N means break out of
// level N and perLoopStep*N-1 means continue into level N.  The
// outermost loop has level 1, therefore #next == perLoopStep means
// to break from the outermost loop, and #next == perLoopStep-1 means
// to continue the outermost loop.
// 
// Loops that might need to propagate a labeled break or continue
// add one or both of these to the #next checks:
// 
// // N == depth of this loop, one less than the one just exited.
// if #next != 0 {
// if #next >= perLoopStep*N-1 { // break or continue this loop
// if #next >= perLoopStep*N+1 { // error checking
// // TODO reason about what exactly can appear
// // here given full  or partial checking.
// runtime.panicrangestate(abi.RF_DONE)
// }
// rv := #next & 1 == 1 // code generates into #next&1
// #next = 0
// return rv
// }
// return false // or handle returns and gotos
// }
// 
// For example (with perLoopStep == 2)
// 
// F: for range f { // 1, 2
// for range g { // 3, 4
// for range h {
// ...
// break F
// ...
// ...
// continue F
// ...
// }
// }
// ...
// }
// 
// becomes
// 
// {
// var #next int
// var #state1 = abi.RF_READY
// f(func() { // 1,2
// if #state1 != abi.RF_READY { #state1 = abi.RF_PANIC; runtime.panicrangestate(#state1) }
// #state1 = abi.RF_PANIC
// var #state2 = abi.RF_READY
// g(func() { // 3,4
// if #state2 != abi.RF_READY { #state2 = abi.RF_PANIC; runtime.panicrangestate(#state2) }
// #state2 = abi.RF_PANIC
// var #state3 = abi.RF_READY
// h(func() { // 5,6
// if #state3 != abi.RF_READY { #state3 = abi.RF_PANIC; runtime.panicrangestate(#state3) }
// #state3 = abi.RF_PANIC
// ...
// {
// // break F
// #next = 2
// #state3 = abi.RF_DONE
// return false
// }
// ...
// {
// // continue F
// #next = 1
// #state3 = abi.RF_DONE
// return false
// }
// ...
// #state3 = abi.RF_READY
// return true
// })
// if #state3 == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state3 = abi.RF_EXHAUSTED
// if #next != 0 {
// // no breaks or continues targeting this loop
// #state2 = abi.RF_DONE
// return false
// }
// return true
// })
// if #state2 == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state2 = abi.RF_EXHAUSTED
// if #next != 0 { // just exited g, test for break/continue applied to f/F
// if #next >= 1 {
// if #next >= 3 { runtime.panicrangestate(abi.RF_DONE) } // error
// rv := #next&1 == 1
// #next = 0
// return rv
// }
// #state1 = abi.RF_DONE
// return false
// }
// ...
// return true
// })
// if #state1 == abi.RF_PANIC {
// panic(runtime.panicrangestate(abi.RF_MISSING_PANIC))
// }
// #state1 = abi.RF_EXHAUSTED
// }
// 
// Note that the post-h checks only consider a break,
// since no generated code tries to continue g.
// 
// # Gotos and other labeled break/continue
// 
// The final control flow translations are goto and break/continue of a
// non-range-over-func statement. In both cases, we may need to break
// out of one or more range-over-func loops before we can do the actual
// control flow statement. Each such break/continue/goto L statement is
// assigned a unique negative #next value (since -1 is return). Then
// the post-checks for a given loop test for the specific codes that
// refer to labels directly targetable from that block. Otherwise, the
// generic
// 
// if #next < 0 { return false }
// 
// check handles stopping the next loop to get one step closer to the label.
// 
// For example
// 
// Top: print("start\n")
// for range f {
// for range g {
// ...
// for range h {
// ...
// goto Top
// ...
// }
// }
// }
// 
// becomes
// 
// Top: print("start\n")
// {
// var #next int
// var #state1 = abi.RF_READY
// f(func() {
// if #state1 != abi.RF_READY{ #state1 = abi.RF_PANIC; runtime.panicrangestate(#state1) }
// #state1 = abi.RF_PANIC
// var #state2 = abi.RF_READY
// g(func() {
// if #state2 != abi.RF_READY { #state2 = abi.RF_PANIC; runtime.panicrangestate(#state2) }
// #state2 = abi.RF_PANIC
// ...
// var #state3 bool = abi.RF_READY
// h(func() {
// if #state3 != abi.RF_READY { #state3 = abi.RF_PANIC; runtime.panicrangestate(#state3) }
// #state3 = abi.RF_PANIC
// ...
// {
// // goto Top
// #next = -3
// #state3 = abi.RF_DONE
// return false
// }
// ...
// #state3 = abi.RF_READY
// return true
// })
// if #state3 == abi.RF_PANIC {runtime.panicrangestate(abi.RF_MISSING_PANIC)}
// #state3 = abi.RF_EXHAUSTED
// if #next < 0 {
// #state2 = abi.RF_DONE
// return false
// }
// #state2 = abi.RF_READY
// return true
// })
// if #state2 == abi.RF_PANIC {runtime.panicrangestate(abi.RF_MISSING_PANIC)}
// #state2 = abi.RF_EXHAUSTED
// if #next < 0 {
// #state1 = abi.RF_DONE
// return false
// }
// #state1 = abi.RF_READY
// return true
// })
// if #state1 == abi.RF_PANIC {runtime.panicrangestate(abi.RF_MISSING_PANIC)}
// #state1 = abi.RF_EXHAUSTED
// if #next == -3 {
// #next = 0
// goto Top
// }
// }
// 
// Labeled break/continue to non-range-over-funcs are handled the same
// way as goto.
// 
// # Defers
// 
// The last wrinkle is handling defer statements. If we have
// 
// for range f {
// defer print("A")
// }
// 
// we cannot rewrite that into
// 
// f(func() {
// defer print("A")
// })
// 
// because the deferred code will run at the end of the iteration, not
// the end of the containing function. To fix that, the runtime provides
// a special hook that lets us obtain a defer "token" representing the
// outer function and then use it in a later defer to attach the deferred
// code to that outer function.
// 
// Normally,
// 
// defer print("A")
// 
// compiles to
// 
// runtime.deferproc(func() { print("A") })
// 
// This changes in a range-over-func. For example:
// 
// for range f {
// defer print("A")
// }
// 
// compiles to
// 
// var #defers = runtime.deferrangefunc()
// f(func() {
// runtime.deferprocat(func() { print("A") }, #defers)
// })
// 
// For this rewriting phase, we insert the explicit initialization of
// #defers and then attach the #defers variable to the CallStmt
// representing the defer. That variable will be propagated to the
// backend and will cause the backend to compile the defer using
// deferprocat instead of an ordinary deferproc.
// 
// TODO: Could call runtime.deferrangefuncend after f.
// 

// Translated from go1.27.5 src/cmd/compile/internal/rangefunc/rewrite.go
module rangefunc

import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.compile.internal.types2
import fmt
import go.constant
import internal.abi
import os

// nopos is the zero syntax.Pos.
let mutable nopos = syntax::Pos {}

// A rewriter implements rewriting the range-over-funcs in a given function.
struct Rewriter {
    pkg: &types2::Package,
    info: &types2::Info,
    sig: &types2::Signature,
    outer: &syntax::FuncType,
    body: &syntax::BlockStmt,
    any: types2::Object,
    bool: types2::Object,
    int: types2::Object,
    true_val: types2::Object,
    false_val: types2::Object,
    branch_next: {Branch: integer},
    label_loop: {string: &syntax::ForStmt},
    stack: [syntax::Node],
    for_stack: [&ForLoop],
    rewritten: {&syntax::ForStmt: syntax::Stmt},
    decl_stmt: &syntax::DeclStmt,
    next_var: types2::Object,
    defers: types2::Object,
    state_var_count: integer,
    body_closure_count: integer,
    rangefunc_body_closures: {&syntax::FuncLit: boolean},
}

// A branch is a single labeled branch.
struct Branch {
    tok: syntax::Token,
    label: string,
}

// A forLoop describes a single range-over-func loop being processed.
struct ForLoop {
    nfor: &syntax::ForStmt,
    state_var: &types2::Var,
    state_var_decl: &syntax::VarDecl,
    depth: integer,
    check_ret: boolean,
    check_break: boolean,
    check_continue: boolean,
    check_branch: [Branch],
}

export type State = integer

// rewrite rewrites all the range-over-funcs in the files.
// It returns the set of function literals generated from rangefunc loop bodies.
// This allows for rangefunc loop bodies to be distinguished by debuggers.
export function rewrite(pkg: &types2::Package, info: &types2::Info, files: [&syntax::File]) -> {&syntax::FuncLit: boolean} {
    let ri = ({&syntax::FuncLit: boolean})::new()
    for file in files {
        syntax::inspect(file, function(n: syntax::Node) -> boolean {
            when n is {
                &syntax::FuncDecl as n => {
                    let (sig, _) = try_as<&types2::Signature>(info.defs[n.name].type())
                    rewrite_func(pkg, info, n.type, n.body, sig, ri)
                    return false
                }
                &syntax::FuncLit as n => {
                    let (mutable sig, _) = try_as<&types2::Signature>(info.types[n].type)
                    if sig == nil {
                        let tv = n.expr.type_and_value.get_type_info()
                        sig = assert_as<&types2::Signature>(tv.type)
                    }
                    rewrite_func(pkg, info, n.type, n.body, sig, ri)
                    return false
                }
            }
            return true
        })
    }
    return ri
}

// rewrite_func rewrites all the range-over-funcs in a single function (a top-level func or a func literal).
// The typ and body are the function's type and body.
function rewrite_func(pkg: &types2::Package, info: &types2::Info, typ: &syntax::FuncType, body: &syntax::BlockStmt, sig: &types2::Signature, ri: {&syntax::FuncLit: boolean}) {
    if body == nil {
        return
    }
    let r = &Rewriter { pkg: pkg, info: info, outer: typ, body: body, sig: sig, rangefunc_body_closures: ri }
    syntax::inspect(body, r.inspect)
    if base::flag.w != 0 and r.for_stack != nil {
        syntax::fdump(os::stderr, body)
    }
}

// Rewriter.check_func_misuse reports whether to check for misuse of iterator callbacks functions.
function (r: &Rewriter).check_func_misuse() -> boolean {
    return base::debug.range_func_check != 0
}

// Rewriter.inspect is a callback for syntax.Inspect that drives the actual rewriting.
// If it sees a func literal, it kicks off a separate rewrite for that literal.
// Otherwise, it maintains a stack of range-over-func loops and
// converts each in turn.
function (mutable r: &Rewriter).inspect(n: syntax::Node) -> boolean {
    when n is {
        &syntax::FuncLit as n => {
            let (mutable sig, _) = try_as<&types2::Signature>(r.info.types[n].type)
            if sig == nil {
                let tv = n.expr.type_and_value.get_type_info()
                sig = assert_as<&types2::Signature>(tv.type)
            }
            rewrite_func(r.pkg, r.info, n.type, n.body, sig, r.rangefunc_body_closures)
            return false
        }
        _ => {
            r.stack = r.stack.appending(n)
            {
                let (nfor, ok) = for_range_func(n)
                if ok {
                    let loop_count = &ForLoop { nfor: nfor, depth: 1 + r.for_stack.length() }
                    r.for_stack = r.for_stack.appending(loop_count)
                    r.start_loop(loop_count)
                }
            }
        }
        nil as n => {
            n = r.stack[r.stack.length() - 1]
            when n is {
                &syntax::BlockStmt as n => {
                    for (i, s) in n.list {
                        n.list[i] = r.edit_stmt(s)
                    }
                }
                &syntax::CaseClause as n => {
                    for (i, s) in n.body {
                        n.body[i] = r.edit_stmt(s)
                    }
                }
                &syntax::CommClause as n => {
                    for (i, s) in n.body {
                        n.body[i] = r.edit_stmt(s)
                    }
                }
                &syntax::LabeledStmt as n => {
                    n.stmt = r.edit_stmt(n.stmt)
                }
            }
            if r.for_stack.length() > 0 and r.stack[r.stack.length() - 1] == r.for_stack[r.for_stack.length() - 1].nfor {
                r.end_loop(r.for_stack[r.for_stack.length() - 1])
                r.for_stack = r.for_stack[..<r.for_stack.length() - 1]
            }
            r.stack = r.stack[..<r.stack.length() - 1]
        }
    }
    return true
}

// Rewriter.start_loop sets up for converting a range-over-func loop.
function (mutable r: &Rewriter).start_loop(mutable loop_count: &ForLoop) {
    if r.any == nil {
        r.any = types2::universe.lookup("any")
        r.bool = types2::universe.lookup("bool")
        r.int = types2::universe.lookup("int")
        r.true_val = types2::universe.lookup("true")
        r.false_val = types2::universe.lookup("false")
        r.rewritten = ({&syntax::ForStmt: syntax::Stmt})::new()
    }
    if r.check_func_misuse() {
        (loop_count.state_var, loop_count.state_var_decl) = r.state_var(loop_count.nfor.stmt.node.pos())
    }
}

// Rewriter.edit_stmt returns the replacement for the statement x,
// or x itself if it should be left alone.
// This includes the for loops we are converting,
// as left in x.rewritten by r.endLoop.
function (mutable r: &Rewriter).edit_stmt(x: syntax::Stmt) -> syntax::Stmt {
    {
        let (x, ok) = try_as<&syntax::ForStmt>(x)
        if ok {
            {
                let s = r.rewritten[x]
                if s != nil {
                    return s
                }
            }
        }
    }
    if r.for_stack.length() > 0 {
        when x is {
            &syntax::BranchStmt as x => {
                return r.edit_branch(x)
            }
            &syntax::CallStmt as x => {
                if x.tok == syntax::DEFER {
                    return r.edit_defer(x)
                }
            }
            &syntax::ReturnStmt as x => {
                return r.edit_return(x)
            }
        }
    }
    return x
}

// Rewriter.edit_defer returns the replacement for the defer statement x.
// See the "Defers" section in the package doc comment above for more context.
function (mutable r: &Rewriter).edit_defer(mutable x: &syntax::CallStmt) -> syntax::Stmt {
    if r.defers == nil {
        let mutable init = &syntax::CallExpr { fun: runtime_sym(r.info, "deferrangefunc") }
        let mutable tv = syntax::TypeAndValue { type: r.any.type() }
        tv.expr_flags.set_is_value()
        init.expr.type_and_value.set_type_info(tv)
        r.defers = r.decl_outer_var("#defers", r.any.type(), init)
    }
    x.defer_at = r.use_obj(r.defers)
    set_pos(x.defer_at, x.stmt.node.pos())
    return x
}

function (mutable r: &Rewriter).state_var(pos: syntax::Pos) -> (&types2::Var, &syntax::VarDecl) {
    r.state_var_count += 1
    let name = fmt::sprintf("#state%d", r.state_var_count)
    let typ = r.int.type()
    let obj = types2::new_var(pos, r.pkg, name, typ)
    let n = syntax::new_name(pos, name)
    set_value_type(n, typ)
    r.info.defs[n] = obj
    return (obj, &syntax::VarDecl { name_list: [n], values: r.state_const(abi::RF_READY) })
}

// Rewriter.edit_return returns the replacement for the return statement x.
// See the "Return" section in the package doc comment above for more context.
function (mutable r: &Rewriter).edit_return(mutable x: &syntax::ReturnStmt) -> syntax::Stmt {
    let mutable bl = &syntax::BlockStmt {}
    if x.results != nil {
        if r.outer.result_list.length() > 0 {
            for (i, a) in r.outer.result_list {
                if a.name == nil or a.name.value == "_" {
                    r.generate_param_name(r.outer.result_list, i)
                }
            }
        }
        let mutable results = []
        for a in r.outer.result_list {
            results = results.appending(r.info.defs[a.name])
        }
        bl.list = bl.list.appending(&syntax::AssignStmt { lhs: r.use_list(results), rhs: x.results })
        x.results = nil
    }
    let next = -1
    for loop_count in r.for_stack {
        loop_count.check_ret = true
    }
    bl.list = bl.list.appending(&syntax::AssignStmt { lhs: r.next(), rhs: r.int_const(next) })
    if r.check_func_misuse() {
        bl.list = bl.list.appending(r.set_state(abi::RF_DONE, x.stmt.node.pos()))
    }
    bl.list = bl.list.appending(&syntax::ReturnStmt { results: r.use_obj(r.false_val) })
    set_pos(bl, x.stmt.node.pos())
    return bl
}

// PER_LOOP_STEP is part of the encoding of loop-spanning control flow
// for function range iterators.  Each multiple of two encodes a "return false"
// passing control to an enclosing iterator; a terminal value of 1 encodes
// "return true" (i.e., local continue) from the body function, and a terminal
// value of 0 encodes executing the remainder of the body function.
const PER_LOOP_STEP = 2

// Rewriter.edit_branch returns the replacement for the branch statement x,
// or x itself if it should be left alone.
// See the package doc comment above for more context.
function (mutable r: &Rewriter).edit_branch(mutable x: &syntax::BranchStmt) -> syntax::Stmt {
    if x.tok == syntax::FALLTHROUGH {
        return x
    }
    let targ = x.target
    let mutable i = r.for_stack.length() - 1
    if x.label == nil and r.for_stack[i].nfor != targ {
        return x
    }
    while i >= 0 and r.for_stack[i].nfor != targ {
        i -= 1
    }
    let mutable exit_from = i + 1
    let mutable next: integer = 0
    let mutable ret: &syntax::ReturnStmt = nil
    if x.tok == syntax::GOTO or i < 0 {
        r.compute_branch_next()
        let nfor = r.for_stack[r.for_stack.length() - 1].nfor
        let label = x.label.value
        let targ = r.label_loop[label]
        if nfor == targ {
            return x
        }
        next = r.branch_next[Branch { tok: x.tok, label: label }]
        let mutable i = r.for_stack.length() - 1
        while i >= 0 and r.for_stack[i].nfor != targ {
            i -= 1
        }
        exit_from = i + 1
        let mutable top = r.for_stack[exit_from]
        top.check_branch = top.check_branch.appending(Branch { tok: x.tok, label: label })
        {
            let mutable j = exit_from + 1
            while j < r.for_stack.length() {
                r.for_stack[j].check_ret = true
                j += 1
            }
        }
        ret = &syntax::ReturnStmt { results: r.use_obj(r.false_val) }
    } else {
        if exit_from == r.for_stack.length() {
            let mutable state: abi::RF_State = 0
            if x.tok == syntax::CONTINUE {
                ret = &syntax::ReturnStmt { results: r.use_obj(r.true_val) }
                state = abi::RF_READY
            } else {
                ret = &syntax::ReturnStmt { results: r.use_obj(r.false_val) }
                state = abi::RF_DONE
            }
            let mutable stmts: [syntax::Stmt] = nil
            if r.check_func_misuse() {
                stmts = [r.set_state(state, x.stmt.node.pos()), ret]
            } else {
                stmts = [ret]
            }
            let bl = &syntax::BlockStmt { list: stmts }
            set_pos(bl, x.stmt.node.pos())
            return bl
        }
        ret = &syntax::ReturnStmt { results: r.use_obj(r.false_val) }
        if x.tok == syntax::CONTINUE {
            r.for_stack[exit_from].check_continue = true
        } else {
            exit_from = i
            r.for_stack[exit_from].check_break = true
        }
        {
            let mutable j = exit_from + 1
            while j < r.for_stack.length() {
                r.for_stack[j].check_break = true
                j += 1
            }
        }
        next = PER_LOOP_STEP * (i + 1)
        if x.tok == syntax::CONTINUE {
            next -= 1
        }
    }
    let as = &syntax::AssignStmt { lhs: r.next(), rhs: r.int_const(next) }
    let mutable bl = &syntax::BlockStmt { list: [as] }
    if r.check_func_misuse() {
        bl.list = bl.list.appending(r.set_state(abi::RF_DONE, x.stmt.node.pos()))
    }
    bl.list = bl.list.appending(ret)
    set_pos(bl, x.stmt.node.pos())
    return bl
}

// Rewriter.compute_branch_next computes the branchNext numbering
// and determines which labels end up inside which range-over-func loop bodies.
function (mutable r: &Rewriter).compute_branch_next() {
    if r.label_loop != nil {
        return
    }
    r.label_loop = ({string: &syntax::ForStmt})::new()
    r.branch_next = ({Branch: integer})::new()
    let mutable labels: [string] = nil
    let mutable stack: [syntax::Node] = nil
    let mutable for_stack: [&syntax::ForStmt] = nil
    for_stack = for_stack.appending(nil)
    syntax::inspect(r.body, function(n: syntax::Node) -> boolean {
        if n != nil {
            stack = stack.appending(n)
            {
                let (nfor, ok) = for_range_func(n)
                if ok {
                    for_stack = for_stack.appending(nfor)
                }
            }
            {
                let (n, ok) = try_as<&syntax::LabeledStmt>(n)
                if ok {
                    let l = n.label.value
                    labels = labels.appending(l)
                    let f = for_stack[for_stack.length() - 1]
                    {
                        let (_, existed) = r.label_loop[l]
                        if existed {
                        } else {
                            r.label_loop[l] = f
                        }
                    }
                }
            }
        } else {
            let n = stack[stack.length() - 1]
            stack = stack[..<stack.length() - 1]
            if n == for_stack[for_stack.length() - 1] {
                for_stack = for_stack[..<for_stack.length() - 1]
            }
        }
        return true
    })
    let mutable used = -1
    for l in labels {
        used -= 3
        r.branch_next[Branch { tok: syntax::BREAK, label: l }] = used
        r.branch_next[Branch { tok: syntax::CONTINUE, label: l }] = used + 1
        r.branch_next[Branch { tok: syntax::GOTO, label: l }] = used + 2
    }
}

// Rewriter.end_loop finishes the conversion of a range-over-func loop.
// We have inspected and rewritten the body of the loop and can now
// construct the body function and rewrite the for loop into a call
// bracketed by any declarations and checks it requires.
function (mutable r: &Rewriter).end_loop(loop_count: &ForLoop) {
    let mutable nfor = loop_count.nfor
    let start = nfor.stmt.node.pos()
    let end = nfor.body.rbrace
    let rclause = assert_as<&syntax::RangeClause>(nfor.init)
    let mutable rfunc = assert_as<&types2::Signature>(types2::core_type(rclause.x.get_type_info().type))
    if rfunc.params().len() != 1 {
        base::fatalf("invalid typecheck of range func")
    }
    let mutable ftyp = assert_as<&types2::Signature>(types2::core_type(rfunc.params().at(0).object.type()))
    if ftyp.results().len() != 1 {
        base::fatalf("invalid typecheck of range func")
    }
    r.body_closure_count += 1
    let mutable clo = r.body_func(nfor.body.list, syntax::unpack_list_expr(rclause.lhs), rclause.def, ftyp, start, end)
    let (clo_decl, clo_var) = r.decl_single_var(fmt::sprintf("#yield%d", r.body_closure_count), clo.expr.type_and_value.get_type_info().type, clo)
    set_pos(clo_decl, start)
    let call = &syntax::ExprStmt { x: &syntax::CallExpr { fun: rclause.x, arg_list: [r.use_obj(clo_var)] } }
    set_pos(call, start)
    let checks = r.checks(loop_count, end)
    let mutable block = &syntax::BlockStmt { rbrace: end }
    set_pos(block, start)
    if r.for_stack.length() == 1 and r.decl_stmt != nil {
        set_pos(r.decl_stmt, start)
        block.list = block.list.appending(r.decl_stmt)
    }
    if r.check_func_misuse() {
        let state_var_decl = &syntax::DeclStmt { decl_list: [loop_count.state_var_decl] }
        set_pos(state_var_decl, start)
        block.list = block.list.appending(state_var_decl)
    }
    block.list = block.list.appending_all([clo_decl, call])
    if r.check_func_misuse() {
        let nif = &syntax::IfStmt { cond: r.cond(syntax::EQL, r.use_obj(loop_count.state_var), r.state_const(abi::RF_PANIC)), then: &syntax::BlockStmt { list: [r.call_panic(start, r.state_const(abi::RF_MISSING_PANIC))] } }
        set_pos(nif, end)
        block.list = block.list.appending(nif)
        block.list = block.list.appending(r.set_state(abi::RF_EXHAUSTED, end))
    }
    block.list = block.list.extend(checks)
    if r.for_stack.length() == 1 {
        r.decl_stmt = nil
        r.next_var = nil
        r.defers = nil
    }
    r.rewritten[nfor] = block
}

function (r: &Rewriter).cond(op: syntax::Operator, x: syntax::Expr, y: syntax::Expr) -> &syntax::Operation {
    let mutable cond = &syntax::Operation { op: op, x: x, y: y }
    let mutable tv = syntax::TypeAndValue { type: r.bool.type() }
    tv.expr_flags.set_is_value()
    cond.expr.type_and_value.set_type_info(tv)
    return cond
}

function (mutable r: &Rewriter).set_state(val: abi::RF_State, pos: syntax::Pos) -> &syntax::AssignStmt {
    let ss = r.set_state_at(r.for_stack.length() - 1, val)
    set_pos(ss, pos)
    return ss
}

function (mutable r: &Rewriter).set_state_at(index: integer, state_val: abi::RF_State) -> &syntax::AssignStmt {
    let loop_count = r.for_stack[index]
    return &syntax::AssignStmt { lhs: r.use_obj(loop_count.state_var), rhs: r.state_const(state_val) }
}

// Rewriter.body_func converts the loop body (control flow has already been updated)
// to a func literal that can be passed to the range function.
// vars is the range variables from the range statement.
// def indicates whether this is a := range statement.
// ftyp is the type of the function we are creating
// start and end are the syntax positions to use for new nodes
// that should be at the start or end of the loop.
function (mutable r: &Rewriter).body_func(body: [syntax::Stmt], lhs: [syntax::Expr], def: boolean, mutable ftyp: &types2::Signature, start: syntax::Pos, end: syntax::Pos) -> &syntax::FuncLit {
    let mutable params: [&types2::Var] = nil
    let mutable results: [&types2::Var] = nil
    results = results.appending(types2::new_var(start, nil, "#r", r.bool.type()))
    let mutable body_func = &syntax::FuncLit { type: &syntax::FuncType {}, body: &syntax::BlockStmt { list: [], rbrace: end } }
    r.rangefunc_body_closures[body_func] = true
    set_pos(body_func, start)
    {
        let mutable i = 0
        while i < ftyp.params().len() {
            let typ = ftyp.params().at(i).object.type()
            let mutable param_var: &types2::Var = nil
            if i < lhs.length() and def {
                let x = lhs[i]
                param_var = assert_as<&types2::Var>(r.info.defs[assert_as<&syntax::Name>(x)])
            } else {
                param_var = types2::new_var(start, r.pkg, fmt::sprintf("#p%d", 1 + i), typ)
                if i < lhs.length() {
                    let x = lhs[i]
                    let mutable as = &syntax::AssignStmt { lhs: x, rhs: r.use_obj(param_var) }
                    as.simple_stmt.stmt.node.set_pos(x.pos())
                    set_pos(as.rhs, x.pos())
                    body_func.body.list = body_func.body.list.appending(as)
                }
            }
            params = params.appending(param_var)
            i += 1
        }
    }
    let mutable tv = syntax::TypeAndValue { type: types2::new_signature_type(nil, nil, nil, types2::new_tuple(params...), types2::new_tuple(results...), ftyp.variadic()) }
    tv.expr_flags.set_is_value()
    body_func.expr.type_and_value.set_type_info(tv)
    let loop_count = r.for_stack[r.for_stack.length() - 1]
    if r.check_func_misuse() {
        let (tmp_decl, tmp_state) = r.decl_single_var("#tmpState", r.int.type(), r.use_obj(loop_count.state_var))
        body_func.body.list = body_func.body.list.appending(tmp_decl)
        body_func.body.list = body_func.body.list.appending(r.set_state(abi::RF_PANIC, start))
        body_func.body.list = body_func.body.list.appending(r.assert_ready(start, tmp_state))
    }
    body_func.body.list = body_func.body.list.extend(body)
    if r.check_func_misuse() {
        body_func.body.list = body_func.body.list.appending(r.set_state(abi::RF_READY, end))
    }
    let mutable ret = &syntax::ReturnStmt { results: r.use_obj(r.true_val) }
    ret.stmt.node.set_pos(end)
    body_func.body.list = body_func.body.list.appending(ret)
    return body_func
}

// Rewriter.checks returns the post-call checks that need to be done for the given loop.
function (mutable r: &Rewriter).checks(loop_count: &ForLoop, pos: syntax::Pos) -> [syntax::Stmt] {
    let mutable list: [syntax::Stmt] = nil
    if loop_count.check_branch.length() > 0 {
        let mutable did = ({Branch: boolean})::new()
        for br in loop_count.check_branch {
            if did[br] {
                continue
            }
            did[br] = true
            let do_branch = &syntax::BranchStmt { tok: br.tok, label: &syntax::Name { value: br.label } }
            list = list.appending(r.if_next(syntax::EQL, r.branch_next[br], true, do_branch))
        }
    }
    let cur_loop = loop_count.depth - 1
    let cur_loop_index = cur_loop - 1
    if r.for_stack.length() == 1 {
        if loop_count.check_ret {
            list = list.appending(r.if_next(syntax::EQL, -1, false, ret_stmt(nil)))
        }
    } else {
        if loop_count.check_ret {
            if r.check_func_misuse() {
                list = list.appending(r.if_next(syntax::LSS, 0, false, r.set_state_at(cur_loop_index, abi::RF_DONE), ret_stmt(r.use_obj(r.false_val))))
            } else {
                list = list.appending(r.if_next(syntax::LSS, 0, false, ret_stmt(r.use_obj(r.false_val))))
            }
        }
        let depth_step = PER_LOOP_STEP * cur_loop
        if r.check_func_misuse() {
            list = list.appending(r.if_next(syntax::GTR, depth_step, false, r.call_panic(pos, r.state_const(abi::RF_DONE))))
        } else {
            list = list.appending(r.if_next(syntax::GTR, depth_step, true))
        }
        if r.check_func_misuse() {
            if loop_count.check_continue {
                list = list.appending(r.if_next(syntax::EQL, depth_step - 1, true, r.set_state_at(cur_loop_index, abi::RF_READY), ret_stmt(r.use_obj(r.true_val))))
            }
            if loop_count.check_break {
                list = list.appending(r.if_next(syntax::EQL, depth_step, true, r.set_state_at(cur_loop_index, abi::RF_DONE), ret_stmt(r.use_obj(r.false_val))))
            }
            if loop_count.check_continue or loop_count.check_break {
                list = list.appending(r.if_next(syntax::GTR, 0, false, r.set_state_at(cur_loop_index, abi::RF_DONE), ret_stmt(r.use_obj(r.false_val))))
            }
        } else {
            if loop_count.check_continue {
                list = list.appending(r.if_next(syntax::EQL, depth_step - 1, true, ret_stmt(r.use_obj(r.true_val))))
            }
            if loop_count.check_break {
                list = list.appending(r.if_next(syntax::EQL, depth_step, true, ret_stmt(r.use_obj(r.false_val))))
            }
            if loop_count.check_continue or loop_count.check_break {
                list = list.appending(r.if_next(syntax::GTR, 0, false, ret_stmt(r.use_obj(r.false_val))))
            }
        }
    }
    for j in list {
        set_pos(j, pos)
    }
    return list
}

// ret_stmt returns a return statement returning the given return values.
function ret_stmt(results: syntax::Expr) -> &syntax::ReturnStmt {
    return &syntax::ReturnStmt { results: results }
}

// Rewriter.if_next returns the statement:
// if #next op c { [#next = 0;] thens... }
function (mutable r: &Rewriter).if_next(op: syntax::Operator, c: integer, zero_next: boolean, thens: [syntax::Stmt]...) -> syntax::Stmt {
    let mutable then_list: [syntax::Stmt] = nil
    if zero_next {
        let clr = &syntax::AssignStmt { lhs: r.next(), rhs: r.int_const(0) }
        then_list = then_list.appending(clr)
    }
    for then in thens {
        then_list = then_list.appending(then)
    }
    let nif = &syntax::IfStmt { cond: r.cond(op, r.next(), r.int_const(c)), then: &syntax::BlockStmt { list: then_list } }
    return nif
}

// set_value_type marks x as a value with type typ.
function set_value_type(x: syntax::Expr, typ: syntax::Type) {
    let mutable tv = syntax::TypeAndValue { type: typ }
    tv.expr_flags.set_is_value()
    x.set_type_info(tv)
}

// Rewriter.assert_ready returns the statement:
// if #tmpState != abi.RF_READY { runtime.panicrangestate(#tmpState) }
function (mutable r: &Rewriter).assert_ready(start: syntax::Pos, tmp_state: &types2::Var) -> syntax::Stmt {
    let nif = &syntax::IfStmt { cond: r.cond(syntax::NEQ, r.use_obj(tmp_state), r.state_const(abi::RF_READY)), then: &syntax::BlockStmt { list: [r.call_panic(start, r.use_obj(tmp_state))] } }
    set_pos(nif, start)
    return nif
}

function (r: &Rewriter).call_panic(start: syntax::Pos, arg: syntax::Expr) -> syntax::Stmt {
    let call_panic_expr = &syntax::CallExpr { fun: runtime_sym(r.info, "panicrangestate"), arg_list: [arg] }
    set_value_type(call_panic_expr, nil)
    return &syntax::ExprStmt { x: call_panic_expr }
}

// Rewriter.next returns a reference to the #next variable.
function (mutable r: &Rewriter).next() -> &syntax::Name {
    if r.next_var == nil {
        r.next_var = r.decl_outer_var("#next", r.int.type(), nil)
    }
    return r.use_obj(r.next_var)
}

// for_range_func checks whether n is a range-over-func.
// If so, it returns n.(*syntax.ForStmt), true.
// Otherwise it returns nil, false.
function for_range_func(n: syntax::Node) -> (&syntax::ForStmt, boolean) {
    let (nfor, mutable ok) = try_as<&syntax::ForStmt>(n)
    if not ok {
        return (nil, false)
    }
    let mutable nrange: &syntax::RangeClause = nil
    (nrange, ok) = try_as<&syntax::RangeClause>(nfor.init)
    if not ok {
        return (nil, false)
    }
    (_, ok) = try_as<&types2::Signature>(types2::core_type(nrange.x.get_type_info().type))
    if not ok {
        return (nil, false)
    }
    return (nfor, true)
}

// Rewriter.int_const returns syntax for an integer literal with the given value.
function (r: &Rewriter).int_const(c: integer) -> &syntax::BasicLit {
    let mutable lit = &syntax::BasicLit { value: fmt::sprint(c), kind: syntax::INT_LIT }
    let mutable tv = syntax::TypeAndValue { type: r.int.type(), value: constant::make_int64(c as int64) }
    tv.expr_flags.set_is_value()
    lit.expr.type_and_value.set_type_info(tv)
    return lit
}

function (mutable r: &Rewriter).state_const(s: abi::RF_State) -> &syntax::BasicLit {
    return r.int_const(s as integer)
}

// Rewriter.use_obj returns syntax for a reference to decl, which should be its declaration.
function (mutable r: &Rewriter).use_obj(obj: types2::Object) -> &syntax::Name {
    let mutable n = syntax::new_name(nopos, obj.name())
    let mutable tv = syntax::TypeAndValue { type: obj.type() }
    tv.expr_flags.set_is_value()
    n.expr.type_and_value.set_type_info(tv)
    r.info.uses[n] = obj
    return n
}

// Rewriter.use_list is useVar for a list of decls.
function (mutable r: &Rewriter).use_list(vars: [types2::Object]) -> syntax::Expr {
    let mutable new: [syntax::Expr] = nil
    for obj in vars {
        new = new.appending(r.use_obj(obj))
    }
    if new.length() == 1 {
        return new[0]
    }
    return &syntax::ListExpr { elem_list: new }
}

function (mutable r: &Rewriter).make_var_name(pos: syntax::Pos, name: string, typ: types2::Type) -> (&types2::Var, &syntax::Name) {
    let obj = types2::new_var(pos, r.pkg, name, typ)
    let mutable n = syntax::new_name(pos, name)
    let mutable tv = syntax::TypeAndValue { type: typ }
    tv.expr_flags.set_is_value()
    n.expr.type_and_value.set_type_info(tv)
    r.info.defs[n] = obj
    return (obj, n)
}

function (mutable r: &Rewriter).generate_param_name(results: [&syntax::Field], i: integer) {
    let (obj, n) = r.sig.rename_result(results, i)
    r.info.defs[n] = obj
}

// Rewriter.decl_outer_var declares a variable with a given name, type, and initializer value,
// in the same scope as the outermost loop in a loop nest.
function (mutable r: &Rewriter).decl_outer_var(name: string, typ: types2::Type, init: syntax::Expr) -> &types2::Var {
    if r.decl_stmt == nil {
        r.decl_stmt = &syntax::DeclStmt {}
    }
    let mutable stmt = r.decl_stmt
    let (obj, n) = r.make_var_name(stmt.stmt.node.pos(), name, typ)
    stmt.decl_list = stmt.decl_list.appending(&syntax::VarDecl { name_list: [n], values: init })
    return obj
}

// Rewriter.decl_single_var declares a variable with a given name, type, and initializer value,
// and returns both the declaration and variable, so that the declaration can be placed
// in a specific scope.
function (mutable r: &Rewriter).decl_single_var(name: string, typ: types2::Type, init: syntax::Expr) -> (&syntax::DeclStmt, &types2::Var) {
    let mutable stmt = &syntax::DeclStmt {}
    let (obj, n) = r.make_var_name(stmt.stmt.node.pos(), name, typ)
    stmt.decl_list = stmt.decl_list.appending(&syntax::VarDecl { name_list: [n], values: init })
    return (stmt, obj)
}

// runtime_pkg is a fake runtime package that contains what we need to refer to in package runtime.
let mutable runtime_pkg = function() -> &types2::Package {
    let nopos = syntax::Pos {}
    let mutable pkg = types2::new_package("runtime", "runtime")
    let any_type = types2::universe.lookup("any").type()
    let int_type = types2::universe.lookup("int").type()
    let mutable obj = types2::new_func(nopos, pkg, "deferrangefunc", types2::new_signature_type(nil, nil, nil, nil, types2::new_tuple(types2::new_param(nopos, pkg, "extra", any_type)), false))
    pkg.scope().insert(obj)
    obj = types2::new_func(nopos, pkg, "panicrangestate", types2::new_signature_type(nil, nil, nil, types2::new_tuple(types2::new_param(nopos, pkg, "state", int_type)), nil, false))
    pkg.scope().insert(obj)
    return pkg
}()

// runtime_sym returns a reference to a symbol in the fake runtime package.
function runtime_sym(mutable info: &types2::Info, name: string) -> &syntax::Name {
    let obj = runtime_pkg.scope().lookup(name)
    let mutable n = syntax::new_name(nopos, "runtime." + name)
    let mutable tv = syntax::TypeAndValue { type: obj.type() }
    tv.expr_flags.set_is_value()
    tv.expr_flags.set_is_runtime_helper()
    n.expr.type_and_value.set_type_info(tv)
    info.uses[n] = obj
    return n
}

// set_pos walks the top structure of x that has no position assigned
// and assigns it all to have position pos.
// When setPos encounters a syntax node with a position assigned,
// setPos does not look inside that node.
// setPos only needs to handle syntax we create in this package;
// all other syntax should have positions assigned already.
function set_pos(x: syntax::Node, pos: syntax::Pos) {
    if x == nil {
        return
    }
    syntax::inspect(x, function(n: syntax::Node) -> boolean {
        if n == nil or n.pos() != nopos {
            return false
        }
        n.set_pos(pos)
        when n is {
            &syntax::BlockStmt as n => {
                if n.rbrace == nopos {
                    n.rbrace = pos
                }
            }
        }
        return true
    })
}
