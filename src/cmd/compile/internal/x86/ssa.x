// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/x86/ssa.go
module x86

import fmt
import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.x86
import internal.abi

// ssa_mark_moves marks any MOVXconst ops that need to avoid clobbering flags.
function ssa_mark_moves(s: &ssagen::State, mutable b: &ssa::Block) {
    let mutable flive = b.flags_live_at_end
    for c in b.control_values() {
        flive = c.type.is_flags() or flive
    }
    {
        let mutable i = b.values.length() - 1
        while i >= 0 {
            let mutable v = b.values[i]
            if flive and v.op == ssa::OP386_MOV_LCONST {
                v.aux = ssa::aux_mark
            }
            if v.type.is_flags() {
                flive = false
            }
            for a in v.args {
                if a.type.is_flags() {
                    flive = true
                }
            }
            i -= 1
        }
    }
}

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type) -> obj::As {
    if not t.is_float() {
        when t.size() is {
            1 => {
                return x86::AMOVBLZX
            }
            2 => {
                return x86::AMOVWLZX
            }
        }
    }
    return store_by_type(t)
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type) -> obj::As {
    let width = t.size()
    if t.is_float() {
        when width is {
            4 => {
                return x86::AMOVSS
            }
            8 => {
                return x86::AMOVSD
            }
        }
    } else {
        when width is {
            1 => {
                return x86::AMOVB
            }
            2 => {
                return x86::AMOVW
            }
            4 => {
                return x86::AMOVL
            }
        }
    }
    panic("bad store type")
}

// move_by_type returns the reg->reg move instruction of the given type.
function move_by_type(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return x86::AMOVSS
            }
            8 => {
                return x86::AMOVSD
            }
            _ => {
                panic(fmt::sprintf("bad float register width %d:%s", t.size(), t))
            }
        }
    } else {
        when t.size() is {
            1 => {
                return x86::AMOVL
            }
            2 => {
                return x86::AMOVL
            }
            4 => {
                return x86::AMOVL
            }
            _ => {
                panic(fmt::sprintf("bad int register width %d:%s", t.size(), t))
            }
        }
    }
}

// opregreg emits instructions for
// dest := dest(To) op src(From)
// and also returns the created obj.Prog so it
// may be further adjusted (offset, scale, etc).
function opregreg(mutable s: &ssagen::State, op: obj::As, dest: int16, src: int16) -> &obj::Prog {
    let mutable p = s.prog(op)
    p.from.type = obj::TYPE_REG
    p.to.type = obj::TYPE_REG
    p.to.reg = dest
    p.from.reg = src
    return p
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP386_ADDL => {
            let r = v.reg()
            let r1 = v.args[0].reg()
            let r2 = v.args[1].reg()
            when {
                r == r1 => {
                    let mutable p = s.prog(v.op.asm())
                    p.from.type = obj::TYPE_REG
                    p.from.reg = r2
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
                r == r2 => {
                    let mutable p = s.prog(v.op.asm())
                    p.from.type = obj::TYPE_REG
                    p.from.reg = r1
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
                _ => {
                    let mutable p = s.prog(x86::ALEAL)
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = r1
                    p.from.scale = 1
                    p.from.index = r2
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
            }
        }
        ssa::OP386_SUBL | ssa::OP386_MULL | ssa::OP386_ANDL | ssa::OP386_ORL | ssa::OP386_XORL | ssa::OP386_SHLL | ssa::OP386_SHRL | ssa::OP386_SHRW | ssa::OP386_SHRB | ssa::OP386_SARL | ssa::OP386_SARW | ssa::OP386_SARB | ssa::OP386_ROLL | ssa::OP386_ROLW | ssa::OP386_ROLB | ssa::OP386_ADDSS | ssa::OP386_ADDSD | ssa::OP386_SUBSS | ssa::OP386_SUBSD | ssa::OP386_MULSS | ssa::OP386_MULSD | ssa::OP386_DIVSS | ssa::OP386_DIVSD | ssa::OP386_PXOR | ssa::OP386_ADCL | ssa::OP386_SBBL => {
            opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
        }
        ssa::OP386_ADD_LCARRY | ssa::OP386_ADC_LCARRY | ssa::OP386_SUB_LCARRY => {
            opregreg(s, v.op.asm(), v.reg0(), v.args[1].reg())
        }
        ssa::OP386_ADD_LCONSTCARRY | ssa::OP386_SUB_LCONSTCARRY => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP386_DIVL | ssa::OP386_DIVW | ssa::OP386_DIVLU | ssa::OP386_DIVWU | ssa::OP386_MODL | ssa::OP386_MODW | ssa::OP386_MODLU | ssa::OP386_MODWU => {
            let x = v.args[1].reg()
            let mutable j: &obj::Prog = nil
            if v.op == ssa::OP386_DIVL or v.op == ssa::OP386_DIVW or v.op == ssa::OP386_MODL or v.op == ssa::OP386_MODW {
                if ssa::division_needs_fix_up(v) {
                    let mutable c: &obj::Prog = nil
                    when v.op is {
                        ssa::OP386_DIVL | ssa::OP386_MODL => {
                            c = s.prog(x86::ACMPL)
                            j = s.prog(x86::AJEQ)
                        }
                        ssa::OP386_DIVW | ssa::OP386_MODW => {
                            c = s.prog(x86::ACMPW)
                            j = s.prog(x86::AJEQ)
                        }
                    }
                    c.from.type = obj::TYPE_REG
                    c.from.reg = x
                    c.to.type = obj::TYPE_CONST
                    c.to.offset = -1
                    j.to.type = obj::TYPE_BRANCH
                }
                when v.op is {
                    ssa::OP386_DIVL | ssa::OP386_MODL => {
                        s.prog(x86::ACDQ)
                    }
                    ssa::OP386_DIVW | ssa::OP386_MODW => {
                        s.prog(x86::ACWD)
                    }
                }
            }
            if v.op == ssa::OP386_DIVLU or v.op == ssa::OP386_MODLU or v.op == ssa::OP386_DIVWU or v.op == ssa::OP386_MODWU {
                let mutable c = s.prog(x86::AXORL)
                c.from.type = obj::TYPE_REG
                c.from.reg = x86::REG_DX
                c.to.type = obj::TYPE_REG
                c.to.reg = x86::REG_DX
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = x
            if j != nil {
                let mutable j2 = s.prog(obj::AJMP)
                j2.to.type = obj::TYPE_BRANCH
                let mutable n: &obj::Prog = nil
                if v.op == ssa::OP386_DIVL or v.op == ssa::OP386_DIVW {
                    n = s.prog(x86::ANEGL)
                    n.to.type = obj::TYPE_REG
                    n.to.reg = x86::REG_AX
                } else {
                    n = s.prog(x86::AXORL)
                    n.from.type = obj::TYPE_REG
                    n.from.reg = x86::REG_DX
                    n.to.type = obj::TYPE_REG
                    n.to.reg = x86::REG_DX
                }
                j.to.set_target(n)
                j2.to.set_target(s.pc())
            }
        }
        ssa::OP386_HMULL | ssa::OP386_HMULLU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            if v.type.size() == 1 {
                let mutable m = s.prog(x86::AMOVB)
                m.from.type = obj::TYPE_REG
                m.from.reg = x86::REG_AH
                m.to.type = obj::TYPE_REG
                m.to.reg = x86::REG_DX
            }
        }
        ssa::OP386_MULLU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
        }
        ssa::OP386_MULLQU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
        }
        ssa::OP386_AVGLU => {
            let mutable p = s.prog(x86::AADDL)
            p.from.type = obj::TYPE_REG
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.from.reg = v.args[1].reg()
            p = s.prog(x86::ARCRL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_ADD_LCONST => {
            let r = v.reg()
            let a = v.args[0].reg()
            if r == a {
                if v.aux_int == 1 {
                    let mutable p = s.prog(x86::AINCL)
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                    return
                }
                if v.aux_int == -1 {
                    let mutable p = s.prog(x86::ADECL)
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                    return
                }
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_CONST
                p.from.offset = v.aux_int
                p.to.type = obj::TYPE_REG
                p.to.reg = r
                return
            }
            let mutable p = s.prog(x86::ALEAL)
            p.from.type = obj::TYPE_MEM
            p.from.reg = a
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP386_MUL_LCONST => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p.add_rest_source_reg(v.args[0].reg())
        }
        ssa::OP386_SUB_LCONST | ssa::OP386_ADC_LCONST | ssa::OP386_SBB_LCONST | ssa::OP386_AND_LCONST | ssa::OP386_OR_LCONST | ssa::OP386_XOR_LCONST | ssa::OP386_SHL_LCONST | ssa::OP386_SHR_LCONST | ssa::OP386_SHR_WCONST | ssa::OP386_SHR_BCONST | ssa::OP386_SAR_LCONST | ssa::OP386_SAR_WCONST | ssa::OP386_SAR_BCONST | ssa::OP386_ROL_LCONST | ssa::OP386_ROL_WCONST | ssa::OP386_ROL_BCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_SBB_LCARRYMASK => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP386_LEAL1 | ssa::OP386_LEAL2 | ssa::OP386_LEAL4 | ssa::OP386_LEAL8 => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            let mutable p = s.prog(x86::ALEAL)
            when v.op is {
                ssa::OP386_LEAL1 => {
                    p.from.scale = 1
                    if i == x86::REG_SP {
                        (r, i) = (i, r)
                    }
                }
                ssa::OP386_LEAL2 => {
                    p.from.scale = 2
                }
                ssa::OP386_LEAL4 => {
                    p.from.scale = 4
                }
                ssa::OP386_LEAL8 => {
                    p.from.scale = 8
                }
            }
            p.from.type = obj::TYPE_MEM
            p.from.reg = r
            p.from.index = i
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_LEAL => {
            let mutable p = s.prog(x86::ALEAL)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_CMPL | ssa::OP386_CMPW | ssa::OP386_CMPB | ssa::OP386_TESTL | ssa::OP386_TESTW | ssa::OP386_TESTB => {
            opregreg(s, v.op.asm(), v.args[1].reg(), v.args[0].reg())
        }
        ssa::OP386_UCOMISS | ssa::OP386_UCOMISD => {
            opregreg(s, v.op.asm(), v.args[0].reg(), v.args[1].reg())
        }
        ssa::OP386_CMP_LCONST | ssa::OP386_CMP_WCONST | ssa::OP386_CMP_BCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP386_TEST_LCONST | ssa::OP386_TEST_WCONST | ssa::OP386_TEST_BCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[0].reg()
        }
        ssa::OP386_CMP_LLOAD | ssa::OP386_CMP_WLOAD | ssa::OP386_CMP_BLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[1].reg()
        }
        ssa::OP386_CMP_LCONSTLOAD | ssa::OP386_CMP_WCONSTLOAD | ssa::OP386_CMP_BCONSTLOAD => {
            let sc = v.aux_val_and_off()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux2(&p.from, v, sc.off64())
            p.to.type = obj::TYPE_CONST
            p.to.offset = sc.val64()
        }
        ssa::OP386_MOV_LCONST => {
            let x = v.reg()
            if v.aux_int == 0 and v.aux == nil {
                let mutable p = s.prog(x86::AXORL)
                p.from.type = obj::TYPE_REG
                p.from.reg = x
                p.to.type = obj::TYPE_REG
                p.to.reg = x
                break
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP386_MOVS_SCONST | ssa::OP386_MOVS_DCONST => {
            let x = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP386_MOVS_SCONST1 | ssa::OP386_MOVS_DCONST1 => {
            let mutable p = s.prog(x86::ALEAL)
            p.from.type = obj::TYPE_MEM
            p.from.name = obj::NAME_EXTERN
            let f = math::float64frombits(v.aux_int as uint64)
            if v.op == ssa::OP386_MOVS_DCONST1 {
                p.from.sym = base::ctxt.float64_sym(f)
            } else {
                p.from.sym = base::ctxt.float32_sym(f as float32)
            }
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_MOVS_SCONST2 | ssa::OP386_MOVS_DCONST2 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_MOVS_SLOAD | ssa::OP386_MOVS_DLOAD | ssa::OP386_MOV_LLOAD | ssa::OP386_MOV_WLOAD | ssa::OP386_MOV_BLOAD | ssa::OP386_MOVBLS_XLOAD | ssa::OP386_MOVWLS_XLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_MOV_BLOADIDX1 | ssa::OP386_MOV_WLOADIDX1 | ssa::OP386_MOV_LLOADIDX1 | ssa::OP386_MOVS_SLOADIDX1 | ssa::OP386_MOVS_DLOADIDX1 | ssa::OP386_MOVS_DLOADIDX8 | ssa::OP386_MOV_LLOADIDX4 | ssa::OP386_MOVS_SLOADIDX4 | ssa::OP386_MOV_WLOADIDX2 => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            when v.op is {
                ssa::OP386_MOV_BLOADIDX1 | ssa::OP386_MOV_WLOADIDX1 | ssa::OP386_MOV_LLOADIDX1 | ssa::OP386_MOVS_SLOADIDX1 | ssa::OP386_MOVS_DLOADIDX1 => {
                    if i == x86::REG_SP {
                        (r, i) = (i, r)
                    }
                    p.from.scale = 1
                }
                ssa::OP386_MOVS_DLOADIDX8 => {
                    p.from.scale = 8
                }
                ssa::OP386_MOV_LLOADIDX4 | ssa::OP386_MOVS_SLOADIDX4 => {
                    p.from.scale = 4
                }
                ssa::OP386_MOV_WLOADIDX2 => {
                    p.from.scale = 2
                }
            }
            p.from.reg = r
            p.from.index = i
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_ADD_LLOADIDX4 | ssa::OP386_SUB_LLOADIDX4 | ssa::OP386_MUL_LLOADIDX4 | ssa::OP386_AND_LLOADIDX4 | ssa::OP386_OR_LLOADIDX4 | ssa::OP386_XOR_LLOADIDX4 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[1].reg()
            p.from.index = v.args[2].reg()
            p.from.scale = 4
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_ADD_LLOAD | ssa::OP386_SUB_LLOAD | ssa::OP386_MUL_LLOAD | ssa::OP386_AND_LLOAD | ssa::OP386_OR_LLOAD | ssa::OP386_XOR_LLOAD | ssa::OP386_ADDS_DLOAD | ssa::OP386_ADDS_SLOAD | ssa::OP386_SUBS_DLOAD | ssa::OP386_SUBS_SLOAD | ssa::OP386_MULS_DLOAD | ssa::OP386_MULS_SLOAD | ssa::OP386_DIVS_SLOAD | ssa::OP386_DIVS_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[1].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_MOVS_SSTORE | ssa::OP386_MOVS_DSTORE | ssa::OP386_MOV_LSTORE | ssa::OP386_MOV_WSTORE | ssa::OP386_MOV_BSTORE | ssa::OP386_ADD_LMODIFY | ssa::OP386_SUB_LMODIFY | ssa::OP386_AND_LMODIFY | ssa::OP386_OR_LMODIFY | ssa::OP386_XOR_LMODIFY => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP386_ADD_LCONSTMODIFY => {
            let sc = v.aux_val_and_off()
            let val = sc.val()
            if val == 1 or val == -1 {
                let mutable p: &obj::Prog = nil
                if val == 1 {
                    p = s.prog(x86::AINCL)
                } else {
                    p = s.prog(x86::ADECL)
                }
                let off = sc.off64()
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                ssagen::add_aux2(&p.to, v, off)
                break
            }
            {
                let sc = v.aux_val_and_off()
                let off = sc.off64()
                let val = sc.val64()
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_CONST
                p.from.offset = val
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                ssagen::add_aux2(&p.to, v, off)
            }
        }
        ssa::OP386_AND_LCONSTMODIFY | ssa::OP386_OR_LCONSTMODIFY | ssa::OP386_XOR_LCONSTMODIFY => {
            let sc = v.aux_val_and_off()
            let off = sc.off64()
            let val = sc.val64()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = val
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, off)
        }
        ssa::OP386_MOV_BSTOREIDX1 | ssa::OP386_MOV_WSTOREIDX1 | ssa::OP386_MOV_LSTOREIDX1 | ssa::OP386_MOVS_SSTOREIDX1 | ssa::OP386_MOVS_DSTOREIDX1 | ssa::OP386_MOVS_DSTOREIDX8 | ssa::OP386_MOVS_SSTOREIDX4 | ssa::OP386_MOV_LSTOREIDX4 | ssa::OP386_MOV_WSTOREIDX2 | ssa::OP386_ADD_LMODIFYIDX4 | ssa::OP386_SUB_LMODIFYIDX4 | ssa::OP386_AND_LMODIFYIDX4 | ssa::OP386_OR_LMODIFYIDX4 | ssa::OP386_XOR_LMODIFYIDX4 => {
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_MEM
            when v.op is {
                ssa::OP386_MOV_BSTOREIDX1 | ssa::OP386_MOV_WSTOREIDX1 | ssa::OP386_MOV_LSTOREIDX1 | ssa::OP386_MOVS_SSTOREIDX1 | ssa::OP386_MOVS_DSTOREIDX1 => {
                    if i == x86::REG_SP {
                        (r, i) = (i, r)
                    }
                    p.to.scale = 1
                }
                ssa::OP386_MOVS_DSTOREIDX8 => {
                    p.to.scale = 8
                }
                ssa::OP386_MOVS_SSTOREIDX4 | ssa::OP386_MOV_LSTOREIDX4 | ssa::OP386_ADD_LMODIFYIDX4 | ssa::OP386_SUB_LMODIFYIDX4 | ssa::OP386_AND_LMODIFYIDX4 | ssa::OP386_OR_LMODIFYIDX4 | ssa::OP386_XOR_LMODIFYIDX4 => {
                    p.to.scale = 4
                }
                ssa::OP386_MOV_WSTOREIDX2 => {
                    p.to.scale = 2
                }
            }
            p.to.reg = r
            p.to.index = i
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP386_MOV_LSTORECONST | ssa::OP386_MOV_WSTORECONST | ssa::OP386_MOV_BSTORECONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP386_ADD_LCONSTMODIFYIDX4 => {
            let sc = v.aux_val_and_off()
            let val = sc.val()
            if val == 1 or val == -1 {
                let mutable p: &obj::Prog = nil
                if val == 1 {
                    p = s.prog(x86::AINCL)
                } else {
                    p = s.prog(x86::ADECL)
                }
                let off = sc.off64()
                p.to.type = obj::TYPE_MEM
                p.to.reg = v.args[0].reg()
                p.to.scale = 4
                p.to.index = v.args[1].reg()
                ssagen::add_aux2(&p.to, v, off)
                break
            }
            {
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_CONST
                let sc = v.aux_val_and_off()
                p.from.offset = sc.val64()
                let mutable r = v.args[0].reg()
                let mutable i = v.args[1].reg()
                when v.op is {
                    ssa::OP386_MOV_BSTORECONSTIDX1 | ssa::OP386_MOV_WSTORECONSTIDX1 | ssa::OP386_MOV_LSTORECONSTIDX1 => {
                        p.to.scale = 1
                        if i == x86::REG_SP {
                            (r, i) = (i, r)
                        }
                    }
                    ssa::OP386_MOV_WSTORECONSTIDX2 => {
                        p.to.scale = 2
                    }
                    ssa::OP386_MOV_LSTORECONSTIDX4 | ssa::OP386_ADD_LCONSTMODIFYIDX4 | ssa::OP386_AND_LCONSTMODIFYIDX4 | ssa::OP386_OR_LCONSTMODIFYIDX4 | ssa::OP386_XOR_LCONSTMODIFYIDX4 => {
                        p.to.scale = 4
                    }
                }
                p.to.type = obj::TYPE_MEM
                p.to.reg = r
                p.to.index = i
                ssagen::add_aux2(&p.to, v, sc.off64())
            }
        }
        ssa::OP386_MOV_LSTORECONSTIDX1 | ssa::OP386_MOV_LSTORECONSTIDX4 | ssa::OP386_MOV_WSTORECONSTIDX1 | ssa::OP386_MOV_WSTORECONSTIDX2 | ssa::OP386_MOV_BSTORECONSTIDX1 | ssa::OP386_AND_LCONSTMODIFYIDX4 | ssa::OP386_OR_LCONSTMODIFYIDX4 | ssa::OP386_XOR_LCONSTMODIFYIDX4 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            let mutable r = v.args[0].reg()
            let mutable i = v.args[1].reg()
            when v.op is {
                ssa::OP386_MOV_BSTORECONSTIDX1 | ssa::OP386_MOV_WSTORECONSTIDX1 | ssa::OP386_MOV_LSTORECONSTIDX1 => {
                    p.to.scale = 1
                    if i == x86::REG_SP {
                        (r, i) = (i, r)
                    }
                }
                ssa::OP386_MOV_WSTORECONSTIDX2 => {
                    p.to.scale = 2
                }
                ssa::OP386_MOV_LSTORECONSTIDX4 | ssa::OP386_ADD_LCONSTMODIFYIDX4 | ssa::OP386_AND_LCONSTMODIFYIDX4 | ssa::OP386_OR_LCONSTMODIFYIDX4 | ssa::OP386_XOR_LCONSTMODIFYIDX4 => {
                    p.to.scale = 4
                }
            }
            p.to.type = obj::TYPE_MEM
            p.to.reg = r
            p.to.index = i
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP386_MOVWLSX | ssa::OP386_MOVBLSX | ssa::OP386_MOVWLZX | ssa::OP386_MOVBLZX | ssa::OP386_CVTSL2_SS | ssa::OP386_CVTSL2_SD | ssa::OP386_CVTTSS2_SL | ssa::OP386_CVTTSD2_SL | ssa::OP386_CVTSS2_SD | ssa::OP386_CVTSD2_SS => {
            opregreg(s, v.op.asm(), v.reg(), v.args[0].reg())
        }
        ssa::OP386_DUFFZERO => {
            let mutable p = s.prog(obj::ADUFFZERO)
            p.to.type = obj::TYPE_ADDR
            p.to.sym = ir::syms.duffzero
            p.to.offset = v.aux_int
        }
        ssa::OP386_DUFFCOPY => {
            let mutable p = s.prog(obj::ADUFFCOPY)
            p.to.type = obj::TYPE_ADDR
            p.to.sym = ir::syms.duffcopy
            p.to.offset = v.aux_int
        }
        ssa::OP_COPY => {
            if v.type.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x != y {
                opregreg(s, move_by_type(v.type), y, x)
            }
        }
        ssa::OP_LOAD_REG => {
            if v.type.is_flags() {
                v.fatalf("load flags not implemented: %v", v.long_string())
                return
            }
            let mutable p = s.prog(load_by_type(v.type))
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_STORE_REG => {
            if v.type.is_flags() {
                v.fatalf("store flags not implemented: %v", v.long_string())
                return
            }
            let mutable p = s.prog(store_by_type(v.type))
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP386_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP386_LOWERED_GET_G => {
            let r = v.reg()
            if x86::can_use1_insn_tls(base::ctxt) {
                let mutable p = s.prog(x86::AMOVL)
                p.from.type = obj::TYPE_MEM
                p.from.reg = x86::REG_TLS
                p.to.type = obj::TYPE_REG
                p.to.reg = r
            } else {
                let mutable p = s.prog(x86::AMOVL)
                p.from.type = obj::TYPE_REG
                p.from.reg = x86::REG_TLS
                p.to.type = obj::TYPE_REG
                p.to.reg = r
                let mutable q = s.prog(x86::AMOVL)
                q.from.type = obj::TYPE_MEM
                q.from.reg = r
                q.from.index = x86::REG_TLS
                q.from.scale = 1
                q.to.type = obj::TYPE_REG
                q.to.reg = r
            }
        }
        ssa::OP386_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_MEM
            p.from.offset = -4
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP386_LOWERED_PANIC_BOUNDS_RR | ssa::OP386_LOWERED_PANIC_BOUNDS_RC | ssa::OP386_LOWERED_PANIC_BOUNDS_CR | ssa::OP386_LOWERED_PANIC_BOUNDS_CC | ssa::OP386_LOWERED_PANIC_EXTEND_RR | ssa::OP386_LOWERED_PANIC_EXTEND_RC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            let mutable extend = false
            when v.op is {
                ssa::OP386_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - x86::REG_AX) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - x86::REG_AX) as integer
                }
                ssa::OP386_LOWERED_PANIC_EXTEND_RR => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - x86::REG_AX) as integer
                    let lo = (v.args[1].reg() - x86::REG_AX) as integer
                    x_val = (hi << 2) + lo
                    y_is_reg = true
                    y_val = (v.args[2].reg() - x86::REG_AX) as integer
                }
                ssa::OP386_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - x86::REG_AX) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (y_val as int16)
                    }
                }
                ssa::OP386_LOWERED_PANIC_EXTEND_RC => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - x86::REG_AX) as integer
                    let lo = (v.args[1].reg() - x86::REG_AX) as integer
                    x_val = (hi << 2) + lo
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        while y_val == hi or y_val == lo {
                            y_val += 1
                        }
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (y_val as int16)
                    }
                }
                ssa::OP386_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - x86::REG_AX) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (x_val as int16)
                    } else {
                        extend = true
                        x_is_reg = true
                        let mutable hi = 0
                        let mutable lo = 1
                        if hi == y_val {
                            hi = 2
                        }
                        if lo == y_val {
                            lo = 2
                        }
                        x_val = (hi << 2) + lo
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (hi as int16)
                        p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (lo as int16)
                    }
                }
                ssa::OP386_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (x_val as int16)
                    } else {
                        extend = true
                        x_is_reg = true
                        let hi = 0
                        let lo = 1
                        x_val = (hi << 2) + lo
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (hi as int16)
                        p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (lo as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 2
                        let mutable p = s.prog(x86::AMOVL)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (y_val as int16)
                    }
                }
            }
            let c = abi::bounds_encode(code, signed, x_is_reg, y_is_reg, x_val, y_val)
            let mutable p = s.prog(obj::APCDATA)
            p.from.set_const(abi::PCDATA_PANIC_BOUNDS)
            p.to.set_const(c as int64)
            p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            if extend {
                p.to.sym = ir::syms.panic_extend
            } else {
                p.to.sym = ir::syms.panic_bounds
            }
        }
        ssa::OP386_CAL_LSTATIC | ssa::OP386_CAL_LCLOSURE | ssa::OP386_CAL_LINTER => {
            s.call(v)
        }
        ssa::OP386_CAL_LTAIL | ssa::OP386_CAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP386_NEGL | ssa::OP386_BSWAPL | ssa::OP386_NOTL => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_BSFL | ssa::OP386_BSFW | ssa::OP386_BSRL | ssa::OP386_BSRW | ssa::OP386_SQRTSS | ssa::OP386_SQRTSD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_SETEQ | ssa::OP386_SETNE | ssa::OP386_SETL | ssa::OP386_SETLE | ssa::OP386_SETG | ssa::OP386_SETGE | ssa::OP386_SETGF | ssa::OP386_SETGEF | ssa::OP386_SETB | ssa::OP386_SETBE | ssa::OP386_SETORD | ssa::OP386_SETNAN | ssa::OP386_SETA | ssa::OP386_SETAE | ssa::OP386_SETO => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP386_SETNEF => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable q = s.prog(x86::ASETPS)
            q.to.type = obj::TYPE_REG
            q.to.reg = x86::REG_AX
            opregreg(s, x86::AORL, v.reg(), x86::REG_AX)
        }
        ssa::OP386_SETEQF => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable q = s.prog(x86::ASETPC)
            q.to.type = obj::TYPE_REG
            q.to.reg = x86::REG_AX
            opregreg(s, x86::AANDL, v.reg(), x86::REG_AX)
        }
        ssa::OP386_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP386_FLAG_EQ | ssa::OP386_FLAG_LT_ULT | ssa::OP386_FLAG_LT_UGT | ssa::OP386_FLAG_GT_ULT | ssa::OP386_FLAG_GT_UGT => {
            v.fatalf("Flag* ops should never make it to codegen %v", v.long_string())
        }
        ssa::OP386_REPSTOSL => {
            s.prog(x86::AREP)
            s.prog(x86::ASTOSL)
        }
        ssa::OP386_REPMOVSL => {
            s.prog(x86::AREP)
            s.prog(x86::AMOVSL)
        }
        ssa::OP386_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(x86::ATESTB)
            p.from.type = obj::TYPE_REG
            p.from.reg = x86::REG_AX
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP386_LOWERED_CTZ32 => {
            let mutable p = s.prog(x86::ABSFL)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable p1 = s.prog(x86::AJNE)
            p1.to.type = obj::TYPE_BRANCH
            let mutable p2 = s.prog(x86::AMOVL)
            p2.from.type = obj::TYPE_CONST
            p2.from.offset = 32
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg()
            let nop = s.prog(obj::ANOP)
            p1.to.set_target(nop)
        }
        ssa::OP386_LOWERED_CTZ64 => {
            if v.args[0].reg() == v.reg() {
                v.fatalf("input[0] and output in the same register %s", v.long_string())
            }
            if v.args[1].reg() == v.reg() {
                v.fatalf("input[1] and output in the same register %s", v.long_string())
            }
            let mutable p = s.prog(x86::ABSFL)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable p1 = s.prog(x86::AJNE)
            p1.to.type = obj::TYPE_BRANCH
            let mutable p2 = s.prog(x86::ABSFL)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = v.args[1].reg()
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg()
            let mutable p3 = s.prog(x86::AJNE)
            p3.to.type = obj::TYPE_BRANCH
            let mutable p4 = s.prog(x86::AMOVL)
            p4.from.type = obj::TYPE_CONST
            p4.from.offset = 32
            p4.to.type = obj::TYPE_REG
            p4.to.reg = v.reg()
            let mutable p5 = s.prog(x86::AADDL)
            p5.from.type = obj::TYPE_CONST
            p5.from.offset = 32
            p5.to.type = obj::TYPE_REG
            p5.to.reg = v.reg()
            p3.to.set_target(p5)
            let nop = s.prog(obj::ANOP)
            p1.to.set_target(nop)
        }
        ssa::OP_CLOBBER => {
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0xdeaddead
            p.to.type = obj::TYPE_MEM
            p.to.reg = x86::REG_SP
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

let block_jump = ([struct { asm: obj::As, invasm: obj::As }; 17]) { struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJEQ, invasm: x86::AJNE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJNE, invasm: x86::AJEQ }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLT, invasm: x86::AJGE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLE, invasm: x86::AJGT }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJGT, invasm: x86::AJLE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJGE, invasm: x86::AJLT }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJOS, invasm: x86::AJOC }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJOC, invasm: x86::AJOS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJCS, invasm: x86::AJCC }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLS, invasm: x86::AJHI }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJHI, invasm: x86::AJLS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJCC, invasm: x86::AJCS }, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJPC, invasm: x86::AJPS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJPS, invasm: x86::AJPC } }

let mutable eqf_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: x86::AJNE, index: 1 }, ssagen::IndexJump { jump: x86::AJPS, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: x86::AJNE, index: 1 }, ssagen::IndexJump { jump: x86::AJPC, index: 0 } } }

let mutable nef_jumps = ([[ssagen::IndexJump; 2]; 2]) { ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: x86::AJNE, index: 0 }, ssagen::IndexJump { jump: x86::AJPC, index: 1 } }, ([ssagen::IndexJump; 2]) { ssagen::IndexJump { jump: x86::AJNE, index: 0 }, ssagen::IndexJump { jump: x86::AJPS, index: 0 } } }

function ssa_gen_block(mutable s: &ssagen::State, mutable b: &ssa::Block, next: &ssa::Block) {
    when b.kind is {
        ssa::BLOCK_PLAIN | ssa::BLOCK_DEFER => {
            if b.succs[0].block() != next {
                let mutable p = s.prog(obj::AJMP)
                p.to.type = obj::TYPE_BRANCH
                s.branches = s.branches.appending(ssagen::Branch { p: p, b: b.succs[0].block() })
            }
        }
        ssa::BLOCK_EXIT | ssa::BLOCK_RET_JMP => {
        }
        ssa::BLOCK_RET => {
            s.prog(obj::ARET)
        }
        ssa::BLOCK386_EQF => {
            s.comb_jump(b, next, &eqf_jumps)
        }
        ssa::BLOCK386_NEF => {
            s.comb_jump(b, next, &nef_jumps)
        }
        ssa::BLOCK386_EQ | ssa::BLOCK386_NE | ssa::BLOCK386_LT | ssa::BLOCK386_GE | ssa::BLOCK386_LE | ssa::BLOCK386_GT | ssa::BLOCK386_OS | ssa::BLOCK386_OC | ssa::BLOCK386_ULT | ssa::BLOCK386_UGT | ssa::BLOCK386_ULE | ssa::BLOCK386_UGE => {
            let jmp = block_jump[b.kind]
            when next is {
                b.succs[0].block() => {
                    s.br(jmp.invasm, b.succs[1].block())
                }
                b.succs[1].block() => {
                    s.br(jmp.asm, b.succs[0].block())
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        s.br(jmp.asm, b.succs[0].block())
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        s.br(jmp.invasm, b.succs[1].block())
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}
