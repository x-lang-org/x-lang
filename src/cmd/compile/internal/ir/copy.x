// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/copy.go
module ir

import cmd.internal.src

// copy returns a shallow copy of n.
export function copy(n: Node) -> Node {
    return n.copy()
}

// deep_copy returns a “deep” copy of n, with its entire structure copied
// (except for shared nodes like ONAME, ONONAME, OLITERAL, and OTYPE).
// If pos.IsKnown(), it sets the source position of newly allocated Nodes to pos.
export function deep_copy(pos: src::XPos, n: Node) -> Node {
    let mutable edit: (Node) -> Node = nil
    edit = function(mutable x: Node) -> Node {
        when x.op() is {
            ONAME | ONONAME | OLITERAL | ONIL | OTYPE => {
                return x
            }
        }
        x = copy(x)
        if pos.is_known() {
            x.set_pos(pos)
        }
        edit_children(x, edit)
        return x
    }
    return edit(n)
}
