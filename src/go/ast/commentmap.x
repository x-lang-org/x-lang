// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/commentmap.go
module ast

import bytes
import cmp
import fmt
import go.token
import slices
import strings

// sort_comments sorts the list of comment groups in source order.
function sort_comments(list: [&CommentGroup]) {
    slices::sort_func(list, function(mutable a: &CommentGroup, mutable b: &CommentGroup) -> integer {
        return cmp::compare(a.pos(), b.pos())
    })
}

// A CommentMap maps an AST node to a list of comment groups
// associated with it. See `new_comment_map` for a description of
// the association.
export type CommentMap = {Node: [&CommentGroup]}

function (mutable cmap: CommentMap).add_comment(n: Node, c: &CommentGroup) {
    let mutable list = cmap[n]
    if list.length() == 0 {
        list = [c]
    } else {
        list = list.appending(c)
    }
    cmap[n] = list
}

// node_list returns the list of nodes of the AST n in source order.
function node_list(n: Node) -> [Node] {
    let mutable list: [Node] = nil
    inspect(n, function(n: Node) -> boolean {
        when n is {
            nil | &CommentGroup | &Comment => {
                return false
            }
        }
        list = list.appending(n)
        return true
    })
    return list
}

// A commentListReader helps iterating through a list of comment groups.
struct CommentListReader {
    fset: &token::FileSet,
    list: [&CommentGroup],
    index: integer,
    comment: &CommentGroup,
    pos: token::Position,
    end: token::Position,
}

function (r: &CommentListReader).eol() -> boolean {
    return r.index >= r.list.length()
}

function (mutable r: &CommentListReader).next() {
    if not r.eol() {
        r.comment = r.list[r.index]
        r.pos = r.fset.position(r.comment.pos())
        r.end = r.fset.position(r.comment.end())
        r.index += 1
    }
}

// A nodeStack keeps track of nested nodes.
// A node lower on the stack lexically contains the nodes higher on the stack.
type NodeStack = [Node]

// NodeStack.push pops all nodes that appear lexically before n
// and then pushes n on the stack.
function (mutable s: &NodeStack).push(n: Node) {
    s.pop(n.pos())
    *s = (*s).appending(n)
}

// NodeStack.pop pops all nodes that appear lexically before pos
// (i.e., whose lexical extent has ended before or at pos).
// It returns the last node popped.
function (mutable s: &NodeStack).pop(pos: token::Pos) -> Node {
    let mutable top: Node = nil
    let mutable i = (*s).length()
    while i > 0 and (*s)[i - 1].end() <= pos {
        top = (*s)[i - 1]
        i -= 1
    }
    *s = (*s)[0..<i]
    return top
}

// new_comment_map creates a new comment map by associating comment groups
// of the comments list with the nodes of the AST specified by node.
// A comment group g is associated with a node n if:
// - g starts on the same line as n ends
// - g starts on the line immediately following n, and there is
// at least one empty line after g and before the next node
// - g starts before n and is not associated to the node before n
// via the previous rules
// NewCommentMap tries to associate a comment group to the "largest"
// node possible: For instance, if the comment is a line comment
// trailing an assignment, the comment is associated with the entire
// assignment rather than just the last operand in the assignment.
export function new_comment_map(mutable fset: &token::FileSet, node: Node, comments: [&CommentGroup]) -> CommentMap {
    if comments.length() == 0 {
        return nil
    }
    let cmap = CommentMap::new()
    let tmp = ([&CommentGroup])::with_length(comments.length())
    tmp.copy_from(comments)
    sort_comments(tmp)
    let mutable r = CommentListReader { fset: fset, list: tmp }
    r.next()
    let mutable nodes = node_list(node)
    nodes = nodes.appending(nil)
    let mutable p: Node = nil
    let mutable pend = token::Position {}
    let mutable pg: Node = nil
    let mutable pgend = token::Position {}
    let mutable stack: NodeStack = nil
    for q in nodes {
        let mutable qpos = token::Position {}
        if q != nil {
            qpos = fset.position(q.pos())
        } else {
            // set fake sentinel position to infinity so that
            // all comments get processed before the sentinel
            const INFINITY = 1 << 30
            qpos.offset = INFINITY
            qpos.line = INFINITY
        }
        while r.end.offset <= qpos.offset {
            {
                let top = stack.pop(r.comment.pos())
                if top != nil {
                    pg = top
                    pgend = fset.position(pg.end())
                }
            }
            let mutable assoc: Node = nil
            when {
                pg != nil and (pgend.line == r.pos.line or (pgend.line + 1 == r.pos.line and r.end.line + 1 < qpos.line)) => {
                    assoc = pg
                }
                p != nil and (pend.line == r.pos.line or (pend.line + 1 == r.pos.line and r.end.line + 1 < qpos.line) or q == nil) => {
                    assoc = p
                }
                _ => {
                    if q == nil {
                        panic("internal error: no comments should be associated with sentinel")
                    }
                    assoc = q
                }
            }
            cmap.add_comment(assoc, r.comment)
            if r.eol() {
                return cmap
            }
            r.next()
        }
        p = q
        pend = fset.position(p.end())
        when q is {
            &File | &Field | Decl | Spec | Stmt => {
                stack.push(q)
            }
        }
    }
    return cmap
}

// CommentMap.update replaces an old node in the comment map with the new node
// and returns the new node. Comments that were associated with the
// old node are associated with the new node.
export function (mutable cmap: CommentMap).update(old: Node, new: Node) -> Node {
    {
        let list = cmap[old]
        if list.length() > 0 {
            cmap.remove(old)
            cmap[new] = cmap[new].extend(list)
        }
    }
    return new
}

// CommentMap.filter returns a new comment map consisting of only those
// entries of cmap for which a corresponding node exists in
// the AST specified by node.
export function (cmap: CommentMap).filter(node: Node) -> CommentMap {
    let mutable umap = CommentMap::new()
    inspect(node, function(n: Node) -> boolean {
        {
            let g = cmap[n]
            if g.length() > 0 {
                umap[n] = g
            }
        }
        return true
    })
    return umap
}

// CommentMap.comments returns the list of comment groups in the comment map.
// The result is sorted in source order.
export function (cmap: CommentMap).comments() -> [&CommentGroup] {
    let mutable list = ([&CommentGroup])::with_capacity(cmap.length())
    for e in cmap.values() {
        list = list.extend(e)
    }
    sort_comments(list)
    return list
}

function summary(list: [&CommentGroup]) -> string {
    const MAX_LEN = 40
    let mutable buf = bytes::Buffer {}
    label 'loop:
    for group in list {
        for comment in group.list {
            if buf.len() >= MAX_LEN {
                break 'loop
            }
            buf.write_string(comment.text)
        }
    }
    if buf.len() > MAX_LEN {
        buf.truncate(MAX_LEN - 3)
        buf.write_string("...")
    }
    let mutable bytes = buf.bytes()
    for (i, b) in bytes {
        when b is {
            '\t' | '\n' | '\r' => {
                bytes[i] = ' '
            }
        }
    }
    return bytes as string
}

export function (cmap: CommentMap).string() -> string {
    let mutable nodes: [Node] = nil
    for node in cmap.keys() {
        nodes = nodes.appending(node)
    }
    slices::sort_func(nodes, function(a: Node, b: Node) -> integer {
        let r = cmp::compare(a.pos(), b.pos())
        if r != 0 {
            return r
        }
        return cmp::compare(a.end(), b.end())
    })
    let mutable buf = strings::Builder {}
    fmt::fprintln(&buf, "CommentMap {")
    for node in nodes {
        let comment = cmap[node]
        let mutable s: string = ""
        {
            let (ident, ok) = try_as<&Ident>(node)
            if ok {
                s = ident.name
            } else {
                s = fmt::sprintf("%T", node)
            }
        }
        fmt::fprintf(&buf, "\t%p  %20s:  %s\n", node, s, summary(comment))
    }
    fmt::fprintln(&buf, "}")
    return buf.string()
}
