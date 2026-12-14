// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/s390x/ggen.go
module s390x

import cmd.compile.internal.base
import cmd.compile.internal.objw
import cmd.internal.obj
import cmd.internal.obj.s390x

// CLEAR_LOOP_CUTOFF is the (somewhat arbitrary) value above which it is better
// to have a loop of clear instructions (e.g. XCs) rather than just generating
// multiple instructions (i.e. loop unrolling).
// Must be between 256 and 4096.
const CLEAR_LOOP_CUTOFF = 1024

// zerorange clears the stack in the given range.
function zerorange(mutable pp: &objw::Progs, mutable p: &obj::Prog, mutable off: int64, mutable cnt: int64, _: &uint32) -> &obj::Prog {
    if cnt == 0 {
        return p
    }
    off += base::ctxt.arch.arch.fixed_frame_size
    let mutable reg = s390x::REGSP as int16
    if off < 0 or off > 4096 - CLEAR_LOOP_CUTOFF or cnt > CLEAR_LOOP_CUTOFF {
        p = pp.append(p, s390x::AADD, obj::TYPE_CONST, 0, off, obj::TYPE_REG, s390x::REGRT1, 0)
        p.reg = s390x::REGSP as int16
        reg = s390x::REGRT1
        off = 0
    }
    if cnt > CLEAR_LOOP_CUTOFF {
        let ireg = s390x::REGRT2 as int16
        p = pp.append(p, s390x::AMOVD, obj::TYPE_CONST, 0, cnt / 256, obj::TYPE_REG, ireg, 0)
        p = pp.append(p, s390x::ACLEAR, obj::TYPE_CONST, 0, 256, obj::TYPE_MEM, reg, off)
        let pl = p
        p = pp.append(p, s390x::AADD, obj::TYPE_CONST, 0, 256, obj::TYPE_REG, reg, 0)
        p = pp.append(p, s390x::ABRCTG, obj::TYPE_REG, ireg, 0, obj::TYPE_BRANCH, 0, 0)
        p.to.set_target(pl)
        cnt = cnt % 256
    }
    while cnt > 0 {
        let mutable n = cnt
        if n > 256 {
            n = 256
        }
        when n is {
            8 | 4 | 2 | 1 => {
                let mutable ins = s390x::AMOVB
                when n is {
                    8 => {
                        ins = s390x::AMOVD
                    }
                    4 => {
                        ins = s390x::AMOVW
                    }
                    2 => {
                        ins = s390x::AMOVH
                    }
                }
                p = pp.append(p, ins, obj::TYPE_CONST, 0, 0, obj::TYPE_MEM, reg, off)
            }
            _ => {
                p = pp.append(p, s390x::ACLEAR, obj::TYPE_CONST, 0, n, obj::TYPE_MEM, reg, off)
            }
        }
        cnt -= n
        off += n
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    return pp.prog(s390x::ANOPH)
}
