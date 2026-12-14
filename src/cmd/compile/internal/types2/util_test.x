// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file exports various functionality of util.go
// so that it can be used in (package-external) tests.

// Translated from go1.27.5 src/cmd/compile/internal/types2/util_test.go
module types2

import cmd.compile.internal.syntax

export function cmp_pos(p: syntax::Pos, q: syntax::Pos) -> integer {
    return cmp_pos_inner(p, q)
}

export function scope_comment(s: &Scope) -> string {
    return s.comment_field
}

export function object_scope_pos(obj: Object) -> syntax::Pos {
    return obj.scope_pos()
}
