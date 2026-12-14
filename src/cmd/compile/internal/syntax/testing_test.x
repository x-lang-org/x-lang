// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/testing_test.go
module syntax

import fmt
import regexp
import strings
import testing

export function test_comment_map(mutable t: &testing::T) {
    const SRC = "/* ERROR \"0:0\" */ /* ERROR \"0:0\" */ // ERROR \"0:0\"\n// ERROR \"0:0\"\nx /* ERROR \"3:1\" */                // ignore automatically inserted semicolon here\n/* ERROR \"3:1\" */                  // position of x on previous line\n   x /* ERROR \"5:4\" */ ;           // do not ignore this semicolon\n/* ERROR \"5:24\" */                 // position of ; on previous line\n\tpackage /* ERROR \"7:2\" */  // indented with tab\n        import  /* ERROR \"8:9\" */  // indented with blanks\n"
    let m = comment_map(strings::new_reader(SRC), regexp::must_compile("^ ERROR "))
    let mutable found = 0
    for (line, errlist) in m {
        for err in errlist {
            if err.pos.line() != line {
                t.common.errorf("%v: got map line %d; want %d", err, err.pos.line(), line)
                continue
            }
            let got = strings::trim_space(err.msg[" ERROR ".length()..])
            let want = fmt::sprintf("\"%d:%d\"", line, err.pos.col())
            if got != want {
                t.common.errorf("%v: got msg %q; want %q", err, got, want)
                continue
            }
            found += 1
        }
    }
    let want = strings::count(SRC, " ERROR ")
    if found != want {
        t.common.errorf("CommentMap got %d errors; want %d", found, want)
    }
}
