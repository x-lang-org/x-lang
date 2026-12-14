// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/plusbuild.go
module modernize

import go.ast
import go.parser
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/versions"

export let plus_build_analyzer = &analysis::Analyzer {
    name: "plusbuild",
    doc: analyzerutil::must_extract_doc(doc, "plusbuild"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#plusbuild",
    run: plusbuild,
}

function plusbuild(pass: &analysis::Pass) -> (any, Error) {
    let check = function(f: &ast::File) {
        if not analyzerutil::file_uses_go_version(pass, f, versions::GO1_18) {
            return
        }
        for g in f.comments {
            let mutable saw_go_build = false
            for c in g.list {
                if saw_go_build and strings::has_prefix(c.text, "// +build ") {
                    pass.report(analysis::Diagnostic {
                        pos: c.pos(),
                        end: c.end(),
                        message: "+build line is no longer needed",
                        suggested_fixes: [analysis::SuggestedFix { message: "Remove obsolete +build line", text_edits: [analysis::TextEdit { pos: c.pos(), end: c.end() }] }],
                    })
                    break
                }
                if strings::has_prefix(c.text, "//go:build ") {
                    saw_go_build = true
                }
            }
        }
    }
    for f in pass.files {
        check(f)
    }
    for name in pass.ignored_files {
        if strings::has_suffix(name, ".go") {
            let (f, err) = parser::parse_file(pass.fset, name, nil, parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
            if err != nil {
                continue
            }
            check(f)
        }
    }
    return (nil, nil)
}
