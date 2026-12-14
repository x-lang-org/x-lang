// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/x86/ggen.go
module x86

import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.x86

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, off: int64, cnt: int64, mutable ax: &uint32) -> &obj::Prog {
    if cnt == 0 {
        return p
    }
    if *ax == 0 {
        p = pp.append(p, x86::AMOVL, obj::TYPE_CONST, 0, 0, obj::TYPE_REG, x86::REG_AX, 0)
        *ax = 1
    }
    if cnt <= (4 * types::reg_size) as int64 {
        {
            let mutable i = 0 as int64
            while i < cnt {
                p = pp.append(p, x86::AMOVL, obj::TYPE_REG, x86::REG_AX, 0, obj::TYPE_MEM, x86::REG_SP, off + i)
                i += types::reg_size as int64
            }
        }
    } else if cnt <= (128 * types::reg_size) as int64 {
        p = pp.append(p, x86::ALEAL, obj::TYPE_MEM, x86::REG_SP, off, obj::TYPE_REG, x86::REG_DI, 0)
        p = pp.append(p, obj::ADUFFZERO, obj::TYPE_NONE, 0, 0, obj::TYPE_ADDR, 0, 1 * (128 - cnt / (types::reg_size as int64)))
        p.to.sym = ir::syms.duffzero
    } else {
        p = pp.append(p, x86::AMOVL, obj::TYPE_CONST, 0, cnt / (types::reg_size as int64), obj::TYPE_REG, x86::REG_CX, 0)
        p = pp.append(p, x86::ALEAL, obj::TYPE_MEM, x86::REG_SP, off, obj::TYPE_REG, x86::REG_DI, 0)
        p = pp.append(p, x86::AREP, obj::TYPE_NONE, 0, 0, obj::TYPE_NONE, 0, 0)
        p = pp.append(p, x86::ASTOSL, obj::TYPE_NONE, 0, 0, obj::TYPE_NONE, 0, 0)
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
