// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/internal/analysis/driverutil/print.x
module driverutil

import cmp
import encoding.json
import fmt
import go.token
import io
import log
import os
import strings
import "golang.org/x/tools/go/analysis"

// print_plain prints a diagnostic in plain text form.
// If contextLines is nonnegative, it also prints the
// offending line plus this many lines of context.
export function print_plain(out: io::Writer, mutable fset: &token::FileSet, context_lines: integer, diag: analysis::Diagnostic) {
    let print = function(pos: token::Pos, end: token::Pos, message: string) {
        let posn = fset.position(pos)
        fmt::fprintf(out, "%s: %s\n", posn, message)
        if context_lines >= 0 {
            let mutable end = fset.position(end)
            if not end.is_valid() {
                end = posn
            }
            let (data, _) = os::read_file(posn.filename)
            let lines = strings::split(data as string, "\n")
            {
                let mutable i = posn.line - context_lines
                while i <= end.line + context_lines {
                    if 1 <= i and i <= lines.length() {
                        fmt::fprintf(out, "%d\t%s\n", i, lines[i - 1])
                    }
                    i += 1
                }
            }
        }
    }
    print(diag.pos, diag.end, diag.message)
    for rel in diag.related {
        print(rel.pos, rel.end, "\t" + rel.message)
    }
}

// A JSONTree is a mapping from package ID to analysis name to result.
// Each result is either a jsonError or a list of JSONDiagnostic.
export type JSONTree = {string: {string: any}}

// A TextEdit describes the replacement of a portion of a file.
// Start and End are zero-based half-open indices into the original byte
// sequence of the file, and New is the new text.
export struct JSONTextEdit {
    export filename: string `json:"filename"`,
    export start: integer `json:"start"`,
    export end: integer `json:"end"`,
    export new: string `json:"new"`,
}

// A JSONSuggestedFix describes an edit that should be applied as a whole or not
// at all. It might contain multiple TextEdits/text_edits if the SuggestedFix
// consists of multiple non-contiguous edits.
export struct JSONSuggestedFix {
    export message: string `json:"message"`,
    export edits: [JSONTextEdit] `json:"edits"`,
}

// A JSONDiagnostic describes the JSON schema of an analysis.Diagnostic.
export struct JSONDiagnostic {
    export category: string `json:"category,omitempty"`,
    export posn: string `json:"posn"`,
    export end: string `json:"end"`,
    export message: string `json:"message"`,
    export suggested_fixes: [JSONSuggestedFix] `json:"suggested_fixes,omitempty"`,
    export related: [JSONRelatedInformation] `json:"related,omitempty"`,
}

// A JSONRelated describes a secondary position and message related to
// a primary diagnostic.
export struct JSONRelatedInformation {
    export posn: string `json:"posn"`,
    export end: string `json:"end"`,
    export message: string `json:"message"`,
}

// JSONTree.add adds the result of analysis 'name' on package 'id'.
// The result is either a list of diagnostics or an error.
export function (mutable tree: JSONTree).add(mutable fset: &token::FileSet, id: string, name: string, diags: [analysis::Diagnostic], err: Error) {
    let mutable v: any = nil
    if err != nil {
        struct JsonError {
            export err: string `json:"error"`,
        }
        v = JsonError { err: err.error() }
    } else if diags.length() > 0 {
        let mutable diagnostics = ([JSONDiagnostic])::with_capacity(diags.length())
        for f in diags {
            let mutable fixes: [JSONSuggestedFix] = nil
            for fix in f.suggested_fixes {
                let mutable edits: [JSONTextEdit] = nil
                for edit in fix.text_edits {
                    edits = edits.appending(JSONTextEdit {
                        filename: fset.position(edit.pos).filename,
                        start: fset.position(edit.pos).offset,
                        end: fset.position(edit.end).offset,
                        new: edit.new_text as string,
                    })
                }
                fixes = fixes.appending(JSONSuggestedFix { message: fix.message, edits: edits })
            }
            let mutable related: [JSONRelatedInformation] = nil
            for r in f.related {
                related = related.appending(JSONRelatedInformation { posn: fset.position(r.pos).string(), end: fset.position(cmp::or_else(r.end, r.pos)).string(), message: r.message })
            }
            let jdiag = JSONDiagnostic {
                category: f.category,
                posn: fset.position(f.pos).string(),
                end: fset.position(cmp::or_else(f.end, f.pos)).string(),
                message: f.message,
                suggested_fixes: fixes,
                related: related,
            }
            diagnostics = diagnostics.appending(jdiag)
        }
        v = diagnostics
    }
    if v != nil {
        let (mutable m, ok) = tree[id]
        if not ok {
            m = ({string: any})::new()
            tree[id] = m
        }
        m[name] = v
    }
}

export function (tree: JSONTree).print(out: io::Writer) -> Error {
    let (data, mutable err) = json::marshal_indent(tree, "", "\t")
    if err != nil {
        log::panicf("internal error: JSON marshaling failed: %v", err)
    }
    (_, err) = fmt::fprintf(out, "%s\n", data)
    return err
}
