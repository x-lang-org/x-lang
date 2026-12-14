// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/pos.go
module unify

import fmt

export struct Pos {
    export path: string,
    export line: integer,
}

export function (p: Pos).string() -> string {
    let mutable b: [byte] = nil
    (b, _) = p.append_text(b)
    return b as string
}

export function (p: Pos).append_text(b: [byte]) -> ([byte], Error) {
    if p.line == 0 {
        if p.path == "" {
            return (b.extend("?:?"), nil)
        } else {
            return (b.extend(p.path), nil)
        }
    } else if p.path == "" {
        return (fmt::appendf(b, "?:%d", p.line), nil)
    }
    return (fmt::appendf(b, "%s:%d", p.path, p.line), nil)
}
