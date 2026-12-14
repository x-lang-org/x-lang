// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/inl.go
module obj

import cmd.internal.src

// InlTree is a collection of inlined calls. The Parent field of an
// InlinedCall is the index of another InlinedCall in InlTree.
// The compiler maintains a global inlining tree and adds a node to it
// every time a function is inlined. For example, suppose f() calls g()
// and g has two calls to h(), and that f, g, and h are inlineable:
// 1 func main() {
// 2     f()
// 3 }
// 4 func f() {
// 5     g()
// 6 }
// 7 func g() {
// 8     h()
// 9     h()
// 10 }
// 11 func h() {
// 12     println("H")
// 13 }
// Assuming the global tree starts empty, inlining will produce the
// following tree:
// []InlinedCall{
// {Parent: -1, Func: "f", Pos: <line 2>},
// {Parent:  0, Func: "g", Pos: <line 5>},
// {Parent:  1, Func: "h", Pos: <line 8>},
// {Parent:  1, Func: "h", Pos: <line 9>},
// }
// The nodes of h inlined into main will have inlining indexes 2 and 3.
// Eventually, the compiler extracts a per-function inlining tree from
// the global inlining tree (see pcln.go).
export struct InlTree {
    nodes: [InlinedCall],
}

// InlinedCall is a node in an InlTree.
export struct InlinedCall {
    export parent: integer,
    export pos: src::XPos,
    export func: &LSym,
    export name: string,
    export parent_pc: int32,
}

// InlTree.add adds a new call to the tree, returning its index.
export function (mutable tree: &InlTree).add(parent: integer, pos: src::XPos, func_: &LSym, name: string) -> integer {
    let r = tree.nodes.length()
    let call = InlinedCall { parent: parent, pos: pos, func: func_, name: name }
    tree.nodes = tree.nodes.appending(call)
    return r
}

// InlTree.all_parents invokes do on each InlinedCall in the inlining call
// stack, from outermost to innermost.
// That is, if inlIndex corresponds to f inlining g inlining h,
// AllParents invokes do with the call for inlining g into f, and then
// inlining h into g.
export function (mutable tree: &InlTree).all_parents(inl_index: integer, do: (InlinedCall) -> unit) {
    if inl_index >= 0 {
        let call = tree.nodes[inl_index]
        tree.all_parents(call.parent, do)
        do(call)
    }
}

export function (tree: &InlTree).parent(inl_index: integer) -> integer {
    return tree.nodes[inl_index].parent
}

export function (tree: &InlTree).inlined_function(inl_index: integer) -> &LSym {
    return tree.nodes[inl_index].func
}

export function (tree: &InlTree).inlined_func_name(inl_index: integer) -> string {
    return tree.nodes[inl_index].name
}

export function (tree: &InlTree).inlined_func_pkg(inl_index: integer) -> string {
    return tree.nodes[inl_index].func.pkg
}

export function (tree: &InlTree).call_pos(inl_index: integer) -> src::XPos {
    return tree.nodes[inl_index].pos
}

function (mutable tree: &InlTree).set_parent_pc(inl_index: integer, pc: int32) {
    tree.nodes[inl_index].parent_pc = pc
}

// Link.outermost_pos returns the outermost position corresponding to xpos,
// which is where xpos was ultimately inlined to. In the example for
// InlTree, main() contains inlined AST nodes from h(), but the
// outermost position for those nodes is line 2.
export function (mutable ctxt: &Link).outermost_pos(xpos: src::XPos) -> src::Pos {
    let pos = ctxt.innermost_pos(xpos)
    let mutable outerxpos = xpos
    {
        let mutable ix = pos.base().inlining_index()
        while ix >= 0 {
            let call = ctxt.inl_tree.nodes[ix]
            ix = call.parent
            outerxpos = call.pos
        }
    }
    return ctxt.pos_table.pos(outerxpos)
}

// Link.innermost_pos returns the innermost position corresponding to xpos,
// that is, the code that is inlined and that inlines nothing else.
// In the example for InlTree above, the code for println within h
// would have an innermost position with line number 12, whether
// h was not inlined, inlined into g, g-then-f, or g-then-f-then-main.
// This corresponds to what someone debugging main, f, g, or h might
// expect to see while single-stepping.
export function (mutable ctxt: &Link).innermost_pos(xpos: src::XPos) -> src::Pos {
    return ctxt.pos_table.pos(xpos)
}

// Link.all_pos invokes do with every position in the inlining call stack for xpos,
// from outermost to innermost. That is, xpos corresponds to f inlining g inlining h,
// AllPos invokes do with the position in f, then the position in g, then the position in h.
export function (mutable ctxt: &Link).all_pos(xpos: src::XPos, do: (src::Pos) -> unit) {
    let pos = ctxt.innermost_pos(xpos)
    ctxt.inl_tree.all_parents(pos.base().inlining_index(), function(call: InlinedCall) {
        do(ctxt.innermost_pos(call.pos))
    })
    do(pos)
}

function dump_inl_tree(mutable ctxt: &Link, tree: InlTree) {
    for (i, call) in tree.nodes {
        let pos = ctxt.pos_table.pos(call.pos)
        ctxt.logf("%0d | %0d | %s (%s) pc=%d\n", i, call.parent, call.func, pos, call.parent_pc)
    }
}
