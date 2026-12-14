// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/comment.go
module doc

import go.doc.comment
import io

// to_html converts comment text to formatted HTML.
// Deprecated: ToHTML cannot identify documentation links
// in the doc comment, because they depend on knowing what
// package the text came from, which is not included in this API.
// Given the *[doc.Package] p where text was found,
// ToHTML(w, text, nil) can be replaced by:
// w.Write(p.HTML(text))
// which is in turn shorthand for:
// w.Write(p.Printer().HTML(p.Parser().Parse(text)))
// If words may be non-nil, the longer replacement is:
// parser := p.Parser()
// parser.Words = words
// w.Write(p.Printer().HTML(parser.Parse(d)))
export function to_html(w: io::Writer, text: string, words: {string: string}) {
    let mutable p = (&Package {}).parser()
    p.words = words
    let d = p.parse(text)
    let mutable pr = &comment::Printer {}
    w.write(pr.html(d))
}

// to_text converts comment text to formatted text.
// Deprecated: ToText cannot identify documentation links
// in the doc comment, because they depend on knowing what
// package the text came from, which is not included in this API.
// Given the *[doc.Package] p where text was found,
// ToText(w, text, "", "\t", 80) can be replaced by:
// w.Write(p.Text(text))
// In the general case, ToText(w, text, prefix, codePrefix, width)
// can be replaced by:
// d := p.Parser().Parse(text)
// pr := p.Printer()
// pr.TextPrefix = prefix
// pr.TextCodePrefix = codePrefix
// pr.TextWidth = width
// w.Write(pr.Text(d))
// See the documentation for `Package.text` and [comment.Printer.Text]
// for more details.
export function to_text(w: io::Writer, text: string, prefix: string, code_prefix: string, width: integer) {
    let d = (&Package {}).parser().parse(text)
    let mutable pr = &comment::Printer { text_prefix: prefix, text_code_prefix: code_prefix, text_width: width }
    w.write(pr.text(d))
}
