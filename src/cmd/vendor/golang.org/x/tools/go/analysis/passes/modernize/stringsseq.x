// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/stringsseq.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let strings_seq_analyzer = &analysis::Analyzer {
    name: "stringsseq",
    doc: analyzerutil::must_extract_doc(doc, "stringsseq"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: stringsseq,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#stringsseq",
}

// stringsseq offers a fix to replace a call to strings.Split with
// SplitSeq or strings.Fields with FieldsSeq
// when it is the operand of a range loop, either directly:
// for _, line := range strings.Split() {...}
// or indirectly, if the variable's sole use is the range statement:
// lines := strings.Split()
// for _, line := range lines {...}
// Variants:
// - bytes.SplitSeq
// - bytes.FieldsSeq
function stringsseq(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    let strings_split = index.object("strings", "Split")
    let strings_fields = index.object("strings", "Fields")
    let bytes_split = index.object("bytes", "Split")
    let bytes_fields = index.object("bytes", "Fields")
    if not index.used(strings_split, strings_fields, bytes_split, bytes_fields) {
        return (nil, nil)
    }
    for cur_file in files_using_go_version(pass, versions::GO1_24) {
        for cur_range in cur_file.preorder(nil as &ast::RangeStmt) {
            let rng = assert_as<&ast::RangeStmt>(cur_range.node())
            {
                let (id, ok) = try_as<&ast::Ident>(rng.key)
                if ok and id.name != "_" {
                    continue
                }
            }
            let (mutable call, ok) = try_as<&ast::CallExpr>(rng.x)
            if not ok {
                {
                    let (id, ok) = try_as<&ast::Ident>(rng.x)
                    if ok {
                        {
                            let (v, ok) = try_as<&types::Var>(info.uses[id])
                            if ok {
                                {
                                    let (ek, idx) = cur_range.parent_edge()
                                    if ek == edge::BLOCK_STMT_LIST and idx > 0 {
                                        let (cur_prev, _) = cur_range.prev_sibling()
                                        {
                                            let (assign, ok) = try_as<&ast::AssignStmt>(cur_prev.node())
                                            if ok and assign.tok == token::DEFINE and assign.lhs.length() == 1 and assign.rhs.length() == 1 and info.defs[assert_as<&ast::Ident>(assign.lhs[0])] == v and sole_use_is(index, v, id) {
                                                (call, _) = try_as<&ast::CallExpr>(assign.rhs[0])
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if call != nil {
                let mutable edits: [analysis::TextEdit] = nil
                if rng.key != nil {
                    let mutable end = rng.range
                    if rng.value != nil {
                        end = rng.value.pos()
                    }
                    edits = edits.appending(analysis::TextEdit { pos: rng.key.pos(), end: end })
                }
                let (mutable sel, ok) = try_as<&ast::SelectorExpr>(call.fun)
                if not ok {
                    continue
                }
                {
                    let obj = typeutil::callee(info, call)
                    when obj is {
                        nil => {
                        }
                        strings_split | strings_fields | bytes_split | bytes_fields => {
                            let old_fn_name = obj.name()
                            let seq_fn_name = fmt::sprintf("%sSeq", old_fn_name)
                            pass.report(analysis::Diagnostic {
                                pos: sel.pos(),
                                end: sel.end(),
                                message: fmt::sprintf("Ranging over %s is more efficient", seq_fn_name),
                                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace %s with %s", old_fn_name, seq_fn_name), text_edits: edits.appending(analysis::TextEdit { pos: sel.sel.pos(), end: sel.sel.end(), new_text: seq_fn_name as [byte] }) }],
                            })
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}
