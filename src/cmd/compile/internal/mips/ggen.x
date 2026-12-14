// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/mips/ggen.go
module mips

import cmd.compile.internal.base
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.mips

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt % (types::ptr_size as int64) != 0 {
        panic("zeroed region not aligned")
    }
    while cnt != 0 {
        p = pp.append(p, mips::AMOVW, obj::TYPE_REG, mips::REGZERO, 0, obj::TYPE_MEM, mips::REGSP, base::ctxt.arch.arch.fixed_frame_size + off)
        cnt -= types::ptr_size as int64
        off += types::ptr_size as int64
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let p = pp.prog(mips::ANOOP)
    return p
}
