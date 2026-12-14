// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/lex/slice.go
module lex

import text.scanner
import cmd.internal.src

// A Slice reads from a slice of Tokens.
export struct Slice {
    tokens: [Token],
    base_field: &src::PosBase,
    line_field: integer,
    pos: integer,
}

export function new_slice(base: &src::PosBase, line: integer, tokens: [Token]) -> &Slice {
    return &Slice { tokens: tokens, base_field: base, line_field: line, pos: -1 }
}

export function (mutable s: &Slice).next() -> ScanToken {
    s.pos += 1
    if s.pos >= s.tokens.length() {
        return scanner::EOF
    }
    return s.tokens[s.pos].scan_token
}

export function (s: &Slice).text() -> string {
    return s.tokens[s.pos].text
}

export function (mutable s: &Slice).file() -> string {
    return s.base_field.filename()
}

export function (s: &Slice).base() -> &src::PosBase {
    return s.base_field
}

export function (mutable s: &Slice).set_base(base: &src::PosBase) {
    s.base_field = base
}

export function (s: &Slice).line() -> integer {
    return s.line_field
}

export function (s: &Slice).col() -> integer {
    return s.pos
}

export function (s: &Slice).close() {
}
