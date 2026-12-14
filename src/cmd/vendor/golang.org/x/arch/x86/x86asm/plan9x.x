// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/x86/x86asm/plan9x.go
module x86asm

import fmt
import strings

export type SymLookup = (uint64) -> (string, uint64)

// go_syntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for expanding
// PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name and base
// address of the symbol containing the target, if any; otherwise it returns "", 0.
export function go_syntax(mutable inst: Inst, pc: uint64, mutable symname: SymLookup) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable args: [string] = nil
    {
        let mutable i = inst.args.length() - 1
        while i >= 0 {
            let a = inst.args[i]
            if a == nil {
                i -= 1
                continue
            }
            args = args.appending(plan9_arg(&inst, pc, symname, a))
            i -= 1
        }
    }
    let mutable rep: string = ""
    let mutable last: Prefix = 0
    for p in inst.prefix {
        if p == 0 or p.is_rex() or p.is_vex() or p.is_evex() {
            break
        }
        when {
            p & 0xFF00 == PREFIX_IMPLICIT => {
                continue
            }
            p & 0xFF == PREFIX_REP => {
                rep = "REP; "
            }
            p & 0xFF == PREFIX_REPN => {
                rep = "REPNE; "
            }
            _ => {
                last = p
            }
        }
    }
    let mutable prefix = ""
    when last & 0xFF is {
        0 | 0x66 | 0x67 => {
        }
        _ => {
            prefix += last.string() + " "
        }
    }
    let mutable op = inst.op.string()
    if inst.op == VFPCLASSPD or inst.op == VFPCLASSPS or inst.op == VCVTTPD2_DQ or inst.op == VCVTTPD2_UDQ or inst.op == VCVTTPD2_QQ or inst.op == VCVTTPD2_UQQ or inst.op == VCVTPD2_DQ or inst.op == VCVTPD2_UDQ or inst.op == VCVTPD2_QQ or inst.op == VCVTPD2_UQQ or inst.op == VCVTPD2_PS {
        let mutable vex_l = 0
        let mutable is_evex = false
        for (i, p) in inst.prefix {
            if p.is_evex() and i + 3 < inst.prefix.length() and inst.prefix[i + 3] != 0 {
                vex_l = (((inst.prefix[i + 3] & 0xFF) >> 5) as integer) & 3
                is_evex = true
                break
            } else if p.is_vex() and i + 2 < inst.prefix.length() {
                if p & 0xFF == 0xC4 {
                    vex_l = (((inst.prefix[i + 2] & 0xFF) >> 2) as integer) & 1
                } else if p & 0xFF == 0xC5 {
                    vex_l = (((inst.prefix[i + 1] & 0xFF) >> 2) as integer) & 1
                }
                break
            }
        }
        if not is_evex or inst.op == VFPCLASSPD or inst.op == VFPCLASSPS or inst.op == VCVTPD2_DQ {
            when vex_l is {
                0 => {
                    op += "X"
                }
                1 => {
                    if inst.op != VCMPPD and inst.op != VCMPPS and inst.op != VCMPPH and inst.op != VCMPBF16 {
                        op += "Y"
                    }
                }
                2 => {
                    if inst.op != VCMPPD and inst.op != VCMPPS and inst.op != VCMPPH and inst.op != VCMPBF16 {
                        op += "Z"
                    }
                }
            }
        }
    } else if inst.op == VCVTTSD2_SI or inst.op == VCVTTSS2_SI or inst.op == VCVTSD2_SI or inst.op == VCVTSS2_SI or inst.op == VCVTSI2_SD or inst.op == VCVTSI2_SS {
        let mutable is64 = false
        if (inst.op == VCVTSI2_SD or inst.op == VCVTSI2_SS) and inst.mem_bytes == 8 {
            is64 = true
        } else {
            for a in inst.args {
                {
                    let (r, ok) = try_as<Reg>(a)
                    if ok and RAX <= r and r <= R15 {
                        is64 = true
                        break
                    }
                }
            }
        }
        if inst.op == VCVTSI2_SD or inst.op == VCVTSI2_SS {
            if is64 {
                op += "Q"
            } else {
                op += "L"
            }
        } else {
            if is64 {
                op += "Q"
            }
        }
    } else if plan9_suffix[inst.op] {
        let mutable s = inst.data_size
        if inst.mem_bytes != 0 {
            s = inst.mem_bytes * 8
        } else if inst.args[1] == nil {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok and RAX <= r and r <= R15 {
                    s = 64
                }
            }
        }
        when s is {
            8 => {
                op += "B"
            }
            16 => {
                op += "W"
            }
            32 => {
                op += "L"
            }
            64 => {
                op += "Q"
            }
        }
    }
    if inst.broadcast {
        op += ".BCST"
    }
    if inst.sae {
        if has_rc(inst.op) {
            when inst.rounding is {
                0 => {
                    op += ".RN_SAE"
                }
                1 => {
                    op += ".RD_SAE"
                }
                2 => {
                    op += ".RU_SAE"
                }
                3 => {
                    op += ".RZ_SAE"
                }
            }
        } else {
            op += ".SAE"
        }
    }
    if inst.zeroing {
        op += ".Z"
    }
    if inst.op == CMP {
        (args[0], args[1]) = (args[1], args[0])
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return rep + prefix + op
}

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Reg as a => {
            return plan9_reg[a]
        }
        Rel as a => {
            if pc == 0 {
                break
            }
            let addr = pc + (inst.len as uint64) + (a as uint64)
            {
                let (s, base) = symname(addr)
                if s != "" and addr == base {
                    return fmt::sprintf("%s(SB)", s)
                }
            }
            return fmt::sprintf("%#x", addr)
        }
        Imm as a => {
            if (inst.op == MOV or inst.op == PUSH) and inst.data_size == 32 {
                {
                    let (s, base) = symname(a as uint64)
                    if s != "" {
                        let mutable suffix = ""
                        if a as uint64 != base {
                            suffix = fmt::sprintf("%+d", (a as uint64) - base)
                        }
                        return fmt::sprintf("$%s%s(SB)", s, suffix)
                    }
                }
            }
            if inst.mode == 32 {
                return fmt::sprintf("$%#x", a as uint32)
            }
            if a as int32 as Imm == a {
                return fmt::sprintf("$%#x", a as int64)
            }
            return fmt::sprintf("$%#x", a as uint64)
        }
        Mem as a => {
            {
                let (s, disp) = mem_arg_to_symbol(a, pc, inst.len, symname)
                if s != "" {
                    let mutable suffix = ""
                    if disp != 0 {
                        suffix = fmt::sprintf("%+d", disp)
                    }
                    return fmt::sprintf("%s%s(SB)", s, suffix)
                }
            }
            let mutable s = ""
            if a.segment != 0 {
                s += fmt::sprintf("%s:", plan9_reg[a.segment])
            }
            if a.disp != 0 {
                s += fmt::sprintf("%#x", a.disp)
            } else {
                s += "0"
            }
            if a.base != 0 {
                s += fmt::sprintf("(%s)", plan9_reg[a.base])
            }
            if a.index != 0 and a.scale != 0 {
                s += fmt::sprintf("(%s*%d)", plan9_reg[a.index], a.scale)
            }
            return s
        }
    }
    return arg.string()
}

function mem_arg_to_symbol(a: Mem, pc: uint64, instr_len: integer, symname: SymLookup) -> (string, int64) {
    if a.segment != 0 or a.disp == 0 or a.index != 0 or a.scale != 0 {
        return ("", 0)
    }
    let mutable disp: uint64 = 0
    when a.base is {
        IP | EIP | RIP => {
            disp = (a.disp + (pc as int64) + (instr_len as int64)) as uint64
        }
        0 => {
            disp = a.disp as uint64
        }
        _ => {
            return ("", 0)
        }
    }
    let (s, base) = symname(disp)
    return (s, (disp as int64) - (base as int64))
}

let plan9_suffix: [boolean; 1521] = [
    false, false, false, false, false, true, true, false, false, false, false, false, false,
    false, false, false, false, false, false, true, false, false, false, false, false, false,
    false, false, false, false, true, true, false, true, true, true, true, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, true, false, false,
    false, false, false, false, false, false, true, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, true, false,
    true, true, false, true, false, false, false, false, true, true, false, false, false,
    false, true, true, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, true, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, true,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, true, true, true, true, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, true, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, true, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, true, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, true, false, false, false, false, false,
    true, true, true, true, false, false, true, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, true, true, false, true, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, true, true, false, false, false, false, false, true, false, false, true, false,
    false, false, false, false, false, false, false, true, true, false, false, false, false,
    false, false, false, false, true, true, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, true, true, true, true,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, true, false, false, false, false, false, false, false,
    false, false, true, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, true, false, true, false, false, false,
    true, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false, false, false, false, false, false
]

let plan9_reg: [string; 243] = [
    "", "AL", "CL", "DL", "BL", "AH", "CH", "DH", "BH", "SP", "BP", "SI", "DI", "R8", "R9",
    "R10", "R11", "R12", "R13", "R14", "R15", "AX", "CX", "DX", "BX", "SP", "BP", "SI", "DI",
    "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "AX", "CX", "DX", "BX", "SP", "BP",
    "SI", "DI", "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "AX", "CX", "DX", "BX",
    "SP", "BP", "SI", "DI", "R8", "R9", "R10", "R11", "R12", "R13", "R14", "R15", "IP", "IP",
    "IP", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "M0", "M1", "M2", "M3", "M4", "M5",
    "M6", "M7", "X0", "X1", "X2", "X3", "X4", "X5", "X6", "X7", "X8", "X9", "X10", "X11",
    "X12", "X13", "X14", "X15", "X16", "X17", "X18", "X19", "X20", "X21", "X22", "X23", "X24",
    "X25", "X26", "X27", "X28", "X29", "X30", "X31", "Y0", "Y1", "Y2", "Y3", "Y4", "Y5", "Y6",
    "Y7", "Y8", "Y9", "Y10", "Y11", "Y12", "Y13", "Y14", "Y15", "Y16", "Y17", "Y18", "Y19",
    "Y20", "Y21", "Y22", "Y23", "Y24", "Y25", "Y26", "Y27", "Y28", "Y29", "Y30", "Y31", "Z0",
    "Z1", "Z2", "Z3", "Z4", "Z5", "Z6", "Z7", "Z8", "Z9", "Z10", "Z11", "Z12", "Z13", "Z14",
    "Z15", "Z16", "Z17", "Z18", "Z19", "Z20", "Z21", "Z22", "Z23", "Z24", "Z25", "Z26", "Z27",
    "Z28", "Z29", "Z30", "Z31", "K0", "K1", "K2", "K3", "K4", "K5", "K6", "K7", "ES", "CS",
    "SS", "DS", "FS", "GS", "GDTR", "IDTR", "LDTR", "MSW", "TASK", "CR0", "CR1", "CR2", "CR3",
    "CR4", "CR5", "CR6", "CR7", "CR8", "CR9", "CR10", "CR11", "CR12", "CR13", "CR14", "CR15",
    "DR0", "DR1", "DR2", "DR3", "DR4", "DR5", "DR6", "DR7", "DR8", "DR9", "DR10", "DR11",
    "DR12", "DR13", "DR14", "DR15", "TR0", "TR1", "TR2", "TR3", "TR4", "TR5", "TR6", "TR7"
]
