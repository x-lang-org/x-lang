// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/src/xpos_test.go
module src

import testing
import unsafe

export function test_no_x_pos(mutable t: &testing::T) {
    let mutable tab = PosTable {}
    if tab.pos(no_x_pos) != no_pos {
        t.common.errorf("failed to translate NoXPos to Pos using zero PosTable")
    }
}

export function test_conversion(mutable t: &testing::T) {
    let b1 = new_file_base("b1", "b1")
    let b2 = new_file_base("b2", "b2")
    let b3 = new_line_pragma_base(make_pos(b1, 10, 0), "b3", "b3", 123, 0)
    let mutable tab = PosTable {}
    for want in [
        no_pos, make_pos(nil, 0, 0), make_pos(b1, 0, 0), make_pos(nil, 10, 20),
        make_pos(b2, 10, 20), make_pos(b3, 10, 20), make_pos(b3, 123, 0)
    ] {
        let mutable xpos = tab.x_pos(want)
        let got = tab.pos(xpos)
        if got != want {
            t.common.errorf("got %v; want %v", got, want)
        }
        for x in [
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_default_stmt, e: POS_DEFAULT_STMT },
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_is_stmt, e: POS_IS_STMT },
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_not_stmt, e: POS_NOT_STMT },
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_is_stmt, e: POS_IS_STMT },
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_default_stmt, e: POS_DEFAULT_STMT },
            struct { f: (XPos) -> XPos, e: uint } { f: XPos::with_not_stmt, e: POS_NOT_STMT }
        ] {
            let xpos_with = x.f(xpos)
            let mutable expected = x.e
            if xpos.lico.line() == 0 and xpos.lico.col() == 0 {
                expected = POS_NOT_STMT
            }
            {
                let got = xpos_with.lico.is_stmt()
                if got != expected {
                    t.common.errorf("expected %v; got %v", expected, got)
                }
            }
            if xpos_with.lico.col() != xpos.lico.col() or xpos_with.lico.line() != xpos.lico.line() {
                t.common.errorf("line:col, before = %d:%d, after=%d:%d", xpos.lico.line(), xpos.lico.col(), xpos_with.lico.line(), xpos_with.lico.col())
            }
            xpos = xpos_with
        }
    }
    if tab.base_list.length() != 1 + tab.index_map.length() {
        t.common.errorf("table length discrepancy: %d != 1+%d", tab.base_list.length(), tab.index_map.length())
    }
    const WANT_LEN = 4
    if tab.base_list.length() != WANT_LEN {
        t.common.errorf("got table length %d; want %d", tab.base_list.length(), WANT_LEN)
    }
    {
        let got = tab.x_pos(no_pos)
        if got != no_x_pos {
            t.common.errorf("XPos(NoPos): got %v; want %v", got, no_x_pos)
        }
    }
    if tab.base_list[0] != nil or tab.index_map[nil] != 0 {
        t.common.errorf("nil base not at index 0")
    }
}

export function test_size(mutable t: &testing::T) {
    let p = XPos {}
    if unsafe::alignof(p) != 4 {
        t.common.errorf("alignment = %v; want 4", unsafe::alignof(p))
    }
    if unsafe::sizeof(p) != 8 {
        t.common.errorf("size = %v; want 8", unsafe::sizeof(p))
    }
}

export function test_set_base(mutable t: &testing::T) {
    let mutable tab = PosTable {}
    let b1 = new_file_base("b1", "b1")
    let orig = make_pos(b1, 42, 7)
    let mutable xpos = tab.x_pos(orig)
    let mutable pos = tab.pos(xpos)
    let new = new_inlining_base(b1, 2)
    pos.set_base(new)
    xpos = tab.x_pos(pos)
    pos = tab.pos(xpos)
    {
        let inl = pos.base().inlining_index()
        if inl != 2 {
            t.common.fatalf("wrong inlining index: %d", inl)
        }
    }
}
