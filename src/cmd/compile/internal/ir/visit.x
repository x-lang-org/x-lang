// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// IR visitors for walking the IR tree.
//
// The lowest level helpers are DoChildren and EditChildren, which
// nodes help implement and provide control over whether and when
// recursion happens during the walk of the IR.
//
// Although these are both useful directly, two simpler patterns
// are fairly common and also provided: Visit and Any.

// Translated from go1.27.5 src/cmd/compile/internal/ir/visit.go
module ir

// do_children calls do(x) on each of n's non-nil child nodes x.
// If any call returns true, DoChildren stops and returns true.
// Otherwise, DoChildren returns false.
// Note that DoChildren(n, do) only calls do(x) for n's immediate children.
// If x's children should be processed, then do(x) must call DoChildren(x, do).
// DoChildren allows constructing general traversals of the IR graph
// that can stop early if needed. The most general usage is:
// var do func(ir.Node) bool
// do = func(x ir.Node) bool {
// ... processing BEFORE visiting children ...
// if ... should visit children ... {
// ir.DoChildren(x, do)
// ... processing AFTER visiting children ...
// }
// if ... should stop parent DoChildren call from visiting siblings ... {
// return true
// }
// return false
// }
// do(root)
// Since DoChildren does not return true itself, if the do function
// never wants to stop the traversal, it can assume that DoChildren
// itself will always return false, simplifying to:
// var do func(ir.Node) bool
// do = func(x ir.Node) bool {
// ... processing BEFORE visiting children ...
// if ... should visit children ... {
// ir.DoChildren(x, do)
// }
// ... processing AFTER visiting children ...
// return false
// }
// do(root)
// The Visit function illustrates a further simplification of the pattern,
// only processing before visiting children and never stopping:
// func Visit(n ir.Node, visit func(ir.Node)) {
// if n == nil {
// return
// }
// var do func(ir.Node) bool
// do = func(x ir.Node) bool {
// visit(x)
// return ir.DoChildren(x, do)
// }
// do(n)
// }
// The Any function illustrates a different simplification of the pattern,
// visiting each node and then its children, recursively, until finding
// a node x for which cond(x) returns true, at which point the entire
// traversal stops and returns true.
// func Any(n ir.Node, cond(ir.Node) bool) bool {
// if n == nil {
// return false
// }
// var do func(ir.Node) bool
// do = func(x ir.Node) bool {
// return cond(x) || ir.DoChildren(x, do)
// }
// return do(n)
// }
// Visit and Any are presented above as examples of how to use
// DoChildren effectively, but of course, usage that fits within the
// simplifications captured by Visit or Any will be best served
// by directly calling the ones provided by this package.
export function do_children(n: Node, do: (Node) -> boolean) -> boolean {
    if n == nil {
        return false
    }
    return n.do_children(do)
}

// do_children_with_hidden is like DoChildren, but also visits
// Node-typed fields tagged with `mknode:"-"`.
// TODO(mdempsky): Remove the `mknode:"-"` tags so this function can
// go away.
export function do_children_with_hidden(n: Node, do: (Node) -> boolean) -> boolean {
    if n == nil {
        return false
    }
    return n.do_children_with_hidden(do)
}

// visit visits each non-nil node x in the IR tree rooted at n
// in a depth-first preorder traversal, calling visit on each node visited.
export function visit(n: Node, visit: (Node) -> unit) {
    if n == nil {
        return
    }
    let mutable do: (Node) -> boolean = nil
    do = function(x: Node) -> boolean {
        visit(x)
        return do_children(x, do)
    }
    do(n)
}

// visit_list calls Visit(x, visit) for each node x in the list.
export function visit_list(list: Nodes, visit_1: (Node) -> unit) {
    for x in list {
        visit(x, visit_1)
    }
}

// visit_func_and_closures calls visit on each non-nil node in fn.Body,
// including any nested closure bodies.
export function visit_func_and_closures(fn: &Func, visit: (Node) -> unit) {
    visit_list(fn.body, function(n: Node) {
        visit(n)
        {
            let (mutable n, ok) = try_as<&ClosureExpr>(n)
            if ok and n.mini_expr.mini_node.op() == OCLOSURE {
                visit_func_and_closures(n.func, visit)
            }
        }
    })
}

// any_val looks for a non-nil node x in the IR tree rooted at n
// for which cond(x) returns true.
// Any considers nodes in a depth-first, preorder traversal.
// When Any finds a node x such that cond(x) is true,
// Any ends the traversal and returns true immediately.
// Otherwise Any returns false after completing the entire traversal.
export function any_val(n: Node, cond: (Node) -> boolean) -> boolean {
    if n == nil {
        return false
    }
    let mutable do: (Node) -> boolean = nil
    do = function(x: Node) -> boolean {
        return cond(x) or do_children(x, do)
    }
    return do(n)
}

// edit_children edits the child nodes of n, replacing each child x with edit(x).
// Note that EditChildren(n, edit) only calls edit(x) for n's immediate children.
// If x's children should be processed, then edit(x) must call EditChildren(x, edit).
// EditChildren allows constructing general editing passes of the IR graph.
// The most general usage is:
// var edit func(ir.Node) ir.Node
// edit = func(x ir.Node) ir.Node {
// ... processing BEFORE editing children ...
// if ... should edit children ... {
// EditChildren(x, edit)
// ... processing AFTER editing children ...
// }
// ... return x ...
// }
// n = edit(n)
// EditChildren edits the node in place. To edit a copy, call Copy first.
// As an example, a simple deep copy implementation would be:
// func deepCopy(n ir.Node) ir.Node {
// var edit func(ir.Node) ir.Node
// edit = func(x ir.Node) ir.Node {
// x = ir.Copy(x)
// ir.EditChildren(x, edit)
// return x
// }
// return edit(n)
// }
// Of course, in this case it is better to call ir.DeepCopy than to build one anew.
export function edit_children(n: Node, edit: (Node) -> Node) {
    if n == nil {
        return
    }
    n.edit_children(edit)
}

// edit_children_with_hidden is like EditChildren, but also edits
// Node-typed fields tagged with `mknode:"-"`.
// TODO(mdempsky): Remove the `mknode:"-"` tags so this function can
// go away.
export function edit_children_with_hidden(n: Node, edit: (Node) -> Node) {
    if n == nil {
        return
    }
    n.edit_children_with_hidden(edit)
}
