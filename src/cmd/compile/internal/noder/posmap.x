// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/posmap.go
module noder

import cmd.compile.internal.base
import cmd.compile.internal.syntax
import cmd.internal.src

// A posMap handles mapping from syntax.Pos to src.XPos.
struct PosMap {
    bases: {&syntax::PosBase: &src::PosBase},
    cache: struct { last: &syntax::PosBase, base: &src::PosBase },
}

interface Poser {
    function pos() -> syntax::Pos
}

interface Ender {
    function end() -> syntax::Pos
}

function (mutable m: &PosMap).pos(p: Poser) -> src::XPos {
    return m.make_x_pos(p.pos())
}

function (mutable m: &PosMap).make_x_pos(pos: syntax::Pos) -> src::XPos {
    if not pos.is_known() {
        return src::no_x_pos
    }
    let pos_base = m.make_src_pos_base(pos.base())
    return base::ctxt.pos_table.x_pos(src::make_pos(pos_base, pos.line(), pos.col()))
}

// PosMap.make_src_pos_base translates from a *syntax.PosBase to a *src.PosBase.
function (mutable m: &PosMap).make_src_pos_base(mutable b0: &syntax::PosBase) -> &src::PosBase {
    if m.cache.last == b0 {
        return m.cache.base
    }
    let (mutable b1, ok) = m.bases[b0]
    if not ok {
        let fn = b0.filename()
        let absfn = trim_filename(b0)
        if b0.is_file_base() {
            b1 = src::new_file_base(fn, absfn)
        } else {
            let p0 = b0.pos()
            let p0b = p0.base()
            if p0b == b0 {
                panic("infinite recursion in makeSrcPosBase")
            }
            let p1 = src::make_pos(m.make_src_pos_base(p0b), p0.line(), p0.col())
            b1 = src::new_line_pragma_base(p1, fn, absfn, b0.line(), b0.col())
        }
        if m.bases == nil {
            m.bases = ({&syntax::PosBase: &src::PosBase})::new()
        }
        m.bases[b0] = b1
    }
    m.cache.last = b0
    m.cache.base = b1
    return b1
}
