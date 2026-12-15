// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/fmtappendf.x
module modernize

import fmt
import go.ast
import go.constant
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/fmtstr"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let fmt_appendf_analyzer = &analysis::Analyzer {
    name: "fmtappendf",
    doc: analyzerutil::must_extract_doc(doc, "fmtappendf"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: fmtappendf,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#fmtappendf",
}

// The fmtappend function replaces [byte](fmt.Sprintf(...)) by
// fmt.Appendf(nil, ...), and similarly for Sprint, Sprintln.
function fmtappendf(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    for fn in (([types::Object]) { index.object("fmt", "Sprintf"), index.object("fmt", "Sprintln"), index.object("fmt", "Sprint") }) {
        for cur_call in index.calls(fn) {
            let call = assert_as<&ast::CallExpr>(cur_call.node())
            {
                let (ek, idx) = cur_call.parent_edge()
                if ek == edge::CALL_EXPR_ARGS and idx == 0 {
                    let mutable conv = assert_as<&ast::CallExpr>(cur_call.parent().node())
                    let info = pass.types_info
                    let tv = info.types[conv.fun]
                    if tv.is_type() and types::identical(tv.type, byte_slice_type) {
                        if call.args.length() == 0 {
                            continue
                        }
                        if fn.name() == "Sprint" or fn.name() == "Sprintf" {
                            let format = info.types[call.args[0]].value
                            if format != nil and may_format_empty(constant::string_val(format)) {
                                continue
                            }
                        }
                        let mutable id: &ast::Ident = nil
                        when ast::unparen(call.fun) is {
                            &ast::SelectorExpr as e => {
                                id = e.sel
                            }
                            &ast::Ident as e => {
                                id = e
                            }
                        }
                        let old = fn.name()
                        let new = strings::replace(fn.name(), "Sprint", "Append", 1)
                        let edits: [analysis::TextEdit] = [analysis::TextEdit { pos: conv.pos(), end: conv.args[0].pos() }, analysis::TextEdit { pos: conv.args[0].end(), end: conv.rparen + 1 }, analysis::TextEdit { pos: id.pos(), end: id.end(), new_text: new as [byte] }, analysis::TextEdit { pos: call.lparen + 1, new_text: "nil, " as [byte] }]
                        if not analyzerutil::file_uses_go_version(pass, astutil::enclosing_file(cur_call), versions::GO1_19) {
                            continue
                        }
                        pass.report(analysis::Diagnostic {
                            pos: conv.pos(),
                            end: conv.end(),
                            message: fmt::sprintf("Replace []byte(fmt.%s...) with fmt.%s", old, new),
                            suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace []byte(fmt.%s...) with fmt.%s", old, new), text_edits: edits }],
                        })
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// may_format_empty reports whether fmt.Sprintf might produce an empty string.
// It returns false in the following two cases:
// 1. formatStr contains non-operation characters.
// 2. formatStr contains formatting verbs besides s, v, x, X (verbs which may
// produce empty results)
// In all other cases it returns true.
function may_format_empty(format_str: string) -> boolean {
    if format_str == "" {
        return true
    }
    let (operations, err) = fmtstr::parse(format_str, 0)
    if err != nil {
        return false
    }
    let mutable total_ops_len = 0
    for op in operations {
        total_ops_len += op.text.length()
        if not strings::contains_rune("svxX", op.verb.verb as character) and op.prec.fixed != 0 {
            return false
        }
    }
    if total_ops_len != format_str.length() {
        return false
    }
    return true
}
