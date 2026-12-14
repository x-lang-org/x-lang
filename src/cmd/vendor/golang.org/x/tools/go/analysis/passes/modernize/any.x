// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/any.go
module modernize

import go.ast
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/versions"

export let any_analyzer = &analysis::Analyzer {
    name: "any",
    doc: analyzerutil::must_extract_doc(doc, "any"),
    requires: [inspect::analyzer],
    run: run_any,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#any",
}

// The any pass replaces interface{} with go1.18's 'any'.
function run_any(pass: &analysis::Pass) -> (any, Error) {
    for cur_file in files_using_go_version(pass, versions::GO1_18) {
        for cur_iface in cur_file.preorder(nil as &ast::InterfaceType) {
            let mutable iface = assert_as<&ast::InterfaceType>(cur_iface.node())
            if iface.methods.num_fields() == 0 {
                if lookup(pass.types_info, cur_iface, "any") == builtin_any {
                    pass.report(analysis::Diagnostic {
                        pos: iface.pos(),
                        end: iface.end(),
                        message: "interface{} can be replaced by any",
                        suggested_fixes: [analysis::SuggestedFix { message: "Replace interface{} by any", text_edits: [analysis::TextEdit { pos: iface.pos(), end: iface.end(), new_text: "any" as [byte] }] }],
                    })
                }
            }
        }
    }
    return (nil, nil)
}
