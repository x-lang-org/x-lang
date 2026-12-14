// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/diagnostic.go
module analysis

import go.token

// A Diagnostic is a message associated with a source location or range.
// An Analyzer may return a variety of diagnostics; the optional Category,
// which should be a constant, may be used to classify them.
// It is primarily intended to make it easy to look up documentation.
// All Pos values are interpreted relative to Pass.Fset. If End is
// provided, the diagnostic is specified to apply to the range between
// Pos and End.
export struct Diagnostic {
    export pos: token::Pos,
    export end: token::Pos,
    export category: string,
    export message: string,
    export url: string,
    export suggested_fixes: [SuggestedFix],
    export related: [RelatedInformation],
}

// RelatedInformation contains information related to a diagnostic.
// For example, a diagnostic that flags duplicated declarations of a
// variable may include one RelatedInformation per existing
// declaration.
export struct RelatedInformation {
    export pos: token::Pos,
    export end: token::Pos,
    export message: string,
}

// A SuggestedFix is a code change associated with a Diagnostic that a
// user can choose to apply to their code. Usually the SuggestedFix is
// meant to fix the issue flagged by the diagnostic.
// The TextEdits must not overlap, nor contain edits for other
// packages. Edits need not be totally ordered, but the order
// determines how insertions at the same point will be applied.
export struct SuggestedFix {
    export message: string,
    export text_edits: [TextEdit],
}

// A TextEdit represents the replacement of the code between Pos and End with the new text.
// Each TextEdit should apply to a single file. End should not be earlier in the file than Pos.
export struct TextEdit {
    export pos: token::Pos,
    export end: token::Pos,
    export new_text: [byte],
}
