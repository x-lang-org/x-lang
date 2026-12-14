// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/scanner/example_test.go
module scanner_test

import fmt
import strings
import text.scanner
import unicode

export function example() {
    const SRC = "\n// This is scanned code.\nif a > 10 {\n\tsomeParsable = text\n}"
    let mutable s = scanner::Scanner {}
    s.init(strings::new_reader(SRC))
    s.position.filename = "example"
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            fmt::printf("%s: %s\n", s.position, s.token_text())
            tok = s.scan()
        }
    }
}

export function example_is_ident_rune() {
    const SRC = "%var1 var2%"
    let mutable s = scanner::Scanner {}
    s.init(strings::new_reader(SRC))
    s.position.filename = "default"
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            fmt::printf("%s: %s\n", s.position, s.token_text())
            tok = s.scan()
        }
    }
    fmt::println()
    s.init(strings::new_reader(SRC))
    s.position.filename = "percent"
    s.is_ident_rune = function(ch: character, i: integer) -> boolean {
        return (ch == '%' and i == 0) or unicode::is_letter(ch) or (unicode::is_digit(ch) and i > 0)
    }
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            fmt::printf("%s: %s\n", s.position, s.token_text())
            tok = s.scan()
        }
    }
}

export function example_mode() {
    const SRC = "\n    // Comment begins at column 5.\n\nThis line should not be included in the output.\n\n/*\nThis multiline comment\nshould be extracted in\nits entirety.\n*/\n"
    let mutable s = scanner::Scanner {}
    s.init(strings::new_reader(SRC))
    s.position.filename = "comments"
    s.mode ^= scanner::SKIP_COMMENTS
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            let txt = s.token_text()
            if strings::has_prefix(txt, "//") or strings::has_prefix(txt, "/*") {
                fmt::printf("%s: %s\n", s.position, txt)
            }
            tok = s.scan()
        }
    }
}

export function example_whitespace() {
    // tab-separated values
    const SRC = "aa\tab\tac\tad\nba\tbb\tbc\tbd\nca\tcb\tcc\tcd\nda\tdb\tdc\tdd"
    let mutable col: integer = 0
    let mutable row: integer = 0
    let mutable s = scanner::Scanner {}
    let mutable tsv: [[string; 4]; 4] = ([[string; 4]; 4])::zero()
    s.init(strings::new_reader(SRC))
    s.whitespace ^= (1 << '\t') | (1 << '\n')
    {
        let mutable tok = s.scan()
        while tok != scanner::EOF {
            when tok is {
                '\n' => {
                    row += 1
                    col = 0
                }
                '\t' => {
                    col += 1
                }
                _ => {
                    tsv[row][col] = s.token_text()
                }
            }
            tok = s.scan()
        }
    }
    fmt::print(tsv)
}
