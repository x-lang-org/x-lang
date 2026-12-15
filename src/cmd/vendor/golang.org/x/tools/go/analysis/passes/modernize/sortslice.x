// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/sortslice.x
module modernize

import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

// (Not to be confused with go/analysis/passes/sortslice.)
export let slices_sort_analyzer = &analysis::Analyzer {
    name: "slicessort",
    doc: analyzerutil::must_extract_doc(doc, "slicessort"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: slicessort,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#slicessort",
}

// The slicessort pass replaces sort.Slice(slice, less) with
// slices.Sort(slice) when slice is a []T and less is a FuncLit
// equivalent to cmp.Ordered[T].
// sort.Slice(s, func(i, j int) bool { return s[i] < s[j] })
// =>	slices.Sort(s)
// There is no slices.SortStable.
// TODO(adonovan): support
// - sort.Slice(s, func(i, j int) bool { return s[i] ... s[j] })
// -> slices.SortFunc(s, func(x, y T) int { return x ... y })
// iff all uses of i, j can be replaced by s[i], s[j] and "<" can be replaced with cmp.Compare.
// - As above for sort.SliceStable -> slices.SortStableFunc.
// - sort.Sort(x) where x has a named slice type whose Less method is the natural order.
// -> sort.Slice(x)
function slicessort(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "slices", "sort", "runtime") {
        return (nil, nil)
    }
    let info = pass.types_info
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let sort_slice = index.object("sort", "Slice")
    for cur_call in index.calls(sort_slice) {
        let mutable call = assert_as<&ast::CallExpr>(cur_call.node())
        {
            let (lit, ok) = try_as<&ast::FuncLit>(call.args[1])
            if ok and lit.body.list.length() == 1 {
                let mutable sig = assert_as<&types::Signature>(info.types[lit.type].type)
                let s = call.args[0]
                let i = sig.params().at(0)
                let j = sig.params().at(1)
                {
                    let (ret, ok) = try_as<&ast::ReturnStmt>(lit.body.list[0])
                    if ok {
                        {
                            let (compare, ok) = try_as<&ast::BinaryExpr>(ret.results[0])
                            if ok and compare.op == token::LSS {
                                let is_index = function(e: ast::Expr, v: &types::Var) -> boolean {
                                    let (index, ok) = try_as<&ast::IndexExpr>(e)
                                    return ok and astutil::equal_syntax(index.x, s) and is<&ast::Ident>(index.index) and info.uses[assert_as<&ast::Ident>(index.index)] == v
                                }
                                let file = astutil::enclosing_file(cur_call)
                                if is_index(compare.x, i) and is_index(compare.y, j) and analyzerutil::file_uses_go_version(pass, file, versions::GO1_21) {
                                    let (prefix, import_edits) = refactor::add_import(info, file, "slices", "slices", "Sort", call.pos())
                                    pass.report(analysis::Diagnostic {
                                        pos: call.fun.pos(),
                                        end: call.fun.end(),
                                        message: "sort.Slice can be modernized using slices.Sort",
                                        suggested_fixes: [analysis::SuggestedFix { message: "Replace sort.Slice call by slices.Sort", text_edits: import_edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: (prefix + "Sort") as [byte] }, analysis::TextEdit { pos: call.args[0].end(), end: call.rparen } }) }],
                                    })
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}
