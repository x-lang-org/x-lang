// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package timeformat defines an Analyzer that checks for the use
// of time.Format or time.Parse calls with a bad format.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/timeformat/timeformat.go
module timeformat

import embed as _
import go.ast
import go.constant
import go.token
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

const BAD_FORMAT = "2006-02-01"

const GOOD_FORMAT = "2006-01-02"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "timeformat",
    doc: analyzerutil::must_extract_doc(doc, "timeformat"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/timeformat",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let call = assert_as<&ast::CallExpr>(n)
        let obj = typeutil::callee(pass.types_info, call)
        if not typesinternal::is_method_named(obj, "time", "Time", "Format") and not typesinternal::is_function_named(obj, "time", "Parse") {
            return
        }
        if call.args.length() > 0 {
            let arg = call.args[0]
            let bad_at = bad_format_at(pass.types_info, arg)
            if bad_at > -1 {
                {
                    let (_, ok) = try_as<&ast::BasicLit>(arg)
                    if ok {
                        let pos = (arg.pos() as integer) + bad_at + 1
                        let end = pos + BAD_FORMAT.length()
                        pass.report(analysis::Diagnostic {
                            pos: pos as token::Pos,
                            end: end as token::Pos,
                            message: BAD_FORMAT + " should be " + GOOD_FORMAT,
                            suggested_fixes: [analysis::SuggestedFix { message: "Replace " + BAD_FORMAT + " with " + GOOD_FORMAT, text_edits: [analysis::TextEdit { pos: pos as token::Pos, end: end as token::Pos, new_text: GOOD_FORMAT as [byte] }] }],
                        })
                    } else {
                        pass.reportf(arg.pos(), BAD_FORMAT + " should be " + GOOD_FORMAT)
                    }
                }
            }
        }
    })
    return (nil, nil)
}

// bad_format_at return the start of a bad format in e or -1 if no bad format is found.
function bad_format_at(info: &types::Info, e: ast::Expr) -> integer {
    let (tv, mutable ok) = info.types[e]
    if not ok {
        return -1
    }
    let mutable t: &types::Basic = nil
    (t, ok) = try_as<&types::Basic>(tv.type)
    if not ok or t.info() & types::IS_STRING == 0 {
        return -1
    }
    if tv.value == nil {
        return -1
    }
    return strings::index(constant::string_val(tv.value), BAD_FORMAT)
}
