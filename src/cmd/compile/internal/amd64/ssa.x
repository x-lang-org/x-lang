// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/amd64/ssa.go
module amd64

import fmt
import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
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
            if flive and (v.op == ssa::OP_AMD64_MOV_LCONST or v.op == ssa::OP_AMD64_MOV_QCONST) {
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

function is_gp_reg(r: int16) -> boolean {
    return x86::REG_AL <= r and r <= x86::REG_R15
}

function is_fp_reg(r: int16) -> boolean {
    return x86::REG_X0 <= r and r <= x86::REG_Z31
}

function is_k_reg(r: int16) -> boolean {
    return x86::REG_K0 <= r and r <= x86::REG_K7
}

function is_low_fp_reg(r: int16) -> boolean {
    return x86::REG_X0 <= r and r <= x86::REG_X15
}

function is_high_fp_reg(r: int16) -> boolean {
    return (x86::REG_X16 <= r and r <= x86::REG_X31) or (x86::REG_Y16 <= r and r <= x86::REG_Y31) or (x86::REG_Z16 <= r and r <= x86::REG_Z31)
}

// load_by_reg_width returns the load instruction of the given register of a given width.
function load_by_reg_width(r: int16, width: int64) -> obj::As {
    if not is_fp_reg(r) and not is_k_reg(r) {
        when width is {
            1 => {
                return x86::AMOVBLZX
            }
            2 => {
                return x86::AMOVWLZX
            }
        }
    }
    return store_by_reg_width(r, width)
}

// store_by_reg_width returns the store instruction of the given register of a given width.
// It's also used for loading const to a reg.
function store_by_reg_width(r: int16, width: int64) -> obj::As {
    if is_high_fp_reg(r) {
        return x86::AVMOVDQU64
    }
    if is_fp_reg(r) {
        when width is {
            4 => {
                return x86::AMOVSS
            }
            8 => {
                return x86::AMOVSD
            }
            16 => {
                return x86::AMOVUPS
            }
            32 => {
                return x86::AVMOVDQU
            }
            64 => {
                return x86::AVMOVDQU64
            }
        }
    }
    if is_k_reg(r) {
        return x86::AKMOVQ
    }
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
        8 => {
            return x86::AMOVQ
        }
    }
    panic(fmt::sprintf("bad store reg=%v, width=%d", r, width))
}

// move_by_regs_width returns the reg->reg move instruction of the given dest/src registers of a given width.
function move_by_regs_width(dest: int16, src: int16, width: int64) -> obj::As {
    if is_fp_reg(dest) and is_fp_reg(src) {
        if is_high_fp_reg(src) or is_high_fp_reg(dest) {
            return x86::AVMOVDQU64
        }
        if width <= 16 {
            return x86::AMOVUPS
        }
        if width <= 32 {
            return x86::AVMOVDQU
        }
        return x86::AVMOVDQU64
    }
    if is_k_reg(dest) or is_k_reg(src) {
        if is_fp_reg(dest) or is_fp_reg(src) {
            panic(fmt::sprintf("bad move, src=%v, dest=%v, width=%d", src, dest, width))
        }
        return x86::AKMOVQ
    }
    when width is {
        1 => {
            return x86::AMOVL
        }
        2 => {
            return x86::AMOVL
        }
        4 => {
            return x86::AMOVL
        }
        8 => {
            return x86::AMOVQ
        }
        16 => {
            return x86::AMOVUPS
        }
        32 => {
            return x86::AVMOVDQU
        }
        64 => {
            return x86::AVMOVDQU64
        }
    }
    panic(fmt::sprintf("bad move, src=%v, dest=%v, width=%d", src, dest, width))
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

// mem_idx fills out a as an indexed memory reference for v.
// It assumes that the base register and the index register
// are v.Args[0].Reg() and v.Args[1].Reg(), respectively.
// The caller must still use gc.AddAux/gc.AddAux2 to handle v.Aux as necessary.
function mem_idx(mutable a: &obj::Addr, mutable v: &ssa::Value) {
    let mutable r = v.args[0].reg()
    let mutable i = v.args[1].reg()
    a.type = obj::TYPE_MEM
    a.scale = v.op.scale()
    if a.scale == 1 and i == x86::REG_SP {
        (r, i) = (i, r)
    }
    a.reg = r
    a.index = i
}

function getg_from_tls(mutable s: &ssagen::State, r: int16) {
    if x86::can_use1_insn_tls(base::ctxt) {
        let mutable p = s.prog(x86::AMOVQ)
        p.from.type = obj::TYPE_MEM
        p.from.reg = x86::REG_TLS
        p.to.type = obj::TYPE_REG
        p.to.reg = r
    } else {
        let mutable p = s.prog(x86::AMOVQ)
        p.from.type = obj::TYPE_REG
        p.from.reg = x86::REG_TLS
        p.to.type = obj::TYPE_REG
        p.to.reg = r
        let mutable q = s.prog(x86::AMOVQ)
        q.from.type = obj::TYPE_MEM
        q.from.reg = r
        q.from.index = x86::REG_TLS
        q.from.scale = 1
        q.to.type = obj::TYPE_REG
        q.to.reg = r
    }
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_AMD64_VFMADD231_SD | ssa::OP_AMD64_VFMADD231_SS => {
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_REG, reg: v.args[2].reg() }
            p.to = obj::Addr { type: obj::TYPE_REG, reg: v.reg() }
            p.add_rest_source_reg(v.args[1].reg())
        }
        ssa::OP_AMD64_ADDQ | ssa::OP_AMD64_ADDL => {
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
                    let mutable asm: obj::As = 0
                    if v.op == ssa::OP_AMD64_ADDQ {
                        asm = x86::ALEAQ
                    } else {
                        asm = x86::ALEAL
                    }
                    let mutable p = s.prog(asm)
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = r1
                    p.from.scale = 1
                    p.from.index = r2
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
            }
        }
        ssa::OP_AMD64_SUBQ | ssa::OP_AMD64_SUBL | ssa::OP_AMD64_MULQ | ssa::OP_AMD64_MULL | ssa::OP_AMD64_ANDQ | ssa::OP_AMD64_ANDL | ssa::OP_AMD64_ORQ | ssa::OP_AMD64_ORL | ssa::OP_AMD64_XORQ | ssa::OP_AMD64_XORL | ssa::OP_AMD64_SHLQ | ssa::OP_AMD64_SHLL | ssa::OP_AMD64_SHRQ | ssa::OP_AMD64_SHRL | ssa::OP_AMD64_SHRW | ssa::OP_AMD64_SHRB | ssa::OP_AMD64_SARQ | ssa::OP_AMD64_SARL | ssa::OP_AMD64_SARW | ssa::OP_AMD64_SARB | ssa::OP_AMD64_ROLQ | ssa::OP_AMD64_ROLL | ssa::OP_AMD64_ROLW | ssa::OP_AMD64_ROLB | ssa::OP_AMD64_RORQ | ssa::OP_AMD64_RORL | ssa::OP_AMD64_RORW | ssa::OP_AMD64_RORB | ssa::OP_AMD64_ADDSS | ssa::OP_AMD64_ADDSD | ssa::OP_AMD64_SUBSS | ssa::OP_AMD64_SUBSD | ssa::OP_AMD64_MULSS | ssa::OP_AMD64_MULSD | ssa::OP_AMD64_DIVSS | ssa::OP_AMD64_DIVSD | ssa::OP_AMD64_MINSS | ssa::OP_AMD64_MINSD | ssa::OP_AMD64_POR | ssa::OP_AMD64_PXOR | ssa::OP_AMD64_BTSL | ssa::OP_AMD64_BTSQ | ssa::OP_AMD64_BTCL | ssa::OP_AMD64_BTCQ | ssa::OP_AMD64_BTRL | ssa::OP_AMD64_BTRQ | ssa::OP_AMD64_PCMPEQB | ssa::OP_AMD64_PSIGNB | ssa::OP_AMD64_PUNPCKLBW => {
            opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
        }
        ssa::OP_AMD64_PSHUFLW => {
            let mutable p = s.prog(v.op.asm())
            let imm = v.aux_int
            if imm < 0 or imm > 255 {
                v.fatalf("Invalid source selection immediate")
            }
            p.from.offset = imm
            p.from.type = obj::TYPE_CONST
            p.add_rest_source_reg(v.args[0].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_PSHUF_BBROADCAST => {
            if s.abi != obj::ABI_INTERNAL {
                opregreg(s, x86::AXORPS, x86::REG_X15, x86::REG_X15)
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.from.reg = x86::REG_X15
        }
        ssa::OP_AMD64_BLSIQ | ssa::OP_AMD64_BLSIL | ssa::OP_AMD64_BLSMSKQ | ssa::OP_AMD64_BLSMSKL | ssa::OP_AMD64_BLSRQ | ssa::OP_AMD64_BLSRL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            when v.op is {
                ssa::OP_AMD64_BLSRQ | ssa::OP_AMD64_BLSRL => {
                    p.to.reg = v.reg0()
                }
                _ => {
                    p.to.reg = v.reg()
                }
            }
        }
        ssa::OP_AMD64_ANDNQ | ssa::OP_AMD64_ANDNL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.add_rest_source_reg(v.args[1].reg())
        }
        ssa::OP_AMD64_SARXL | ssa::OP_AMD64_SARXQ | ssa::OP_AMD64_SHLXL | ssa::OP_AMD64_SHLXQ | ssa::OP_AMD64_SHRXL | ssa::OP_AMD64_SHRXQ => {
            let mutable p = opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
            p.add_rest_source_reg(v.args[0].reg())
        }
        ssa::OP_AMD64_SHLX_LLOAD | ssa::OP_AMD64_SHLX_QLOAD | ssa::OP_AMD64_SHRX_LLOAD | ssa::OP_AMD64_SHRX_QLOAD | ssa::OP_AMD64_SARX_LLOAD | ssa::OP_AMD64_SARX_QLOAD => {
            let mutable p = opregreg(s, v.op.asm(), v.reg(), v.args[1].reg())
            let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[0].reg() }
            ssagen::add_aux(&m, v)
            p.add_rest_source(m)
        }
        ssa::OP_AMD64_SHLX_LLOADIDX1 | ssa::OP_AMD64_SHLX_LLOADIDX4 | ssa::OP_AMD64_SHLX_LLOADIDX8 | ssa::OP_AMD64_SHRX_LLOADIDX1 | ssa::OP_AMD64_SHRX_LLOADIDX4 | ssa::OP_AMD64_SHRX_LLOADIDX8 | ssa::OP_AMD64_SARX_LLOADIDX1 | ssa::OP_AMD64_SARX_LLOADIDX4 | ssa::OP_AMD64_SARX_LLOADIDX8 | ssa::OP_AMD64_SHLX_QLOADIDX1 | ssa::OP_AMD64_SHLX_QLOADIDX8 | ssa::OP_AMD64_SHRX_QLOADIDX1 | ssa::OP_AMD64_SHRX_QLOADIDX8 | ssa::OP_AMD64_SARX_QLOADIDX1 | ssa::OP_AMD64_SARX_QLOADIDX8 => {
            let mutable p = opregreg(s, v.op.asm(), v.reg(), v.args[2].reg())
            let mutable m = obj::Addr { type: obj::TYPE_MEM }
            mem_idx(&m, v)
            ssagen::add_aux(&m, v)
            p.add_rest_source(m)
        }
        ssa::OP_AMD64_DIVQU | ssa::OP_AMD64_DIVLU | ssa::OP_AMD64_DIVWU => {
            let r = v.args[1].reg()
            opregreg(s, x86::AXORL, x86::REG_DX, x86::REG_DX)
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r
        }
        ssa::OP_AMD64_DIVQ | ssa::OP_AMD64_DIVL | ssa::OP_AMD64_DIVW => {
            let r = v.args[1].reg()
            let mutable op_cmp: obj::As = 0
            let mutable op_neg: obj::As = 0
            let mutable op_sxd: obj::As = 0
            when v.op is {
                ssa::OP_AMD64_DIVQ => {
                    (op_cmp, op_neg, op_sxd) = (x86::ACMPQ, x86::ANEGQ, x86::ACQO)
                }
                ssa::OP_AMD64_DIVL => {
                    (op_cmp, op_neg, op_sxd) = (x86::ACMPL, x86::ANEGL, x86::ACDQ)
                }
                ssa::OP_AMD64_DIVW => {
                    (op_cmp, op_neg, op_sxd) = (x86::ACMPW, x86::ANEGW, x86::ACWD)
                }
            }
            let mutable j1: &obj::Prog = nil
            let mutable j2: &obj::Prog = nil
            if ssa::division_needs_fix_up(v) {
                let mutable c = s.prog(op_cmp)
                c.from.type = obj::TYPE_REG
                c.from.reg = r
                c.to.type = obj::TYPE_CONST
                c.to.offset = -1
                j1 = s.prog(x86::AJNE)
                j1.to.type = obj::TYPE_BRANCH
                let mutable n1 = s.prog(op_neg)
                n1.to.type = obj::TYPE_REG
                n1.to.reg = x86::REG_AX
                opregreg(s, x86::AXORL, x86::REG_DX, x86::REG_DX)
                j2 = s.prog(obj::AJMP)
                j2.to.type = obj::TYPE_BRANCH
            }
            let mutable p = s.prog(op_sxd)
            if j1 != nil {
                j1.to.set_target(p)
            }
            p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            if j2 != nil {
                j2.to.set_target(s.pc())
            }
        }
        ssa::OP_AMD64_HMULQ | ssa::OP_AMD64_HMULL | ssa::OP_AMD64_HMULQU | ssa::OP_AMD64_HMULLU => {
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
        ssa::OP_AMD64_MULQU | ssa::OP_AMD64_MULLU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
        }
        ssa::OP_AMD64_MULQU2 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
        }
        ssa::OP_AMD64_DIVQU2 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
        }
        ssa::OP_AMD64_AVGQU => {
            let mutable p = s.prog(x86::AADDQ)
            p.from.type = obj::TYPE_REG
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.from.reg = v.args[1].reg()
            p = s.prog(x86::ARCRQ)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_ADD_QCARRY | ssa::OP_AMD64_ADCQ => {
            let r = v.reg0()
            let r0 = v.args[0].reg()
            let r1 = v.args[1].reg()
            when r is {
                r0 => {
                    let mutable p = s.prog(v.op.asm())
                    p.from.type = obj::TYPE_REG
                    p.from.reg = r1
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
                r1 => {
                    let mutable p = s.prog(v.op.asm())
                    p.from.type = obj::TYPE_REG
                    p.from.reg = r0
                    p.to.type = obj::TYPE_REG
                    p.to.reg = r
                }
                _ => {
                    v.fatalf("output not in same register as an input %s", v.long_string())
                }
            }
        }
        ssa::OP_AMD64_SUB_QBORROW | ssa::OP_AMD64_SBBQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_ADD_QCONSTCARRY | ssa::OP_AMD64_ADC_QCONST | ssa::OP_AMD64_SUB_QCONSTBORROW | ssa::OP_AMD64_SBB_QCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_ADD_QCONST | ssa::OP_AMD64_ADD_LCONST => {
            let r = v.reg()
            let a = v.args[0].reg()
            if r == a {
                when v.aux_int is {
                    1 => {
                        let mutable asm: obj::As = 0
                        if v.op == ssa::OP_AMD64_ADD_QCONST {
                            asm = x86::AINCQ
                        } else {
                            asm = x86::AINCL
                        }
                        let mutable p = s.prog(asm)
                        p.to.type = obj::TYPE_REG
                        p.to.reg = r
                        return
                    }
                    -1 => {
                        let mutable asm: obj::As = 0
                        if v.op == ssa::OP_AMD64_ADD_QCONST {
                            asm = x86::ADECQ
                        } else {
                            asm = x86::ADECL
                        }
                        let mutable p = s.prog(asm)
                        p.to.type = obj::TYPE_REG
                        p.to.reg = r
                        return
                    }
                    0x80 => {
                        let mutable asm = x86::ASUBL
                        if v.op == ssa::OP_AMD64_ADD_QCONST {
                            asm = x86::ASUBQ
                        }
                        let mutable p = s.prog(asm)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = -0x80
                        p.to.type = obj::TYPE_REG
                        p.to.reg = r
                        return
                    }
                }
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_CONST
                p.from.offset = v.aux_int
                p.to.type = obj::TYPE_REG
                p.to.reg = r
                return
            }
            let mutable asm: obj::As = 0
            if v.op == ssa::OP_AMD64_ADD_QCONST {
                asm = x86::ALEAQ
            } else {
                asm = x86::ALEAL
            }
            let mutable p = s.prog(asm)
            p.from.type = obj::TYPE_MEM
            p.from.reg = a
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_AMD64_CMOVQEQ | ssa::OP_AMD64_CMOVLEQ | ssa::OP_AMD64_CMOVWEQ | ssa::OP_AMD64_CMOVQLT | ssa::OP_AMD64_CMOVLLT | ssa::OP_AMD64_CMOVWLT | ssa::OP_AMD64_CMOVQNE | ssa::OP_AMD64_CMOVLNE | ssa::OP_AMD64_CMOVWNE | ssa::OP_AMD64_CMOVQGT | ssa::OP_AMD64_CMOVLGT | ssa::OP_AMD64_CMOVWGT | ssa::OP_AMD64_CMOVQLE | ssa::OP_AMD64_CMOVLLE | ssa::OP_AMD64_CMOVWLE | ssa::OP_AMD64_CMOVQGE | ssa::OP_AMD64_CMOVLGE | ssa::OP_AMD64_CMOVWGE | ssa::OP_AMD64_CMOVQHI | ssa::OP_AMD64_CMOVLHI | ssa::OP_AMD64_CMOVWHI | ssa::OP_AMD64_CMOVQLS | ssa::OP_AMD64_CMOVLLS | ssa::OP_AMD64_CMOVWLS | ssa::OP_AMD64_CMOVQCC | ssa::OP_AMD64_CMOVLCC | ssa::OP_AMD64_CMOVWCC | ssa::OP_AMD64_CMOVQCS | ssa::OP_AMD64_CMOVLCS | ssa::OP_AMD64_CMOVWCS | ssa::OP_AMD64_CMOVQGTF | ssa::OP_AMD64_CMOVLGTF | ssa::OP_AMD64_CMOVWGTF | ssa::OP_AMD64_CMOVQGEF | ssa::OP_AMD64_CMOVLGEF | ssa::OP_AMD64_CMOVWGEF => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_CMOVQNEF | ssa::OP_AMD64_CMOVLNEF | ssa::OP_AMD64_CMOVWNEF => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable q: &obj::Prog = nil
            if v.op == ssa::OP_AMD64_CMOVQNEF {
                q = s.prog(x86::ACMOVQPS)
            } else if v.op == ssa::OP_AMD64_CMOVLNEF {
                q = s.prog(x86::ACMOVLPS)
            } else {
                q = s.prog(x86::ACMOVWPS)
            }
            q.from.type = obj::TYPE_REG
            q.from.reg = v.args[1].reg()
            q.to.type = obj::TYPE_REG
            q.to.reg = v.reg()
        }
        ssa::OP_AMD64_CMOVQEQF | ssa::OP_AMD64_CMOVLEQF | ssa::OP_AMD64_CMOVWEQF => {
            let t = v.reg_tmp()
            opregreg(s, move_by_regs_width(t, v.args[1].reg(), v.type.size()), t, v.args[1].reg())
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = t
            let mutable q: &obj::Prog = nil
            if v.op == ssa::OP_AMD64_CMOVQEQF {
                q = s.prog(x86::ACMOVQPC)
            } else if v.op == ssa::OP_AMD64_CMOVLEQF {
                q = s.prog(x86::ACMOVLPC)
            } else {
                q = s.prog(x86::ACMOVWPC)
            }
            q.from.type = obj::TYPE_REG
            q.from.reg = t
            q.to.type = obj::TYPE_REG
            q.to.reg = v.reg()
        }
        ssa::OP_AMD64_MUL_QCONST | ssa::OP_AMD64_MUL_LCONST => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            p.add_rest_source_reg(v.args[0].reg())
        }
        ssa::OP_AMD64_AND_QCONST => {
            let mutable asm = v.op.asm()
            if 0 <= v.aux_int and v.aux_int <= (1 << 32) - 1 {
                asm = x86::AANDL
            }
            let mutable p = s.prog(asm)
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_SUB_QCONST | ssa::OP_AMD64_SUB_LCONST | ssa::OP_AMD64_AND_LCONST | ssa::OP_AMD64_OR_QCONST | ssa::OP_AMD64_OR_LCONST | ssa::OP_AMD64_XOR_QCONST | ssa::OP_AMD64_XOR_LCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_SHL_QCONST | ssa::OP_AMD64_SHL_LCONST | ssa::OP_AMD64_SHR_QCONST | ssa::OP_AMD64_SHR_LCONST | ssa::OP_AMD64_SHR_WCONST | ssa::OP_AMD64_SHR_BCONST | ssa::OP_AMD64_SAR_QCONST | ssa::OP_AMD64_SAR_LCONST | ssa::OP_AMD64_SAR_WCONST | ssa::OP_AMD64_SAR_BCONST | ssa::OP_AMD64_ROL_QCONST | ssa::OP_AMD64_ROL_LCONST | ssa::OP_AMD64_ROL_WCONST | ssa::OP_AMD64_ROL_BCONST => {
            let mutable max_shift: int64 = 0
            when v.op is {
                ssa::OP_AMD64_SHL_QCONST | ssa::OP_AMD64_SHR_QCONST | ssa::OP_AMD64_SAR_QCONST | ssa::OP_AMD64_ROL_QCONST => {
                    max_shift = 63
                }
                ssa::OP_AMD64_SHL_LCONST | ssa::OP_AMD64_SHR_LCONST | ssa::OP_AMD64_SAR_LCONST | ssa::OP_AMD64_ROL_LCONST => {
                    max_shift = 31
                }
                ssa::OP_AMD64_SHR_WCONST | ssa::OP_AMD64_SAR_WCONST | ssa::OP_AMD64_ROL_WCONST => {
                    max_shift = 15
                }
                ssa::OP_AMD64_SHR_BCONST | ssa::OP_AMD64_SAR_BCONST | ssa::OP_AMD64_ROL_BCONST => {
                    max_shift = 7
                }
                _ => {
                    panic("unreachable")
                }
            }
            if v.aux_int < 0 or v.aux_int > max_shift {
                v.fatalf("shift amount out of range [0,%d]: %d", max_shift, v.aux_int)
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_SBB_QCARRYMASK | ssa::OP_AMD64_SBB_LCARRYMASK => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            p.to.type = obj::TYPE_REG
            p.to.reg = r
        }
        ssa::OP_AMD64_LEAQ1 | ssa::OP_AMD64_LEAQ2 | ssa::OP_AMD64_LEAQ4 | ssa::OP_AMD64_LEAQ8 | ssa::OP_AMD64_LEAL1 | ssa::OP_AMD64_LEAL2 | ssa::OP_AMD64_LEAL4 | ssa::OP_AMD64_LEAL8 | ssa::OP_AMD64_LEAW1 | ssa::OP_AMD64_LEAW2 | ssa::OP_AMD64_LEAW4 | ssa::OP_AMD64_LEAW8 => {
            let mutable p = s.prog(v.op.asm())
            mem_idx(&p.from, v)
            let o = v.reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = o
            if v.aux_int != 0 and v.aux == nil {
                when v.op is {
                    ssa::OP_AMD64_LEAQ1 | ssa::OP_AMD64_LEAQ2 | ssa::OP_AMD64_LEAQ4 | ssa::OP_AMD64_LEAQ8 => {
                        p = s.prog(x86::ALEAQ)
                    }
                    ssa::OP_AMD64_LEAL1 | ssa::OP_AMD64_LEAL2 | ssa::OP_AMD64_LEAL4 | ssa::OP_AMD64_LEAL8 => {
                        p = s.prog(x86::ALEAL)
                    }
                    ssa::OP_AMD64_LEAW1 | ssa::OP_AMD64_LEAW2 | ssa::OP_AMD64_LEAW4 | ssa::OP_AMD64_LEAW8 => {
                        p = s.prog(x86::ALEAW)
                    }
                }
                p.from.type = obj::TYPE_MEM
                p.from.reg = o
                p.to.type = obj::TYPE_REG
                p.to.reg = o
            }
            ssagen::add_aux(&p.from, v)
        }
        ssa::OP_AMD64_LEAQ | ssa::OP_AMD64_LEAL | ssa::OP_AMD64_LEAW => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_CMPQ | ssa::OP_AMD64_CMPL | ssa::OP_AMD64_CMPW | ssa::OP_AMD64_CMPB | ssa::OP_AMD64_TESTQ | ssa::OP_AMD64_TESTL | ssa::OP_AMD64_TESTW | ssa::OP_AMD64_TESTB | ssa::OP_AMD64_BTL | ssa::OP_AMD64_BTQ => {
            opregreg(s, v.op.asm(), v.args[1].reg(), v.args[0].reg())
        }
        ssa::OP_AMD64_UCOMISS | ssa::OP_AMD64_UCOMISD => {
            opregreg(s, v.op.asm(), v.args[0].reg(), v.args[1].reg())
        }
        ssa::OP_AMD64_CMP_QCONST | ssa::OP_AMD64_CMP_LCONST | ssa::OP_AMD64_CMP_WCONST | ssa::OP_AMD64_CMP_BCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_CONST
            p.to.offset = v.aux_int
        }
        ssa::OP_AMD64_BT_LCONST | ssa::OP_AMD64_BT_QCONST | ssa::OP_AMD64_TEST_QCONST | ssa::OP_AMD64_TEST_LCONST | ssa::OP_AMD64_TEST_WCONST | ssa::OP_AMD64_TEST_BCONST | ssa::OP_AMD64_BTS_QCONST | ssa::OP_AMD64_BTC_QCONST | ssa::OP_AMD64_BTR_QCONST => {
            let mutable op = v.op
            if op == ssa::OP_AMD64_BT_QCONST and v.aux_int < 32 {
                op = ssa::OP_AMD64_BT_LCONST
            }
            let mutable p = s.prog(op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[0].reg()
        }
        ssa::OP_AMD64_CMP_QLOAD | ssa::OP_AMD64_CMP_LLOAD | ssa::OP_AMD64_CMP_WLOAD | ssa::OP_AMD64_CMP_BLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[1].reg()
        }
        ssa::OP_AMD64_CMP_QCONSTLOAD | ssa::OP_AMD64_CMP_LCONSTLOAD | ssa::OP_AMD64_CMP_WCONSTLOAD | ssa::OP_AMD64_CMP_BCONSTLOAD => {
            let sc = v.aux_val_and_off()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux2(&p.from, v, sc.off64())
            p.to.type = obj::TYPE_CONST
            p.to.offset = sc.val64()
        }
        ssa::OP_AMD64_CMP_QLOADIDX8 | ssa::OP_AMD64_CMP_QLOADIDX1 | ssa::OP_AMD64_CMP_LLOADIDX4 | ssa::OP_AMD64_CMP_LLOADIDX1 | ssa::OP_AMD64_CMP_WLOADIDX2 | ssa::OP_AMD64_CMP_WLOADIDX1 | ssa::OP_AMD64_CMP_BLOADIDX1 => {
            let mutable p = s.prog(v.op.asm())
            mem_idx(&p.from, v)
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.args[2].reg()
        }
        ssa::OP_AMD64_CMP_QCONSTLOADIDX8 | ssa::OP_AMD64_CMP_QCONSTLOADIDX1 | ssa::OP_AMD64_CMP_LCONSTLOADIDX4 | ssa::OP_AMD64_CMP_LCONSTLOADIDX1 | ssa::OP_AMD64_CMP_WCONSTLOADIDX2 | ssa::OP_AMD64_CMP_WCONSTLOADIDX1 | ssa::OP_AMD64_CMP_BCONSTLOADIDX1 => {
            let sc = v.aux_val_and_off()
            let mutable p = s.prog(v.op.asm())
            mem_idx(&p.from, v)
            ssagen::add_aux2(&p.from, v, sc.off64())
            p.to.type = obj::TYPE_CONST
            p.to.offset = sc.val64()
        }
        ssa::OP_AMD64_MOV_LCONST | ssa::OP_AMD64_MOV_QCONST => {
            let x = v.reg()
            if v.aux_int == 0 and v.aux == nil {
                opregreg(s, x86::AXORL, x, x)
                break
            }
            let mutable asm = v.op.asm()
            if 0 <= v.aux_int and v.aux_int <= (1 << 32) - 1 {
                asm = x86::AMOVL
            }
            let mutable p = s.prog(asm)
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP_AMD64_MOVS_SCONST | ssa::OP_AMD64_MOVS_DCONST => {
            let x = v.reg()
            if not is_fp_reg(x) and v.aux_int == 0 and v.aux == nil {
                opregreg(s, x86::AXORL, x, x)
                break
            }
            let mutable p = s.prog(store_by_reg_width(x, v.type.size()))
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP_AMD64_MOV_QLOAD | ssa::OP_AMD64_MOV_LLOAD | ssa::OP_AMD64_MOV_WLOAD | ssa::OP_AMD64_MOV_BLOAD | ssa::OP_AMD64_MOV_OLOAD | ssa::OP_AMD64_MOVS_SLOAD | ssa::OP_AMD64_MOVS_DLOAD | ssa::OP_AMD64_MOVBQS_XLOAD | ssa::OP_AMD64_MOVWQS_XLOAD | ssa::OP_AMD64_MOVLQS_XLOAD | ssa::OP_AMD64_MOVBE_QLOAD | ssa::OP_AMD64_MOVBE_LLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_MOV_BLOADIDX1 | ssa::OP_AMD64_MOV_WLOADIDX1 | ssa::OP_AMD64_MOV_LLOADIDX1 | ssa::OP_AMD64_MOV_QLOADIDX1 | ssa::OP_AMD64_MOVS_SLOADIDX1 | ssa::OP_AMD64_MOVS_DLOADIDX1 | ssa::OP_AMD64_MOV_QLOADIDX8 | ssa::OP_AMD64_MOVS_DLOADIDX8 | ssa::OP_AMD64_MOV_LLOADIDX8 | ssa::OP_AMD64_MOV_LLOADIDX4 | ssa::OP_AMD64_MOVS_SLOADIDX4 | ssa::OP_AMD64_MOV_WLOADIDX2 | ssa::OP_AMD64_MOVBE_LLOADIDX1 | ssa::OP_AMD64_MOVBE_LLOADIDX4 | ssa::OP_AMD64_MOVBE_LLOADIDX8 | ssa::OP_AMD64_MOVBE_QLOADIDX1 | ssa::OP_AMD64_MOVBE_QLOADIDX8 => {
            let mutable p = s.prog(v.op.asm())
            mem_idx(&p.from, v)
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_MOV_QSTORE | ssa::OP_AMD64_MOVS_SSTORE | ssa::OP_AMD64_MOVS_DSTORE | ssa::OP_AMD64_MOV_LSTORE | ssa::OP_AMD64_MOV_WSTORE | ssa::OP_AMD64_MOV_BSTORE | ssa::OP_AMD64_MOV_OSTORE | ssa::OP_AMD64_ADD_QMODIFY | ssa::OP_AMD64_SUB_QMODIFY | ssa::OP_AMD64_AND_QMODIFY | ssa::OP_AMD64_OR_QMODIFY | ssa::OP_AMD64_XOR_QMODIFY | ssa::OP_AMD64_ADD_LMODIFY | ssa::OP_AMD64_SUB_LMODIFY | ssa::OP_AMD64_AND_LMODIFY | ssa::OP_AMD64_OR_LMODIFY | ssa::OP_AMD64_XOR_LMODIFY | ssa::OP_AMD64_MOVBE_QSTORE | ssa::OP_AMD64_MOVBE_LSTORE | ssa::OP_AMD64_MOVBE_WSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_MOV_BSTOREIDX1 | ssa::OP_AMD64_MOV_WSTOREIDX1 | ssa::OP_AMD64_MOV_LSTOREIDX1 | ssa::OP_AMD64_MOV_QSTOREIDX1 | ssa::OP_AMD64_MOVS_SSTOREIDX1 | ssa::OP_AMD64_MOVS_DSTOREIDX1 | ssa::OP_AMD64_MOV_QSTOREIDX8 | ssa::OP_AMD64_MOVS_DSTOREIDX8 | ssa::OP_AMD64_MOV_LSTOREIDX8 | ssa::OP_AMD64_MOVS_SSTOREIDX4 | ssa::OP_AMD64_MOV_LSTOREIDX4 | ssa::OP_AMD64_MOV_WSTOREIDX2 | ssa::OP_AMD64_ADD_LMODIFYIDX1 | ssa::OP_AMD64_ADD_LMODIFYIDX4 | ssa::OP_AMD64_ADD_LMODIFYIDX8 | ssa::OP_AMD64_ADD_QMODIFYIDX1 | ssa::OP_AMD64_ADD_QMODIFYIDX8 | ssa::OP_AMD64_SUB_LMODIFYIDX1 | ssa::OP_AMD64_SUB_LMODIFYIDX4 | ssa::OP_AMD64_SUB_LMODIFYIDX8 | ssa::OP_AMD64_SUB_QMODIFYIDX1 | ssa::OP_AMD64_SUB_QMODIFYIDX8 | ssa::OP_AMD64_AND_LMODIFYIDX1 | ssa::OP_AMD64_AND_LMODIFYIDX4 | ssa::OP_AMD64_AND_LMODIFYIDX8 | ssa::OP_AMD64_AND_QMODIFYIDX1 | ssa::OP_AMD64_AND_QMODIFYIDX8 | ssa::OP_AMD64_OR_LMODIFYIDX1 | ssa::OP_AMD64_OR_LMODIFYIDX4 | ssa::OP_AMD64_OR_LMODIFYIDX8 | ssa::OP_AMD64_OR_QMODIFYIDX1 | ssa::OP_AMD64_OR_QMODIFYIDX8 | ssa::OP_AMD64_XOR_LMODIFYIDX1 | ssa::OP_AMD64_XOR_LMODIFYIDX4 | ssa::OP_AMD64_XOR_LMODIFYIDX8 | ssa::OP_AMD64_XOR_QMODIFYIDX1 | ssa::OP_AMD64_XOR_QMODIFYIDX8 | ssa::OP_AMD64_MOVBE_WSTOREIDX1 | ssa::OP_AMD64_MOVBE_WSTOREIDX2 | ssa::OP_AMD64_MOVBE_LSTOREIDX1 | ssa::OP_AMD64_MOVBE_LSTOREIDX4 | ssa::OP_AMD64_MOVBE_LSTOREIDX8 | ssa::OP_AMD64_MOVBE_QSTOREIDX1 | ssa::OP_AMD64_MOVBE_QSTOREIDX8 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            mem_idx(&p.to, v)
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_ADD_QCONSTMODIFY | ssa::OP_AMD64_ADD_LCONSTMODIFY => {
            let sc = v.aux_val_and_off()
            let off = sc.off64()
            let val = sc.val()
            if val == 1 or val == -1 {
                let mutable asm: obj::As = 0
                if v.op == ssa::OP_AMD64_ADD_QCONSTMODIFY {
                    if val == 1 {
                        asm = x86::AINCQ
                    } else {
                        asm = x86::ADECQ
                    }
                } else {
                    if val == 1 {
                        asm = x86::AINCL
                    } else {
                        asm = x86::ADECL
                    }
                }
                let mutable p = s.prog(asm)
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
        ssa::OP_AMD64_AND_QCONSTMODIFY | ssa::OP_AMD64_AND_LCONSTMODIFY | ssa::OP_AMD64_OR_QCONSTMODIFY | ssa::OP_AMD64_OR_LCONSTMODIFY | ssa::OP_AMD64_XOR_QCONSTMODIFY | ssa::OP_AMD64_XOR_LCONSTMODIFY | ssa::OP_AMD64_BTS_QCONSTMODIFY | ssa::OP_AMD64_BTR_QCONSTMODIFY | ssa::OP_AMD64_BTC_QCONSTMODIFY => {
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
        ssa::OP_AMD64_MOV_QSTORECONST | ssa::OP_AMD64_MOV_LSTORECONST | ssa::OP_AMD64_MOV_WSTORECONST | ssa::OP_AMD64_MOV_BSTORECONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP_AMD64_MOV_OSTORECONST => {
            let sc = v.aux_val_and_off()
            if sc.val() != 0 {
                v.fatalf("MOVO for non zero constants not implemented: %s", v.long_string())
            }
            if s.abi != obj::ABI_INTERNAL {
                opregreg(s, x86::AXORPS, x86::REG_X15, x86::REG_X15)
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = x86::REG_X15
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP_AMD64_MOV_QSTORECONSTIDX1 | ssa::OP_AMD64_MOV_QSTORECONSTIDX8 | ssa::OP_AMD64_MOV_LSTORECONSTIDX1 | ssa::OP_AMD64_MOV_LSTORECONSTIDX4 | ssa::OP_AMD64_MOV_WSTORECONSTIDX1 | ssa::OP_AMD64_MOV_WSTORECONSTIDX2 | ssa::OP_AMD64_MOV_BSTORECONSTIDX1 | ssa::OP_AMD64_ADD_LCONSTMODIFYIDX1 | ssa::OP_AMD64_ADD_LCONSTMODIFYIDX4 | ssa::OP_AMD64_ADD_LCONSTMODIFYIDX8 | ssa::OP_AMD64_ADD_QCONSTMODIFYIDX1 | ssa::OP_AMD64_ADD_QCONSTMODIFYIDX8 | ssa::OP_AMD64_AND_LCONSTMODIFYIDX1 | ssa::OP_AMD64_AND_LCONSTMODIFYIDX4 | ssa::OP_AMD64_AND_LCONSTMODIFYIDX8 | ssa::OP_AMD64_AND_QCONSTMODIFYIDX1 | ssa::OP_AMD64_AND_QCONSTMODIFYIDX8 | ssa::OP_AMD64_OR_LCONSTMODIFYIDX1 | ssa::OP_AMD64_OR_LCONSTMODIFYIDX4 | ssa::OP_AMD64_OR_LCONSTMODIFYIDX8 | ssa::OP_AMD64_OR_QCONSTMODIFYIDX1 | ssa::OP_AMD64_OR_QCONSTMODIFYIDX8 | ssa::OP_AMD64_XOR_LCONSTMODIFYIDX1 | ssa::OP_AMD64_XOR_LCONSTMODIFYIDX4 | ssa::OP_AMD64_XOR_LCONSTMODIFYIDX8 | ssa::OP_AMD64_XOR_QCONSTMODIFYIDX1 | ssa::OP_AMD64_XOR_QCONSTMODIFYIDX8 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            let sc = v.aux_val_and_off()
            p.from.offset = sc.val64()
            when {
                p.as == x86::AADDQ and p.from.offset == 1 => {
                    p.as = x86::AINCQ
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDQ and p.from.offset == -1 => {
                    p.as = x86::ADECQ
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDL and p.from.offset == 1 => {
                    p.as = x86::AINCL
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDL and p.from.offset == -1 => {
                    p.as = x86::ADECL
                    p.from.type = obj::TYPE_NONE
                }
            }
            mem_idx(&p.to, v)
            ssagen::add_aux2(&p.to, v, sc.off64())
        }
        ssa::OP_AMD64_MOVLQSX | ssa::OP_AMD64_MOVWQSX | ssa::OP_AMD64_MOVBQSX | ssa::OP_AMD64_MOVLQZX | ssa::OP_AMD64_MOVWQZX | ssa::OP_AMD64_MOVBQZX | ssa::OP_AMD64_CVTTSS2_SL | ssa::OP_AMD64_CVTTSD2_SL | ssa::OP_AMD64_CVTTSS2_SQ | ssa::OP_AMD64_CVTTSD2_SQ | ssa::OP_AMD64_CVTSS2_SD | ssa::OP_AMD64_CVTSD2_SS | ssa::OP_AMD64_VPBROADCASTB | ssa::OP_AMD64_PMOVMSKB => {
            opregreg(s, v.op.asm(), v.reg(), v.args[0].reg())
        }
        ssa::OP_AMD64_CVTSL2_SD | ssa::OP_AMD64_CVTSQ2_SD | ssa::OP_AMD64_CVTSQ2_SS | ssa::OP_AMD64_CVTSL2_SS => {
            let r = v.reg()
            opregreg(s, x86::AXORPS, r, r)
            opregreg(s, v.op.asm(), r, v.args[0].reg())
        }
        ssa::OP_AMD64_MOV_QI2F | ssa::OP_AMD64_MOV_QF2I | ssa::OP_AMD64_MOV_LI2F | ssa::OP_AMD64_MOV_LF2I => {
            let mutable p: &obj::Prog = nil
            when v.op is {
                ssa::OP_AMD64_MOV_QI2F | ssa::OP_AMD64_MOV_QF2I => {
                    p = s.prog(x86::AMOVQ)
                }
                ssa::OP_AMD64_MOV_LI2F | ssa::OP_AMD64_MOV_LF2I => {
                    p = s.prog(x86::AMOVL)
                }
            }
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_ADD_QLOAD | ssa::OP_AMD64_ADD_LLOAD | ssa::OP_AMD64_SUB_QLOAD | ssa::OP_AMD64_SUB_LLOAD | ssa::OP_AMD64_AND_QLOAD | ssa::OP_AMD64_AND_LLOAD | ssa::OP_AMD64_OR_QLOAD | ssa::OP_AMD64_OR_LLOAD | ssa::OP_AMD64_XOR_QLOAD | ssa::OP_AMD64_XOR_LLOAD | ssa::OP_AMD64_ADDS_DLOAD | ssa::OP_AMD64_ADDS_SLOAD | ssa::OP_AMD64_SUBS_DLOAD | ssa::OP_AMD64_SUBS_SLOAD | ssa::OP_AMD64_MULS_DLOAD | ssa::OP_AMD64_MULS_SLOAD | ssa::OP_AMD64_DIVS_DLOAD | ssa::OP_AMD64_DIVS_SLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[1].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_ADD_LLOADIDX1 | ssa::OP_AMD64_ADD_LLOADIDX4 | ssa::OP_AMD64_ADD_LLOADIDX8 | ssa::OP_AMD64_ADD_QLOADIDX1 | ssa::OP_AMD64_ADD_QLOADIDX8 | ssa::OP_AMD64_SUB_LLOADIDX1 | ssa::OP_AMD64_SUB_LLOADIDX4 | ssa::OP_AMD64_SUB_LLOADIDX8 | ssa::OP_AMD64_SUB_QLOADIDX1 | ssa::OP_AMD64_SUB_QLOADIDX8 | ssa::OP_AMD64_AND_LLOADIDX1 | ssa::OP_AMD64_AND_LLOADIDX4 | ssa::OP_AMD64_AND_LLOADIDX8 | ssa::OP_AMD64_AND_QLOADIDX1 | ssa::OP_AMD64_AND_QLOADIDX8 | ssa::OP_AMD64_OR_LLOADIDX1 | ssa::OP_AMD64_OR_LLOADIDX4 | ssa::OP_AMD64_OR_LLOADIDX8 | ssa::OP_AMD64_OR_QLOADIDX1 | ssa::OP_AMD64_OR_QLOADIDX8 | ssa::OP_AMD64_XOR_LLOADIDX1 | ssa::OP_AMD64_XOR_LLOADIDX4 | ssa::OP_AMD64_XOR_LLOADIDX8 | ssa::OP_AMD64_XOR_QLOADIDX1 | ssa::OP_AMD64_XOR_QLOADIDX8 | ssa::OP_AMD64_ADDS_SLOADIDX1 | ssa::OP_AMD64_ADDS_SLOADIDX4 | ssa::OP_AMD64_ADDS_DLOADIDX1 | ssa::OP_AMD64_ADDS_DLOADIDX8 | ssa::OP_AMD64_SUBS_SLOADIDX1 | ssa::OP_AMD64_SUBS_SLOADIDX4 | ssa::OP_AMD64_SUBS_DLOADIDX1 | ssa::OP_AMD64_SUBS_DLOADIDX8 | ssa::OP_AMD64_MULS_SLOADIDX1 | ssa::OP_AMD64_MULS_SLOADIDX4 | ssa::OP_AMD64_MULS_DLOADIDX1 | ssa::OP_AMD64_MULS_DLOADIDX8 | ssa::OP_AMD64_DIVS_SLOADIDX1 | ssa::OP_AMD64_DIVS_SLOADIDX4 | ssa::OP_AMD64_DIVS_DLOADIDX1 | ssa::OP_AMD64_DIVS_DLOADIDX8 => {
            let mutable p = s.prog(v.op.asm())
            let mutable r = v.args[1].reg()
            let mutable i = v.args[2].reg()
            p.from.type = obj::TYPE_MEM
            p.from.scale = v.op.scale()
            if p.from.scale == 1 and i == x86::REG_SP {
                (r, i) = (i, r)
            }
            p.from.reg = r
            p.from.index = i
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_LOWERED_ZERO => {
            if s.abi != obj::ABI_INTERNAL {
                opregreg(s, x86::AXORPS, x86::REG_X15, x86::REG_X15)
            }
            let ptr_reg = v.args[0].reg()
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Zero too small %d", n)
            }
            let zero16_1 = function(off: int64) {
                zero16(s, ptr_reg, off)
            }
            let mutable off: int64 = 0
            while n >= 16 {
                zero16_1(off)
                off += 16
                n -= 16
            }
            if n != 0 {
                zero16_1(off + n - 16)
            }
        }
        ssa::OP_AMD64_LOWERED_ZERO_LOOP => {
            if s.abi != obj::ABI_INTERNAL {
                opregreg(s, x86::AXORPS, x86::REG_X15, x86::REG_X15)
            }
            let ptr_reg = v.args[0].reg()
            let count_reg = v.reg_tmp()
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("ZeroLoop size too small %d", n)
            }
            let zero16_1 = function(off: int64) {
                zero16(s, ptr_reg, off)
            }
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = n / loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            let cnt_init = p
            {
                let mutable i: int64 = 0
                while i < loop_size / 16 {
                    zero16_1(i * 16)
                    i += 1
                }
            }
            p = s.prog(x86::AADDQ)
            p.from.type = obj::TYPE_CONST
            p.from.offset = loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = ptr_reg
            p = s.prog(x86::ADECL)
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            p = s.prog(x86::AJNE)
            p.to.type = obj::TYPE_BRANCH
            p.to.set_target(cnt_init.link)
            n %= loop_size
            let mutable off: int64 = 0
            while n >= 16 {
                zero16_1(off)
                off += 16
                n -= 16
            }
            if n != 0 {
                zero16_1(off + n - 16)
            }
        }
        ssa::OP_AMD64_LOWERED_MOVE => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let tmp_reg = x86::REG_X14 as int16
            let mutable n = v.aux_int
            if n < 16 {
                v.fatalf("Move too small %d", n)
            }
            let move16_1 = function(off: int64) {
                move16(s, src_reg, dst_reg, tmp_reg, off)
            }
            let mutable off: int64 = 0
            while n >= 16 {
                move16_1(off)
                off += 16
                n -= 16
            }
            if n != 0 {
                move16_1(off + n - 16)
            }
        }
        ssa::OP_AMD64_LOWERED_MOVE_LOOP => {
            let dst_reg = v.args[0].reg()
            let src_reg = v.args[1].reg()
            if dst_reg == src_reg {
                break
            }
            let count_reg = v.reg_tmp()
            let tmp_reg = x86::REG_X14 as int16
            let mutable n = v.aux_int
            let loop_size = 64 as int64
            if n < 3 * loop_size {
                v.fatalf("ZeroLoop size too small %d", n)
            }
            let move16_1 = function(off: int64) {
                move16(s, src_reg, dst_reg, tmp_reg, off)
            }
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = n / loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            let cnt_init = p
            {
                let mutable i: int64 = 0
                while i < loop_size / 16 {
                    move16_1(i * 16)
                    i += 1
                }
            }
            p = s.prog(x86::AADDQ)
            p.from.type = obj::TYPE_CONST
            p.from.offset = loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = src_reg
            p = s.prog(x86::AADDQ)
            p.from.type = obj::TYPE_CONST
            p.from.offset = loop_size
            p.to.type = obj::TYPE_REG
            p.to.reg = dst_reg
            p = s.prog(x86::ADECL)
            p.to.type = obj::TYPE_REG
            p.to.reg = count_reg
            p = s.prog(x86::AJNE)
            p.to.type = obj::TYPE_BRANCH
            p.to.set_target(cnt_init.link)
            n %= loop_size
            let mutable off: int64 = 0
            while n >= 16 {
                move16_1(off)
                off += 16
                n -= 16
            }
            if n != 0 {
                move16_1(off + n - 16)
            }
        }
        ssa::OP_COPY => {
            if v.type.is_memory() {
                return
            }
            let mutable arg = v.args[0]
            let mutable x = arg.reg()
            let mutable y = v.reg()
            if v.type.is_simd() {
                x = simd_or_mask_reg(arg)
                y = simd_or_mask_reg(v)
            }
            if x != y {
                let mutable width = v.type.size()
                if width == 8 and is_gp_reg(y) and ssa::zero_upper32_bits(arg, 3) {
                    width = 4
                }
                opregreg(s, move_by_regs_width(y, x, width), y, x)
            }
        }
        ssa::OP_LOAD_REG => {
            if v.type.is_flags() {
                v.fatalf("load flags not implemented: %v", v.long_string())
                return
            }
            let mutable r = v.reg()
            let mutable p = s.prog(load_by_reg_width(r, v.type.size()))
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            if v.type.is_simd() {
                r = simd_or_mask_reg(v)
            }
            p.to.reg = r
        }
        ssa::OP_STORE_REG => {
            if v.type.is_flags() {
                v.fatalf("store flags not implemented: %v", v.long_string())
                return
            }
            let mutable r = v.args[0].reg()
            if v.type.is_simd() {
                r = simd_or_mask_reg(v.args[0])
            }
            let mutable p = s.prog(store_by_reg_width(r, v.type.size()))
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_AMD64_LOWERED_HAS_CPU_FEATURE => {
            let mutable p = s.prog(x86::AMOVBLZX)
            p.from.type = obj::TYPE_MEM
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_ARG_INT_REG | ssa::OP_ARG_FLOAT_REG => {
            for ap in v.block.func.reg_args {
                let addr = ssagen::spill_slot_addr(ap, x86::REG_SP, v.block.func.config.ptr_size)
                let mutable reg = ap.reg
                let mutable t = ap.type
                let sz = t.size()
                if t.is_simd() {
                    reg = simd_reg_by_size(reg, sz)
                }
                s.func_info().add_spill(obj::RegSpill { reg: reg, addr: addr, unspill: load_by_reg_width(reg, sz), spill: store_by_reg_width(reg, sz) })
            }
            v.block.func.reg_args = nil
            ssagen::check_arg_reg(v)
        }
        ssa::OP_AMD64_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_AMD64_LOWERED_GET_G => {
            if s.abi == obj::ABI_INTERNAL {
                v.fatalf("LoweredGetG should not appear in ABIInternal")
            }
            let r = v.reg()
            getg_from_tls(s, r)
        }
        ssa::OP_AMD64_CAL_LSTATIC | ssa::OP_AMD64_CAL_LTAIL | ssa::OP_AMD64_CAL_LTAILINTER => {
            if s.abi == obj::ABI0 and (assert_as<&ssa::AuxCall>(v.aux)).fn.attribute.abi() == obj::ABI_INTERNAL {
                zero_x15(s)
                getg_from_tls(s, x86::REG_R14)
            }
            if v.op == ssa::OP_AMD64_CAL_LTAIL or v.op == ssa::OP_AMD64_CAL_LTAILINTER {
                s.tail_call(v)
                break
            }
            s.call(v)
            if s.abi == obj::ABI_INTERNAL and (assert_as<&ssa::AuxCall>(v.aux)).fn.attribute.abi() == obj::ABI0 {
                zero_x15(s)
                getg_from_tls(s, x86::REG_R14)
            }
        }
        ssa::OP_AMD64_CAL_LCLOSURE | ssa::OP_AMD64_CAL_LINTER => {
            s.call(v)
        }
        ssa::OP_AMD64_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(x86::AMOVQ)
            p.from.type = obj::TYPE_MEM
            p.from.offset = -8
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_LOWERED_GET_CALLER_SP => {
            let mutable mov = x86::AMOVQ
            if types::ptr_size == 4 {
                mov = x86::AMOVL
            }
            let mutable p = s.prog(mov)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_RR | ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_RC | ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_CR | ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_CC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            when v.op is {
                ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - x86::REG_AX) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - x86::REG_AX) as integer
                }
                ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_RC => {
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
                        let mutable p = s.prog(x86::AMOVQ)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (y_val as int16)
                    }
                }
                ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - x86::REG_AX) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(x86::AMOVQ)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (x_val as int16)
                    }
                }
                ssa::OP_AMD64_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else {
                        x_is_reg = true
                        let mutable p = s.prog(x86::AMOVQ)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = x86::REG_AX + (x_val as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 1
                        let mutable p = s.prog(x86::AMOVQ)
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
            p.to.sym = ir::syms.panic_bounds
        }
        ssa::OP_AMD64_NEGQ | ssa::OP_AMD64_NEGL | ssa::OP_AMD64_BSWAPQ | ssa::OP_AMD64_BSWAPL | ssa::OP_AMD64_NOTQ | ssa::OP_AMD64_NOTL => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_NEG_LFLAGS => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_ADD_QCONSTFLAGS | ssa::OP_AMD64_ADD_LCONSTFLAGS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            when {
                p.as == x86::AADDQ and p.from.offset == 1 => {
                    p.as = x86::AINCQ
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDQ and p.from.offset == -1 => {
                    p.as = x86::ADECQ
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDL and p.from.offset == 1 => {
                    p.as = x86::AINCL
                    p.from.type = obj::TYPE_NONE
                }
                p.as == x86::AADDL and p.from.offset == -1 => {
                    p.as = x86::ADECL
                    p.from.type = obj::TYPE_NONE
                }
            }
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_BSFQ | ssa::OP_AMD64_BSRQ | ssa::OP_AMD64_BSFL | ssa::OP_AMD64_BSRL | ssa::OP_AMD64_SQRTSD | ssa::OP_AMD64_SQRTSS => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            when v.op is {
                ssa::OP_AMD64_BSFQ | ssa::OP_AMD64_BSRQ => {
                    p.to.reg = v.reg0()
                }
                ssa::OP_AMD64_BSFL | ssa::OP_AMD64_BSRL | ssa::OP_AMD64_SQRTSD | ssa::OP_AMD64_SQRTSS => {
                    p.to.reg = v.reg()
                }
            }
        }
        ssa::OP_AMD64_LOWERED_ROUND32_F | ssa::OP_AMD64_LOWERED_ROUND64_F => {
        }
        ssa::OP_AMD64_ROUNDSD | ssa::OP_AMD64_ROUNDSS => {
            let mutable p = s.prog(v.op.asm())
            let val = v.aux_int
            if val < 0 or val > 3 {
                v.fatalf("Invalid rounding mode")
            }
            p.from.offset = val
            p.from.type = obj::TYPE_CONST
            p.add_rest_source_reg(v.args[0].reg())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_POPCNTQ | ssa::OP_AMD64_POPCNTL | ssa::OP_AMD64_TZCNTQ | ssa::OP_AMD64_TZCNTL | ssa::OP_AMD64_LZCNTQ | ssa::OP_AMD64_LZCNTL => {
            if v.args[0].reg() != v.reg() {
                opregreg(s, x86::AXORL, v.reg(), v.reg())
            }
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_SETEQ | ssa::OP_AMD64_SETNE | ssa::OP_AMD64_SETL | ssa::OP_AMD64_SETLE | ssa::OP_AMD64_SETG | ssa::OP_AMD64_SETGE | ssa::OP_AMD64_SETGF | ssa::OP_AMD64_SETGEF | ssa::OP_AMD64_SETB | ssa::OP_AMD64_SETBE | ssa::OP_AMD64_SETORD | ssa::OP_AMD64_SETNAN | ssa::OP_AMD64_SETA | ssa::OP_AMD64_SETAE | ssa::OP_AMD64_SETO => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_SETE_QSTORE | ssa::OP_AMD64_SETN_ESTORE | ssa::OP_AMD64_SET_LSTORE | ssa::OP_AMD64_SETL_ESTORE | ssa::OP_AMD64_SET_GSTORE | ssa::OP_AMD64_SETG_ESTORE | ssa::OP_AMD64_SET_BSTORE | ssa::OP_AMD64_SETB_ESTORE | ssa::OP_AMD64_SET_ASTORE | ssa::OP_AMD64_SETA_ESTORE => {
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_SETE_QSTOREIDX1 | ssa::OP_AMD64_SETN_ESTOREIDX1 | ssa::OP_AMD64_SET_LSTOREIDX1 | ssa::OP_AMD64_SETL_ESTOREIDX1 | ssa::OP_AMD64_SET_GSTOREIDX1 | ssa::OP_AMD64_SETG_ESTOREIDX1 | ssa::OP_AMD64_SET_BSTOREIDX1 | ssa::OP_AMD64_SETB_ESTOREIDX1 | ssa::OP_AMD64_SET_ASTOREIDX1 | ssa::OP_AMD64_SETA_ESTOREIDX1 => {
            let mutable p = s.prog(v.op.asm())
            mem_idx(&p.to, v)
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_SETNEF => {
            let t = v.reg_tmp()
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable q = s.prog(x86::ASETPS)
            q.to.type = obj::TYPE_REG
            q.to.reg = t
            opregreg(s, x86::AORL, v.reg(), t)
        }
        ssa::OP_AMD64_SETEQF => {
            let t = v.reg_tmp()
            let mutable p = s.prog(v.op.asm())
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable q = s.prog(x86::ASETPC)
            q.to.type = obj::TYPE_REG
            q.to.reg = t
            opregreg(s, x86::AANDL, v.reg(), t)
        }
        ssa::OP_AMD64_INVERT_FLAGS => {
            v.fatalf("InvertFlags should never make it to codegen %v", v.long_string())
        }
        ssa::OP_AMD64_FLAG_EQ | ssa::OP_AMD64_FLAG_LT_ULT | ssa::OP_AMD64_FLAG_LT_UGT | ssa::OP_AMD64_FLAG_GT_ULT | ssa::OP_AMD64_FLAG_GT_UGT => {
            v.fatalf("Flag* ops should never make it to codegen %v", v.long_string())
        }
        ssa::OP_AMD64_ADD_TUPLE_FIRST32 | ssa::OP_AMD64_ADD_TUPLE_FIRST64 => {
            v.fatalf("AddTupleFirst* should never make it to codegen %v", v.long_string())
        }
        ssa::OP_AMD64_REPSTOSQ => {
            s.prog(x86::AREP)
            s.prog(x86::ASTOSQ)
        }
        ssa::OP_AMD64_REPMOVSQ => {
            s.prog(x86::AREP)
            s.prog(x86::AMOVSQ)
        }
        ssa::OP_AMD64_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(x86::ATESTB)
            p.from.type = obj::TYPE_REG
            p.from.reg = x86::REG_AX
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_AMD64_MOV_BATOMICLOAD | ssa::OP_AMD64_MOV_LATOMICLOAD | ssa::OP_AMD64_MOV_QATOMICLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_XCHGB | ssa::OP_AMD64_XCHGL | ssa::OP_AMD64_XCHGQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.reg0()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[1].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_XADD_LLOCK | ssa::OP_AMD64_XADD_QLOCK => {
            s.prog(x86::ALOCK)
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.reg0()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[1].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_CMPXCHG_LLOCK | ssa::OP_AMD64_CMPXCHG_QLOCK => {
            if v.args[1].reg() != x86::REG_AX {
                v.fatalf("input[1] not in AX %s", v.long_string())
            }
            s.prog(x86::ALOCK)
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
            p = s.prog(x86::ASETEQ)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
        }
        ssa::OP_AMD64_AND_BLOCK | ssa::OP_AMD64_AND_LLOCK | ssa::OP_AMD64_AND_QLOCK | ssa::OP_AMD64_OR_BLOCK | ssa::OP_AMD64_OR_LLOCK | ssa::OP_AMD64_OR_QLOCK => {
            s.prog(x86::ALOCK)
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_LOWERED_ATOMIC_AND64 | ssa::OP_AMD64_LOWERED_ATOMIC_OR64 | ssa::OP_AMD64_LOWERED_ATOMIC_AND32 | ssa::OP_AMD64_LOWERED_ATOMIC_OR32 => {
            let mutable mov = x86::AMOVQ
            let mutable op = x86::AANDQ
            let mutable cmpxchg = x86::ACMPXCHGQ
            when v.op is {
                ssa::OP_AMD64_LOWERED_ATOMIC_OR64 => {
                    op = x86::AORQ
                }
                ssa::OP_AMD64_LOWERED_ATOMIC_AND32 => {
                    mov = x86::AMOVL
                    op = x86::AANDL
                    cmpxchg = x86::ACMPXCHGL
                }
                ssa::OP_AMD64_LOWERED_ATOMIC_OR32 => {
                    mov = x86::AMOVL
                    op = x86::AORL
                    cmpxchg = x86::ACMPXCHGL
                }
            }
            let addr = v.args[0].reg()
            let mask = v.args[1].reg()
            let tmp = v.reg_tmp()
            let mutable p1 = s.prog(mov)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = mask
            p1.to.type = obj::TYPE_REG
            p1.to.reg = tmp
            let mutable p2 = s.prog(mov)
            p2.from.type = obj::TYPE_MEM
            p2.from.reg = addr
            ssagen::add_aux(&p2.from, v)
            p2.to.type = obj::TYPE_REG
            p2.to.reg = x86::REG_AX
            let mutable p3 = s.prog(op)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = x86::REG_AX
            p3.to.type = obj::TYPE_REG
            p3.to.reg = tmp
            s.prog(x86::ALOCK)
            let mutable p5 = s.prog(cmpxchg)
            p5.from.type = obj::TYPE_REG
            p5.from.reg = tmp
            p5.to.type = obj::TYPE_MEM
            p5.to.reg = addr
            ssagen::add_aux(&p5.to, v)
            let mutable p6 = s.prog(x86::AJNE)
            p6.to.type = obj::TYPE_BRANCH
            p6.to.set_target(p1)
        }
        ssa::OP_AMD64_PREFETCH_T0 | ssa::OP_AMD64_PREFETCH_NTA => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
        }
        ssa::OP_CLOBBER => {
            let mutable p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0xdeaddead
            p.to.type = obj::TYPE_MEM
            p.to.reg = x86::REG_SP
            ssagen::add_aux(&p.to, v)
            p = s.prog(x86::AMOVL)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 0xdeaddead
            p.to.type = obj::TYPE_MEM
            p.to.reg = x86::REG_SP
            ssagen::add_aux(&p.to, v)
            p.to.offset += 4
        }
        ssa::OP_CLOBBER_REG => {
            let x = 0xdeaddeaddeaddead as uint64
            let mutable p = s.prog(x86::AMOVQ)
            p.from.type = obj::TYPE_CONST
            p.from.offset = x as int64
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_VZEROUPPER | ssa::OP_AMD64_VZEROALL => {
            s.prog(v.op.asm())
        }
        ssa::OP_AMD64_ZERO128 => {
        }
        ssa::OP_AMD64_ZERO256 | ssa::OP_AMD64_ZERO512 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_reg(v)
            p.add_rest_source_reg(simd_reg(v))
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
        }
        ssa::OP_AMD64_VMOVS_SF2V | ssa::OP_AMD64_VMOVS_DF2V => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.add_rest_source_reg(x86::REG_X15)
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
        }
        ssa::OP_AMD64_VMOV_QLOAD | ssa::OP_AMD64_VMOV_DLOAD | ssa::OP_AMD64_VMOVS_SLOAD | ssa::OP_AMD64_VMOVS_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
        }
        ssa::OP_AMD64_VMOVS_SCONST | ssa::OP_AMD64_VMOVS_DCONST => {
            let x = simd_reg(v)
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = x
        }
        ssa::OP_AMD64_VMOVD | ssa::OP_AMD64_VMOVQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
        }
        ssa::OP_AMD64_VMOVDQ_ULOAD128 | ssa::OP_AMD64_VMOVDQ_ULOAD256 | ssa::OP_AMD64_VMOVDQ_ULOAD512 | ssa::OP_AMD64_KMOV_BLOAD | ssa::OP_AMD64_KMOV_WLOAD | ssa::OP_AMD64_KMOV_DLOAD | ssa::OP_AMD64_KMOV_QLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_or_mask_reg(v)
        }
        ssa::OP_AMD64_VMOVDQ_USTORE128 | ssa::OP_AMD64_VMOVDQ_USTORE256 | ssa::OP_AMD64_VMOVDQ_USTORE512 | ssa::OP_AMD64_KMOV_BSTORE | ssa::OP_AMD64_KMOV_WSTORE | ssa::OP_AMD64_KMOV_DSTORE | ssa::OP_AMD64_KMOV_QSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_or_mask_reg(v.args[1])
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_AMD64_VPMASK32LOAD128 | ssa::OP_AMD64_VPMASK64LOAD128 | ssa::OP_AMD64_VPMASK32LOAD256 | ssa::OP_AMD64_VPMASK64LOAD256 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
            p.add_rest_source_reg(simd_reg(v.args[1]))
        }
        ssa::OP_AMD64_VPMASK32STORE128 | ssa::OP_AMD64_VPMASK64STORE128 | ssa::OP_AMD64_VPMASK32STORE256 | ssa::OP_AMD64_VPMASK64STORE256 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_reg(v.args[2])
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
            p.add_rest_source_reg(simd_reg(v.args[1]))
        }
        ssa::OP_AMD64_VPMASK64LOAD512 | ssa::OP_AMD64_VPMASK32LOAD512 | ssa::OP_AMD64_VPMASK16LOAD512 | ssa::OP_AMD64_VPMASK8LOAD512 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
            p.add_rest_source_reg(v.args[1].reg())
            x86::parse_suffix(p, "Z")
        }
        ssa::OP_AMD64_KANDB | ssa::OP_AMD64_KANDW | ssa::OP_AMD64_KANDD | ssa::OP_AMD64_KANDQ | ssa::OP_AMD64_KORB | ssa::OP_AMD64_KORW | ssa::OP_AMD64_KORD | ssa::OP_AMD64_KORQ | ssa::OP_AMD64_KXORB | ssa::OP_AMD64_KXORW | ssa::OP_AMD64_KXORD | ssa::OP_AMD64_KXORQ | ssa::OP_AMD64_KXNORB | ssa::OP_AMD64_KXNORW | ssa::OP_AMD64_KXNORD | ssa::OP_AMD64_KXNORQ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            p.add_rest_source_reg(v.args[1].reg())
        }
        ssa::OP_AMD64_VPMASK64STORE512 | ssa::OP_AMD64_VPMASK32STORE512 | ssa::OP_AMD64_VPMASK16STORE512 | ssa::OP_AMD64_VPMASK8STORE512 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_reg(v.args[2])
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
            p.add_rest_source_reg(v.args[1].reg())
        }
        ssa::OP_AMD64_VPMOVM_TO_VEC8X16 | ssa::OP_AMD64_VPMOVM_TO_VEC8X32 | ssa::OP_AMD64_VPMOVM_TO_VEC8X64 | ssa::OP_AMD64_VPMOVM_TO_VEC16X8 | ssa::OP_AMD64_VPMOVM_TO_VEC16X16 | ssa::OP_AMD64_VPMOVM_TO_VEC16X32 | ssa::OP_AMD64_VPMOVM_TO_VEC32X4 | ssa::OP_AMD64_VPMOVM_TO_VEC32X8 | ssa::OP_AMD64_VPMOVM_TO_VEC32X16 | ssa::OP_AMD64_VPMOVM_TO_VEC64X2 | ssa::OP_AMD64_VPMOVM_TO_VEC64X4 | ssa::OP_AMD64_VPMOVM_TO_VEC64X8 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v)
        }
        ssa::OP_AMD64_VPMOV_VEC8X16_TO_M | ssa::OP_AMD64_VPMOV_VEC8X32_TO_M | ssa::OP_AMD64_VPMOV_VEC8X64_TO_M | ssa::OP_AMD64_VPMOV_VEC16X8_TO_M | ssa::OP_AMD64_VPMOV_VEC16X16_TO_M | ssa::OP_AMD64_VPMOV_VEC16X32_TO_M | ssa::OP_AMD64_VPMOV_VEC32X4_TO_M | ssa::OP_AMD64_VPMOV_VEC32X8_TO_M | ssa::OP_AMD64_VPMOV_VEC32X16_TO_M | ssa::OP_AMD64_VPMOV_VEC64X2_TO_M | ssa::OP_AMD64_VPMOV_VEC64X4_TO_M | ssa::OP_AMD64_VPMOV_VEC64X8_TO_M | ssa::OP_AMD64_VPMOVMSKB128 | ssa::OP_AMD64_VPMOVMSKB256 | ssa::OP_AMD64_VMOVMSKPS128 | ssa::OP_AMD64_VMOVMSKPS256 | ssa::OP_AMD64_VMOVMSKPD128 | ssa::OP_AMD64_VMOVMSKPD256 => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_reg(v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_KMOV_QK | ssa::OP_AMD64_KMOV_DK | ssa::OP_AMD64_KMOV_WK | ssa::OP_AMD64_KMOV_BK | ssa::OP_AMD64_KMOV_QI | ssa::OP_AMD64_KMOV_DI | ssa::OP_AMD64_KMOV_WI | ssa::OP_AMD64_KMOV_BI => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_AMD64_VPTEST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = simd_reg(v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = simd_reg(v.args[1])
        }
        _ => {
            if not ssa_gen_simd_value(s, v) {
                v.fatalf("genValue not implemented: %s", v.long_string())
            }
        }
    }
}

// zero_x15 zeroes the X15 register.
function zero_x15(s: &ssagen::State) {
    opregreg(s, x86::AXORPS, x86::REG_X15, x86::REG_X15)
}

// Example instruction: VRSQRTPS X1, X1
function simd_v11(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[0])
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPSUBD X1, X2, X3
function simd_v21(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// This function is to accustomize the shifts.
// The 2nd arg is an XMM, and this function merely checks that.
// Example instruction: VPSLLQ Z1, X1, Z2
function simd_vfpv(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = v.args[1].reg()
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPCMPEQW Z26, Z30, K4
function simd_v2k(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VPMINUQ X21, X3, K3, X31
function simd_v2kv(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPABSB X1, X2, K3 (masking merging)
function simd_v2kv_result_in_arg0(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// This function is to accustomize the shifts.
// The 2nd arg is an XMM, and this function merely checks that.
// Example instruction: VPSLLQ Z1, X1, K1, Z2
function simd_vfpkv(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = v.args[1].reg()
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPCMPEQW Z26, Z30, K1, K4
function simd_v2kk(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VPOPCNTB X14, K4, X16
function simd_vkv(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[0])
    p.add_rest_source_reg(mask_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VROUNDPD $7, X2, X2
function simd_v11_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VREDUCEPD $126, X1, K3, X31
function simd_vkv_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VCMPPS $7, X2, X9, X2
function simd_v21_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPINSRB $3, DX, X0, X0
function simd_vgpv_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(v.args[1].reg())
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

function simd_vgpv_imm(s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    return simd_vgpv_imm8(s, v)
}

// Example instruction: VPCMPD $1, Z1, Z2, K1
function simd_v2k_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VPCMPD $1, Z1, Z2, K2, K1
function simd_v2kk_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

function simd_v2kv_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VFMADD213PD Z2, Z1, Z0
function simd_v31_result_in_arg0(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[2])
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

function simd_v31_result_in_arg0_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[2]))
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// v31loadResultInArg0Imm8
// Example instruction:
// for (VPTERNLOGD128load {sym} [makeValAndOff(int32(int8(c)),off)]  x y ptr mem)
function simd_v31load_result_in_arg0_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[2].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(simd_reg(v.args[1]))
    return p
}

// Example instruction: VFMADD213PD Z2, Z1, K1, Z0
function simd_v3kv_result_in_arg0(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[2])
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(mask_reg(v.args[3]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

function simd_vgp_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = v.reg()
    return p
}

function simd_vgp_imm(s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    return simd_vgp_imm8(s, v)
}

// Currently unused
function simd_v31(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[2])
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Currently unused
function simd_v3kv(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[2])
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[3]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VRCP14PS (DI), K6, X22
function simd_vkvload(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[0].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(mask_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPSLLVD (DX), X7, X18
function simd_v21load(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[1].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPDPWSSD (SI), X24, X18
function simd_v31load_result_in_arg0(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[2].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPDPWSSD (SI), X24, K1, X18
function simd_v3kvload_result_in_arg0(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[2].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.add_rest_source_reg(mask_reg(v.args[3]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPSLLVD (SI), X1, K1, X2
function simd_v2kvload(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[1].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPCMPEQD (SI), X1, K1
function simd_v2kload(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[1].reg()
    ssagen::add_aux(&p.from, v)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VCVTTPS2DQ (BX), X2
function simd_v11load(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_MEM
    p.from.reg = v.args[0].reg()
    ssagen::add_aux(&p.from, v)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPSHUFD $7, (BX), X11
function simd_v11load_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[0].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPRORD $81, -15(R14), K7, Y1
function simd_vkvload_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[0].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(mask_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VPSHLDD $82, 7(SI), Y21, Y3
function simd_v21load_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: VCMPPS $81, -7(DI), Y16, K3
function simd_v2kload_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VCMPPS $81, -7(DI), Y16, K1, K3
function simd_v2kkload_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = mask_reg(v)
    return p
}

// Example instruction: VGF2P8AFFINEINVQB $64, -17(BP), X31, K3, X26
function simd_v2kvload_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let sc = v.aux_val_and_off()
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_CONST
    p.from.offset = sc.val64()
    let mutable m = obj::Addr { type: obj::TYPE_MEM, reg: v.args[1].reg() }
    ssagen::add_aux2(&m, v, sc.off64())
    p.add_rest_source(m)
    p.add_rest_source_reg(simd_reg(v.args[0]))
    p.add_rest_source_reg(mask_reg(v.args[2]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: SHA1NEXTE X2, X2
function simd_v21_result_in_arg0(mutable s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.type = obj::TYPE_REG
    p.from.reg = simd_reg(v.args[1])
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: SHA1RNDS4 $1, X2, X2
function simd_v21_result_in_arg0_imm8(mutable s: &ssagen::State, mutable v: &ssa::Value) -> &obj::Prog {
    let mutable p = s.prog(v.op.asm())
    p.from.offset = v.aux_u_int8() as int64
    p.from.type = obj::TYPE_CONST
    p.add_rest_source_reg(simd_reg(v.args[1]))
    p.to.type = obj::TYPE_REG
    p.to.reg = simd_reg(v)
    return p
}

// Example instruction: SHA256RNDS2 X0, X11, X2
function simd_v31x0_at_in2_result_in_arg0(s: &ssagen::State, v: &ssa::Value) -> &obj::Prog {
    return simd_v31_result_in_arg0(s, v)
}

let block_jump = ([struct { asm: obj::As, invasm: obj::As }; 33]) { struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJEQ, invasm: x86::AJNE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJNE, invasm: x86::AJEQ }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLT, invasm: x86::AJGE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLE, invasm: x86::AJGT }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJGT, invasm: x86::AJLE }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJGE, invasm: x86::AJLT }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJOS, invasm: x86::AJOC }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJOC, invasm: x86::AJOS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJCS, invasm: x86::AJCC }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJLS, invasm: x86::AJHI }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJHI, invasm: x86::AJLS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJCC, invasm: x86::AJCS }, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } {}, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJPC, invasm: x86::AJPS }, struct { asm: obj::As, invasm: obj::As } { asm: x86::AJPS, invasm: x86::AJPC } }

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
        ssa::BLOCK_AMD64_EQF => {
            s.comb_jump(b, next, &eqf_jumps)
        }
        ssa::BLOCK_AMD64_NEF => {
            s.comb_jump(b, next, &nef_jumps)
        }
        ssa::BLOCK_AMD64_EQ | ssa::BLOCK_AMD64_NE | ssa::BLOCK_AMD64_LT | ssa::BLOCK_AMD64_GE | ssa::BLOCK_AMD64_LE | ssa::BLOCK_AMD64_GT | ssa::BLOCK_AMD64_OS | ssa::BLOCK_AMD64_OC | ssa::BLOCK_AMD64_ULT | ssa::BLOCK_AMD64_UGT | ssa::BLOCK_AMD64_ULE | ssa::BLOCK_AMD64_UGE => {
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
        ssa::BLOCK_AMD64_JUMPTABLE => {
            let mutable p = s.prog(obj::AJMP)
            p.to.type = obj::TYPE_MEM
            p.to.reg = b.controls[1].reg()
            p.to.index = b.controls[0].reg()
            p.to.scale = 8
            s.jump_tables = s.jump_tables.appending(b)
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}

function load_reg_result(mutable s: &ssagen::State, f: &ssa::Func, mutable t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    let mutable p = s.prog(load_by_reg_width(reg, t.size()))
    p.from.type = obj::TYPE_MEM
    p.from.name = obj::NAME_AUTO
    p.from.sym = n.linksym()
    p.from.offset = n.frame_offset() + off
    p.to.type = obj::TYPE_REG
    p.to.reg = reg
    return p
}

function spill_arg_reg(mutable pp: &objw::Progs, mutable p: &obj::Prog, f: &ssa::Func, mutable t: &types::Type, reg: int16, mutable n: &ir::Name, off: int64) -> &obj::Prog {
    p = pp.append(p, store_by_reg_width(reg, t.size()), obj::TYPE_REG, reg, 0, obj::TYPE_MEM, 0, n.frame_offset() + off)
    p.to.name = obj::NAME_PARAM
    p.to.sym = n.linksym()
    p.pos = p.pos.with_not_stmt()
    return p
}

// zero 16 bytes at reg+off.
function zero16(mutable s: &ssagen::State, reg: int16, off: int64) {
    let mutable p = s.prog(x86::AMOVUPS)
    p.from.type = obj::TYPE_REG
    p.from.reg = x86::REG_X15
    p.to.type = obj::TYPE_MEM
    p.to.reg = reg
    p.to.offset = off
}

// move 16 bytes from src+off to dst+off using temporary register tmp.
function move16(mutable s: &ssagen::State, src: int16, dst: int16, tmp: int16, off: int64) {
    let mutable p = s.prog(x86::AMOVUPS)
    p.from.type = obj::TYPE_MEM
    p.from.reg = src
    p.from.offset = off
    p.to.type = obj::TYPE_REG
    p.to.reg = tmp
    p = s.prog(x86::AMOVUPS)
    p.from.type = obj::TYPE_REG
    p.from.reg = tmp
    p.to.type = obj::TYPE_MEM
    p.to.reg = dst
    p.to.offset = off
}

// XXX maybe make this part of v.Reg?
// On the other hand, it is architecture-specific.
function simd_reg(mutable v: &ssa::Value) -> int16 {
    let mutable t = v.type
    if not t.is_simd() {
        base::fatalf("simdReg: not a simd type; v=%s, b=b%d, f=%s", v.long_string(), v.block.id, v.block.func.name)
    }
    return simd_reg_by_size(v.reg(), t.size())
}

function simd_reg_by_size(reg: int16, size: int64) -> int16 {
    when size is {
        16 => {
            return reg
        }
        32 => {
            return reg + x86::REG_Y0 - x86::REG_X0
        }
        64 => {
            return reg + x86::REG_Z0 - x86::REG_X0
        }
    }
    panic("simdRegBySize: bad size")
}

// XXX k mask
function mask_reg(mutable v: &ssa::Value) -> int16 {
    let mutable t = v.type
    if not t.is_simd() {
        base::fatalf("maskReg: not a simd type; v=%s, b=b%d, f=%s", v.long_string(), v.block.id, v.block.func.name)
    }
    when t.size() is {
        8 => {
            return v.reg()
        }
    }
    panic("unreachable")
}

// XXX k mask + vec
function simd_or_mask_reg(v: &ssa::Value) -> int16 {
    let mutable t = v.type
    if t.size() <= 8 {
        return mask_reg(v)
    }
    return simd_reg(v)
}

// XXX this is used for shift operations only.
// regalloc will issue OpCopy with incorrect type, but the assigned
// register should be correct, and this function is merely checking
// the sanity of this part.
function simd_check_reg_only(mutable v: &ssa::Value, reg_start: int16, reg_end: int16) -> int16 {
    if v.reg() > reg_end or v.reg() < reg_start {
        panic("simdCheckRegOnly: not the desired register")
    }
    return v.reg()
}
