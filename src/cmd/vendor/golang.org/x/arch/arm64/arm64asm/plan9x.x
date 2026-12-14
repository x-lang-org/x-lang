// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/arm64/arm64asm/plan9x.go
module arm64asm

import fmt
import io
import sort
import strings

// go_syntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for
// expanding PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name
// and base address of the symbol containing the target, if any;
// otherwise it returns "", 0.
// The reader text should read from the text segment using text addresses
// as offsets; it is used to display pc-relative loads as constant loads.
export function go_syntax(mutable inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64), text: io::ReaderAt) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(plan9_arg(&inst, pc, symname, a))
    }
    let mutable op = inst.op.string()
    when inst.op is {
        LDR | LDRB | LDRH | LDRSB | LDRSH | LDRSW => {
            {
                let (offset, ok) = try_as<PCRel>(inst.args[1])
                if ok {
                    let addr = pc + (offset as uint64)
                    {
                        let (_, ok) = try_as<Reg>(inst.args[0])
                        if not ok {
                            break
                        }
                    }
                    {
                        let (s, base) = symname(addr)
                        if s != "" and addr == base {
                            args[1] = fmt::sprintf("$%s(SB)", s)
                        }
                    }
                }
            }
        }
    }
    let mutable suffix = ""
    for i in 0..<inst.args.length() {
        when inst.args[i] is {
            MemImmediate as mem => {
                when mem.mode is {
                    ADDR_OFFSET => {
                    }
                    ADDR_PRE_INDEX => {
                        suffix += ".W"
                    }
                    ADDR_POST_INDEX | ADDR_POST_REG => {
                        suffix += ".P"
                    }
                }
            }
        }
    }
    when inst.op is {
        BL => {
            return "CALL " + args[0]
        }
        BLR => {
            let r = assert_as<Reg>(inst.args[0])
            let regno = (r as uint16) & 31
            return fmt::sprintf("CALL (R%d)", regno)
        }
        RET => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok and r == X30 {
                    return "RET"
                }
            }
        }
        B => {
            {
                let (cond, ok) = try_as<Cond>(inst.args[0])
                if ok {
                    return "B" + cond.string() + " " + args[1]
                }
            }
            return "JMP" + " " + args[0]
        }
        BR => {
            let r = assert_as<Reg>(inst.args[0])
            let regno = (r as uint16) & 31
            return fmt::sprintf("JMP (R%d)", regno)
        }
        MOV => {
            let mutable rno = -1
            when inst.args[0] is {
                Reg as a => {
                    rno = a as integer
                }
                RegSP as a => {
                    rno = a as integer
                }
                RegisterWithArrangementAndIndex => {
                    op = "VMOV"
                }
                RegisterWithArrangement => {
                    op = "VMOV"
                }
            }
            if rno >= 0 and rno <= WZR as integer {
                op = "MOVW"
            } else if rno >= X0 as integer and rno <= XZR as integer {
                op = "MOVD"
            }
            {
                let (_, ok) = try_as<RegisterWithArrangementAndIndex>(inst.args[1])
                if ok {
                    op = "VMOV"
                }
            }
        }
        LDR | LDUR => {
            let mutable rno: uint16 = 0
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    rno = r as uint16
                } else {
                    rno = assert_as<RegSP>(inst.args[0]) as uint16
                }
            }
            if rno <= WZR as uint16 {
                op = "MOVWU" + suffix
            } else if rno >= B0 as uint16 and rno <= B31 as uint16 {
                op = "FMOVB" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= H0 as uint16 and rno <= H31 as uint16 {
                op = "FMOVH" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= S0 as uint16 and rno <= S31 as uint16 {
                op = "FMOVS" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                op = "FMOVD" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= Q0 as uint16 and rno <= Q31 as uint16 {
                op = "FMOVQ" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else {
                op = "MOVD" + suffix
            }
        }
        LDRB => {
            op = "MOVBU" + suffix
        }
        LDRH => {
            op = "MOVHU" + suffix
        }
        LDRSW => {
            op = "MOVW" + suffix
        }
        LDRSB => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op = "MOVBW" + suffix
                    } else {
                        op = "MOVB" + suffix
                    }
                }
            }
        }
        LDRSH => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op = "MOVHW" + suffix
                    } else {
                        op = "MOVH" + suffix
                    }
                }
            }
        }
        STR | STUR => {
            let mutable rno: uint16 = 0
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    rno = r as uint16
                } else {
                    rno = assert_as<RegSP>(inst.args[0]) as uint16
                }
            }
            if rno <= WZR as uint16 {
                op = "MOVW" + suffix
            } else if rno >= B0 as uint16 and rno <= B31 as uint16 {
                op = "FMOVB" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= H0 as uint16 and rno <= H31 as uint16 {
                op = "FMOVH" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= S0 as uint16 and rno <= S31 as uint16 {
                op = "FMOVS" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                op = "FMOVD" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else if rno >= Q0 as uint16 and rno <= Q31 as uint16 {
                op = "FMOVQ" + suffix
                args[0] = fmt::sprintf("F%d", rno & 31)
            } else {
                op = "MOVD" + suffix
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        STRB | STURB => {
            op = "MOVB" + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        STRH | STURH => {
            op = "MOVH" + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        TBNZ | TBZ => {
            (args[0], args[1], args[2]) = (args[2], args[0], args[1])
        }
        MADD | MSUB | SMADDL | SMSUBL | UMADDL | UMSUBL => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            (args[2], args[3]) = (args[3], args[2])
        }
        STLR => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        STLRB | STLRH => {
            (args[0], args[1]) = (args[1], args[0])
        }
        STLXR | STXR => {
            {
                let (r, ok) = try_as<Reg>(inst.args[1])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            (args[1], args[2]) = (args[2], args[1])
        }
        STLXRB | STLXRH | STXRB | STXRH => {
            (args[1], args[2]) = (args[2], args[1])
        }
        BFI | BFXIL | SBFIZ | SBFX | UBFIZ | UBFX => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            (args[1], args[2], args[3]) = (args[3], args[1], args[2])
        }
        LDAXP | LDXP => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            args[0] = fmt::sprintf("(%s, %s)", args[0], args[1])
            args[1] = args[2]
            return op + " " + args[1] + ", " + args[0]
        }
        STP | LDP => {
            args[0] = fmt::sprintf("(%s, %s)", args[0], args[1])
            args[1] = args[2]
            let (mutable rno, ok) = try_as<Reg>(inst.args[0])
            if not ok {
                rno = assert_as<RegSP>(inst.args[0]) as Reg
            }
            if rno <= WZR {
                op = op + "W"
            } else if rno >= S0 and rno <= S31 {
                op = "F" + op + "S"
            } else if rno >= D0 and rno <= D31 {
                op = "F" + op + "D"
            } else if rno >= Q0 and rno <= Q31 {
                op = "F" + op + "Q"
            }
            op = op + suffix
            if inst.op.string() == "STP" {
                return op + " " + args[0] + ", " + args[1]
            } else {
                return op + " " + args[1] + ", " + args[0]
            }
        }
        STLXP | STXP => {
            {
                let (r, ok) = try_as<Reg>(inst.args[1])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            args[1] = fmt::sprintf("(%s, %s)", args[1], args[2])
            args[2] = args[3]
            return op + " " + args[1] + ", " + args[2] + ", " + args[0]
        }
        FCCMP | FCCMPE => {
            (args[0], args[1]) = (args[1], args[0])
            {
                {
                    let (_, ok) = try_as<Imm>(inst.args[1])
                    if ok {
                        args[1] = "$(0.0)"
                    }
                }
            }
            {
                if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                    (args[2], args[3]) = (args[3], args[2])
                }
                {
                    let (r, ok) = try_as<Reg>(inst.args[0])
                    if ok {
                        let rno = r as uint16
                        if rno >= S0 as uint16 and rno <= S31 as uint16 {
                            op = fmt::sprintf("%sS", op)
                        } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                            op = fmt::sprintf("%sD", op)
                        }
                    }
                }
            }
        }
        FCMP | FCMPE => {
            {
                let (_, ok) = try_as<Imm>(inst.args[1])
                if ok {
                    args[1] = "$(0.0)"
                }
            }
            {
                if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                    (args[2], args[3]) = (args[3], args[2])
                }
                {
                    let (r, ok) = try_as<Reg>(inst.args[0])
                    if ok {
                        let rno = r as uint16
                        if rno >= S0 as uint16 and rno <= S31 as uint16 {
                            op = fmt::sprintf("%sS", op)
                        } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                            op = fmt::sprintf("%sD", op)
                        }
                    }
                }
            }
        }
        FADD | FSUB | FMUL | FNMUL | FDIV | FMAX | FMIN | FMAXNM | FMINNM | FCSEL | FMADD | FMSUB | FNMADD | FNMSUB => {
            if strings::has_suffix(op, "MADD") or strings::has_suffix(op, "MSUB") {
                (args[2], args[3]) = (args[3], args[2])
            }
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno >= S0 as uint16 and rno <= S31 as uint16 {
                        op = fmt::sprintf("%sS", op)
                    } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                        op = fmt::sprintf("%sD", op)
                    }
                }
            }
        }
        FCVT => {
            {
                let mutable i = 1
                while i >= 0 {
                    {
                        let (r, ok) = try_as<Reg>(inst.args[i])
                        if ok {
                            let rno = r as uint16
                            if rno >= H0 as uint16 and rno <= H31 as uint16 {
                                op = fmt::sprintf("%sH", op)
                            } else if rno >= S0 as uint16 and rno <= S31 as uint16 {
                                op = fmt::sprintf("%sS", op)
                            } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                                op = fmt::sprintf("%sD", op)
                            }
                        }
                    }
                    i -= 1
                }
            }
        }
        FABS | FNEG | FSQRT | FRINTN | FRINTP | FRINTM | FRINTZ | FRINTA | FRINTX | FRINTI => {
            {
                let (r, ok) = try_as<Reg>(inst.args[1])
                if ok {
                    let rno = r as uint16
                    if rno >= S0 as uint16 and rno <= S31 as uint16 {
                        op = fmt::sprintf("%sS", op)
                    } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                        op = fmt::sprintf("%sD", op)
                    }
                }
            }
        }
        FCVTZS | FCVTZU | SCVTF | UCVTF => {
            {
                let (_, ok) = try_as<Imm>(inst.args[2])
                if not ok {
                    {
                        let mutable i = 1
                        while i >= 0 {
                            {
                                let (r, ok) = try_as<Reg>(inst.args[i])
                                if ok {
                                    let rno = r as uint16
                                    if rno >= S0 as uint16 and rno <= S31 as uint16 {
                                        op = fmt::sprintf("%sS", op)
                                    } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                                        op = fmt::sprintf("%sD", op)
                                    } else if rno <= WZR as uint16 {
                                        op += "W"
                                    }
                                }
                            }
                            i -= 1
                        }
                    }
                }
            }
        }
        FMOV => {
            {
                let mutable i = 0
                while i <= 1 {
                    {
                        let (r, ok) = try_as<Reg>(inst.args[i])
                        if ok {
                            let rno = r as uint16
                            if rno >= S0 as uint16 and rno <= S31 as uint16 {
                                op = fmt::sprintf("%sS", op)
                                break
                            } else if rno >= D0 as uint16 and rno <= D31 as uint16 {
                                op = fmt::sprintf("%sD", op)
                                break
                            }
                        }
                    }
                    i += 1
                }
            }
        }
        SYSL => {
            let op1 = (assert_as<Imm>(inst.args[1])).imm as integer
            let cn = assert_as<Imm_c>(inst.args[2]) as integer
            let cm = assert_as<Imm_c>(inst.args[3]) as integer
            let op2 = (assert_as<Imm>(inst.args[4])).imm as integer
            let sysregno = ((op1 << 16) | (cn << 12) | (cm << 8) | (op2 << 5)) as int32
            args[1] = fmt::sprintf("$%d", sysregno)
            return op + " " + args[1] + ", " + args[0]
        }
        CBNZ | CBZ => {
            {
                let (r, ok) = try_as<Reg>(inst.args[0])
                if ok {
                    let rno = r as uint16
                    if rno <= WZR as uint16 {
                        op += "W"
                    }
                }
            }
            (args[0], args[1]) = (args[1], args[0])
        }
        ADR | ADRP => {
            let addr = assert_as<PCRel>(inst.args[1]) as int64
            args[1] = fmt::sprintf("%d(PC)", addr)
        }
        MSR => {
            args[0] = inst.args[0].string()
        }
        ST1 => {
            op = fmt::sprintf("V%s", op) + suffix
            (args[0], args[1]) = (args[1], args[0])
        }
        LD1 => {
            op = fmt::sprintf("V%s", op) + suffix
        }
        UMOV => {
            op = "VMOV"
        }
        NOP => {
            op = "NOOP"
        }
        _ => {
            let index = sort::search_strings(no_suffix_op_set, op)
            if not (index < no_suffix_op_set.length() and no_suffix_op_set[index] == op) {
                let mutable rno = -1
                when inst.args[0] is {
                    Reg as a => {
                        rno = a as integer
                    }
                    RegSP as a => {
                        rno = a as integer
                    }
                    RegisterWithArrangement => {
                        op = fmt::sprintf("V%s", op)
                    }
                }
                if rno >= B0 as integer and rno <= Q31 as integer and not strings::has_prefix(op, "F") {
                    op = fmt::sprintf("V%s", op)
                }
                if rno >= 0 and rno <= WZR as integer {
                    op += "W"
                }
            }
            op = op + suffix
        }
    }
    {
        let (_, ok) = try_as<Cond>(inst.args[3])
        if ok {
            {
                let (_, ok) = try_as<Reg>(inst.args[2])
                if ok {
                    (args[1], args[2]) = (args[2], args[1])
                } else {
                    (args[0], args[2]) = (args[2], args[0])
                }
            }
        }
    }
    {
        let mutable i = 0
        let mutable j = args.length() - 1
        while i < j {
            (args[i], args[j]) = (args[j], args[i])
            (i, j) = (i + 1, j - 1)
        }
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

// No need add "W" to opcode suffix.
// Opcode must be inserted in ascending order.
let no_suffix_op_set = strings::fields("\nAESD\nAESE\nAESIMC\nAESMC\nCRC32B\nCRC32CB\nCRC32CH\nCRC32CW\nCRC32CX\nCRC32H\nCRC32W\nCRC32X\nLDARB\nLDARH\nLDAXRB\nLDAXRH\nLDTRH\nLDXRB\nLDXRH\nSHA1C\nSHA1H\nSHA1M\nSHA1P\nSHA1SU0\nSHA1SU1\nSHA256H\nSHA256H2\nSHA256SU0\nSHA256SU1\n")

// floating point instructions without "F" prefix.
let f_ops_without_f_prefix = { LDP: true, STP: true }

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Imm as a => {
            return fmt::sprintf("$%d", a.imm as uint32)
        }
        Imm64 as a => {
            return fmt::sprintf("$%d", a.imm as int64)
        }
        ImmShift as a => {
            if a.shift == 0 {
                return fmt::sprintf("$%d", a.imm)
            }
            return fmt::sprintf("$(%d<<%d)", a.imm, a.shift)
        }
        PCRel as a => {
            let addr = (pc as int64) + (a as int64)
            {
                let (s, base) = symname(addr as uint64)
                if s != "" and addr as uint64 == base {
                    return fmt::sprintf("%s(SB)", s)
                }
            }
            return fmt::sprintf("%d(PC)", a / 4)
        }
        Reg as a => {
            let regenum = a as uint16
            let regno = (a as uint16) & 31
            if regenum >= B0 as uint16 and regenum <= Q31 as uint16 {
                if strings::has_prefix(inst.op.string(), "F") or strings::has_suffix(inst.op.string(), "CVTF") or f_ops_without_f_prefix[inst.op] {
                    return fmt::sprintf("F%d", regno)
                } else {
                    return fmt::sprintf("V%d", regno)
                }
            }
            return plan9gpr(a)
        }
        RegSP as a => {
            let regno = (a as uint16) & 31
            if regno == 31 {
                return "RSP"
            }
            return fmt::sprintf("R%d", regno)
        }
        RegExtshiftAmount as a => {
            let reg = plan9gpr(a.reg)
            let mutable extshift = ""
            let mutable amount = ""
            if a.ext_shift != 0 as ExtShift {
                when a.ext_shift is {
                    LSL_inner => {
                        extshift = "<<"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    LSR_inner => {
                        extshift = ">>"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    ASR_inner => {
                        extshift = "->"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    ROR_inner => {
                        extshift = "@>"
                        amount = fmt::sprintf("%d", a.amount)
                        return reg + extshift + amount
                    }
                    _ => {
                        extshift = "." + a.ext_shift.string()
                    }
                }
                if a.amount != 0 {
                    amount = fmt::sprintf("<<%d", a.amount)
                }
            }
            return reg + extshift + amount
        }
        MemImmediate as a => {
            let mutable off = ""
            let mutable base = ""
            let regno = (a.base as uint16) & 31
            if regno == 31 {
                base = "(RSP)"
            } else {
                base = fmt::sprintf("(R%d)", regno)
            }
            if a.imm != 0 and a.mode != ADDR_POST_REG {
                off = fmt::sprintf("%d", a.imm)
            } else if a.mode == ADDR_POST_REG {
                let post_r = fmt::sprintf("(R%d)", a.imm)
                return base + post_r
            }
            return off + base
        }
        MemExtend as a => {
            let mutable base = ""
            let mutable index = ""
            let regno = (a.base as uint16) & 31
            if regno == 31 {
                base = "(RSP)"
            } else {
                base = fmt::sprintf("(R%d)", regno)
            }
            let indexreg = plan9gpr(a.index)
            if a.extend == LSL_inner {
                if a.amount != 0 and not a.shift_must_be_zero {
                    index = fmt::sprintf("(%s<<%d)", indexreg, a.amount)
                } else if a.shift_must_be_zero and a.amount == 1 {
                    index = fmt::sprintf("(%s<<0)", indexreg)
                } else {
                    index = fmt::sprintf("(%s)", indexreg)
                }
            } else {
                if a.amount != 0 and not a.shift_must_be_zero {
                    index = fmt::sprintf("(%s.%s<<%d)", indexreg, a.extend.string(), a.amount)
                } else {
                    index = fmt::sprintf("(%s.%s)", indexreg, a.extend.string())
                }
            }
            return base + index
        }
        Cond => {
            when arg.string() is {
                "CS" => {
                    return "HS"
                }
                "CC" => {
                    return "LO"
                }
            }
        }
        Imm_clrex as a => {
            return fmt::sprintf("$%d", a as uint32)
        }
        Imm_dcps as a => {
            return fmt::sprintf("$%d", a as uint32)
        }
        Imm_option as a => {
            return fmt::sprintf("$%d", a as uint8)
        }
        Imm_hint as a => {
            return fmt::sprintf("$%d", a as uint8)
        }
        Imm_fp as a => {
            let mutable s: int16 = 0
            let mutable pre: int16 = 0
            let mutable numerator: int16 = 0
            let mutable denominator: int16 = 0
            let mutable result: float = 0.0
            if a.s == 0 {
                s = 1
            } else {
                s = -1
            }
            pre = s * ((16 + a.pre) as int16)
            if a.exp > 0 {
                numerator = pre << (a.exp as uint8)
                denominator = 16
            } else {
                numerator = pre
                denominator = 16 << ((-1 * a.exp) as uint8)
            }
            result = (numerator as float) / (denominator as float)
            return strings::trim_right(fmt::sprintf("$%f", result), "0")
        }
        RegisterWithArrangement as a => {
            let mutable result = a.r.string()
            let mutable arrange = a.a.string()
            let mutable c = arrange as [character]
            when c.length() is {
                3 => {
                    (c[1], c[2]) = (c[2], c[1])
                }
                4 => {
                    (c[1], c[2], c[3]) = (c[3], c[1], c[2])
                }
            }
            arrange = c as string
            result += arrange
            if a.cnt > 0 {
                result = "[" + result
                {
                    let mutable i = 1
                    while i < a.cnt as integer {
                        let cur = V0 + ((((a.r as uint16) - (V0 as uint16) + (i as uint16)) & 31) as Reg)
                        result += ", " + cur.string() + arrange
                        i += 1
                    }
                }
                result += "]"
            }
            return result
        }
        RegisterWithArrangementAndIndex as a => {
            let mutable result = a.r.string()
            let arrange = a.a.string()
            result += arrange
            if a.cnt > 1 {
                result = "[" + result
                {
                    let mutable i = 1
                    while i < a.cnt as integer {
                        let cur = V0 + ((((a.r as uint16) - (V0 as uint16) + (i as uint16)) & 31) as Reg)
                        result += ", " + cur.string() + arrange
                        i += 1
                    }
                }
                result += "]"
            }
            return fmt::sprintf("%s[%d]", result, a.index)
        }
        Systemreg as a => {
            return fmt::sprintf("$%d", (((a.op0 & 1) as uint32) << 14) | (((a.op1 & 7) as uint32) << 11) | (((a.cn & 15) as uint32) << 7) | (((a.cm & 15) as uint32) << 3) | ((a.op2 as uint32) & 7))
        }
        Imm_prfop as a => {
            if strings::contains(a.string(), "#") {
                return fmt::sprintf("$%d", a)
            }
        }
        SysOp as a => {
            let mutable result = a.op.string()
            if a.r != 0 {
                result += ", " + plan9gpr(a.r)
            }
            return result
        }
    }
    return strings::to_upper(arg.string())
}

// Convert a general-purpose register to plan9 assembly format.
function plan9gpr(r: Reg) -> string {
    let regno = (r as uint16) & 31
    if regno == 31 {
        return "ZR"
    }
    return fmt::sprintf("R%d", regno)
}
