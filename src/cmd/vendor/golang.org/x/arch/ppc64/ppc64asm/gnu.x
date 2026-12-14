// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/ppc64/ppc64asm/gnu.go
module ppc64asm

import bytes
import fmt
import strings

// bit 3 of index is a negated check.
let cond_bit = ([string; 8]) { "lt", "gt", "eq", "so", "ge", "le", "ne", "ns" }

// gnu_syntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This form typically matches the syntax defined in the Power ISA Reference Manual.
export function gnu_syntax(mutable inst: Inst, pc: uint64) -> string {
    let mutable buf = bytes::Buffer {}
    if inst.enc == 0 {
        return ".long 0x0"
    } else if inst.op == 0 {
        return "error: unknown instruction"
    }
    let pc_1 = pc
    let mutable start_arg = 0
    let mutable sep = " "
    let op_name = inst.op.string()
    let mutable arg_list = inst.args[..]
    when op_name is {
        "bc" | "bcl" | "bca" | "bcla" | "bclr" | "bclrl" | "bcctr" | "bcctrl" | "bctar" | "bctarl" => {
            let mutable sfx = inst.op.string()[2..]
            let bo = assert_as<Imm>(inst.args[0]) as integer
            let bi = assert_as<CondReg>(inst.args[1])
            let atsfx = ([string; 4]) { "", "?", "-", "+" }
            let decsfx = ([string; 2]) { "dnz", "dz" }
            let mutable at = 0
            let mutable form = 1
            let cr = (bi - COND0_LT) / 4
            let mutable bh = -1
            when op_name is {
                "bclr" | "bclrl" | "bcctr" | "bcctrl" | "bctar" | "bctarl" => {
                    bh = assert_as<Imm>(inst.args[2]) as integer
                }
            }
            if bo & 0x14 == 0x14 {
                if bo == 0x14 and bi == COND0_LT {
                    if op_name != "bc" and op_name != "bca" and op_name != "bcl" and op_name != "bcla" {
                        start_arg = 2
                    }
                }
            } else if bo & 0x04 == 0 {
                if op_name != "bcctr" and op_name != "bcctrl" {
                    start_arg = 1
                    let mutable tf = ""
                    if bo & 0x10 == 0x00 {
                        tf = "f"
                        if bo & 0x08 == 0x08 {
                            tf = "t"
                        }
                    }
                    sfx = decsfx[(bo >> 1) & 1] + tf + sfx
                }
                if bo & 0x10 == 0x10 {
                    if op_name != "bcctr" and op_name != "bcctrl" {
                        start_arg = 2
                    }
                    if bi != COND0_LT {
                        start_arg = 0
                    }
                    at = ((bo & 0x8) >> 2) | (bo & 0x1)
                } else if bo & 0x4 == 0x4 {
                    at = bo & 0x3
                }
            } else if bo & 0x10 == 0x10 {
                if op_name != "bca" and op_name != "bc" {
                    at = ((bo & 0x8) >> 2) | (bo & 0x1)
                    start_arg = 2
                }
                if bo & 0x14 == 0x14 {
                    start_arg = 0
                }
            } else {
                form = (bo & 0x8) >> 1
                start_arg = 2
                if bo & 0x14 == 0x04 {
                    at = bo & 0x3
                }
            }
            sfx += atsfx[at]
            if form != 1 {
                let bit = (((bi - COND0_LT) % 4) as integer) | (~form & 0x4)
                sfx = cond_bit[bit] + sfx
            }
            if at != 1 and start_arg > 0 and bh <= 0 {
                let mutable str = fmt::sprintf("b%s", sfx)
                if start_arg > 1 and (cr != 0 or bh > 0) {
                    str += fmt::sprintf(" cr%d", cr)
                    sep = ","
                }
                buf.write_string(str)
                if start_arg < 2 and bh == 0 {
                    let str = fmt::sprintf(" %s", gnu_arg(&inst, 1, inst.args[1], pc_1))
                    buf.write_string(str)
                    start_arg = 3
                } else if bh == 0 {
                    start_arg = 3
                }
            } else {
                if start_arg == 0 or bh > 0 or at == 1 {
                    buf.write_string(inst.op.string())
                    buf.write_string(atsfx[at])
                    start_arg = 0
                } else {
                    buf.write_string("b" + sfx)
                }
                if bh == 0 {
                    let str = fmt::sprintf(" %d,%s", bo, gnu_arg(&inst, 1, inst.args[1], pc_1))
                    buf.write_string(str)
                    start_arg = 3
                }
            }
        }
        "mtspr" => {
            let opcode = inst.op.string()
            buf.write_string(opcode[0..<2])
            when inst.args[0] is {
                SpReg as spr => {
                    when spr is {
                        1 => {
                            buf.write_string("xer")
                            start_arg = 1
                        }
                        8 => {
                            buf.write_string("lr")
                            start_arg = 1
                        }
                        9 => {
                            buf.write_string("ctr")
                            start_arg = 1
                        }
                        _ => {
                            buf.write_string("spr")
                        }
                    }
                }
                _ => {
                    buf.write_string("spr")
                }
            }
        }
        "mfspr" => {
            let opcode = inst.op.string()
            buf.write_string(opcode[0..<2])
            let arg = inst.args[0]
            when inst.args[1] is {
                SpReg as spr => {
                    when spr is {
                        1 => {
                            buf.write_string("xer ")
                            buf.write_string(gnu_arg(&inst, 0, arg, pc_1))
                            start_arg = 2
                        }
                        8 => {
                            buf.write_string("lr ")
                            buf.write_string(gnu_arg(&inst, 0, arg, pc_1))
                            start_arg = 2
                        }
                        9 => {
                            buf.write_string("ctr ")
                            buf.write_string(gnu_arg(&inst, 0, arg, pc_1))
                            start_arg = 2
                        }
                        268 => {
                            buf.write_string("tb ")
                            buf.write_string(gnu_arg(&inst, 0, arg, pc_1))
                            start_arg = 2
                        }
                        _ => {
                            buf.write_string("spr")
                        }
                    }
                }
                _ => {
                    buf.write_string("spr")
                }
            }
        }
        "mtfsfi" | "mtfsfi." => {
            buf.write_string(op_name)
            let l = assert_as<Imm>(inst.args[2])
            if l == 0 {
                let asm = fmt::sprintf(" %s,%s", gnu_arg(&inst, 0, inst.args[0], pc_1), gnu_arg(&inst, 1, inst.args[1], pc_1))
                buf.write_string(asm)
                start_arg = 3
            }
        }
        "paste." => {
            buf.write_string(op_name)
            let l = assert_as<Imm>(inst.args[2])
            if l == 1 {
                let asm = fmt::sprintf(" %s,%s", gnu_arg(&inst, 0, inst.args[0], pc_1), gnu_arg(&inst, 1, inst.args[1], pc_1))
                buf.write_string(asm)
                start_arg = 3
            }
        }
        "mtfsf" | "mtfsf." => {
            buf.write_string(op_name)
            let l = assert_as<Imm>(inst.args[3])
            if l == 0 {
                let asm = fmt::sprintf(" %s,%s,%s", gnu_arg(&inst, 0, inst.args[0], pc_1), gnu_arg(&inst, 1, inst.args[1], pc_1), gnu_arg(&inst, 2, inst.args[2], pc_1))
                buf.write_string(asm)
                start_arg = 4
            }
        }
        "sync" => {
            let lsc = (assert_as<Imm>(inst.args[0]) << 4) | assert_as<Imm>(inst.args[1])
            when lsc is {
                0x00 => {
                    buf.write_string("hwsync")
                    start_arg = 2
                }
                0x10 => {
                    buf.write_string("lwsync")
                    start_arg = 2
                }
                _ => {
                    buf.write_string(op_name)
                }
            }
        }
        "lbarx" | "lharx" | "lwarx" | "ldarx" => {
            let eh = assert_as<Imm>(inst.args[3])
            if eh == 0 {
                arg_list = inst.args[..<3]
            }
            buf.write_string(inst.op.string())
        }
        "paddi" => {
            let r = assert_as<Imm>(inst.args[3])
            let ra = assert_as<Reg>(inst.args[1])
            let mutable str = op_name
            if ra == R0 {
                let name = ["pli", "pla"]
                str = fmt::sprintf("%s %s,%s", name[r & 1], gnu_arg(&inst, 0, inst.args[0], pc_1), gnu_arg(&inst, 2, inst.args[2], pc_1))
                start_arg = 4
            } else {
                str = fmt::sprintf("%s %s,%s,%s", op_name, gnu_arg(&inst, 0, inst.args[0], pc_1), gnu_arg(&inst, 1, inst.args[1], pc_1), gnu_arg(&inst, 2, inst.args[2], pc_1))
                start_arg = 4
                if r == 1 {
                    let v = ((inst.enc as uint64) << 32) | (inst.suffix_enc as uint64)
                    return fmt::sprintf(".quad 0x%x", v)
                }
            }
            buf.write_string(str)
        }
        _ => {
            if strings::has_prefix(op_name, "pl") or strings::has_prefix(op_name, "pst") {
                let r = assert_as<Imm>(inst.args[3])
                let ra = assert_as<Reg>(inst.args[2])
                let d = assert_as<Offset>(inst.args[1])
                if r == 1 and ra == R0 {
                    let str = fmt::sprintf("%s %s,%d", op_name, gnu_arg(&inst, 0, inst.args[0], pc_1), d)
                    buf.write_string(str)
                    start_arg = 4
                } else {
                    let str = fmt::sprintf("%s %s,%d(%s)", op_name, gnu_arg(&inst, 0, inst.args[0], pc_1), d, gnu_arg(&inst, 2, inst.args[2], pc_1))
                    if r == 1 {
                        let v = ((inst.enc as uint64) << 32) | (inst.suffix_enc as uint64)
                        return fmt::sprintf(".quad 0x%x", v)
                    }
                    buf.write_string(str)
                    start_arg = 4
                }
            } else {
                buf.write_string(op_name)
            }
        }
    }
    for (i, arg) in arg_list {
        if arg == nil {
            break
        }
        if i < start_arg {
            continue
        }
        let text = gnu_arg(&inst, i, arg, pc_1)
        if text == "" {
            continue
        }
        buf.write_string(sep)
        sep = ","
        buf.write_string(text)
    }
    return buf.string()
}

// gnu_arg formats arg (which is the argIndex's arg in inst) according to GNU rules.
// NOTE: because GNUSyntax is the only caller of this func, and it receives a copy
// of inst, it's ok to modify inst.Args here.
function gnu_arg(inst: &Inst, arg_index: integer, arg: Arg, pc: uint64) -> string {
    {
        let (_, ok) = try_as<Offset>(arg)
        if ok {
            if arg_index + 1 == inst.args.length() or inst.args[arg_index + 1] == nil {
                panic(fmt::errorf("wrong table: offset not followed by register"))
            }
        }
    }
    when arg is {
        Reg as arg => {
            if is_load_store_op(inst.op) and arg_index == 1 and arg == R0 {
                return "0"
            }
            return arg.string()
        }
        CondReg as arg => {
            if arg == CR0 and strings::has_prefix(inst.op.string(), "cmp") {
                return ""
            } else if arg >= CR0 {
                return fmt::sprintf("cr%d", (arg - CR0) as integer)
            }
            let bit = cond_bit[(arg - COND0_LT) % 4]
            if arg <= COND0_SO {
                return bit
            }
            return fmt::sprintf("4*cr%d+%s", ((arg - COND0_LT) as integer) / 4, bit)
        }
        Imm as arg => {
            return fmt::sprintf("%d", arg)
        }
        SpReg as arg => {
            when arg as integer is {
                1 => {
                    return "xer"
                }
                8 => {
                    return "lr"
                }
                9 => {
                    return "ctr"
                }
                268 => {
                    return "tb"
                }
                _ => {
                    return fmt::sprintf("%d", arg as integer)
                }
            }
        }
        PCRel as arg => {
            if arg as integer == 0 {
                return fmt::sprintf(".%+#x", arg as integer)
            }
            let addr = pc + (arg as int64 as uint64)
            return fmt::sprintf("%#x", addr)
        }
        Label as arg => {
            return fmt::sprintf("%#x", arg as uint32)
        }
        Offset as arg => {
            let reg = assert_as<Reg>(inst.args[arg_index + 1])
            remove_arg(inst, arg_index + 1)
            if reg == R0 {
                return fmt::sprintf("%d(0)", arg as integer)
            }
            return fmt::sprintf("%d(r%d)", arg as integer, reg - R0)
        }
    }
    return fmt::sprintf("???(%v)", arg)
}

// remove_arg removes the arg in inst.Args[index].
function remove_arg(mutable inst: &Inst, index: integer) {
    {
        let mutable i = index
        while i < inst.args.length() {
            if i + 1 < inst.args.length() {
                inst.args[i] = inst.args[i + 1]
            } else {
                inst.args[i] = nil
            }
            i += 1
        }
    }
}

// is_load_store_op returns true if op is a load or store instruction
function is_load_store_op(op: Op) -> boolean {
    when op is {
        LBZ | LBZU | LBZX | LBZUX => {
            return true
        }
        LHZ | LHZU | LHZX | LHZUX => {
            return true
        }
        LHA | LHAU | LHAX | LHAUX => {
            return true
        }
        LWZ | LWZU | LWZX | LWZUX => {
            return true
        }
        LWA | LWAX | LWAUX => {
            return true
        }
        LD | LDU | LDX | LDUX => {
            return true
        }
        LQ => {
            return true
        }
        STB | STBU | STBX | STBUX => {
            return true
        }
        STH | STHU | STHX | STHUX => {
            return true
        }
        STW | STWU | STWX | STWUX => {
            return true
        }
        STD | STDU | STDX | STDUX => {
            return true
        }
        STQ => {
            return true
        }
        LHBRX | LWBRX | STHBRX | STWBRX => {
            return true
        }
        LBARX | LWARX | LHARX | LDARX => {
            return true
        }
    }
    return false
}
