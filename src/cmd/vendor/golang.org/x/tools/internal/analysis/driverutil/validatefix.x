// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/driverutil/validatefix.go
module driverutil

import cmp
import fmt
import go.token
import slices
import "golang.org/x/tools/go/analysis"

// validate_fixes validates the set of fixes for a single diagnostic.
// Any error indicates a bug in the originating analyzer.
// It updates fixes so that fixes[*].End.IsValid().
// It may be used as part of an analysis driver implementation.
export function validate_fixes(fset: &token::FileSet, a: &analysis::Analyzer, mutable fixes: [analysis::SuggestedFix]) -> Error {
    let mutable fix_messages = ({string: boolean})::new()
    for i in 0..<fixes.length() {
        let fix = &fixes[i]
        if fix_messages[fix.message] {
            return fmt::errorf("analyzer %q suggests two fixes with same Message (%s)", a.name, fix.message)
        }
        fix_messages[fix.message] = true
        {
            let err = validate_fix(fset, fix)
            if err != nil {
                return fmt::errorf("analyzer %q suggests invalid fix (%s): %v", a.name, fix.message, err)
            }
        }
    }
    return nil
}

// validate_fix validates a single fix.
// Any error indicates a bug in the originating analyzer.
// It updates fix so that fix.End.IsValid().
function validate_fix(mutable fset: &token::FileSet, mutable fix: &analysis::SuggestedFix) -> Error {
    slices::sort_stable_func(fix.text_edits, function(x: analysis::TextEdit, y: analysis::TextEdit) -> integer {
        {
            let sign = cmp::compare(x.pos, y.pos)
            if sign != 0 {
                return sign
            }
        }
        return cmp::compare(x.end, y.end)
    })
    let mutable prev: &analysis::TextEdit = nil
    for i in 0..<fix.text_edits.length() {
        let mutable edit = &fix.text_edits[i]
        let start = edit.pos
        let mutable file = fset.file(start)
        if file == nil {
            return fmt::errorf("no token.File for TextEdit.Pos (%v)", edit.pos)
        }
        let file_end = (file.base() + file.size()) as token::Pos
        {
            let end = edit.end
            if end.is_valid() {
                if end < start {
                    return fmt::errorf("TextEdit.Pos (%v) > TextEdit.End (%v)", edit.pos, edit.end)
                }
                let mutable end_file = fset.file(end)
                if end_file != file and end < file_end + 10 {
                    edit.end = file_end
                    continue
                }
                if end_file == nil {
                    return fmt::errorf("no token.File for TextEdit.End (%v; File(start).FileEnd is %d)", end, file.base() + file.size())
                }
                if end_file != file {
                    return fmt::errorf("edit #%d spans files (%v and %v)", i, file.position(edit.pos), end_file.position(edit.end))
                }
            } else {
                edit.end = start
            }
        }
        {
            let eof = file_end
            if edit.end > eof {
                return fmt::errorf("end is (%v) beyond end of file (%v)", edit.end, eof)
            }
        }
        if prev != nil and edit.pos < prev.end {
            let xpos = fset.position(prev.pos)
            let xend = fset.position(prev.end)
            let ypos = fset.position(edit.pos)
            let yend = fset.position(edit.end)
            return fmt::errorf("overlapping edits to %s (%d:%d-%d:%d and %d:%d-%d:%d)", xpos.filename, xpos.line, xpos.column, xend.line, xend.column, ypos.line, ypos.column, yend.line, yend.column)
        }
        prev = edit
    }
    return nil
}
