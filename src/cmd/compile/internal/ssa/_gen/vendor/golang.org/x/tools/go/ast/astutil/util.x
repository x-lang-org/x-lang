// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/vendor/golang.org/x/tools/go/ast/astutil/util.go
module astutil

import go.ast

// unparen returns e with any enclosing parentheses stripped.
// Deprecated: use `ast::unparen`.
export function unparen(e: ast::Expr) -> ast::Expr {
    return ast::unparen(e)
}
