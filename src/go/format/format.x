// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package format implements standard formatting of Go source.
//
// Note that formatting of Go source code changes over time, so tools relying on
// consistent formatting should execute a specific version of the gofmt binary
// instead of using this package. That way, the formatting will be stable, and
// the tools won't need to be recompiled each time gofmt changes.
//
// For example, pre-submit checks that use this package directly would behave
// differently depending on what Go version each developer uses, causing the
// check to be inherently fragile.

// Translated from go1.27.5 src/go/format/format.go
module format

import bytes
import fmt
import go.ast
import go.parser
import go.printer
import go.token
import io

const TAB_WIDTH = 8

const PRINTER_MODE = printer::USE_SPACES | printer::TAB_INDENT | PRINTER_NORMALIZE_NUMBERS

// PRINTER_NORMALIZE_NUMBERS means to canonicalize number literal prefixes
// and exponents while printing. See https://golang.org/doc/go1.13#gofmt.
// This value is defined in go/printer specifically for go/format and cmd/gofmt.
const PRINTER_NORMALIZE_NUMBERS = 1 << 30

let mutable config = printer::Config { mode: PRINTER_MODE, tabwidth: TAB_WIDTH }

const PARSER_MODE = parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION

// node formats node in canonical gofmt style and writes the result to dst.
// The node type must be *`ast::File`, *`printer::CommentedNode`, []`ast::Decl`,
// []`ast::Stmt`, or assignment-compatible to `ast::Expr`, `ast::Decl`, `ast::Spec`,
// or `ast::Stmt`. Node does not modify node. Imports are not sorted for
// nodes representing partial source files (for instance, if the node is
// not an *`ast::File` or a *`printer::CommentedNode` not wrapping an *`ast::File`).
// The function may return early (before the entire result is written)
// and return a formatting error, for instance due to an incorrect AST.
export function node(dst: io::Writer, fset: &token::FileSet, mutable node: any) -> Error {
    let mutable file: &ast::File = nil
    let mutable cnode: &printer::CommentedNode = nil
    when node is {
        &ast::File as n => {
            file = n
        }
        &printer::CommentedNode as n => {
            {
                let (f, ok) = try_as<&ast::File>(n.node)
                if ok {
                    file = f
                    cnode = n
                }
            }
        }
    }
    if file != nil and has_unsorted_imports(file) {
        let mutable buf = bytes::Buffer {}
        let mutable err = config.fprint(&buf, fset, file)
        if err != nil {
            return err
        }
        (file, err) = parser::parse_file(fset, "", buf.bytes(), PARSER_MODE)
        if err != nil {
            return fmt::errorf("format.Node internal error (%s)", err)
        }
        ast::sort_imports(fset, file)
        node = file
        if cnode != nil {
            node = &printer::CommentedNode { node: file, comments: cnode.comments }
        }
    }
    return config.fprint(dst, fset, node)
}

// source formats src in canonical gofmt style and returns the result
// or an (I/O or syntax) error. src is expected to be a syntactically
// correct Go source file, or a list of Go declarations or statements.
// If src is a partial source file, the leading and trailing space of src
// is applied to the result (such that it has the same leading and trailing
// space as src), and the result is indented by the same amount as the first
//line of src containing code. Imports are not sorted for partial source files.
export function source(src: [byte]) -> ([byte], Error) {
    let fset = token::new_file_set()
    let (file, source_adj, indent_adj, err) = parse(fset, "", src, true)
    if err != nil {
        return (nil, err)
    }
    if source_adj == nil {
        ast::sort_imports(fset, file)
    }
    return format(fset, file, source_adj, indent_adj, src, config)
}

function has_unsorted_imports(file: &ast::File) -> boolean {
    for d in file.decls {
        let (d, ok) = try_as<&ast::GenDecl>(d)
        if not ok or d.tok != token::IMPORT {
            return false
        }
        if d.lparen.is_valid() {
            return true
        }
    }
    return false
}
