// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/reflect.x
module modernize

import go.ast
import go.types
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

export let reflect_type_for_analyzer = &analysis::Analyzer {
    name: "reflecttypefor",
    doc: analyzerutil::must_extract_doc(doc, "reflecttypefor"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: reflecttypefor,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#reflecttypefor",
}

function reflecttypefor(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let reflect_type_of = index.object("reflect", "TypeOf")
    for cur_call in index.calls(reflect_type_of) {
        let mutable call = assert_as<&ast::CallExpr>(cur_call.node())
        let expr = call.args[0]
        if info.types[expr].is_nil() {
            continue
        }
        if not typesinternal::no_effects(info, expr) {
            continue
        }
        let mutable t = info.type_of(expr)
        let mutable edits: [analysis::TextEdit] = nil
        if cur_call.parent_edge_kind() == edge::SELECTOR_EXPR_X {
            let cur_sel = astutil::unparen_enclosing_cursor(cur_call).parent()
            if cur_sel.parent_edge_kind() == edge::CALL_EXPR_FUN {
                let mutable call2 = assert_as<&ast::CallExpr>(astutil::unparen_enclosing_cursor(cur_sel).parent().node())
                let obj = typeutil::callee(info, call2)
                if typesinternal::is_method_named(obj, "reflect", "Type", "Elem") {
                    {
                        let (typ, has_elem) = try_as<interface { function elem() -> types::Type }>(t)
                        if has_elem {
                            t = typ.elem()
                            edits = [analysis::TextEdit { pos: call.end(), end: call2.end() }]
                        }
                    }
                }
            }
        }
        if types::is_interface(t) and edits == nil {
            continue
        }
        if uses_non_type_symbol(info, expr) {
            continue
        }
        let file = astutil::enclosing_file(cur_call)
        if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_22) {
            continue
        }
        let qual = typesinternal::file_qualifier(file, pass.pkg)
        let tstr = types::type_string(t, qual)
        let (mutable sel, ok) = try_as<&ast::SelectorExpr>(call.fun)
        if not ok {
            continue
        }
        if is_complicated_type(t) {
            continue
        }
        let old_len = (expr.end() - expr.pos()) as integer
        let new_len = tstr.length()
        if new_len >= 16 and new_len > 3 * old_len {
            continue
        }
        pass.report(analysis::Diagnostic {
            pos: call.fun.pos(),
            end: call.fun.end(),
            message: "reflect.TypeOf call can be simplified using TypeFor",
            suggested_fixes: [analysis::SuggestedFix { message: "Replace TypeOf by TypeFor", text_edits: ([analysis::TextEdit]) { analysis::TextEdit { pos: sel.sel.pos(), end: sel.sel.end(), new_text: ("TypeFor[" + tstr + "]") as [byte] }, analysis::TextEdit { pos: call.lparen + 1, end: call.rparen } }.extend(edits) }],
        })
    }
    return (nil, nil)
}

// uses_non_type_symbol reports whether expr uses a non-type symbol:
// a value-level object (a var, const, or func) or any other named entity
// whose identifier would disappear in a TypeFor replacement. We suppress
// the fix in that case so the rewrite does not erase a symbol the author
// named on purpose, for example reflect.TypeOf(f), reflect.TypeOf(x.Field),
// or a named array length such as [arrayLen]byte.
// Type names, package names, nil, and builtins are not such symbols: they
// either reappear in the type argument (e.g. T in reflect.TypeOf(T{})) or
// are irrelevant to it, so the rewrite is allowed.
function uses_non_type_symbol(info: &types::Info, expr: ast::Expr) -> boolean {
    for n in ast::preorder(expr) {
        let (id, ok) = try_as<&ast::Ident>(n)
        if not ok {
            continue
        }
        when info.uses[id] is {
            &types::TypeName | &types::PkgName | &types::Nil | &types::Builtin => {
            }
            _ => {
                return true
            }
        }
    }
    return false
}

// is_complicated_type reports whether type t is complicated, e.g. it is or contains an
// unnamed struct, interface, or function signature.
function is_complicated_type(t: types::Type) -> boolean {
    let mutable check: (types::Type) -> boolean = nil
    check = function(typ: types::Type) -> boolean {
        when typ is {
            typesinternal::NamedOrAlias as t => {
                for ta in t.type_args().types() {
                    if check(ta) {
                        return true
                    }
                }
                return false
            }
            &types::Struct | &types::Interface | &types::Signature => {
                return true
            }
            &types::Pointer as t => {
                return check(t.elem())
            }
            &types::Slice as t => {
                return check(t.elem())
            }
            &types::Array as t => {
                return check(t.elem())
            }
            &types::Chan as t => {
                return check(t.elem())
            }
            &types::Map as t => {
                return check(t.key()) or check(t.elem())
            }
            &types::Basic => {
                return false
            }
            &types::TypeParam => {
                return false
            }
            _ => {
                return true
            }
        }
    }
    return check(t)
}
