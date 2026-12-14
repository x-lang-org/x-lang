// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/lostcancel/lostcancel.go
module lostcancel

import embed as _
import fmt
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/ctrlflow"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/cfg"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "lostcancel",
    doc: analyzerutil::must_extract_doc(doc, "lostcancel"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/lostcancel",
    run: run,
    requires: [inspect::analyzer, ctrlflow::analyzer],
}

const DEBUG = false

let context_package = "context"

// checkLostCancel reports a failure to the call the cancel function
// returned by context.WithCancel, either because the variable was
// assigned to the blank identifier, or because there exists a
// control-flow path from the call to a return statement and that path
// does not "use" the cancel function.  Any reference to the variable
// counts as a use, even within a nested function literal.
// If the variable's scope is larger than the function
// containing the assignment, we assume that other uses exist.
// checkLostCancel analyzes a single named or literal function.
function run(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, context_package) {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_types: [ast::Node] = [nil as &ast::FuncLit, nil as &ast::FuncDecl]
    inspect.preorder(node_types, function(n: ast::Node) {
        run_func(pass, n)
    })
    return (nil, nil)
}

function run_func(mutable pass: &analysis::Pass, node: ast::Node) {
    let mutable func_scope: &types::Scope = nil
    when node is {
        &ast::FuncLit as v => {
            func_scope = pass.types_info.scopes[v.type]
        }
        &ast::FuncDecl as v => {
            func_scope = pass.types_info.scopes[v.type]
        }
    }
    let mutable cancelvars = ({&types::Var: ast::Node})::new()
    ast::preorder_stack(node, nil, function(n: ast::Node, stack: [ast::Node]) -> boolean {
        {
            let (_, ok) = try_as<&ast::FuncLit>(n)
            if ok and stack.length() > 0 {
                return false
            }
        }
        if not is_context_with_cancel(pass.types_info, n) or not is_call(stack[stack.length() - 1]) {
            return true
        }
        let mutable id: &ast::Ident = nil
        let stmt = stack[stack.length() - 2]
        when stmt is {
            &ast::ValueSpec as stmt => {
                if stmt.names.length() > 1 {
                    id = stmt.names[1]
                }
            }
            &ast::AssignStmt as stmt => {
                if stmt.lhs.length() > 1 {
                    (id, _) = try_as<&ast::Ident>(stmt.lhs[1])
                }
            }
        }
        if id != nil {
            if id.name == "_" {
                pass.report_rangef(id, "the cancel function returned by context.%s should be called, not discarded, to avoid a context leak", (assert_as<&ast::SelectorExpr>(n)).sel.name)
            } else {
                {
                    let (mutable v, ok) = try_as<&types::Var>(pass.types_info.uses[id])
                    if ok {
                        if func_scope.contains(v.object.pos()) {
                            cancelvars[v] = stmt
                        }
                    } else {
                        {
                            let (v, ok) = try_as<&types::Var>(pass.types_info.defs[id])
                            if ok {
                                cancelvars[v] = stmt
                            }
                        }
                    }
                }
            }
        }
        return true
    })
    if cancelvars.length() == 0 {
        return
    }
    let mutable cfgs = assert_as<&ctrlflow::CFGs>(pass.result_of[ctrlflow::analyzer])
    let mutable g: &cfg::CFG = nil
    let mutable sig: &types::Signature = nil
    when node is {
        &ast::FuncDecl as node => {
            (sig, _) = try_as<&types::Signature>(pass.types_info.defs[node.name].type())
            if node.name.name == "main" and sig.recv() == nil and pass.pkg.name() == "main" {
                return
            }
            g = cfgs.func_decl(node)
        }
        &ast::FuncLit as node => {
            (sig, _) = try_as<&types::Signature>(pass.types_info.types[node.type].type)
            g = cfgs.func_lit(node)
        }
    }
    if sig == nil {
        return
    }
    if DEBUG {
        fmt::println(g.format(pass.fset))
    }
    for (v, stmt) in cancelvars {
        {
            let mutable ret = lost_cancel_path(pass, g, v, stmt, sig)
            if ret != nil {
                let lineno = pass.fset.position(stmt.pos()).line
                pass.report_rangef(stmt, "the %s function is not used on all paths (possible context leak)", v.object.name())
                let pos = ret.pos()
                let mutable end = ret.end()
                if pass.fset.file(pos) != pass.fset.file(end) {
                    end = pos
                }
                pass.report(analysis::Diagnostic { pos: pos, end: end, message: fmt::sprintf("this return statement may be reached without using the %s var defined on line %d", v.object.name(), lineno) })
            }
        }
    }
}

function is_call(n: ast::Node) -> boolean {
    let (_, ok) = try_as<&ast::CallExpr>(n)
    return ok
}

// is_context_with_cancel reports whether n is one of the qualified identifiers
// context.With{Cancel,Timeout,Deadline}.
function is_context_with_cancel(info: &types::Info, n: ast::Node) -> boolean {
    let (sel, ok) = try_as<&ast::SelectorExpr>(n)
    if not ok {
        return false
    }
    when sel.sel.name is {
        "WithCancel" | "WithCancelCause" | "WithTimeout" | "WithTimeoutCause" | "WithDeadline" | "WithDeadlineCause" => {
        }
        _ => {
            return false
        }
    }
    {
        let (x, ok) = try_as<&ast::Ident>(sel.x)
        if ok {
            {
                let (mutable pkgname, ok) = try_as<&types::PkgName>(info.uses[x])
                if ok {
                    return pkgname.imported().path() == context_package
                }
            }
            return x.name == "context"
        }
    }
    return false
}

// lost_cancel_path finds a path through the CFG, from stmt (which defines
// the 'cancel' variable v) to a return statement, that doesn't "use" v.
// If it finds one, it returns the return statement (which may be synthetic).
// sig is the function's type, if known.
function lost_cancel_path(pass: &analysis::Pass, g: &cfg::CFG, v: &types::Var, stmt: ast::Node, mutable sig: &types::Signature) -> &ast::ReturnStmt {
    let v_is_named_result = sig != nil and tuple_contains(sig.results(), v)
    let uses = function(pass: &analysis::Pass, v: &types::Var, stmts: [ast::Node]) -> boolean {
        let mutable found = false
        for stmt in stmts {
            ast::inspect(stmt, function(n: ast::Node) -> boolean {
                when n is {
                    &ast::Ident as n => {
                        if pass.types_info.uses[n] == v {
                            found = true
                        }
                    }
                    &ast::ReturnStmt as n => {
                        if n.results == nil and v_is_named_result {
                            found = true
                        }
                    }
                }
                return not found
            })
        }
        return found
    }
    let mutable memo = ({&cfg::Block: boolean})::new()
    let block_uses = function(pass: &analysis::Pass, v: &types::Var, b: &cfg::Block) -> boolean {
        let (mutable res, ok) = memo[b]
        if not ok {
            res = uses(pass, v, b.nodes)
            memo[b] = res
        }
        return res
    }
    let mutable defblock: &cfg::Block = nil
    let mutable rest: [ast::Node] = nil
    label 'outer:
    for b in g.blocks {
        for (i, n) in b.nodes {
            if n == stmt {
                defblock = b
                rest = b.nodes[i + 1..]
                break 'outer
            }
        }
    }
    if defblock == nil {
        panic("internal error: can't find defining block for cancel var")
    }
    if uses(pass, v, rest) {
        return nil
    }
    {
        let ret = defblock.return()
        if ret != nil {
            return ret
        }
    }
    let mutable seen = ({&cfg::Block: boolean})::new()
    let mutable search: ([&cfg::Block]) -> &ast::ReturnStmt = nil
    search = function(blocks: [&cfg::Block]) -> &ast::ReturnStmt {
        for b in blocks {
            if seen[b] {
                continue
            }
            seen[b] = true
            if block_uses(pass, v, b) {
                continue
            }
            {
                let ret = b.return()
                if ret != nil {
                    if DEBUG {
                        fmt::printf("found path to return in block %s\n", b)
                    }
                    return ret
                }
            }
            {
                let ret = search(b.succs)
                if ret != nil {
                    if DEBUG {
                        fmt::printf(" from block %s\n", b)
                    }
                    return ret
                }
            }
        }
        return nil
    }
    return search(defblock.succs)
}

function tuple_contains(mutable tuple: &types::Tuple, v: &types::Var) -> boolean {
    for v0 in tuple.variables() {
        if v0 == v {
            return true
        }
    }
    return false
}
