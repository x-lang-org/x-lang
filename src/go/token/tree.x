// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/tree.go
module token

import fmt
import iter

// A tree is a tree-based ordered map:
// each value is a *File, keyed by its Pos range.
// All map entries cover disjoint ranges.
// The zero value of tree is an empty map ready to use.
struct Tree {
    root: &Node,
}

struct Node {
    parent: &Node,
    left: &Node,
    right: &Node,
    file: &File,
    key: Key,
    balance: int32,
    height: int32,
}

// A key represents the Pos range of a File.
struct Key {
    start: integer,
    end: integer,
}

function (f: &File).key() -> Key {
    return Key { start: f.base_field, end: f.base_field + f.size_field }
}

// compare_key reports whether x is before y (-1),
// after y (+1), or overlapping y (0).
// This is a total order so long as all
// files in the tree have disjoint ranges.
// All files are separated by at least one unit.
// This allows us to use strict < comparisons.
// Use key{p, p} to search for a zero-width position
// even at the start or end of a file.
function compare_key(x: Key, y: Key) -> integer {
    when {
        x.end < y.start => {
            return -1
        }
        y.end < x.start => {
            return +1
        }
    }
    return 0
}

// Node.check asserts that each node's height, subtree, and parent link is
// correct.
function (mutable n: &Node).check(parent: &Node) {
    const DEBUGGING = false
    if DEBUGGING {
        if n == nil {
            return
        }
        if n.parent != parent {
            panic("bad parent")
        }
        n.left.check(n)
        n.right.check(n)
        n.check_balance()
    }
}

function (mutable n: &Node).check_balance() {
    let lheight = n.left.safe_height()
    let rheight = n.right.safe_height()
    let balance = rheight - lheight
    if balance != n.balance {
        panic("bad node.balance")
    }
    if not (-2 <= balance and balance <= +2) {
        panic(fmt::sprintf("node.balance out of range: %d", balance))
    }
    let h = 1 + max(lheight, rheight)
    if h != n.height {
        panic("bad node.height")
    }
}

// Tree.locate returns a pointer to the variable that holds the node
// identified by k, along with its parent, if any. If the key is not
// present, it returns a pointer to the node where the key should be
// inserted by a subsequent call to `Tree.set`.
function (mutable t: &Tree).locate(k: Key) -> (&&Node, &Node) {
    let mutable pos: &&Node = nil
    let mutable parent: &Node = nil
    let mutable x: &Node = nil
    (pos, x) = (&t.root, t.root)
    while x != nil {
        let sign = compare_key(k, x.key)
        if sign < 0 {
            (pos, x, parent) = (&x.left, x.left, x)
        } else if sign > 0 {
            (pos, x, parent) = (&x.right, x.right, x)
        } else {
            break
        }
    }
    return (pos, parent)
}

// Tree.all returns an iterator over the tree t.
// If t is modified during the iteration,
// some files may not be visited.
// No file will be visited multiple times.
function (mutable t: &Tree).all() -> iter::Seq<&File> {
    return function(yield: (&File) -> boolean) {
        if t == nil {
            return
        }
        let mutable x = t.root
        if x != nil {
            while x.left != nil {
                x = x.left
            }
        }
        while x != nil and yield(x.file) {
            if x.height >= 0 {
                x = x.next()
            } else {
                x = t.next_after(t.locate(x.key))
            }
        }
    }
}

// Tree.next_after returns the node in the key sequence following
// (pos, parent), a result pair from `Tree.locate`.
function (t: &Tree).next_after(mutable pos: &&Node, mutable parent: &Node) -> &Node {
    when {
        *pos != nil => {
            return (*pos).next()
        }
        parent == nil => {
            return nil
        }
        pos == &parent.left => {
            return parent
        }
        _ => {
            return parent.next()
        }
    }
}

function (mutable x: &Node).next() -> &Node {
    if x.right == nil {
        while x.parent != nil and x.parent.right == x {
            x = x.parent
        }
        return x.parent
    }
    x = x.right
    while x.left != nil {
        x = x.left
    }
    return x
}

function (mutable t: &Tree).set_root(mutable x: &Node) {
    t.root = x
    if x != nil {
        x.parent = nil
    }
}

function (mutable x: &Node).set_left(mutable y: &Node) {
    x.left = y
    if y != nil {
        y.parent = x
    }
}

function (mutable x: &Node).set_right(mutable y: &Node) {
    x.right = y
    if y != nil {
        y.parent = x
    }
}

function (n: &Node).safe_height() -> int32 {
    if n == nil {
        return -1
    }
    return n.height
}

function (mutable n: &Node).update() {
    let lheight = n.left.safe_height()
    let rheight = n.right.safe_height()
    n.height = max(lheight, rheight) + 1
    n.balance = rheight - lheight
}

function (mutable t: &Tree).replace_child(mutable parent: &Node, old: &Node, new: &Node) {
    when {
        parent == nil => {
            if t.root != old {
                panic("corrupt tree")
            }
            t.set_root(new)
        }
        parent.left == old => {
            parent.set_left(new)
        }
        parent.right == old => {
            parent.set_right(new)
        }
        _ => {
            panic("corrupt tree")
        }
    }
}

// Tree.rebalance_up visits each excessively unbalanced ancestor
// of x, restoring balance by rotating it.
// x is a node that has just been mutated, and so the height and
// balance of x and its ancestors may be stale, but the children of x
// must be in a valid state.
function (mutable t: &Tree).rebalance_up(mutable x: &Node) {
    while x != nil {
        let h = x.height
        x.update()
        when x.balance is {
            -2 => {
                if x.left.balance == 1 {
                    t.rotate_left(x.left)
                }
                x = t.rotate_right(x)
            }
            +2 => {
                if x.right.balance == -1 {
                    t.rotate_right(x.right)
                }
                x = t.rotate_left(x)
            }
        }
        if x.height == h {
            return
        }
        x = x.parent
    }
}

// Tree.rotate_right rotates the subtree rooted at node y.
// turning (y (x a b) c) into (x a (y b c)).
function (mutable t: &Tree).rotate_right(mutable y: &Node) -> &Node {
    let p = y.parent
    let mutable x = y.left
    let b = x.right
    x.check_balance()
    y.check_balance()
    x.set_right(y)
    y.set_left(b)
    t.replace_child(p, y, x)
    y.update()
    x.update()
    return x
}

// Tree.rotate_left rotates the subtree rooted at node x.
// turning (x a (y b c)) into (y (x a b) c).
function (mutable t: &Tree).rotate_left(mutable x: &Node) -> &Node {
    let p = x.parent
    let mutable y = x.right
    let b = y.left
    x.check_balance()
    y.check_balance()
    y.set_left(x)
    x.set_right(b)
    t.replace_child(p, x, y)
    x.update()
    y.update()
    return y
}

// Tree.add inserts file into the tree, if not present.
// It panics if file overlaps with another.
function (mutable t: &Tree).add(mutable file: &File) {
    let (pos, parent) = t.locate(file.key())
    if *pos == nil {
        t.set(file, pos, parent)
        return
    }
    {
        let mutable prev = (*pos).file
        if prev != file {
            panic(fmt::sprintf("file %s (%d-%d) overlaps with file %s (%d-%d)", prev.name(), prev.base(), prev.end(), file.name(), file.base(), file.end()))
        }
    }
}

// Tree.set updates the existing node at (pos, parent) if present, or
// inserts a new node if not, so that it refers to file.
function (mutable t: &Tree).set(mutable file: &File, mutable pos: &&Node, parent: &Node) {
    {
        let mutable x = *pos
        if x != nil {
            if true {
                panic("unreachable according to current FileSet requirements")
            }
            x.file = file
            return
        }
    }
    let x = &Node { file: file, key: file.key(), parent: parent, height: -1 }
    *pos = x
    t.rebalance_up(x)
}

// Tree.delete deletes the node at pos.
function (mutable t: &Tree).delete(mutable pos: &&Node) {
    t.root.check(nil)
    let mutable x = *pos
    when {
        x == nil => {
            if true {
                panic("unreachable according to current FileSet requirements")
            }
            return
        }
        x.left == nil => {
            {
                *pos = x.right
                if *pos != nil {
                    (*pos).parent = x.parent
                }
            }
            t.rebalance_up(x.parent)
        }
        x.right == nil => {
            *pos = x.left
            x.left.parent = x.parent
            t.rebalance_up(x.parent)
        }
        _ => {
            t.delete_swap(pos)
        }
    }
    x.balance = -100
    x.parent = nil
    x.left = nil
    x.right = nil
    x.height = -1
    t.root.check(nil)
}

// Tree.delete_swap deletes a node that has two children by replacing
// it by its in-order successor, then triggers a rebalance.
function (mutable t: &Tree).delete_swap(mutable pos: &&Node) {
    let mutable x = *pos
    let mutable z = t.delete_min(&x.right)
    *pos = z
    let mutable unbalanced = z.parent
    if unbalanced == x {
        unbalanced = z
    }
    z.parent = x.parent
    z.height = x.height
    z.balance = x.balance
    z.set_left(x.left)
    z.set_right(x.right)
    t.rebalance_up(unbalanced)
}

// Tree.delete_min updates the subtree rooted at *zpos to delete its minimum
// (leftmost) element, which may be *zpos itself. It returns the
// deleted node.
function (t: &Tree).delete_min(mutable zpos: &&Node) -> &Node {
    let mutable z: &Node = nil
    while (*zpos).left != nil {
        zpos = &(*zpos).left
    }
    z = *zpos
    *zpos = z.right
    if *zpos != nil {
        (*zpos).parent = z.parent
    }
    return z
}
