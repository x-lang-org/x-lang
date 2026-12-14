// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ppc64/ggen.go
module ppc64

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.ppc64

function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, off: int64, cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt == 0 {
        return p
    }
    if cnt < (4 * types::ptr_size) as int64 {
        {
            let mutable i = 0 as int64
            while i < cnt {
                p = pp.append(p, ppc64::AMOVD, obj::TYPE_REG, ppc64::REGZERO, 0, obj::TYPE_MEM, ppc64::REGSP, base::ctxt.arch.arch.fixed_frame_size + off + i)
                i += types::ptr_size as int64
            }
        }
    } else if cnt <= (128 * types::ptr_size) as int64 {
        p = pp.append(p, ppc64::AADD, obj::TYPE_CONST, 0, base::ctxt.arch.arch.fixed_frame_size + off - 8, obj::TYPE_REG, ppc64::REGRT1, 0)
        p.reg = ppc64::REGSP
        p = pp.append(p, obj::ADUFFZERO, obj::TYPE_NONE, 0, 0, obj::TYPE_MEM, 0, 0)
        p.to.name = obj::NAME_EXTERN
        p.to.sym = ir::syms.duffzero
        p.to.offset = 4 * (128 - cnt / (types::ptr_size as int64))
    } else {
        p = pp.append(p, ppc64::AMOVD, obj::TYPE_CONST, 0, base::ctxt.arch.arch.fixed_frame_size + off - 8, obj::TYPE_REG, ppc64::REGTMP, 0)
        p = pp.append(p, ppc64::AADD, obj::TYPE_REG, ppc64::REGTMP, 0, obj::TYPE_REG, ppc64::REGRT1, 0)
        p.reg = ppc64::REGSP
        p = pp.append(p, ppc64::AMOVD, obj::TYPE_CONST, 0, cnt, obj::TYPE_REG, ppc64::REGTMP, 0)
        p = pp.append(p, ppc64::AADD, obj::TYPE_REG, ppc64::REGTMP, 0, obj::TYPE_REG, ppc64::REGRT2, 0)
        p.reg = ppc64::REGRT1
        p = pp.append(p, ppc64::AMOVDU, obj::TYPE_REG, ppc64::REGZERO, 0, obj::TYPE_MEM, ppc64::REGRT1, types::ptr_size as int64)
        let p1 = p
        p = pp.append(p, ppc64::ACMP, obj::TYPE_REG, ppc64::REGRT1, 0, obj::TYPE_REG, ppc64::REGRT2, 0)
        p = pp.append(p, ppc64::ABNE, obj::TYPE_NONE, 0, 0, obj::TYPE_BRANCH, 0, 0)
        p.to.set_target(p1)
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    let mutable p = pp.prog(ppc64::AOR)
    p.from = obj::Addr { type: obj::TYPE_CONST, offset: 0 }
    p.to = obj::Addr { type: obj::TYPE_REG, reg: ppc64::REG_R0 }
    return p
}
