// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/mips/ssa.x
module mips

import math
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.mips
import internal.abi

// is_f_preg reports whether r is an FP register.
function is_f_preg(r: int16) -> boolean {
    return mips::REG_F0 <= r and r <= mips::REG_F31
}

// is_hilo reports whether r is HI or LO register.
function is_hilo(r: int16) -> boolean {
    return r == mips::REG_HI or r == mips::REG_LO
}

// load_by_type returns the load instruction of the given type.
function load_by_type(mutable t: &types::Type, r: int16) -> obj::As {
    if is_f_preg(r) {
        if t.size() == 4 {
            return mips::AMOVF
        } else {
            return mips::AMOVD
        }
    } else {
        when t.size() is {
            1 => {
                if t.is_signed() {
                    return mips::AMOVB
                } else {
                    return mips::AMOVBU
                }
            }
            2 => {
                if t.is_signed() {
                    return mips::AMOVH
                } else {
                    return mips::AMOVHU
                }
            }
            4 => {
                return mips::AMOVW
            }
        }
    }
    panic("bad load type")
}

// store_by_type returns the store instruction of the given type.
function store_by_type(mutable t: &types::Type, r: int16) -> obj::As {
    if is_f_preg(r) {
        if t.size() == 4 {
            return mips::AMOVF
        } else {
            return mips::AMOVD
        }
    } else {
        when t.size() is {
            1 => {
                return mips::AMOVB
            }
            2 => {
                return mips::AMOVH
            }
            4 => {
                return mips::AMOVW
            }
        }
    }
    panic("bad store type")
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_COPY | ssa::OP_MIPSMOV_WREG => {
            let mutable t = v.type
            if t.is_memory() {
                return
            }
            let x = v.args[0].reg()
            let y = v.reg()
            if x == y {
                return
            }
            let mutable as = mips::AMOVW
            if is_f_preg(x) and is_f_preg(y) {
                as = mips::AMOVF
                if t.size() == 8 {
                    as = mips::AMOVD
                }
            }
            let mutable p = s.prog(as)
            p.from.type = obj::TYPE_REG
            p.from.reg = x
            p.to.type = obj::TYPE_REG
            p.to.reg = y
            if (is_hilo(x) and is_hilo(y)) or (is_hilo(x) and is_f_preg(y)) or (is_f_preg(x) and is_hilo(y)) {
                p.to.reg = mips::REGTMP
                p = s.prog(mips::AMOVW)
                p.from.type = obj::TYPE_REG
                p.from.reg = mips::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = y
            }
        }
        ssa::OP_MIPSMOV_WNOP => {
        }
        ssa::OP_LOAD_REG => {
            if v.type.is_flags() {
                v.fatalf("load flags not implemented: %v", v.long_string())
                return
            }
            let r = v.reg()
            let mutable p = s.prog(load_by_type(v.type, r))
            ssagen::addr_auto(&p.from, v.args[0])
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            if is_hilo(r) {
                p.to.reg = mips::REGTMP
                p = s.prog(mips::AMOVW)
                p.from.type = obj::TYPE_REG
                p.from.reg = mips::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = r
            }
        }
        ssa::OP_STORE_REG => {
            if v.type.is_flags() {
                v.fatalf("store flags not implemented: %v", v.long_string())
                return
            }
            let mutable r = v.args[0].reg()
            if is_hilo(r) {
                let mutable p = s.prog(mips::AMOVW)
                p.from.type = obj::TYPE_REG
                p.from.reg = r
                p.to.type = obj::TYPE_REG
                p.to.reg = mips::REGTMP
                r = mips::REGTMP
            }
            let mutable p = s.prog(store_by_type(v.type, r))
            p.from.type = obj::TYPE_REG
            p.from.reg = r
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_MIPSADD | ssa::OP_MIPSSUB | ssa::OP_MIPSAND | ssa::OP_MIPSOR | ssa::OP_MIPSXOR | ssa::OP_MIPSNOR | ssa::OP_MIPSSLL | ssa::OP_MIPSSRL | ssa::OP_MIPSSRA | ssa::OP_MIPSADDF | ssa::OP_MIPSADDD | ssa::OP_MIPSSUBF | ssa::OP_MIPSSUBD | ssa::OP_MIPSMULF | ssa::OP_MIPSMULD | ssa::OP_MIPSDIVF | ssa::OP_MIPSDIVD | ssa::OP_MIPSMUL => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSSGT | ssa::OP_MIPSSGTU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSSG_TZERO | ssa::OP_MIPSSGT_UZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = mips::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSAD_DCONST | ssa::OP_MIPSSU_BCONST | ssa::OP_MIPSAN_DCONST | ssa::OP_MIPSO_RCONST | ssa::OP_MIPSXO_RCONST | ssa::OP_MIPSSL_LCONST | ssa::OP_MIPSSR_LCONST | ssa::OP_MIPSSR_ACONST | ssa::OP_MIPSSG_TCONST | ssa::OP_MIPSSGT_UCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSMULT | ssa::OP_MIPSMULTU | ssa::OP_MIPSDIV | ssa::OP_MIPSDIVU => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = v.args[0].reg()
            let mutable p1 = s.prog(mips::AMOVW)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = mips::REG_HI
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg0()
            let mutable p2 = s.prog(mips::AMOVW)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REG_LO
            p2.to.type = obj::TYPE_REG
            p2.to.reg = v.reg1()
        }
        ssa::OP_MIPSMOV_WCONST => {
            let r = v.reg()
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_CONST
            p.from.offset = v.aux_int
            p.to.type = obj::TYPE_REG
            p.to.reg = r
            if is_f_preg(r) or is_hilo(r) {
                p.to.reg = mips::REGTMP
                p = s.prog(mips::AMOVW)
                p.from.type = obj::TYPE_REG
                p.from.reg = mips::REGTMP
                p.to.type = obj::TYPE_REG
                p.to.reg = r
            }
        }
        ssa::OP_MIPSMOV_FCONST | ssa::OP_MIPSMOV_DCONST => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_FCONST
            p.from.val = math::float64frombits(v.aux_int as uint64)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSCMOVZ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[2].reg()
            p.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSCMOV_ZZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.reg = mips::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSCMPEQF | ssa::OP_MIPSCMPEQD | ssa::OP_MIPSCMPGEF | ssa::OP_MIPSCMPGED | ssa::OP_MIPSCMPGTF | ssa::OP_MIPSCMPGTD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = v.args[1].reg()
        }
        ssa::OP_MIPSMOV_WADDR => {
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_ADDR
            p.from.reg = v.args[0].reg()
            let mutable wantreg: string = ""
            when v.aux is {
                _ => {
                    v.fatalf("aux is of unknown type %T", v.aux)
                }
                &obj::LSym => {
                    wantreg = "SB"
                    ssagen::add_aux(&p.from, v)
                }
                &ir::Name => {
                    wantreg = "SP"
                    ssagen::add_aux(&p.from, v)
                }
                nil => {
                    wantreg = "SP"
                    p.from.offset = v.aux_int
                }
            }
            {
                let reg = v.args[0].reg_name()
                if reg != wantreg {
                    v.fatalf("bad reg %s for symbol type %T, want %s", reg, v.aux, wantreg)
                }
            }
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSMOV_BLOAD | ssa::OP_MIPSMOVB_ULOAD | ssa::OP_MIPSMOV_HLOAD | ssa::OP_MIPSMOVH_ULOAD | ssa::OP_MIPSMOV_WLOAD | ssa::OP_MIPSMOV_FLOAD | ssa::OP_MIPSMOV_DLOAD => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSMOV_BSTORE | ssa::OP_MIPSMOV_HSTORE | ssa::OP_MIPSMOV_WSTORE | ssa::OP_MIPSMOV_FSTORE | ssa::OP_MIPSMOV_DSTORE => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_MIPSMOV_BSTOREZERO | ssa::OP_MIPSMOV_HSTOREZERO | ssa::OP_MIPSMOV_WSTOREZERO => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = mips::REGZERO
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            ssagen::add_aux(&p.to, v)
        }
        ssa::OP_MIPSMOV_BREG | ssa::OP_MIPSMOVB_UREG | ssa::OP_MIPSMOV_HREG | ssa::OP_MIPSMOVH_UREG => {
            let mutable a = v.args[0]
            while a.op == ssa::OP_COPY or a.op == ssa::OP_MIPSMOV_WREG or a.op == ssa::OP_MIPSMOV_WNOP {
                a = a.args[0]
            }
            if a.op == ssa::OP_LOAD_REG {
                let mutable t = a.type
                when {
                    v.op == ssa::OP_MIPSMOV_BREG and t.size() == 1 and t.is_signed() | v.op == ssa::OP_MIPSMOVB_UREG and t.size() == 1 and not t.is_signed() | v.op == ssa::OP_MIPSMOV_HREG and t.size() == 2 and t.is_signed() | v.op == ssa::OP_MIPSMOVH_UREG and t.size() == 2 and not t.is_signed() => {
                        if v.reg() == v.args[0].reg() {
                            return
                        }
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_REG
                        p.from.reg = v.args[0].reg()
                        p.to.type = obj::TYPE_REG
                        p.to.reg = v.reg()
                        return
                    }
                    _ => {
                    }
                }
            }
            {
                let mutable p = s.prog(v.op.asm())
                p.from.type = obj::TYPE_REG
                p.from.reg = v.args[0].reg()
                p.to.type = obj::TYPE_REG
                p.to.reg = v.reg()
            }
        }
        ssa::OP_MIPSMOVWF | ssa::OP_MIPSMOVWD | ssa::OP_MIPSTRUNCFW | ssa::OP_MIPSTRUNCDW | ssa::OP_MIPSMOVFD | ssa::OP_MIPSMOVDF | ssa::OP_MIPSMOV_WFPGP | ssa::OP_MIPSMOV_WGPFP | ssa::OP_MIPSNEGF | ssa::OP_MIPSNEGD | ssa::OP_MIPSABSD | ssa::OP_MIPSSQRTF | ssa::OP_MIPSSQRTD | ssa::OP_MIPSCLZ => {
            let mutable p = s.prog(v.op.asm())
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPSNEG => {
            let mutable p = s.prog(mips::ASUBU)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[0].reg()
            p.reg = mips::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPS_LOWERED_ZERO => {
            let mutable sz: int64 = 0
            let mutable mov: obj::As = 0
            when {
                v.aux_int % 4 == 0 => {
                    sz = 4
                    mov = mips::AMOVW
                }
                v.aux_int % 2 == 0 => {
                    sz = 2
                    mov = mips::AMOVH
                }
                _ => {
                    sz = 1
                    mov = mips::AMOVB
                }
            }
            let mutable p = s.prog(mips::ASUBU)
            p.from.type = obj::TYPE_CONST
            p.from.offset = sz
            p.to.type = obj::TYPE_REG
            p.to.reg = mips::REG_R1
            let mutable p2 = s.prog(mov)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REGZERO
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = mips::REG_R1
            p2.to.offset = sz
            let mutable p3 = s.prog(mips::AADDU)
            p3.from.type = obj::TYPE_CONST
            p3.from.offset = sz
            p3.to.type = obj::TYPE_REG
            p3.to.reg = mips::REG_R1
            let mutable p4 = s.prog(mips::ABNE)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = v.args[1].reg()
            p4.reg = mips::REG_R1
            p4.to.type = obj::TYPE_BRANCH
            p4.to.set_target(p2)
        }
        ssa::OP_MIPS_LOWERED_MOVE => {
            let mutable sz: int64 = 0
            let mutable mov: obj::As = 0
            when {
                v.aux_int % 4 == 0 => {
                    sz = 4
                    mov = mips::AMOVW
                }
                v.aux_int % 2 == 0 => {
                    sz = 2
                    mov = mips::AMOVH
                }
                _ => {
                    sz = 1
                    mov = mips::AMOVB
                }
            }
            let mutable p = s.prog(mips::ASUBU)
            p.from.type = obj::TYPE_CONST
            p.from.offset = sz
            p.to.type = obj::TYPE_REG
            p.to.reg = mips::REG_R1
            let mutable p2 = s.prog(mov)
            p2.from.type = obj::TYPE_MEM
            p2.from.reg = mips::REG_R1
            p2.from.offset = sz
            p2.to.type = obj::TYPE_REG
            p2.to.reg = mips::REGTMP
            let mutable p3 = s.prog(mov)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = mips::REGTMP
            p3.to.type = obj::TYPE_MEM
            p3.to.reg = mips::REG_R2
            let mutable p4 = s.prog(mips::AADDU)
            p4.from.type = obj::TYPE_CONST
            p4.from.offset = sz
            p4.to.type = obj::TYPE_REG
            p4.to.reg = mips::REG_R1
            let mutable p5 = s.prog(mips::AADDU)
            p5.from.type = obj::TYPE_CONST
            p5.from.offset = sz
            p5.to.type = obj::TYPE_REG
            p5.to.reg = mips::REG_R2
            let mutable p6 = s.prog(mips::ABNE)
            p6.from.type = obj::TYPE_REG
            p6.from.reg = v.args[2].reg()
            p6.reg = mips::REG_R1
            p6.to.type = obj::TYPE_BRANCH
            p6.to.set_target(p2)
        }
        ssa::OP_MIPSCAL_LSTATIC | ssa::OP_MIPSCAL_LCLOSURE | ssa::OP_MIPSCAL_LINTER => {
            s.call(v)
        }
        ssa::OP_MIPSCAL_LTAIL | ssa::OP_MIPSCAL_LTAILINTER => {
            s.tail_call(v)
        }
        ssa::OP_MIPS_LOWERED_WB => {
            let mutable p = s.prog(obj::ACALL)
            p.to.type = obj::TYPE_MEM
            p.to.name = obj::NAME_EXTERN
            p.to.sym = ir::syms.gc_write_barrier[v.aux_int - 1]
        }
        ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_RR | ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_RC | ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_CR | ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_CC | ssa::OP_MIPS_LOWERED_PANIC_EXTEND_RR | ssa::OP_MIPS_LOWERED_PANIC_EXTEND_RC => {
            let (code, signed) = (v.aux_int as ssa::BoundsKind).code()
            let mutable x_is_reg = false
            let mutable y_is_reg = false
            let mutable x_val = 0
            let mutable y_val = 0
            let mutable extend = false
            when v.op is {
                ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_RR => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - mips::REG_R1) as integer
                    y_is_reg = true
                    y_val = (v.args[1].reg() - mips::REG_R1) as integer
                }
                ssa::OP_MIPS_LOWERED_PANIC_EXTEND_RR => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - mips::REG_R1) as integer
                    let lo = (v.args[1].reg() - mips::REG_R1) as integer
                    x_val = (hi << 2) + lo
                    y_is_reg = true
                    y_val = (v.args[2].reg() - mips::REG_R1) as integer
                }
                ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_RC => {
                    x_is_reg = true
                    x_val = (v.args[0].reg() - mips::REG_R1) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        if y_val == x_val {
                            y_val = 1
                        }
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (y_val as int16)
                    }
                }
                ssa::OP_MIPS_LOWERED_PANIC_EXTEND_RC => {
                    extend = true
                    x_is_reg = true
                    let hi = (v.args[0].reg() - mips::REG_R1) as integer
                    let lo = (v.args[1].reg() - mips::REG_R1) as integer
                    x_val = (hi << 2) + lo
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        while y_val == hi or y_val == lo {
                            y_val += 1
                        }
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (y_val as int16)
                    }
                }
                ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_CR => {
                    y_is_reg = true
                    y_val = (v.args[0].reg() - mips::REG_R1) as integer
                    let c = (assert_as<ssa::PanicBoundsC>(v.aux)).c
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        if x_val == y_val {
                            x_val = 1
                        }
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (x_val as int16)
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
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (hi as int16)
                        p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (lo as int16)
                    }
                }
                ssa::OP_MIPS_LOWERED_PANIC_BOUNDS_CC => {
                    let mutable c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cx
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        x_val = c as integer
                    } else if (signed and c as int32 as int64 == c) or (not signed and c as uint32 as int64 == c) {
                        x_is_reg = true
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (x_val as int16)
                    } else {
                        extend = true
                        x_is_reg = true
                        let hi = 0
                        let lo = 1
                        x_val = (hi << 2) + lo
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c >> 32
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (hi as int16)
                        p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c as int32 as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (lo as int16)
                    }
                    c = (assert_as<ssa::PanicBoundsCC>(v.aux)).cy
                    if c >= 0 and c <= abi::BOUNDS_MAX_CONST {
                        y_val = c as integer
                    } else {
                        y_is_reg = true
                        y_val = 2
                        let mutable p = s.prog(mips::AMOVW)
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = c
                        p.to.type = obj::TYPE_REG
                        p.to.reg = mips::REG_R1 + (y_val as int16)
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
        ssa::OP_MIPS_LOWERED_ATOMIC_LOAD8 | ssa::OP_MIPS_LOWERED_ATOMIC_LOAD32 => {
            s.prog(mips::ASYNC)
            let mutable op: obj::As = 0
            when v.op is {
                ssa::OP_MIPS_LOWERED_ATOMIC_LOAD8 => {
                    op = mips::AMOVB
                }
                ssa::OP_MIPS_LOWERED_ATOMIC_LOAD32 => {
                    op = mips::AMOVW
                }
            }
            let mutable p = s.prog(op)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            s.prog(mips::ASYNC)
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_STORE8 | ssa::OP_MIPS_LOWERED_ATOMIC_STORE32 => {
            s.prog(mips::ASYNC)
            let mutable op: obj::As = 0
            when v.op is {
                ssa::OP_MIPS_LOWERED_ATOMIC_STORE8 => {
                    op = mips::AMOVB
                }
                ssa::OP_MIPS_LOWERED_ATOMIC_STORE32 => {
                    op = mips::AMOVW
                }
            }
            let mutable p = s.prog(op)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            s.prog(mips::ASYNC)
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_STOREZERO => {
            s.prog(mips::ASYNC)
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_REG
            p.from.reg = mips::REGZERO
            p.to.type = obj::TYPE_MEM
            p.to.reg = v.args[0].reg()
            s.prog(mips::ASYNC)
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_EXCHANGE => {
            s.prog(mips::ASYNC)
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_REG
            p.from.reg = v.args[1].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = mips::REGTMP
            let mutable p1 = s.prog(mips::ALL)
            p1.from.type = obj::TYPE_MEM
            p1.from.reg = v.args[0].reg()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg0()
            let mutable p2 = s.prog(mips::ASC)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = v.args[0].reg()
            let mutable p3 = s.prog(mips::ABEQ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = mips::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
            s.prog(mips::ASYNC)
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_ADD => {
            s.prog(mips::ASYNC)
            let mutable p = s.prog(mips::ALL)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(mips::AADDU)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = v.args[1].reg()
            p1.reg = v.reg0()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = mips::REGTMP
            let mutable p2 = s.prog(mips::ASC)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = v.args[0].reg()
            let mutable p3 = s.prog(mips::ABEQ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = mips::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
            s.prog(mips::ASYNC)
            let mutable p4 = s.prog(mips::AADDU)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = v.args[1].reg()
            p4.reg = v.reg0()
            p4.to.type = obj::TYPE_REG
            p4.to.reg = v.reg0()
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_ADDCONST => {
            s.prog(mips::ASYNC)
            let mutable p = s.prog(mips::ALL)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            let mutable p1 = s.prog(mips::AADDU)
            p1.from.type = obj::TYPE_CONST
            p1.from.offset = v.aux_int
            p1.reg = v.reg0()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = mips::REGTMP
            let mutable p2 = s.prog(mips::ASC)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = v.args[0].reg()
            let mutable p3 = s.prog(mips::ABEQ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = mips::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
            s.prog(mips::ASYNC)
            let mutable p4 = s.prog(mips::AADDU)
            p4.from.type = obj::TYPE_CONST
            p4.from.offset = v.aux_int
            p4.reg = v.reg0()
            p4.to.type = obj::TYPE_REG
            p4.to.reg = v.reg0()
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_AND | ssa::OP_MIPS_LOWERED_ATOMIC_OR => {
            s.prog(mips::ASYNC)
            let mutable p = s.prog(mips::ALL)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            p.to.type = obj::TYPE_REG
            p.to.reg = mips::REGTMP
            let mutable p1 = s.prog(v.op.asm())
            p1.from.type = obj::TYPE_REG
            p1.from.reg = v.args[1].reg()
            p1.reg = mips::REGTMP
            p1.to.type = obj::TYPE_REG
            p1.to.reg = mips::REGTMP
            let mutable p2 = s.prog(mips::ASC)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = mips::REGTMP
            p2.to.type = obj::TYPE_MEM
            p2.to.reg = v.args[0].reg()
            let mutable p3 = s.prog(mips::ABEQ)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = mips::REGTMP
            p3.to.type = obj::TYPE_BRANCH
            p3.to.set_target(p)
            s.prog(mips::ASYNC)
        }
        ssa::OP_MIPS_LOWERED_ATOMIC_CAS => {
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_REG
            p.from.reg = mips::REGZERO
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg0()
            s.prog(mips::ASYNC)
            let mutable p1 = s.prog(mips::ALL)
            p1.from.type = obj::TYPE_MEM
            p1.from.reg = v.args[0].reg()
            p1.to.type = obj::TYPE_REG
            p1.to.reg = mips::REGTMP
            let mutable p2 = s.prog(mips::ABNE)
            p2.from.type = obj::TYPE_REG
            p2.from.reg = v.args[1].reg()
            p2.reg = mips::REGTMP
            p2.to.type = obj::TYPE_BRANCH
            let mutable p3 = s.prog(mips::AMOVW)
            p3.from.type = obj::TYPE_REG
            p3.from.reg = v.args[2].reg()
            p3.to.type = obj::TYPE_REG
            p3.to.reg = v.reg0()
            let mutable p4 = s.prog(mips::ASC)
            p4.from.type = obj::TYPE_REG
            p4.from.reg = v.reg0()
            p4.to.type = obj::TYPE_MEM
            p4.to.reg = v.args[0].reg()
            let mutable p5 = s.prog(mips::ABEQ)
            p5.from.type = obj::TYPE_REG
            p5.from.reg = v.reg0()
            p5.to.type = obj::TYPE_BRANCH
            p5.to.set_target(p1)
            s.prog(mips::ASYNC)
            let p6 = s.prog(obj::ANOP)
            p2.to.set_target(p6)
        }
        ssa::OP_MIPS_LOWERED_NIL_CHECK => {
            let mutable p = s.prog(mips::AMOVB)
            p.from.type = obj::TYPE_MEM
            p.from.reg = v.args[0].reg()
            ssagen::add_aux(&p.from, v)
            p.to.type = obj::TYPE_REG
            p.to.reg = mips::REGTMP
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_MIPSFP_FLAG_TRUE | ssa::OP_MIPSFP_FLAG_FALSE => {
            let mutable cmov = mips::ACMOVF
            if v.op == ssa::OP_MIPSFP_FLAG_FALSE {
                cmov = mips::ACMOVT
            }
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_CONST
            p.from.offset = 1
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
            let mutable p1 = s.prog(cmov)
            p1.from.type = obj::TYPE_REG
            p1.from.reg = mips::REGZERO
            p1.to.type = obj::TYPE_REG
            p1.to.reg = v.reg()
        }
        ssa::OP_MIPS_LOWERED_GET_CLOSURE_PTR => {
            ssagen::check_lowered_get_closure_ptr(v)
        }
        ssa::OP_MIPS_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(mips::AMOVW)
            p.from.type = obj::TYPE_ADDR
            p.from.offset = -base::ctxt.arch.arch.fixed_frame_size
            p.from.name = obj::NAME_PARAM
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPS_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(obj::AGETCALLERPC)
            p.to.type = obj::TYPE_REG
            p.to.reg = v.reg()
        }
        ssa::OP_MIPS_LOWERED_PUB_BARRIER => {
            s.prog(v.op.asm())
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            v.fatalf("genValue not implemented: %s", v.long_string())
        }
    }
}

let block_jump: {ssa::BlockKind: struct { asm: obj::As, invasm: obj::As }} = {
    ssa::BLOCK_MIPSEQ: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABEQ, invasm: mips::ABNE },
    ssa::BLOCK_MIPSNE: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABNE, invasm: mips::ABEQ },
    ssa::BLOCK_MIPSLTZ: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABLTZ, invasm: mips::ABGEZ },
    ssa::BLOCK_MIPSGEZ: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABGEZ, invasm: mips::ABLTZ },
    ssa::BLOCK_MIPSLEZ: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABLEZ, invasm: mips::ABGTZ },
    ssa::BLOCK_MIPSGTZ: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABGTZ, invasm: mips::ABLEZ },
    ssa::BLOCK_MIPSFPT: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABFPT, invasm: mips::ABFPF },
    ssa::BLOCK_MIPSFPF: struct { asm: obj::As, invasm: obj::As } { asm: mips::ABFPF, invasm: mips::ABFPT },
}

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
        ssa::BLOCK_MIPSEQ | ssa::BLOCK_MIPSNE | ssa::BLOCK_MIPSLTZ | ssa::BLOCK_MIPSGEZ | ssa::BLOCK_MIPSLEZ | ssa::BLOCK_MIPSGTZ | ssa::BLOCK_MIPSFPT | ssa::BLOCK_MIPSFPF => {
            let jmp = block_jump[b.kind]
            let mutable p: &obj::Prog = nil
            when next is {
                b.succs[0].block() => {
                    p = s.br(jmp.invasm, b.succs[1].block())
                }
                b.succs[1].block() => {
                    p = s.br(jmp.asm, b.succs[0].block())
                }
                _ => {
                    if b.likely != ssa::BRANCH_UNLIKELY {
                        p = s.br(jmp.asm, b.succs[0].block())
                        s.br(obj::AJMP, b.succs[1].block())
                    } else {
                        p = s.br(jmp.invasm, b.succs[1].block())
                        s.br(obj::AJMP, b.succs[0].block())
                    }
                }
            }
            if not b.controls[0].type.is_flags() {
                p.from.type = obj::TYPE_REG
                p.from.reg = b.controls[0].reg()
            }
        }
        _ => {
            b.fatalf("branch not implemented: %s", b.long_string())
        }
    }
}
