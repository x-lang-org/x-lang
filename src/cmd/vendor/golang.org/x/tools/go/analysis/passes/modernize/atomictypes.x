// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/atomictypes.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let atomic_types_analyzer = &analysis::Analyzer {
    name: "atomictypes",
    doc: analyzerutil::must_extract_doc(doc, "atomictypes"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: run_atomic,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#atomictypes",
}

// sync/atomic functions of interest. Some added in go1.19, some added in go1.23.
let sync_atomic_funcs = [
    "AddInt32", "AddInt64", "AddUint32", "AddUint64", "AddUintptr", "CompareAndSwapInt32",
    "CompareAndSwapInt64", "CompareAndSwapUint32", "CompareAndSwapUint64",
    "CompareAndSwapUintptr", "LoadInt32", "LoadInt64", "LoadUint32", "LoadUint64",
    "LoadUintptr", "StoreInt32", "StoreInt64", "StoreUint32", "StoreUint64", "StoreUintptr",
    "SwapInt32", "SwapInt64", "SwapUint32", "SwapUint64", "SwapUintptr", "AndInt32",
    "AndInt64", "AndUint32", "AndUint64", "AndUintptr", "OrInt32", "OrInt64", "OrUint32",
    "OrUint64", "OrUintptr"
]

function run_atomic(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "sync/atomic") {
        return (nil, nil)
    }
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let mutable atomic_pkg: &types::Package = nil
    let mutable vars = ({&types::Var: string})::new()
    for func_name in sync_atomic_funcs {
        let obj = index.object("sync/atomic", func_name)
        if obj == nil {
            continue
        }
        atomic_pkg = obj.pkg()
        for cur_call in index.calls(obj) {
            let call = assert_as<&ast::CallExpr>(cur_call.node())
            {
                let (unary, ok) = try_as<&ast::UnaryExpr>(call.args[0])
                if ok and unary.op == token::AND {
                    let mutable v: &types::Var = nil
                    when unary.x is {
                        &ast::Ident as x => {
                            (v, _) = try_as<&types::Var>(info.uses[x])
                        }
                        &ast::SelectorExpr as x => {
                            {
                                let (mutable seln, ok) = info.selections[x]
                                if ok {
                                    (v, _) = try_as<&types::Var>(seln.obj())
                                }
                            }
                        }
                    }
                    if v != nil and not v.object.exported() {
                        when v.kind() is {
                            types::RECV_VAR | types::PARAM_VAR | types::RESULT_VAR => {
                                continue
                            }
                        }
                        vars[v] = func_name
                    }
                }
            }
        }
    }
    label 'nextvar:
    for (v, func_name) in vars {
        let mutable fix_files = ({&ast::File: boolean})::new()
        let (def, ok) = index.def(v)
        if not ok {
            continue
        }
        let mutable typ: ast::Expr = nil
        let mutable names: [&ast::Ident] = nil
        when def.parent().node() is {
            &ast::Field as parent => {
                names = parent.names
                typ = parent.type
            }
            &ast::ValueSpec as parent => {
                if parent.values.length() > 0 {
                    continue
                }
                names = parent.names
                typ = parent.type
            }
        }
        if names.length() != 1 or typ == nil {
            continue
        }
        let old_type = info.type_of(typ)
        let new_type = strings::title(old_type.underlying().string())
        let file = astutil::enclosing_file(def)
        let (pkg_prefix, mutable edits) = refactor::add_import(pass.types_info, file, "atomic", "sync/atomic", "", def.node().pos())
        edits = edits.appending(analysis::TextEdit { pos: typ.pos(), end: typ.end(), new_text: fmt::appendf(nil, "%s%s", pkg_prefix, new_type) })
        fix_files[file] = true
        let mutable valid_uses: [inspector::Cursor] = nil
        for cur in index.uses(v) {
            if v.is_field() and cur.parent_edge_kind() == edge::KEY_VALUE_EXPR_KEY {
                continue 'nextvar
            }
            if cur.parent_edge_kind() == edge::SELECTOR_EXPR_SEL {
                cur = cur.parent()
            }
            let mutable valid = false
            if cur.parent_edge_kind() == edge::UNARY_EXPR_X and (assert_as<&ast::UnaryExpr>(cur.parent().node())).op == token::AND {
                {
                    let (ek, idx) = cur.parent().parent_edge()
                    if ek == edge::CALL_EXPR_ARGS and idx == 0 {
                        let cur_call = cur.parent().parent()
                        let call = assert_as<&ast::CallExpr>(cur_call.node())
                        {
                            let (mutable fn, ok) = try_as<&types::Func>(typeutil::callee(info, call))
                            if ok and fn.pkg() == atomic_pkg {
                                valid = true
                            }
                        }
                    }
                }
            }
            if not valid {
                continue 'nextvar
            }
            valid_uses = valid_uses.appending(cur)
        }
        for cur in valid_uses {
            let vexpr = cur.node()
            let mutable call = assert_as<&ast::CallExpr>(cur.parent().parent().node())
            let mutable fn = assert_as<&types::Func>(typeutil::callee(info, call))
            let mutable after = vexpr.end()
            if call.args.length() > 1 {
                after = call.args[1].pos()
            }
            let verb = strings::trim_suffix(fn.object.name(), new_type)
            edits = edits.extend([analysis::TextEdit { pos: call.pos(), end: vexpr.pos() }, analysis::TextEdit { pos: vexpr.end(), end: after, new_text: fmt::appendf(nil, ".%s(", verb) }])
            fix_files[astutil::enclosing_file(cur)] = true
        }
        if not (analyzerutil::file_uses_go_version(pass, file, versions::GO1_19) or (analyzerutil::file_uses_go_version(pass, file, versions::GO1_23) and (strings::has_prefix(func_name, "And") or strings::has_prefix(func_name, "Or")))) {
            continue
        }
        if not is_local(v) and pass.ignored_files.length() > 0 {
            continue
        }
        pass.report(analysis::Diagnostic {
            pos: names[0].pos(),
            end: typ.end(),
            message: fmt::sprintf("var %s %s may be simplified using atomic.%s", v.object.name(), old_type, new_type),
            suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace %s by atomic.%s", old_type, new_type), text_edits: edits }],
        })
    }
    return (nil, nil)
}
