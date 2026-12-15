// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/internal/src/pos_test.x
module src

import fmt
import testing

export function test_pos(mutable t: &testing::T) {
    let f0 = new_file_base("", "")
    let f1 = new_file_base("f1", "f1")
    let f2 = new_line_pragma_base(Pos {}, "f2", "f2", 10, 0)
    let f3 = new_line_pragma_base(make_pos(f1, 10, 1), "f3", "f3", 100, 1)
    let f4 = new_line_pragma_base(make_pos(f3, 10, 1), "f4", "f4", 100, 1)
    let f5 = new_line_pragma_base(make_pos(f1, 5, 5), "f5", "f5", 10, 1)
    let fp = new_file_base("p.go", "p.go")
    let fc = new_line_pragma_base(make_pos(fp, 4, 1), "c.go", "c.go", 10, 1)
    let ft = new_line_pragma_base(make_pos(fp, 7, 1), "t.go", "t.go", 20, 1)
    let fv = new_line_pragma_base(make_pos(fp, 10, 1), "v.go", "v.go", 30, 1)
    let ff = new_line_pragma_base(make_pos(fp, 13, 1), "f.go", "f.go", 40, 1)
    for test in (([struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint }]) { struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: Pos {},
        string: "<unknown line number>",
        filename: "",
        line: 0,
        col: 0,
        rel_filename: "",
        rel_line: 0,
        rel_col: 0,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(nil, 2, 3),
        string: ":2:3",
        filename: "",
        line: 2,
        col: 3,
        rel_filename: "",
        rel_line: 0,
        rel_col: 0,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f0, 2, 3),
        string: ":2:3",
        filename: "",
        line: 2,
        col: 3,
        rel_filename: "",
        rel_line: 2,
        rel_col: 3,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f1, 1, 1),
        string: "f1:1:1",
        filename: "f1",
        line: 1,
        col: 1,
        rel_filename: "f1",
        rel_line: 1,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f2, 7, 10),
        string: "f2:17[:7:10]",
        filename: "",
        line: 7,
        col: 10,
        rel_filename: "f2",
        rel_line: 17,
        rel_col: 0,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f3, 12, 7),
        string: "f3:102:7[f1:12:7]",
        filename: "f1",
        line: 12,
        col: 7,
        rel_filename: "f3",
        rel_line: 102,
        rel_col: 7,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f4, 25, 1),
        string: "f4:115:1[f3:25:1]",
        filename: "f3",
        line: 25,
        col: 1,
        rel_filename: "f4",
        rel_line: 115,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f5, 5, 5),
        string: "f5:10:1[f1:5:5]",
        filename: "f1",
        line: 5,
        col: 5,
        rel_filename: "f5",
        rel_line: 10,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f5, 5, 10),
        string: "f5:10:6[f1:5:10]",
        filename: "f1",
        line: 5,
        col: 10,
        rel_filename: "f5",
        rel_line: 10,
        rel_col: 6,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(f5, 6, 10),
        string: "f5:11:10[f1:6:10]",
        filename: "f1",
        line: 6,
        col: 10,
        rel_filename: "f5",
        rel_line: 11,
        rel_col: 10,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(fc, 4, 1),
        string: "c.go:10:1[p.go:4:1]",
        filename: "p.go",
        line: 4,
        col: 1,
        rel_filename: "c.go",
        rel_line: 10,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(ft, 7, 1),
        string: "t.go:20:1[p.go:7:1]",
        filename: "p.go",
        line: 7,
        col: 1,
        rel_filename: "t.go",
        rel_line: 20,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(fv, 10, 1),
        string: "v.go:30:1[p.go:10:1]",
        filename: "p.go",
        line: 10,
        col: 1,
        rel_filename: "v.go",
        rel_line: 30,
        rel_col: 1,
    }, struct { pos: Pos, string: string, filename: string, line: uint, col: uint, rel_filename: string, rel_line: uint, rel_col: uint } {
        pos: make_pos(ff, 13, 1),
        string: "f.go:40:1[p.go:13:1]",
        filename: "p.go",
        line: 13,
        col: 1,
        rel_filename: "f.go",
        rel_line: 40,
        rel_col: 1,
    } }) {
        let pos = test.pos
        {
            let got = pos.string()
            if got != test.string {
                t.errorf("%s: got %q", test.string, got)
            }
        }
        {
            let got = pos.filename()
            if got != test.filename {
                t.errorf("%s: got filename %q; want %q", test.string, got, test.filename)
            }
        }
        {
            let got = pos.lico.line()
            if got != test.line {
                t.errorf("%s: got line %d; want %d", test.string, got, test.line)
            }
        }
        {
            let got = pos.lico.col()
            if got != test.col {
                t.errorf("%s: got col %d; want %d", test.string, got, test.col)
            }
        }
        {
            let got = pos.rel_filename()
            if got != test.rel_filename {
                t.errorf("%s: got relFilename %q; want %q", test.string, got, test.rel_filename)
            }
        }
        {
            let got = pos.rel_line()
            if got != test.rel_line {
                t.errorf("%s: got relLine %d; want %d", test.string, got, test.rel_line)
            }
        }
        {
            let got = pos.rel_col()
            if got != test.rel_col {
                t.errorf("%s: got relCol %d; want %d", test.string, got, test.rel_col)
            }
        }
    }
}

export function test_predicates(mutable t: &testing::T) {
    let b1 = new_file_base("b1", "b1")
    let b2 = new_file_base("b2", "b2")
    for test in (([struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean }]) { struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: no_pos,
        q: no_pos,
        known: false,
        before: false,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: no_pos,
        q: make_pos(nil, 1, 0),
        known: false,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 0, 0),
        q: no_pos,
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 1, 0),
        q: no_pos,
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 1, 1),
        q: make_pos(nil, 1, 1),
        known: true,
        before: false,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 1, 1),
        q: make_pos(nil, 1, 2),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 1, 2),
        q: make_pos(nil, 1, 1),
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 123, 1),
        q: make_pos(nil, 1, 123),
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 1),
        q: make_pos(b1, 1, 1),
        known: true,
        before: false,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 1),
        q: make_pos(b1, 1, 2),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 2),
        q: make_pos(b1, 1, 1),
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 123, 1),
        q: make_pos(b1, 1, 123),
        known: true,
        before: false,
        after: true,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 1),
        q: make_pos(b2, 1, 1),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 1),
        q: make_pos(b2, 1, 2),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 1, 2),
        q: make_pos(b2, 1, 1),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(b1, 123, 1),
        q: make_pos(b2, 1, 123),
        known: true,
        before: true,
        after: false,
    }, struct { p: Pos, q: Pos, known: boolean, before: boolean, after: boolean } {
        p: make_pos(nil, 1, COL_MAX + 10),
        q: make_pos(nil, 1, COL_MAX + 20),
        known: true,
        before: false,
        after: false,
    } }) {
        {
            let got = test.p.is_known()
            if got != test.known {
                t.errorf("%s known: got %v; want %v", test.p, got, test.known)
            }
        }
        {
            let got = test.p.before(test.q)
            if got != test.before {
                t.errorf("%s < %s: got %v; want %v", test.p, test.q, got, test.before)
            }
        }
        {
            let got = test.p.after(test.q)
            if got != test.after {
                t.errorf("%s > %s: got %v; want %v", test.p, test.q, got, test.after)
            }
        }
    }
}

export function test_lico(mutable t: &testing::T) {
    for test in (([struct { x: Lico, string: string, line: uint, col: uint }]) { struct { x: Lico, string: string, line: uint, col: uint } { x: 0, string: ":0", line: 0, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(0, 0), string: ":0", line: 0, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(0, 1), string: ":0:1", line: 0, col: 1 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(1, 0), string: ":1", line: 1, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(1, 1), string: ":1:1", line: 1, col: 1 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(2, 3), string: ":2:3", line: 2, col: 3 }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX, 1),
        string: fmt::sprintf(":%d", LINE_MAX),
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, 1),
        string: fmt::sprintf(":%d", LINE_MAX),
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, COL_MAX),
        string: ":1",
        line: 1,
        col: COL_MAX,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, COL_MAX + 1),
        string: ":1",
        line: 1,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, COL_MAX + 1),
        string: fmt::sprintf(":%d", LINE_MAX),
        line: LINE_MAX,
        col: 0,
    } }) {
        let x = test.x
        {
            let got = formatstr("", x.line(), x.col(), true)
            if got != test.string {
                t.errorf("%s: got %q", test.string, got)
            }
        }
    }
}

export function test_is_stmt(mutable t: &testing::T) {
    let def = fmt::sprintf(":%d", POS_DEFAULT_STMT)
    let is = fmt::sprintf(":%d", POS_IS_STMT)
    let negate = fmt::sprintf(":%d", POS_NOT_STMT)
    for test in (([struct { x: Lico, string: string, line: uint, col: uint }]) { struct { x: Lico, string: string, line: uint, col: uint } { x: 0, string: ":0" + negate, line: 0, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(0, 0), string: ":0" + negate, line: 0, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(0, 1), string: ":0:1" + def, line: 0, col: 1 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(1, 0), string: ":1" + def, line: 1, col: 0 }, struct { x: Lico, string: string, line: uint, col: uint } { x: make_lico(1, 1), string: ":1:1" + def, line: 1, col: 1 }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 1).with_is_stmt(),
        string: ":1:1" + is,
        line: 1,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 1).with_not_stmt(),
        string: ":1:1" + negate,
        line: 1,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX, 1),
        string: fmt::sprintf(":%d", LINE_MAX) + def,
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, 1),
        string: fmt::sprintf(":%d", LINE_MAX) + def,
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, COL_MAX),
        string: ":1" + def,
        line: 1,
        col: COL_MAX,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, COL_MAX + 1),
        string: ":1" + def,
        line: 1,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, COL_MAX + 1),
        string: fmt::sprintf(":%d", LINE_MAX) + def,
        line: LINE_MAX,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, COL_MAX + 1).with_is_stmt(),
        string: fmt::sprintf(":%d", LINE_MAX) + is,
        line: LINE_MAX,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX + 1, COL_MAX + 1).with_not_stmt(),
        string: fmt::sprintf(":%d", LINE_MAX) + negate,
        line: LINE_MAX,
        col: 0,
    } }) {
        let x = test.x
        {
            let got = formatstr("", x.line(), x.col(), true) + fmt::sprintf(":%d", x.is_stmt())
            if got != test.string {
                t.errorf("%s: got %q", test.string, got)
            }
        }
    }
}

export function test_logue(mutable t: &testing::T) {
    let defp = fmt::sprintf(":%d", POS_DEFAULT_LOGUE)
    let pro = fmt::sprintf(":%d", POS_PROLOGUE_END)
    let epi = fmt::sprintf(":%d", POS_EPILOGUE_BEGIN)
    let defs = fmt::sprintf(":%d", POS_DEFAULT_STMT)
    let negate = fmt::sprintf(":%d", POS_NOT_STMT)
    for (i, test) in (([struct { x: Lico, string: string, line: uint, col: uint }]) { struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 0).with_xlogue(POS_DEFAULT_LOGUE),
        string: ":0" + negate + defp,
        line: 0,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 0).with_xlogue(POS_PROLOGUE_END),
        string: ":0" + negate + pro,
        line: 0,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 0).with_xlogue(POS_EPILOGUE_BEGIN),
        string: ":0" + negate + epi,
        line: 0,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 1).with_xlogue(POS_DEFAULT_LOGUE),
        string: ":0:1" + defs + defp,
        line: 0,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 1).with_xlogue(POS_PROLOGUE_END),
        string: ":0:1" + defs + pro,
        line: 0,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(0, 1).with_xlogue(POS_EPILOGUE_BEGIN),
        string: ":0:1" + defs + epi,
        line: 0,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 0).with_xlogue(POS_DEFAULT_LOGUE),
        string: ":1" + defs + defp,
        line: 1,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 0).with_xlogue(POS_PROLOGUE_END),
        string: ":1" + defs + pro,
        line: 1,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 0).with_xlogue(POS_EPILOGUE_BEGIN),
        string: ":1" + defs + epi,
        line: 1,
        col: 0,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 1).with_xlogue(POS_DEFAULT_LOGUE),
        string: ":1:1" + defs + defp,
        line: 1,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 1).with_xlogue(POS_PROLOGUE_END),
        string: ":1:1" + defs + pro,
        line: 1,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(1, 1).with_xlogue(POS_EPILOGUE_BEGIN),
        string: ":1:1" + defs + epi,
        line: 1,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX, 1).with_xlogue(POS_DEFAULT_LOGUE),
        string: fmt::sprintf(":%d", LINE_MAX) + defs + defp,
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX, 1).with_xlogue(POS_PROLOGUE_END),
        string: fmt::sprintf(":%d", LINE_MAX) + defs + pro,
        line: LINE_MAX,
        col: 1,
    }, struct { x: Lico, string: string, line: uint, col: uint } {
        x: make_lico(LINE_MAX, 1).with_xlogue(POS_EPILOGUE_BEGIN),
        string: fmt::sprintf(":%d", LINE_MAX) + defs + epi,
        line: LINE_MAX,
        col: 1,
    } }) {
        let x = test.x
        {
            let got = formatstr("", x.line(), x.col(), true) + fmt::sprintf(":%d:%d", x.is_stmt(), x.xlogue())
            if got != test.string {
                t.errorf("%d: %s: got %q", i, test.string, got)
            }
        }
    }
}
