// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/amd64/ggen.go
module amd64

import cmd.compile.internal.objw
import cmd.internal.obj
import cmd.internal.obj.x86

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, state: &uint32) -> &obj::Prog {
    if cnt % 8 != 0 {
        panic("zeroed region not aligned")
    }
    while cnt >= 16 {
        p = pp.append(p, x86::AMOVUPS, obj::TYPE_REG, x86::REG_X15, 0, obj::TYPE_MEM, x86::REG_SP, off)
        off += 16
        cnt -= 16
    }
    if cnt != 0 {
        p = pp.append(p, x86::AMOVQ, obj::TYPE_REG, x86::REG_X15, 0, obj::TYPE_MEM, x86::REG_SP, off)
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let mutable p = pp.prog(x86::AXCHGL)
    p.from.type = obj::TYPE_REG
    p.from.reg = x86::REG_AX
    p.to.type = obj::TYPE_REG
    p.to.reg = x86::REG_AX
    return p
}
