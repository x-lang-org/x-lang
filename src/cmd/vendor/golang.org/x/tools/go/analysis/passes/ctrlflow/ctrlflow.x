// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ctrlflow is an analysis that provides a syntactic
// control-flow graph (CFG) for the body of a function.
// It records whether a function cannot return.
// By itself, it does not report any diagnostics.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/ctrlflow/ctrlflow.go
module ctrlflow

import go.ast
import go.types
import log
import reflect
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/cfg"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/typesinternal"

export let analyzer = &analysis::Analyzer {
    name: "ctrlflow",
    doc: "build a control-flow graph",
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/ctrlflow",
    run: run,
    result_type: reflect::type_for<&CFGs>(),
    fact_types: [&NoReturn {}],
    requires: [inspect::analyzer],
}

// NoReturn is a fact indicating that a function does not return.
struct NoReturn {}

export function (&NoReturn).a_fact() {
}

export function (&NoReturn).string() -> string {
    return "noReturn"
}

// A CFGs holds the control-flow graphs
// for all the functions of the current package.
export struct CFGs {
    defs: {&ast::Ident: types::Object},
    func_decls: {&types::Func: &DeclInfo},
    func_lits: {&ast::FuncLit: &LitInfo},
    no_return_field: {&types::Func: boolean},
    pass: &analysis::Pass,
}

// CFGs.no_return reports whether the specified control-flow graph cannot return normally.
// It is defined for at least all function symbols that appear as the static callee of a
// CallExpr in the current package, even if the callee was imported from a dependency.
// The result may incorporate interprocedural information based on induction of
// the "no return" property over the static call graph within the package.
// For example, if f simply calls g and g always calls os.Exit, then both f and g may
// be deemed never to return.
export function (c: &CFGs).no_return(fn: &types::Func) -> boolean {
    return c.no_return_field[fn]
}

struct DeclInfo {
    decl: &ast::FuncDecl,
    cfg: &cfg::CFG,
    started: boolean,
}

struct LitInfo {
    cfg: &cfg::CFG,
    no_return: boolean,
}

// CFGs.func_decl returns the control-flow graph for a named function.
// It returns nil if decl.Body==nil.
export function (c: &CFGs).func_decl(decl: &ast::FuncDecl) -> &cfg::CFG {
    if decl.body == nil {
        return nil
    }
    let fn = assert_as<&types::Func>(c.defs[decl.name])
    return c.func_decls[fn].cfg
}

// CFGs.func_lit returns the control-flow graph for a literal function.
export function (c: &CFGs).func_lit(lit: &ast::FuncLit) -> &cfg::CFG {
    return c.func_lits[lit].cfg
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable func_decls = ({&types::Func: &DeclInfo})::new()
    let mutable func_lits = ({&ast::FuncLit: &LitInfo})::new()
    let mutable decls: [&types::Func] = nil
    let mutable lits: [&ast::FuncLit] = nil
    let node_filter: [ast::Node] = [nil as &ast::FuncDecl, nil as &ast::FuncLit]
    inspect.preorder(node_filter, function(n: ast::Node) {
        when n is {
            &ast::FuncDecl as n => {
                {
                    let (fn, ok) = try_as<&types::Func>(pass.types_info.defs[n.name])
                    if ok {
                        func_decls[fn] = &DeclInfo { decl: n }
                        decls = decls.appending(fn)
                    }
                }
            }
            &ast::FuncLit as n => {
                func_lits[n] = &LitInfo {}
                lits = lits.appending(n)
            }
        }
    })
    let mutable c = &CFGs {
        defs: pass.types_info.defs,
        func_decls: func_decls,
        func_lits: func_lits,
        no_return_field: ({&types::Func: boolean})::new(),
        pass: pass,
    }
    for fn in decls {
        c.build_decl(fn, func_decls[fn])
    }
    for lit in lits {
        let mutable li = func_lits[lit]
        if li.cfg == nil {
            li.cfg = cfg::new(lit.body, c.call_may_return)
            if li.cfg.no_return() {
                li.no_return = true
            }
        }
    }
    c.pass = nil
    return (c, nil)
}

// di.cfg may be nil on return.
function (mutable c: &CFGs).build_decl(fn: &types::Func, mutable di: &DeclInfo) {
    if di.started {
        return
    }
    di.started = true
    let (mutable noreturn, known) = known_intrinsic(fn)
    if not known {
        if di.decl.body != nil {
            di.cfg = cfg::new(di.decl.body, c.call_may_return)
            if di.cfg.no_return() {
                noreturn = true
            }
        }
    }
    if noreturn {
        c.pass.export_object_fact(fn, &NoReturn {})
        c.no_return_field[fn] = true
    }
    if false {
        log::printf("CFG for %s:\n%s (noreturn=%t)\n", fn, di.cfg.format(c.pass.fset), noreturn)
    }
}

// CFGs.call_may_return reports whether the called function may return.
// It is passed to the CFG builder.
function (mutable c: &CFGs).call_may_return(call: &ast::CallExpr) -> boolean {
    {
        let (id, ok) = try_as<&ast::Ident>(call.fun)
        if ok and c.pass.types_info.uses[id] == panic_builtin {
            return false
        }
    }
    let fn = typeutil::static_callee(c.pass.types_info, call)
    if fn == nil {
        return true
    }
    {
        let (di, ok) = c.func_decls[fn]
        if ok {
            c.build_decl(fn, di)
            return not c.no_return_field[fn]
        }
    }
    if c.pass.import_object_fact(fn, &NoReturn {}) {
        c.no_return_field[fn] = true
        return false
    }
    return true
}

let panic_builtin = assert_as<&types::Builtin>(types::universe.lookup("panic"))

// known_intrinsic reports whether a function intrinsically never
// returns because it stops execution of the calling thread, or does
// in fact return, contrary to its apparent body, because it is
// handled specially by the compiler.
// It is the base case in the recursion.
function known_intrinsic(fn: &types::Func) -> (boolean, boolean) {
    let noreturn: boolean = false
    let known: boolean = false
    if typesinternal::is_function_named(fn, "syscall", "Exit", "ExitProcess", "ExitThread") or typesinternal::is_function_named(fn, "runtime", "Goexit", "fatalthrow", "fatalpanic", "exit") or typesinternal::is_method_named(fn, "go.uber.org/zap", "Logger", "Fatal", "Panic") or typesinternal::is_method_named(fn, "go.uber.org/zap", "SugaredLogger", "Fatal", "Fatalw", "Fatalf", "Panic", "Panicw", "Panicf") or typesinternal::is_method_named(fn, "github.com/sirupsen/logrus", "Logger", "Exit", "Panic", "Panicf", "Panicln") or typesinternal::is_method_named(fn, "github.com/sirupsen/logrus", "Entry", "Panicf", "Panicln") or typesinternal::is_function_named(fn, "k8s.io/klog", "Exit", "ExitDepth", "Exitf", "Exitln", "Fatal", "FatalDepth", "Fatalf", "Fatalln") or typesinternal::is_function_named(fn, "k8s.io/klog/v2", "Exit", "ExitDepth", "Exitf", "Exitln", "Fatal", "FatalDepth", "Fatalf", "Fatalln") {
        return (true, true)
    }
    if typesinternal::is_function_named(fn, "internal/abi", "EscapeNonString") or typesinternal::is_function_named(fn, "hash/maphash", "Comparable") {
        return (false, true)
    }
    return (noreturn, known)
}
