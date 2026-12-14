// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/cursor.go
module astutil

import go.ast
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"

// unparen_cursor returns the cursor for an expression with any
// enclosing parentheses removed, similar to `ast::unparen`.
// It is often prudent to call this before switching on the
// type of cur.Node().
// See also `unparen_enclosing_cursor`.
export function unparen_cursor(mutable cur: inspector::Cursor) -> inspector::Cursor {
    while is<&ast::ParenExpr>(cur) {
        (cur, _) = cur.first_child()
    }
    return cur
}

// unparen_enclosing_cursor returns the first element of
// the `Cursor.enclosing` sequence that is not itself enclosed
// in parens. It is often prudent to call this before switching on
// cur.ParentEdge().
// See also `unparen_cursor`.
export function unparen_enclosing_cursor(mutable cur: inspector::Cursor) -> inspector::Cursor {
    while cur.parent_edge_kind() == edge::PAREN_EXPR_X {
        cur = cur.parent()
    }
    return cur
}
