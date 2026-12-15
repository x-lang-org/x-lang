// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build go1.23

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/ast/inspector/iter.x
module inspector

import go.ast
import iter

// Inspector.preorder_seq returns an iterator that visits all the
// nodes of the files supplied to `new` in depth-first order.
// It visits each node n before n's children.
// The complete traversal sequence is determined by ast.Inspect.
// The types argument, if non-empty, enables type-based filtering:
// only nodes whose type matches an element of the types slice are
// included in the sequence.
// Example:
// for call := range in.PreorderSeq((*ast.CallExpr)(nil)) { ... }
// The `all` function is more convenient if there is exactly one node type:
// for call := range All[*ast.CallExpr](in) { ... }
// See also the newer and more flexible `Cursor` API, which lets you
// start the traversal at an arbitrary node, and reports each matching
// node by its Cursor, enabling easier navigation.
// The above example would be written thus:
// for curCall := range in.Root().Preorder((*ast.CallExpr)(nil)) {
// call := curCall.Node().(*ast.CallExpr)
// ...
// }
export function (in: &Inspector).preorder_seq(types: [ast::Node]...) -> iter::Seq<ast::Node> {
    return function(yield: (ast::Node) -> boolean) {
        let mask = mask_of(types)
        {
            let mutable i = 0 as int32
            while i < in.events.length() as int32 {
                let ev = in.events[i]
                if ev.index > i {
                    if ev.typ & mask != 0 {
                        if not yield(ev.node) {
                            break
                        }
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
}

// All[N] returns an iterator over all the nodes of type N.
// N must be a pointer-to-struct type that implements ast.Node.
// Example:
// for call := range All[*ast.CallExpr](in) { ... }
// See also the newer and more flexible `Cursor` API, which lets you
// start the traversal at an arbitrary node, and reports each matching
// node by its Cursor, enabling easier navigation.
// The above example would be written thus:
// for curCall := range in.Root().Preorder((*ast.CallExpr)(nil)) {
// call := curCall.Node().(*ast.CallExpr)
// ...
// }
export function all<N: interface { ast::Node }, S>(in: &Inspector) -> iter::Seq<N> {
    let matches = function(n: ast::Node) -> boolean {
        let (_, ok) = try_as<N>(n)
        return ok
    }
    return function(yield: (N) -> boolean) {
        {
            let mutable i = 0 as int32
            while i < in.events.length() as int32 {
                let ev = in.events[i]
                if ev.index > i {
                    if matches(ev.node) {
                        if not yield(assert_as<N>(ev.node)) {
                            break
                        }
                    }
                    let pop = ev.index
                    if not matches(in.events[pop].node) {
                        i = pop + 1
                        continue
                    }
                }
                i += 1
            }
        }
    }
}
