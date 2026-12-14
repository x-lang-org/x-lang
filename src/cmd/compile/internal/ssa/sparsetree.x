// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sparsetree.go
module ssa

import fmt
import strings
import unsafe as _

export struct SparseTreeNode {
    child: &Block,
    sibling: &Block,
    parent: &Block,
    entry_field: int32,
    exit_field: int32,
}

export function (s: &SparseTreeNode).string() -> string {
    return fmt::sprintf("[%d,%d]", s.entry_field, s.exit_field)
}

export function (s: &SparseTreeNode).entry() -> int32 {
    return s.entry_field
}

export function (s: &SparseTreeNode).exit() -> int32 {
    return s.exit_field
}

// When used to lookup up definitions in a sparse tree,
// these adjustments to a block's entry (+adjust) and
// exit (-adjust) numbers allow a distinction to be made
// between assignments (typically branch-dependent
// conditionals) occurring "before" the block (e.g., as inputs
// to the block and its phi functions), "within" the block,
// and "after" the block.
export const ADJUST_BEFORE = -1

export const ADJUST_WITHIN = 0

export const ADJUST_AFTER = 1

// A SparseTree is a tree of Blocks.
// It allows rapid ancestor queries,
// such as whether one block dominates another.
export type SparseTree = [SparseTreeNode]

//go:linkname new_sparse_tree cmd/compile/internal/ssa.newSparseTree
// new_sparse_tree creates a SparseTree from a block-to-parent map (array indexed by Block.ID).
// The children of a given node are in reverse postorder.
// This has the nice property that for a given tree walk, the source block of all
// non-retreating edges are visited before their destination block.
function new_sparse_tree(mutable f: &Func, parent_of: [&Block]) -> SparseTree {
    let po = f.postorder_inner()
    let mutable t = SparseTree::with_length(f.num_blocks())
    for b in po {
        let mutable n = &t[b.id]
        {
            let p = parent_of[b.id]
            if p != nil {
                n.parent = p
                n.sibling = t[p.id].child
                t[p.id].child = b
            }
        }
    }
    t.number_block(f.entry, 1)
    return t
}

// SparseTree.treestructure provides a string description of the dominator
// tree and flow structure of block b and all blocks that it
// dominates.
function (t: SparseTree).treestructure(b: &Block) -> string {
    return t.treestructure1(b, 0)
}

function (t: SparseTree).treestructure1(mutable b: &Block, i: integer) -> string {
    let mutable s = "\n" + strings::repeat("\t", i) + b.string() + "->["
    for (i, e) in b.succs {
        if i > 0 {
            s += ","
        }
        s += e.b.string()
    }
    s += "]"
    {
        let c0 = t[b.id].child
        if c0 != nil {
            s += "("
            {
                let mutable c = c0
                while c != nil {
                    if c != c0 {
                        s += " "
                    }
                    s += t.treestructure1(c, i + 1)
                    c = t[c.id].sibling
                }
            }
            s += ")"
        }
    }
    return s
}

function (mutable t: SparseTree).number_block(b: &Block, mutable n: int32) -> int32 {
    n += 1
    t[b.id].entry_field = n
    n += 2
    {
        let mutable c = t[b.id].child
        while c != nil {
            n = t.number_block(c, n)
            c = t[c.id].sibling
        }
    }
    n += 1
    t[b.id].exit_field = n
    return n + 2
}

// SparseTree.sibling returns a sibling of x in the dominator tree (i.e.,
// a node with the same immediate dominator) or nil if there
// are no remaining siblings in the arbitrary but repeatable
// order chosen. Because the Child-Sibling order is used
// to assign entry and exit numbers in the treewalk, those
// numbers are also consistent with this order (i.e.,
// Sibling(x) has entry number larger than x's exit number).
export function (t: SparseTree).sibling(x: &Block) -> &Block {
    return t[x.id].sibling
}

// SparseTree.child returns a child of x in the dominator tree, or
// nil if there are none. The choice of first child is
// arbitrary but repeatable.
export function (t: SparseTree).child(x: &Block) -> &Block {
    return t[x.id].child
}

// SparseTree.parent returns the parent of x in the dominator tree, or
// nil if x is the function's entry.
export function (t: SparseTree).parent(x: &Block) -> &Block {
    return t[x.id].parent
}

// SparseTree.is_ancestor_eq reports whether x is an ancestor of or equal to y.
export function (mutable t: SparseTree).is_ancestor_eq(x: &Block, y: &Block) -> boolean {
    if x == y {
        return true
    }
    let xx = &t[x.id]
    let yy = &t[y.id]
    return xx.entry_field <= yy.entry_field and yy.exit_field <= xx.exit_field
}

// SparseTree.is_ancestor reports whether x is a strict ancestor of y.
function (mutable t: SparseTree).is_ancestor(x: &Block, y: &Block) -> boolean {
    if x == y {
        return false
    }
    let xx = &t[x.id]
    let yy = &t[y.id]
    return xx.entry_field < yy.entry_field and yy.exit_field < xx.exit_field
}

// SparseTree.domorder returns a value for dominator-oriented sorting.
// Block domination does not provide a total ordering,
// but domorder two has useful properties.
// 1. If domorder(x) > domorder(y) then x does not dominate y.
// 2. If domorder(x) < domorder(y) and domorder(y) < domorder(z) and x does not dominate y,
// then x does not dominate z.
// Property (1) means that blocks sorted by domorder always have a maximal dominant block first.
// Property (2) allows searches for dominated blocks to exit early.
function (t: SparseTree).domorder(x: &Block) -> int32 {
    return t[x.id].entry_field
}
