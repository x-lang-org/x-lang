// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/lex/tokenizer.go
module lex

import go.build.constraint
import io
import os
import strings
import text.scanner
import unicode
import cmd.asm.internal.flags
import cmd.internal.objabi
import cmd.internal.src

// A Tokenizer is a simple wrapping of text/scanner.Scanner, configured
// for our purposes and made a TokenReader. It forms the lowest level,
// turning text from readers into tokens.
export struct Tokenizer {
    tok: ScanToken,
    s: &scanner::Scanner,
    base_field: &src::PosBase,
    line_field: integer,
    file_field: &os::File,
}

export function new_tokenizer(name: string, r: io::Reader, file: &os::File) -> &Tokenizer {
    let mutable s = scanner::Scanner {}
    s.init(r)
    s.whitespace = (1 << '\t') | (1 << '\r') | (1 << ' ')
    s.mode = scanner::SCAN_CHARS | scanner::SCAN_FLOATS | scanner::SCAN_IDENTS | scanner::SCAN_INTS | scanner::SCAN_STRINGS | scanner::SCAN_COMMENTS
    s.position.filename = name
    s.is_ident_rune = is_ident_rune
    return &Tokenizer {
        s: &s,
        base_field: src::new_file_base(name, objabi::abs_file(objabi::working_dir(), name, *flags::trim_path)),
        line_field: 1,
        file_field: file,
    }
}

// We want center dot (·) and division slash (∕) to work as identifier characters.
function is_ident_rune(ch: character, i: integer) -> boolean {
    if unicode::is_letter(ch) {
        return true
    }
    when ch is {
        '_' => {
            return true
        }
        '\u00B7' => {
            return true
        }
        '\u2215' => {
            return true
        }
    }
    return i > 0 and unicode::is_digit(ch)
}

export function (mutable t: &Tokenizer).text() -> string {
    when t.tok is {
        LSH => {
            return "<<"
        }
        RSH => {
            return ">>"
        }
        ARR => {
            return "->"
        }
        ROT => {
            return "@>"
        }
    }
    return t.s.token_text()
}

export function (mutable t: &Tokenizer).file() -> string {
    return t.base_field.filename()
}

export function (t: &Tokenizer).base() -> &src::PosBase {
    return t.base_field
}

export function (mutable t: &Tokenizer).set_base(base: &src::PosBase) {
    t.base_field = base
}

export function (t: &Tokenizer).line() -> integer {
    return t.line_field
}

export function (mutable t: &Tokenizer).col() -> integer {
    return t.s.pos().column
}

export function (mutable t: &Tokenizer).next() -> ScanToken {
    let mutable s = t.s
    loop {
        t.tok = s.scan() as ScanToken
        if t.tok != scanner::COMMENT {
            break
        }
        let text = s.token_text()
        t.line_field += strings::count(text, "\n")
        if constraint::is_go_build(text) {
            t.tok = BUILD_COMMENT
            break
        }
    }
    when t.tok is {
        '\n' => {
            t.line_field += 1
        }
        '-' => {
            if s.peek() == '>' {
                s.next()
                t.tok = ARR
                return ARR
            }
        }
        '@' => {
            if s.peek() == '>' {
                s.next()
                t.tok = ROT
                return ROT
            }
        }
        '<' => {
            if s.peek() == '<' {
                s.next()
                t.tok = LSH
                return LSH
            }
        }
        '>' => {
            if s.peek() == '>' {
                s.next()
                t.tok = RSH
                return RSH
            }
        }
    }
    return t.tok
}

export function (mutable t: &Tokenizer).close() {
    if t.file_field != nil {
        t.file_field.close()
    }
}
