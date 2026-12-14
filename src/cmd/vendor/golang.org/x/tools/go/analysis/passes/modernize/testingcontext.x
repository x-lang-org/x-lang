// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/testingcontext.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import strings
import unicode
import unicode.utf8
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"
import "golang.org/x/tools/go/ast/inspector"

export let testing_context_analyzer = &analysis::Analyzer {
    name: "testingcontext",
    doc: analyzerutil::must_extract_doc(doc, "testingcontext"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: testing_context,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#testingcontext",
}

// The testingContext pass replaces calls to context.WithCancel from within
// tests to a use of testing.{T,B,F}.Context(), added in Go 1.24.
// Specifically, the testingContext pass suggests to replace:
// ctx, cancel := context.WithCancel(context.Background()) // or context.TODO
// defer cancel()
// with:
// ctx := t.Context()
// provided:
// - ctx and cancel are declared by the assignment
// - the deferred call is the only use of cancel
// - the call is within a test or subtest function
// - the relevant testing.{T,B,F} is named and not shadowed at the call
function testing_context(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    let context_with_cancel = index.object("context", "WithCancel")
    label 'calls:
    for cur in index.calls(context_with_cancel) {
        let call = assert_as<&ast::CallExpr>(cur.node())
        let (arg, mutable ok) = try_as<&ast::CallExpr>(call.args[0])
        if not ok {
            continue
        }
        if not typesinternal::is_function_named(typeutil::callee(info, arg), "context", "Background", "TODO") {
            continue
        }
        let parent = cur.parent()
        let mutable assign: &ast::AssignStmt = nil
        (assign, ok) = try_as<&ast::AssignStmt>(parent.node())
        if not ok or assign.tok != token::DEFINE {
            continue
        }
        let mutable lhs: [types::Object] = nil
        for expr in assign.lhs {
            let (id, mutable ok) = try_as<&ast::Ident>(expr)
            if not ok {
                continue 'calls
            }
            let mutable obj: types::Object = nil
            (obj, ok) = info.defs[id]
            if not ok {
                continue 'calls
            }
            lhs = lhs.appending(obj)
        }
        let mutable next = inspector::Cursor {}
        (next, ok) = parent.next_sibling()
        if not ok {
            continue
        }
        let mutable defr: &ast::DeferStmt = nil
        (defr, ok) = try_as<&ast::DeferStmt>(next.node())
        if not ok {
            continue
        }
        let mutable defer_id: &ast::Ident = nil
        (defer_id, ok) = try_as<&ast::Ident>(defr.call.fun)
        if not ok or not sole_use_is(index, lhs[1], defer_id) {
            continue
        }
        let mutable test_obj: types::Object = nil
        {
            let (cur_func, ok) = enclosing_func(cur)
            if ok {
                when cur_func.node() is {
                    &ast::FuncLit as n => {
                        {
                            let (ek, idx) = cur_func.parent_edge()
                            if ek == edge::CALL_EXPR_ARGS and idx == 1 {
                                let obj = typeutil::callee(info, assert_as<&ast::CallExpr>(cur_func.parent().node()))
                                if (typesinternal::is_method_named(obj, "testing", "T", "Run") or typesinternal::is_method_named(obj, "testing", "B", "Run")) and n.type.params.list[0].names.length() == 1 {
                                    test_obj = info.defs[n.type.params.list[0].names[0]]
                                }
                            }
                        }
                    }
                    &ast::FuncDecl as n => {
                        test_obj = is_test_fn(info, n)
                    }
                }
            }
        }
        if test_obj != nil and analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur), versions::GO1_24) {
            {
                let (_, obj) = lhs[0].parent().lookup_parent(test_obj.name(), lhs[0].pos())
                if obj == test_obj {
                    pass.report(analysis::Diagnostic {
                        pos: call.fun.pos(),
                        end: call.fun.end(),
                        message: fmt::sprintf("context.WithCancel can be modernized using %s.Context", test_obj.name()),
                        suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace context.WithCancel with %s.Context", test_obj.name()), text_edits: [analysis::TextEdit { pos: assign.pos(), end: defr.end(), new_text: fmt::appendf(nil, "%s := %s.Context()", lhs[0].name(), test_obj.name()) }] }],
                    })
                }
            }
        }
    }
    return (nil, nil)
}

// sole_use_is reports whether id is the sole Ident that uses obj.
// (It returns false if there were no uses of obj.)
function sole_use_is(mutable index: &typeindex::Index, obj: types::Object, id: &ast::Ident) -> boolean {
    let mutable empty = true
    for use in index.uses(obj) {
        empty = false
        if use.node() != id {
            return false
        }
    }
    return not empty
}

// is_test_fn checks whether fn is a test function (TestX, BenchmarkX, FuzzX),
// returning the corresponding types.Object of the *testing.{T,B,F} argument.
// Returns nil if fn is a test function, but the testing.{T,B,F} argument is
// unnamed (or _).
// TODO(rfindley): consider handling the case of an unnamed argument, by adding
// an edit to give the argument a name.
// Adapted from go/analysis/passes/tests.
// TODO(rfindley): consider refactoring to share logic.
function is_test_fn(info: &types::Info, fn: &ast::FuncDecl) -> types::Object {
    if (fn.type.results != nil and fn.type.results.list.length() > 0) or fn.type.params == nil or fn.type.params.list.length() != 1 or fn.type.params.list[0].names.length() != 1 {
        return nil
    }
    let prefix = test_kind(fn.name.name)
    if prefix == "" {
        return nil
    }
    {
        let tparams = fn.type.type_params
        if tparams != nil and tparams.list.length() > 0 {
            return nil
        }
    }
    let obj = info.defs[fn.type.params.list[0].names[0]]
    if obj == nil {
        return nil
    }
    let mutable name: string = ""
    when prefix is {
        "Test" => {
            name = "T"
        }
        "Benchmark" => {
            name = "B"
        }
        "Fuzz" => {
            name = "F"
        }
    }
    if not typesinternal::is_pointer_to_named(obj.type(), "testing", name) {
        return nil
    }
    return obj
}

// test_kind returns "Test", "Benchmark", or "Fuzz" if name is a valid resp.
// test, benchmark, or fuzz function name. Otherwise, isTestName returns "".
// Adapted from go/analysis/passes/tests.isTestName.
function test_kind(name: string) -> string {
    let mutable prefix: string = ""
    when {
        strings::has_prefix(name, "Test") => {
            prefix = "Test"
        }
        strings::has_prefix(name, "Benchmark") => {
            prefix = "Benchmark"
        }
        strings::has_prefix(name, "Fuzz") => {
            prefix = "Fuzz"
        }
    }
    if prefix == "" {
        return ""
    }
    let suffix = name[prefix.length()..]
    if suffix.length() == 0 {
        return prefix
    }
    let (r, _) = utf8::decode_rune_in_string(suffix)
    if unicode::is_lower(r) {
        return ""
    }
    return prefix
}
