// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package inspector provides helper functions for traversal over the
// syntax trees of a package, including node filtering by type, and
// materialization of the traversal stack.
//
// During construction, the inspector does a complete traversal and
// builds a list of push/pop events and their node type. Subsequent
// method calls that request a traversal scan this list, rather than walk
// the AST, and perform type filtering using efficient bit sets.
// This representation is sometimes called a "balanced parenthesis tree."
//
// Experiments suggest the inspector's traversals are about 2.5x faster
// than [ast.Inspect], but it may take around 5 traversals for this
// benefit to amortize the inspector's construction cost.
// If efficiency is the primary concern, do not use Inspector for
// one-off traversals.
//
// The [Cursor] type provides a more flexible API for efficient
// navigation of syntax trees in all four "cardinal directions". For
// example, traversals may be nested, so you can find each node of
// type A and then search within it for nodes of type B. Or you can
// traverse from a node to its immediate neighbors: its parent, its
// previous and next sibling, or its first and last child. We
// recommend using methods of Cursor in preference to Inspector where
// possible.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/ast/inspector/inspector.go
module inspector

import go.ast
import "golang.org/x/tools/go/ast/edge"

// An Inspector provides methods for inspecting
// (traversing) the syntax trees of a package.
export struct Inspector {
    events: [Event],
}

function pack_edge_kind_and_index(ek: edge::Kind, index: integer) -> int32 {
    return ((((index + 1) as uint32) << 7) | (ek as uint32)) as int32
}

// unpack_edge_kind_and_index unpacks the edge kind and edge index (within
// an []ast.Node slice) from the parent field of a pop event.
function unpack_edge_kind_and_index(x: int32) -> (edge::Kind, integer) {
    return ((x & 0x7f) as edge::Kind, ((x >> 7) as integer) - 1)
}

// new returns an Inspector for the specified syntax trees.
export function new(files: [&ast::File]) -> &Inspector {
    return &Inspector { events: traverse(files) }
}

// An event represents a push or a pop
// of an ast.Node during a traversal.
struct Event {
    node: ast::Node,
    typ: uint64,
    index: int32,
    parent: int32,
}

// Inspector.preorder visits all the nodes of the files supplied to `new` in
// depth-first order. It calls f(n) for each node n before it visits
// n's children.
// The complete traversal sequence is determined by `ast::inspect`.
// The types argument, if non-empty, enables type-based filtering of
// events. The function f is called only for nodes whose type
// matches an element of the types slice.
// The `Cursor.preorder` method provides a richer alternative interface.
// Example:
// for c := range in.Root().Preorder(types) { ... }
export function (in: &Inspector).preorder(types: [ast::Node], f: (ast::Node) -> unit) {
    let mask = mask_of(types)
    {
        let mutable i = 0 as int32
        while i < in.events.length() as int32 {
            let ev = in.events[i]
            if ev.index > i {
                if ev.typ & mask != 0 {
                    f(ev.node)
                }
                let pop = ev.index
                if in.events[pop].typ & mask == 0 {
                    i = pop + 1
                    continue
                }
            }
            i += 1
        }
    }
}

// Inspector.nodes visits the nodes of the files supplied to `new` in depth-first
// order. It calls f(n, true) for each node n before it visits n's
// children. If f returns true, Nodes invokes f recursively for each
// of the non-nil children of the node, followed by a call of
// f(n, false).
// The complete traversal sequence is determined by `ast::inspect`.
// The types argument, if non-empty, enables type-based filtering of
// events. The function f if is called only for nodes whose type
// matches an element of the types slice.
// The `Cursor.inspect` method provides a richer alternative interface.
// Example:
// in.Root().Inspect(types, func(c Cursor) bool {
// ...
// return true
// }
export function (in: &Inspector).nodes(types: [ast::Node], f: (ast::Node, boolean) -> boolean) {
    let mask = mask_of(types)
    {
        let mutable i = 0 as int32
        while i < in.events.length() as int32 {
            let ev = in.events[i]
            if ev.index > i {
                let pop = ev.index
                if ev.typ & mask != 0 {
                    if not f(ev.node, true) {
                        i = pop + 1
                        continue
                    }
                }
                if in.events[pop].typ & mask == 0 {
                    i = pop
                    continue
                }
            } else {
                let push = ev.index
                if in.events[push].typ & mask != 0 {
                    f(ev.node, false)
                }
            }
            i += 1
        }
    }
}

// Inspector.with_stack visits nodes in a similar manner to Nodes, but it
// supplies each call to f an additional argument, the current
// traversal stack. The stack's first element is the outermost node,
// an *ast.File; its last is the innermost, n.
// The `Cursor.inspect` method provides a richer alternative interface.
// Example:
// in.Root().Inspect(types, func(c Cursor) bool {
// stack := slices.Collect(c.Enclosing())
// ...
// return true
// })
export function (in: &Inspector).with_stack(types: [ast::Node], f: (ast::Node, boolean, [ast::Node]) -> boolean) {
    let mask = mask_of(types)
    let mutable stack: [ast::Node] = nil
    {
        let mutable i = 0 as int32
        while i < in.events.length() as int32 {
            let ev = in.events[i]
            if ev.index > i {
                let pop = ev.index
                stack = stack.appending(ev.node)
                if ev.typ & mask != 0 {
                    if not f(ev.node, true, stack) {
                        i = pop + 1
                        stack = stack[..<stack.length() - 1]
                        continue
                    }
                }
                if in.events[pop].typ & mask == 0 {
                    i = pop
                    continue
                }
            } else {
                let push = ev.index
                if in.events[push].typ & mask != 0 {
                    f(ev.node, false, stack)
                }
                stack = stack[..<stack.length() - 1]
            }
            i += 1
        }
    }
}

// traverse builds the table of events representing a traversal.
function traverse(files: [&ast::File]) -> [Event] {
    let mutable extent: integer = 0
    for f in files {
        extent += (f.end() - f.pos()) as integer
    }
    let capacity = min(extent * 33 / 100, 1e6)
    let v = &Visitor { events: ([Event])::with_capacity(capacity), stack: [Item { index: -1 }] }
    for file in files {
        walk(v, edge::INVALID, -1, file)
    }
    return v.events
}

struct Visitor {
    events: [Event],
    stack: [Item],
}

struct Item {
    index: int32,
    parent_index: int32,
    typ_accum: uint64,
    edge_kind_and_index: int32,
}

function (mutable v: &Visitor).push(ek: edge::Kind, eindex: integer, node: ast::Node) {
    let index = v.events.length() as int32
    let parent_index = v.stack[v.stack.length() - 1].index
    v.events = v.events.appending(Event { node: node, parent: parent_index, typ: type_of(node), index: 0 })
    v.stack = v.stack.appending(Item { index: index, parent_index: parent_index, edge_kind_and_index: pack_edge_kind_and_index(ek, eindex) })
    if v.events.length() as int32 < 0 {
        panic("event index exceeded int32")
    }
    {
        let (ek2, eindex2) = unpack_edge_kind_and_index(pack_edge_kind_and_index(ek, eindex))
        if ek2 != ek or eindex2 != eindex {
            panic("Node slice index exceeded uint25")
        }
    }
}

function (mutable v: &Visitor).pop(node: ast::Node) {
    let top = v.stack.length() - 1
    let current = v.stack[top]
    let mutable push = &v.events[current.index]
    let mutable parent = &v.stack[top - 1]
    push.index = v.events.length() as int32
    parent.typ_accum |= current.typ_accum | push.typ
    v.stack = v.stack[..<top]
    v.events = v.events.appending(Event { node: node, typ: current.typ_accum, index: current.index, parent: current.edge_kind_and_index })
}
