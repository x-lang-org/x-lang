// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/arm/ggen.go
module arm

import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.arm

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, off: int64, cnt: int64, mutable r0: &uint32) -> &obj::Prog {
    if cnt == 0 {
        return p
    }
    if *r0 == 0 {
        p = pp.append(p, arm::AMOVW, obj::TYPE_CONST, 0, 0, obj::TYPE_REG, arm::REG_R0, 0)
        *r0 = 1
    }
    if cnt < (4 * types::ptr_size) as int64 {
        {
            let mutable i = 0 as int64
            while i < cnt {
                p = pp.append(p, arm::AMOVW, obj::TYPE_REG, arm::REG_R0, 0, obj::TYPE_MEM, arm::REGSP, 4 + off + i)
                i += types::ptr_size as int64
            }
        }
    } else if cnt <= (128 * types::ptr_size) as int64 {
        p = pp.append(p, arm::AADD, obj::TYPE_CONST, 0, 4 + off, obj::TYPE_REG, arm::REG_R1, 0)
        p.reg = arm::REGSP
        p = pp.append(p, obj::ADUFFZERO, obj::TYPE_NONE, 0, 0, obj::TYPE_MEM, 0, 0)
        p.to.name = obj::NAME_EXTERN
        p.to.sym = ir::syms.duffzero
        p.to.offset = 4 * (128 - cnt / (types::ptr_size as int64))
    } else {
        p = pp.append(p, arm::AADD, obj::TYPE_CONST, 0, 4 + off, obj::TYPE_REG, arm::REG_R1, 0)
        p.reg = arm::REGSP
        p = pp.append(p, arm::AADD, obj::TYPE_CONST, 0, cnt, obj::TYPE_REG, arm::REG_R2, 0)
        p.reg = arm::REG_R1
        p = pp.append(p, arm::AMOVW, obj::TYPE_REG, arm::REG_R0, 0, obj::TYPE_MEM, arm::REG_R1, 4)
        let p1 = p
        p.scond |= arm::C_PBIT
        p = pp.append(p, arm::ACMP, obj::TYPE_REG, arm::REG_R1, 0, obj::TYPE_NONE, 0, 0)
        p.reg = arm::REG_R2
        p = pp.append(p, arm::ABNE, obj::TYPE_NONE, 0, 0, obj::TYPE_BRANCH, 0, 0)
        p.to.set_target(p1)
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let mutable p = pp.prog(arm::AAND)
    p.from.type = obj::TYPE_REG
    p.from.reg = arm::REG_R0
    p.to.type = obj::TYPE_REG
    p.to.reg = arm::REG_R0
    p.scond = arm::C_SCOND_EQ
    return p
}
