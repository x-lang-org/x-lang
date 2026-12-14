// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/loong64/ggen.go
module loong64

import cmd.compile.internal.base
import cmd.compile.internal.objw
import cmd.internal.obj
import cmd.internal.obj.loong64

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt % 8 != 0 {
        panic("zeroed region not aligned")
    }
    off += base::ctxt.arch.arch.fixed_frame_size
    while cnt != 0 {
        p = pp.append(p, loong64::AMOVV, obj::TYPE_REG, loong64::REGZERO, 0, obj::TYPE_MEM, loong64::REGSP, off)
        off += 8
        cnt -= 8
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let p = pp.prog(loong64::ANOOP)
    return p
}
