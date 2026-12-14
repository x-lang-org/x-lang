// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/printer/comment.go
module printer

import go.ast
import go.doc.comment
import strings

// format_doc_comment reformats the doc comment list,
// returning the canonical formatting.
function format_doc_comment(list: [&ast::Comment]) -> [&ast::Comment] {
    let mutable kind: string = ""
    let mutable text: string = ""
    let mutable directives: [&ast::Comment] = nil
    if list.length() == 1 and strings::has_prefix(list[0].text, "/*") {
        kind = "/*"
        text = list[0].text
        if not strings::contains(text, "\n") or all_stars(text) {
            return list
        }
        text = text[2..<text.length() - 2]
    } else if strings::has_prefix(list[0].text, "//") {
        kind = "//"
        let mutable b = strings::Builder {}
        for c in list {
            let (after, found) = strings::cut_prefix(c.text, "//")
            if not found {
                return list
            }
            if is_directive(after) {
                directives = directives.appending(c)
                continue
            }
            b.write_string(strings::trim_prefix(after, " "))
            b.write_string("\n")
        }
        text = b.string()
    } else {
        return list
    }
    if text == "" {
        return list
    }
    let mutable p = comment::Parser {}
    let d = p.parse(text)
    let mutable pr = comment::Printer {}
    text = pr.comment(d) as string
    let slash = list[0].slash
    if kind == "/*" {
        let c = &ast::Comment { slash: slash, text: "/*\n" + text + "*/" }
        return [c]
    }
    let mutable out: [&ast::Comment] = nil
    while text != "" {
        let mutable line: string = ""
        (line, text, _) = strings::cut(text, "\n")
        if line == "" {
            line = "//"
        } else if strings::has_prefix(line, "\t") {
            line = "//" + line
        } else {
            line = "// " + line
        }
        out = out.appending(&ast::Comment { slash: slash, text: line })
    }
    if directives.length() > 0 {
        out = out.appending(&ast::Comment { slash: slash, text: "//" })
        for c in directives {
            out = out.appending(&ast::Comment { slash: slash, text: c.text })
        }
    }
    return out
}

// is_directive reports whether c is a comment directive.
// See go.dev/issue/37974.
// This code is also in go/ast.
function is_directive(c: string) -> boolean {
    if strings::has_prefix(c, "line ") or strings::has_prefix(c, "extern ") or strings::has_prefix(c, "export ") {
        return true
    }
    let colon = strings::index(c, ":")
    if colon <= 0 or colon + 1 >= c.length() {
        return false
    }
    {
        let mutable i = 0
        while i <= colon + 1 {
            if i == colon {
                i += 1
                continue
            }
            let b = c[i]
            if not (('a' <= b and b <= 'z') or ('0' <= b and b <= '9')) {
                return false
            }
            i += 1
        }
    }
    return true
}

// all_stars reports whether text is the interior of an
// old-style /* */ comment with a star at the start of each line.
function all_stars(text: string) -> boolean {
    {
        let mutable i = 0
        while i < text.length() {
            if text[i] == '\n' {
                let mutable j = i + 1
                while j < text.length() and (text[j] == ' ' or text[j] == '\t') {
                    j += 1
                }
                if j < text.length() and text[j] != '*' {
                    return false
                }
            }
            i += 1
        }
    }
    return true
}
