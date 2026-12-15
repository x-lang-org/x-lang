// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/internal/analysis/analyzerutil/extractdoc.x
module analyzerutil

import fmt
import go.parser
import go.token
import strings

// must_extract_doc is like `extract_doc` but it panics on error.
// To use, define a doc.go file such as:
// // Package halting defines an analyzer of program termination.
// //
// // # Analyzer halting
// //
// // halting: reports whether execution will halt.
// //
// // The halting analyzer reports a diagnostic for functions
// // that run forever. To suppress the diagnostics, try inserting
// // a 'break' statement into each loop.
// package halting
// import _ "embed"
// //go:embed doc.go
// var doc string
// And declare your analyzer as:
// var Analyzer = &analysis.Analyzer{
// Name:             "halting",
// Doc:              analyzerutil.MustExtractDoc(doc, "halting"),
// ...
// }
export function must_extract_doc(content: string, name: string) -> string {
    let (doc, err) = extract_doc(content, name)
    if err != nil {
        panic(err)
    }
    return doc
}

// extract_doc extracts a section of a package doc comment from the
// provided contents of an analyzer package's doc.go file.
// A section is a portion of the comment between one heading and
// the next, using this form:
// # Analyzer NAME
// NAME: SUMMARY
// Full description...
// where NAME matches the name argument, and SUMMARY is a brief
// verb-phrase that describes the analyzer. The following lines, up
// until the next heading or the end of the comment, contain the full
// description. ExtractDoc returns the portion following the colon,
// which is the form expected by Analyzer.Doc.
// Example:
// # Analyzer printf
// printf: checks consistency of calls to printf
// The printf analyzer checks consistency of calls to printf.
// Here is the complete description...
// This notation allows a single doc comment to provide documentation
// for multiple analyzers, each in its own section.
// The HTML anchors generated for each heading are predictable.
// It returns an error if the content was not a valid Go source file
// containing a package doc comment with a heading of the required
// form.
// This machinery enables the package documentation (typically
// accessible via the web at https://pkg.go.dev/) and the command
// documentation (typically printed to a terminal) to be derived from
// the same source and formatted appropriately.
export function extract_doc(content: string, name: string) -> (string, Error) {
    if content == "" {
        return ("", fmt::errorf("empty Go source file"))
    }
    let fset = token::new_file_set()
    let src = strings::replace(strings::replace(content, "\n\n// X 0.0.1", "\n// X 0.0.1", -1), "\nmodule ", "\npackage ", -1)
    let (mutable f, err) = parser::parse_file(fset, "", src, parser::PARSE_COMMENTS | parser::PACKAGE_CLAUSE_ONLY)
    if err != nil {
        return ("", fmt::errorf("not a Go source file"))
    }
    if f.doc == nil {
        return ("", fmt::errorf("Go source file has no package doc comment"))
    }
    for section in strings::split_seq(f.doc.text(), "\n\n# ") {
        {
            let mutable body = strings::trim_prefix(section, "Analyzer " + name)
            if (body != section and body != "" and body[0] == '\r') or body[0] == '\n' {
                body = strings::trim_space(body)
                let rest = strings::trim_prefix(body, name + ":")
                if rest == body {
                    return ("", fmt::errorf("'Analyzer %s' heading not followed by '%s: summary...' line", name, name))
                }
                return (strings::trim_space(rest), nil)
            }
        }
    }
    return ("", fmt::errorf("package doc comment contains no 'Analyzer %s' heading", name))
}
