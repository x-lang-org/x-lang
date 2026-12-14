// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/comment.go
module astutil

import go.ast
import go.token
import iter
import sort
import strings

// deprecation returns the paragraph of the doc comment that starts with the
// conventional "Deprecation: " marker, as defined by
// https://go.dev/wiki/Deprecated, or "" if the documented symbol is not
// deprecated.
export function deprecation(mutable doc: &ast::CommentGroup) -> string {
    for p in strings::split_seq(doc.text(), "\n\n") {
        if strings::has_prefix(p, "Deprecated: ") {
            return p
        }
    }
    return ""
}

// A directive is a comment line with special meaning to the Go
// toolchain or another tool. It has the form:
// //tool:name args
// The "tool:" portion is missing for the three directives named
// line, extern, and export.
// See https://go.dev/doc/comment#Syntax for details of Go comment
// syntax and https://pkg.go.dev/cmd/compile#hdr-Compiler_Directives
// for details of directives used by the Go compiler.
export struct Directive {
    export pos: token::Pos,
    export tool: string,
    export name: string,
    export args: string,
}

// is_directive reports whether c is a comment directive.
// This code is also in go/printer.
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

// directives returns the directives within the comment.
export function directives(g: &ast::CommentGroup) -> [&Directive] {
    let mutable res: [&Directive] = nil
    if g != nil {
        for c in g.list {
            if c.text.length() > 2 and c.text[1] == '/' and c.text[2] != ' ' and is_directive(c.text[2..]) {
                let (mutable tool, mutable nameargs, ok) = strings::cut(c.text[2..], ":")
                if not ok {
                    (tool, nameargs) = ("", tool)
                }
                let (name, mutable args, _) = strings::cut(nameargs, " ")
                (args, _, _) = strings::cut(args, "//")
                res = res.appending(&Directive { pos: c.slash, tool: tool, name: name, args: strings::trim_space(args) })
            }
        }
    }
    return res
}

// comments returns an iterator over the comments overlapping the specified interval.
// Comments are sorted by position in the file, so we can use binary search.
export function comments(mutable file: &ast::File, start: token::Pos, end: token::Pos) -> iter::Seq<&ast::Comment> {
    return function(yield: (&ast::Comment) -> boolean) {
        let i = sort::search(file.comments.length(), function(i: integer) -> boolean {
            return file.comments[i].end() >= start
        })
        for cg in file.comments[i..] {
            if cg.pos() > end {
                return
            }
            let j = sort::search(cg.list.length(), function(j: integer) -> boolean {
                return cg.list[j].end() >= start
            })
            for co in cg.list[j..] {
                if co.pos() > end {
                    return
                }
                if not yield(co) {
                    return
                }
            }
        }
    }
}
