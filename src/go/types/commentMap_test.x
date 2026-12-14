// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/commentMap_test.go
module types_test

import fmt
import go.scanner
import go.token
import regexp
import strings
import testing

struct Comment {
    line: integer,
    col: integer,
    text: string,
}

// comment_map collects all comments in the given src with comment text
// that matches the supplied regular expression rx and returns them as
// []comment lists in a map indexed by line number. The comment text is
// the comment with any comment markers ("//", "/*", or "*/") stripped.
// The position for each comment is the position of the token immediately
// preceding the comment, with all comments that are on the same line
// collected in a slice, in source order. If there is no preceding token
// (the matching comment appears at the beginning of the file), then the
// recorded position is unknown (line, col = 0, 0).
// If there are no matching comments, the result is nil.
function comment_map(src: [byte], mutable rx: &regexp::Regexp) -> {integer: [Comment]} {
    let mutable res: {integer: [Comment]} = nil
    let mutable fset = token::new_file_set()
    let file = fset.add_file("", -1, src.length())
    let mutable s = scanner::Scanner {}
    s.init(file, src, nil, scanner::SCAN_COMMENTS)
    let mutable prev: token::Pos = 0
    loop {
        let (pos, tok, mutable lit) = s.scan()
        when tok is {
            token::EOF => {
                return res
            }
            token::COMMENT => {
                if lit[1] == '*' {
                    lit = lit[..<lit.length() - 2]
                }
                lit = lit[2..]
                if rx.match_string(lit) {
                    let p = fset.position(prev)
                    let err = Comment { line: p.line, col: p.column, text: lit }
                    if res == nil {
                        res = ({integer: [Comment]})::new()
                    }
                    res[p.line] = res[p.line].appending(err)
                }
            }
            token::SEMICOLON => {
                if lit == "\n" {
                    continue
                }
                {
                    prev = pos
                }
            }
            _ => {
                prev = pos
            }
        }
    }
}

export function test_comment_map(mutable t: &testing::T) {
    const SRC = "/* ERROR \"0:0\" */ /* ERROR \"0:0\" */ // ERROR \"0:0\"\n// ERROR \"0:0\"\nx /* ERROR \"3:1\" */                // ignore automatically inserted semicolon here\n/* ERROR \"3:1\" */                  // position of x on previous line\n   x /* ERROR \"5:4\" */ ;           // do not ignore this semicolon\n/* ERROR \"5:24\" */                 // position of ; on previous line\n\tpackage /* ERROR \"7:2\" */  // indented with tab\n        import  /* ERROR \"8:9\" */  // indented with blanks\n"
    let m = comment_map(SRC as [byte], regexp::must_compile("^ ERROR "))
    let mutable found = 0
    for (line, errlist) in m {
        for err in errlist {
            if err.line != line {
                t.common.errorf("%v: got map line %d; want %d", err, err.line, line)
                continue
            }
            let got = strings::trim_space(err.text[" ERROR ".length()..])
            let want = fmt::sprintf("\"%d:%d\"", line, err.col)
            if got != want {
                t.common.errorf("%v: got msg %q; want %q", err, got, want)
                continue
            }
            found += 1
        }
    }
    let want = strings::count(SRC, " ERROR ")
    if found != want {
        t.common.errorf("commentMap got %d errors; want %d", found, want)
    }
}
