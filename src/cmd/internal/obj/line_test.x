// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/line_test.go
module obj

import cmd.internal.src
import fmt
import testing

export function test_get_file_symbol_and_line(mutable t: &testing::T) {
    let mutable ctxt = &Link {}
    ctxt.statichash = ({string: &LSym})::new()
    let afile = src::new_file_base("a.go", "a.go")
    let bfile = src::new_file_base("b.go", "/foo/bar/b.go")
    let lfile = src::new_line_pragma_base(src::make_pos(afile, 8, 1), "linedir", "linedir", 100, 1)
    let tests: [struct { pos: src::Pos, want: string }] = [
        struct { pos: src::Pos, want: string } { pos: src::no_pos, want: "??:0" },
        struct { pos: src::Pos, want: string } { pos: src::make_pos(afile, 1, 0), want: "a.go:1" },
        struct { pos: src::Pos, want: string } { pos: src::make_pos(afile, 2, 0), want: "a.go:2" },
        struct { pos: src::Pos, want: string } { pos: src::make_pos(bfile, 10, 4), want: "/foo/bar/b.go:10" },
        struct { pos: src::Pos, want: string } { pos: src::make_pos(lfile, 10, 0), want: "linedir:102" }
    ]
    for test in tests {
        let (file_index, line) = ctxt.get_file_index_and_line(ctxt.pos_table.x_pos(test.pos))
        let mutable file = "??"
        if file_index >= 0 {
            file = ctxt.pos_table.file_table()[file_index]
        }
        let got = fmt::sprintf("%s:%d", file, line)
        if got != test.want {
            t.common.errorf("ctxt.getFileSymbolAndLine(%v) = %q, want %q", test.pos, got, test.want)
        }
    }
}
