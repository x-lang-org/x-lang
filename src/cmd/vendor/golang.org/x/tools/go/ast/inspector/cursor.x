// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/inspector/cursor.go
module inspector

import fmt
import go.ast
import go.token
import iter
import reflect
import "golang.org/x/tools/go/ast/edge"

// A Cursor represents an `ast::Node`. It is immutable.
// Two Cursors compare equal if they represent the same node.
// The zero value of Cursor is not valid.
// Call `Inspector.root` to obtain a cursor for the virtual root node
// of the traversal. This is the sole valid cursor for which `Cursor.node`
// returns nil.
// Use the following methods to navigate efficiently around the tree:
// - for ancestors, use `Cursor.parent` and `Cursor.enclosing`;
// - for children, use `Cursor.child`, `Cursor.children`,
// `Cursor.first_child`, and `Cursor.last_child`;
// - for siblings, use `Cursor.prev_sibling` and `Cursor.next_sibling`;
// - for descendants, use `Cursor.find_by_pos`, `Cursor.find_node`,
// `Cursor.inspect`, and `Cursor.preorder`.
// Use the `Cursor.child_at` and `Cursor.parent_edge` methods for
// information about the edges in a tree: which field (and slice
// element) of the parent node holds the child.
export struct Cursor {
    in: &Inspector,
    index_field: int32,
}

// Inspector.root returns a valid cursor for the virtual root node,
// whose children are the files provided to `new`.
// Its `Cursor.node` method return nil.
export function (in: &Inspector).root() -> Cursor {
    return Cursor { in: in, index_field: -1 }
}

// Inspector.at returns the cursor at the specified index in the traversal,
// which must have been obtained from `Cursor.index` on a Cursor
// belonging to the same Inspector (see `Cursor.inspector`).
export function (in: &Inspector).at(index: int32) -> Cursor {
    if index < 0 {
        panic("negative index")
    }
    if index as integer >= in.events.length() {
        panic("index out of range for this inspector")
    }
    if in.events[index].index < index {
        panic("invalid index")
    }
    return Cursor { in: in, index_field: index }
}

// Cursor.valid reports whether the cursor is valid.
// The zero value of cursor is invalid.
// Unless otherwise documented, it is not safe to call
// any other method on an invalid cursor.
export function (c: Cursor).valid() -> boolean {
    return c.in != nil
}

// Cursor.inspector returns the cursor's Inspector.
// It returns nil if the Cursor is not valid.
export function (c: Cursor).inspector() -> &Inspector {
    return c.in
}

// Cursor.index returns the index of this cursor position within the package.
// Clients should not assume anything about the numeric Index value
// except that it increases monotonically throughout the traversal.
// It is provided for use with `Inspector.at`.
// Index must not be called on the Root node.
export function (c: Cursor).index() -> int32 {
    if c.index_field < 0 {
        panic("Index called on Root node")
    }
    return c.index_field
}

// Cursor.node returns the node at the current cursor position,
// or nil for the cursor returned by `Inspector.root`.
export function (c: Cursor).node() -> ast::Node {
    if c.index_field < 0 {
        return nil
    }
    return c.in.events[c.index_field].node
}

// Cursor.string returns information about the cursor's node, if any.
export function (c: Cursor).string() -> string {
    if not c.valid() {
        return "(invalid)"
    }
    if c.index_field < 0 {
        return "(root)"
    }
    return reflect::type_of(c.node()).string()
}

// Cursor.indices return the [start, end) half-open interval of event indices.
function (c: Cursor).indices() -> (int32, int32) {
    if c.index_field < 0 {
        return (0, c.in.events.length() as int32)
    } else {
        return (c.index_field, c.in.events[c.index_field].index + 1)
    }
}

// Cursor.preorder returns an iterator over the nodes of the subtree
// represented by c in depth-first order. Each node in the sequence is
// represented by a Cursor that allows access to the Node, but may
// also be used to start a new traversal, or to obtain the stack of
// nodes enclosing the cursor.
// The traversal sequence is determined by `ast::inspect`. The types
// argument, if non-empty, enables type-based filtering of events. The
// function f if is called only for nodes whose type matches an
// element of the types slice.
// If you need control over descent into subtrees,
// or need both pre- and post-order notifications, use `Cursor.inspect`
export function (c: Cursor).preorder(types: [ast::Node]...) -> iter::Seq<Cursor> {
    let mask = mask_of(types)
    return function(yield: (Cursor) -> boolean) {
        let events = c.in.events
        {
            let (mutable i, limit) = c.indices()
            while i < limit {
                let ev = events[i]
                if ev.index > i {
                    if ev.typ & mask != 0 and not yield(Cursor { in: c.in, index_field: i }) {
                        break
                    }
                    let pop = ev.index
                    if events[pop].typ & mask == 0 {
                        i = pop + 1
                        continue
                    }
                }
                i += 1
            }
        }
    }
}

// Cursor.inspect visits the nodes of the subtree represented by c in
// depth-first order. It calls f(n) for each node n before it
// visits n's children. If f returns true, Inspect invokes f
// recursively for each of the non-nil children of the node.
// Each node is represented by a Cursor that allows access to the
// Node, but may also be used to start a new traversal, or to obtain
// the stack of nodes enclosing the cursor.
// The complete traversal sequence is determined by `ast::inspect`.
// The types argument, if non-empty, enables type-based filtering of
// events. The function f if is called only for nodes whose type
// matches an element of the types slice.
export function (c: Cursor).inspect(types: [ast::Node], f: (Cursor) -> boolean) {
    let mask = mask_of(types)
    let events = c.in.events
    {
        let (mutable i, limit) = c.indices()
        while i < limit {
            let ev = events[i]
            if ev.index > i {
                let pop = ev.index
                if (ev.typ & mask != 0 and not f(Cursor { in: c.in, index_field: i })) or events[pop].typ & mask == 0 {
                    i = pop + 1
                    continue
                }
            }
            i += 1
        }
    }
}

// Cursor.enclosing returns an iterator over the nodes enclosing the current
// current node, starting with the Cursor itself.
// Enclosing must not be called on the Root node (whose `Cursor.node` returns nil).
// The types argument, if non-empty, enables type-based filtering of
// events: the sequence includes only enclosing nodes whose type
// matches an element of the types slice.
export function (c: Cursor).enclosing(types: [ast::Node]...) -> iter::Seq<Cursor> {
    if c.index_field < 0 {
        panic("Cursor.Enclosing called on Root node")
    }
    let mask = mask_of(types)
    return function(yield: (Cursor) -> boolean) {
        let events = c.in.events
        {
            let mutable i = c.index_field
            while i >= 0 {
                if events[i].typ & mask != 0 and not yield(Cursor { in: c.in, index_field: i }) {
                    break
                }
                i = events[i].parent
            }
        }
    }
}

// Cursor.parent returns the parent of the current node.
// Parent must not be called on the Root node (whose `Cursor.node` returns nil).
export function (c: Cursor).parent() -> Cursor {
    if c.index_field < 0 {
        panic("Cursor.Parent called on Root node")
    }
    return Cursor { in: c.in, index_field: c.in.events[c.index_field].parent }
}

// Cursor.parent_edge returns the identity of the field in the parent node
// that holds this cursor's node, and if it is a list, the index within it.
// For example, f(x, y) is a CallExpr whose three children are Idents.
// f has edge kind `edge::CALL_EXPR_FUN` and index -1.
// x and y have kind `edge::CALL_EXPR_ARGS` and indices 0 and 1, respectively.
// If called on a child of the Root node, it returns (`edge::INVALID`, -1).
// ParentEdge must not be called on the Root node (whose `Cursor.node` returns nil).
export function (c: Cursor).parent_edge() -> (edge::Kind, integer) {
    if c.index_field < 0 {
        panic("Cursor.ParentEdge called on Root node")
    }
    let events = c.in.events
    let pop = events[c.index_field].index
    return unpack_edge_kind_and_index(events[pop].parent)
}

// Cursor.parent_edge_kind returns the kind component of the result of `Cursor.parent_edge`.
export function (c: Cursor).parent_edge_kind() -> edge::Kind {
    let (ek, _) = c.parent_edge()
    return ek
}

// Cursor.parent_edge_index returns the index component of the result of `Cursor.parent_edge`.
export function (c: Cursor).parent_edge_index() -> integer {
    let (_, index) = c.parent_edge()
    return index
}

// Cursor.child_at returns the cursor for the child of the
// current node identified by its edge and index.
// The index must be -1 if the edge.Kind is not a slice.
// The indicated child node must exist.
// ChildAt must not be called on the Root node (whose `Cursor.node` returns nil).
// Invariant: c.Parent().ChildAt(c.ParentEdge()) == c.
export function (c: Cursor).child_at(k: edge::Kind, idx: integer) -> Cursor {
    let target = pack_edge_kind_and_index(k, idx)
    let events = c.in.events
    let mutable i = c.index_field + 1
    loop {
        let pop = events[i].index
        if pop < i {
            break
        }
        if events[pop].parent == target {
            return Cursor { in: c.in, index_field: i }
        }
        i = pop + 1
    }
    panic(fmt::sprintf("ChildAt(%v, %d): no such child of %v", k, idx, c))
}

// Cursor.child returns the cursor for n, which must be a direct child of c's Node.
// Child must not be called on the Root node (whose `Cursor.node` returns nil).
export function (c: Cursor).child(n: ast::Node) -> Cursor {
    if c.index_field < 0 {
        panic("Cursor.Child called on Root node")
    }
    if false {
        for child in c.children() {
            if child.node() == n {
                return child
            }
        }
    } else {
        let events = c.in.events
        {
            let mutable i = c.index_field + 1
            while events[i].index > i {
                if events[i].node == n {
                    return Cursor { in: c.in, index_field: i }
                }
                i = events[i].index + 1
            }
        }
    }
    panic(fmt::sprintf("Child(%T): not a child of %v", n, c))
}

// Cursor.next_sibling returns the cursor for the next sibling node in the same list
// (for example, of files, decls, specs, statements, fields, or expressions) as
// the current node. It returns (zero, false) if the node is the last node in
// the list, or is not part of a list.
// NextSibling must not be called on the Root node.
// See note at `Cursor.children`.
export function (c: Cursor).next_sibling() -> (Cursor, boolean) {
    if c.index_field < 0 {
        panic("Cursor.NextSibling called on Root node")
    }
    let events = c.in.events
    let i = events[c.index_field].index + 1
    if i < events.length() as int32 {
        if events[i].index > i {
            return (Cursor { in: c.in, index_field: i }, true)
        }
    }
    return (Cursor {}, false)
}

// Cursor.prev_sibling returns the cursor for the previous sibling node in the
// same list (for example, of files, decls, specs, statements, fields,
// or expressions) as the current node. It returns zero if the node is
// the first node in the list, or is not part of a list.
// It must not be called on the Root node.
// See note at `Cursor.children`.
export function (c: Cursor).prev_sibling() -> (Cursor, boolean) {
    if c.index_field < 0 {
        panic("Cursor.PrevSibling called on Root node")
    }
    let events = c.in.events
    let i = c.index_field - 1
    if i >= 0 {
        {
            let j = events[i].index
            if j < i {
                return (Cursor { in: c.in, index_field: j }, true)
            }
        }
    }
    return (Cursor {}, false)
}

// Cursor.first_child returns the first direct child of the current node,
// or zero if it has no children.
export function (c: Cursor).first_child() -> (Cursor, boolean) {
    let events = c.in.events
    let i = c.index_field + 1
    if i < events.length() as int32 and events[i].index > i {
        return (Cursor { in: c.in, index_field: i }, true)
    }
    return (Cursor {}, false)
}

// Cursor.last_child returns the last direct child of the current node,
// or zero if it has no children.
export function (c: Cursor).last_child() -> (Cursor, boolean) {
    let events = c.in.events
    if c.index_field < 0 {
        if events.length() > 0 {
            return (Cursor { in: c.in, index_field: events[events.length() - 1].index }, true)
        }
    } else {
        let j = events[c.index_field].index - 1
        if j > c.index_field {
            return (Cursor { in: c.in, index_field: events[j].index }, true)
        }
    }
    return (Cursor {}, false)
}

// Cursor.children returns an iterator over the direct children of the
// current node, if any.
// When using Children, NextChild, and PrevChild, bear in mind that a
// Node's children may come from different fields, some of which may
// be lists of nodes without a distinguished intervening container
// such as `ast::BlockStmt`.
// For example, `ast::CaseClause` has a field List of expressions and a
// field Body of statements, so the children of a CaseClause are a mix
// of expressions and statements. Other nodes that have "uncontained"
// list fields include:
// - `ast::ValueSpec` (Names, Values)
// - `ast::CompositeLit` (Type, Elts)
// - `ast::IndexListExpr` (X, Indices)
// - `ast::CallExpr` (Fun, Args)
// - `ast::AssignStmt` (Lhs, Rhs)
// So, do not assume that the previous sibling of an ast.Stmt is also
// an ast.Stmt, or if it is, that they are executed sequentially,
// unless you have established that, say, its parent is a BlockStmt
// or its `Cursor.parent_edge` is `edge::BLOCK_STMT_LIST`.
// For example, given "for S1; ; S2 {}", the predecessor of S2 is S1,
// even though they are not executed in sequence.
export function (c: Cursor).children() -> iter::Seq<Cursor> {
    return function(yield: (Cursor) -> boolean) {
        let (mutable c, mutable ok) = c.first_child()
        while ok and yield(c) {
            (c, ok) = c.next_sibling()
        }
    }
}

// Cursor.contains reports whether c contains or is equal to c2.
// Both Cursors must belong to the same `Inspector`;
// neither may be its Root node.
export function (c: Cursor).contains(c2: Cursor) -> boolean {
    if c.in != c2.in {
        panic("different inspectors")
    }
    let events = c.in.events
    return c.index_field <= c2.index_field and events[c2.index_field].index <= events[c.index_field].index
}

// Cursor.find_node returns the cursor for node n if it belongs to the subtree
// rooted at c. It returns zero if n is not found.
export function (c: Cursor).find_node(n: ast::Node) -> (Cursor, boolean) {
    if false {
        for candidate in c.preorder(n) {
            if candidate.node() == n {
                return (candidate, true)
            }
        }
        return (Cursor {}, false)
    }
    let mask = mask_of([n])
    let events = c.in.events
    {
        let (mutable i, limit) = c.indices()
        while i < limit {
            let ev = events[i]
            if ev.index > i {
                if ev.typ & mask != 0 and ev.node == n {
                    return (Cursor { in: c.in, index_field: i }, true)
                }
                let pop = ev.index
                if events[pop].typ & mask == 0 {
                    i = pop
                }
            }
            i += 1
        }
    }
    return (Cursor {}, false)
}

// Cursor.find_by_pos returns the cursor for the innermost node n in the tree
// rooted at c such that n.Pos() <= start && end <= n.End().
// (For an *ast.File, it uses the bounds n.FileStart-n.FileEnd.)
// An empty range (start == end) between two adjacent nodes is
// considered to belong to the first node.
// It returns zero if none is found.
// Precondition: start <= end.
// See also [astutil.PathEnclosingInterval], which
// tolerates adjoining whitespace.
export function (c: Cursor).find_by_pos(start: token::Pos, end: token::Pos) -> (Cursor, boolean) {
    if end < start {
        panic("end < start")
    }
    let events = c.in.events
    let mutable best = (-1) as int32
    {
        let (mutable i, mutable limit) = c.indices()
        while i < limit {
            let ev = events[i]
            if ev.index > i {
                let n = ev.node
                let mutable node_end: token::Pos = 0
                {
                    let (file, ok) = try_as<&ast::File>(n)
                    if ok {
                        node_end = file.file_end
                        if file.file_start > start {
                            i = ev.index
                            i += 1
                            continue
                        }
                    } else {
                        if ev.typ == 1 << N_FUNC_TYPE and events[ev.parent].typ == 1 << N_FUNC_DECL and best > ev.parent {
                            i += 1
                            continue
                        }
                        node_end = n.end()
                        if n.pos() > start {
                            break
                        }
                    }
                }
                if end <= node_end {
                    best = i
                    limit = ev.index
                } else if node_end < start {
                    i = ev.index
                }
            }
            i += 1
        }
    }
    if best >= 0 {
        return (Cursor { in: c.in, index_field: best }, true)
    }
    return (Cursor {}, false)
}
