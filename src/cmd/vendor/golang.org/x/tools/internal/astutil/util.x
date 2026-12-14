// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/util.go
module astutil

import fmt
import go.ast
import go.printer
import go.token
import strings
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/moreiters"

// node_contains reports whether the Pos/End range of node n encloses
// the given range.
// It is inclusive of both end points, to allow hovering (etc) when
// the cursor is immediately after a node.
// Like `node_range`, it treats the range of an `ast::File` as the
// file's complete extent.
// Precondition: n must not be nil.
export function node_contains(n: ast::Node, rng: Range) -> boolean {
    return node_range(n).contains(rng)
}

// node_contains_pos reports whether the Pos/End range of node n encloses
// the given pos.
// Like `node_range`, it treats the range of an `ast::File` as the
// file's complete extent.
export function node_contains_pos(n: ast::Node, pos: token::Pos) -> boolean {
    return node_range(n).contains_pos(pos)
}

// enclosing_file returns the syntax tree for the file enclosing c.
// TODO(adonovan): promote this to a method of Cursor.
export function enclosing_file(mutable c: inspector::Cursor) -> &ast::File {
    (c, _) = moreiters::first(c.enclosing(nil as &ast::File))
    return assert_as<&ast::File>(c.node())
}

// doc_comment returns the doc comment for a node, if any.
export function doc_comment(n: ast::Node) -> &ast::CommentGroup {
    when n is {
        &ast::FuncDecl as n => {
            return n.doc
        }
        &ast::GenDecl as n => {
            return n.doc
        }
        &ast::ValueSpec as n => {
            return n.doc
        }
        &ast::TypeSpec as n => {
            return n.doc
        }
        &ast::File as n => {
            return n.doc
        }
        &ast::ImportSpec as n => {
            return n.doc
        }
        &ast::Field as n => {
            return n.doc
        }
    }
    return nil
}

// format returns a string representation of the node n.
export function format(fset: &token::FileSet, n: ast::Node) -> string {
    let mutable buf = strings::Builder {}
    printer::fprint(&buf, fset, n)
    return buf.string()
}

// Range is a Pos interval.
// It implements [analysis.Range] and `ast::Node`.
export struct Range {
    export start: token::Pos,
    export end_pos: token::Pos,
}

// range_of constructs a Range.
// RangeOf exists to pacify the "unkeyed literal" (composites) vet
// check. It would be nice if there were a way for a type to add
// itself to the allowlist.
export function range_of(start: token::Pos, end: token::Pos) -> Range {
    return Range { start: start, end_pos: end }
}

// node_range returns the extent of node n as a Range.
// For unfortunate historical reasons, the Pos/End extent of an
// ast.File runs from the start of its package declaration---excluding
// copyright comments, build tags, and package documentation---to the
// end of its last declaration, excluding any trailing comments. So,
// as a special case, if n is an `ast::File`, NodeContains uses
// n.FileStart <= pos && pos <= n.FileEnd to report whether the
// position lies anywhere within the file.
export function node_range(n: ast::Node) -> Range {
    {
        let (file, ok) = try_as<&ast::File>(n)
        if ok {
            return Range { start: file.file_start, end_pos: file.file_end }
        }
    }
    return Range { start: n.pos(), end_pos: n.end() }
}

export function (r: Range).pos() -> token::Pos {
    return r.start
}

export function (r: Range).end() -> token::Pos {
    return r.end_pos
}

// Range.contains_pos reports whether the range (inclusive of both end points)
// includes the specified position.
export function (r: Range).contains_pos(pos: token::Pos) -> boolean {
    return r.contains(range_of(pos, pos))
}

// Range.contains reports whether the range (inclusive of both end points)
// includes the specified range.
export function (r: Range).contains(rng: Range) -> boolean {
    return r.start <= rng.start and rng.end_pos <= r.end_pos
}

// Range.is_valid reports whether the range is valid.
export function (r: Range).is_valid() -> boolean {
    return r.start.is_valid() and r.start <= r.end_pos
}

// select returns the syntax nodes identified by a user's text
// selection. It returns three nodes: the innermost node that wholly
// encloses the selection; and the first and last nodes that are
// wholly enclosed by the selection.
// For example, given this selection:
// { f(); g(); /* comment */ }
// ~~~~~~~~~~~
// Select returns the enclosing BlockStmt, the f() CallExpr, and the g() CallExpr.
// If the selection does not wholly enclose any nodes, Select returns an error
// and invalid start/end nodes, but it may return a valid enclosing node.
// Callers that require exactly one syntax tree (e.g. just f() or just
// g()) should check that the returned start and end nodes are
// identical.
// This function is intended to be called early in the handling of a
// user's request, since it is tolerant of sloppy selection including
// extraneous whitespace and comments. Use it in new code instead of
// PathEnclosingInterval. When the exact extent of a node is known,
// use `Cursor.find_by_pos` instead.
// TODO(hxjiang): Consider refactoring the function signature. It is currently
// confusing that an error is returned even when a valid enclosing node is
// successfully found. Consider grouping all cursors into one struct.
export function select(cur_file: inspector::Cursor, start: token::Pos, end: token::Pos) -> (inspector::Cursor, inspector::Cursor, inspector::Cursor, Error) {
    let (cur_enclosing, ok) = cur_file.find_by_pos(start, end)
    if not ok {
        return (no_cursor, no_cursor, no_cursor, fmt::errorf("invalid selection"))
    }
    let mutable cur_start = inspector::Cursor {}
    let mutable cur_end = inspector::Cursor {}
    let rng = range_of(start, end)
    for cur in cur_enclosing.preorder() {
        if rng.contains(node_range(cur.node())) {
            if not cur_start.valid() {
                cur_start = cur
            }
            if not cur_end.valid() or cur.node().end() > cur_end.node().end() {
                cur_end = cur
            }
        }
    }
    if not cur_start.valid() {
        return (cur_enclosing, no_cursor, no_cursor, fmt::errorf("invalid selection"))
    }
    return (cur_enclosing, cur_start, cur_end, nil)
}

let mutable no_cursor = inspector::Cursor {}

// maybe_parenthesize returns new, possibly wrapped in parens if needed
// to preserve operator precedence when it replaces old, whose parent
// is parentNode.
// (This would be more naturally written in terms of Cursor, but one of
// the callers--the inliner--does not have cursors handy.)
export function maybe_parenthesize(parent_node: ast::Node, old: ast::Expr, mutable new: ast::Expr) -> ast::Expr {
    if needs_parens(parent_node, old, new) {
        new = &ast::ParenExpr { x: new }
    }
    return new
}

function needs_parens(parent_node: ast::Node, old: ast::Expr, new: ast::Expr) -> boolean {
    let (parent, ok) = try_as<ast::Expr>(parent_node)
    if not ok {
        return false
    }
    let precedence = function(n: ast::Node) -> integer {
        when n is {
            &ast::UnaryExpr | &ast::StarExpr => {
                return token::UNARY_PREC
            }
            &ast::BinaryExpr as n => {
                return n.op.precedence()
            }
        }
        return -1
    }
    let newprec = precedence(new)
    if newprec < 0 {
        return false
    }
    if precedence(parent) > newprec {
        return true
    }
    when parent is {
        &ast::SelectorExpr as parent => {
            return parent.x == old
        }
        &ast::IndexExpr as parent => {
            return parent.x == old
        }
        &ast::SliceExpr as parent => {
            return parent.x == old
        }
        &ast::TypeAssertExpr as parent => {
            return parent.x == old
        }
        &ast::CallExpr as parent => {
            return parent.fun == old
        }
    }
    return false
}

function is<T>(n: any) -> boolean {
    let (_, ok) = try_as<T>(n)
    return ok
}
