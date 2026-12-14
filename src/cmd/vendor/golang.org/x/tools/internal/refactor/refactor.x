// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package refactor provides operators to compute common textual edits
// for refactoring tools.
//
// This package should not use features of the analysis API other than [Edit].

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/refactor.go
module refactor

import fmt
import go.token
import go.types

// fresh_name returns the name of an identifier that is undefined
// at the specified position, based on the preferred name.
// export/use freshName in go/analysis/passes/modernize/modernize.go if you want
// to generate a fresh name only when necessary (i.e., there is both an existing
// declaration and some free reference to the name within a narrower scope)
export function fresh_name(mutable scope: &types::Scope, pos: token::Pos, preferred: string) -> string {
    let mutable new_name = preferred
    {
        let mutable i = 0
        loop {
            {
                let (_, obj) = scope.lookup_parent(new_name, pos)
                if obj == nil {
                    break
                }
            }
            new_name = fmt::sprintf("%s%d", preferred, i)
            i += 1
        }
    }
    return new_name
}
