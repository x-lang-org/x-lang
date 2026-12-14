// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/lex/stack.go
module lex

import text.scanner
import cmd.internal.src

// A Stack is a stack of TokenReaders. As the top TokenReader hits EOF,
// it resumes reading the next one down.
export struct Stack {
    tr: [TokenReader],
}

// Stack.push adds tr to the top (end) of the input stack. (Popping happens automatically.)
export function (mutable s: &Stack).push(tr: TokenReader) {
    s.tr = s.tr.appending(tr)
}

export function (mutable s: &Stack).next() -> ScanToken {
    let tos = s.tr[s.tr.length() - 1]
    let mutable tok = tos.next()
    while tok == scanner::EOF and s.tr.length() > 1 {
        tos.close()
        s.tr = s.tr[..<s.tr.length() - 1]
        tok = s.next()
    }
    return tok
}

export function (s: &Stack).text() -> string {
    return s.tr[s.tr.length() - 1].text()
}

export function (mutable s: &Stack).file() -> string {
    return s.base().filename()
}

export function (s: &Stack).base() -> &src::PosBase {
    return s.tr[s.tr.length() - 1].base()
}

export function (s: &Stack).set_base(base: &src::PosBase) {
    s.tr[s.tr.length() - 1].set_base(base)
}

export function (s: &Stack).line() -> integer {
    return s.tr[s.tr.length() - 1].line()
}

export function (s: &Stack).col() -> integer {
    return s.tr[s.tr.length() - 1].col()
}

export function (s: &Stack).close() {
}
