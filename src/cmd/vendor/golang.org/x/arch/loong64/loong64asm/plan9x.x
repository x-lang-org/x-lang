// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/loong64/loong64asm/plan9x.go
module loong64asm

import fmt
import strings

// go_syntax returns the Go assembler syntax for the instruction.
// The syntax was originally defined by Plan 9.
// The pc is the program counter of the instruction, used for
// expanding PC-relative addresses into absolute ones.
// The symname function queries the symbol table for the program
// being disassembled. Given a target address it returns the name
// and base address of the symbol containing the target, if any;
// otherwise it returns "", 0.
export function go_syntax(mutable inst: Inst, pc: uint64, mutable symname: (uint64) -> (string, uint64)) -> string {
    if symname == nil {
        symname = function(_: uint64) -> (string, uint64) {
            return ("", 0)
        }
    }
    if inst.op == 0 and inst.enc == 0 {
        return "WORD $0"
    } else if inst.op == 0 {
        return "?"
    }
    let mutable args: [string] = nil
    for a in inst.args {
        if a == nil {
            break
        }
        args = args.appending(plan9_arg(&inst, pc, symname, a))
    }
    let mutable op: string = plan9_op_map[inst.op]
    if op == "" {
        op = "Unknown " + inst.op.string()
    }
    when inst.op is {
        BSTRPICK_W | BSTRPICK_D | BSTRINS_W | BSTRINS_D => {
            let msbw = assert_as<Uimm>(inst.args[2])
            let lsbw = assert_as<Uimm>(inst.args[3])
            if inst.op == BSTRPICK_D and msbw.imm == 15 and lsbw.imm == 0 {
                op = "MOVHU"
                args = args[1..<2].extend(args[0..<1])
            } else {
                (args[0], args[2], args[3]) = (args[2], args[3], args[0])
            }
        }
        BCNEZ | BCEQZ => {
            args = args[1..<2]
        }
        BEQ | BNE => {
            let rj = assert_as<Reg>(inst.args[0])
            let rd = assert_as<Reg>(inst.args[1])
            if rj == rd and inst.op == BEQ {
                op = "JMP"
                args = args[2..]
            } else if rj == R0 {
                args = args[1..]
            } else if rd == R0 {
                args = args[..<1].extend(args[2..])
            }
        }
        BEQZ | BNEZ => {
            if assert_as<Reg>(inst.args[0]) == R0 and inst.op == BEQ {
                op = "JMP"
                args = args[1..]
            }
        }
        BLT | BLTU | BGE | BGEU => {
            let rj = assert_as<Reg>(inst.args[0])
            let rd = assert_as<Reg>(inst.args[1])
            if rj == rd and (inst.op == BGE or inst.op == BGEU) {
                op = "JMP"
                args = args[2..]
            } else if rj == R0 {
                when inst.op is {
                    BGE => {
                        op = "BLEZ"
                    }
                    BLT => {
                        op = "BGTZ"
                    }
                }
                args = args[1..]
            } else if rd == R0 {
                if not strings::has_suffix(op, "U") {
                    op += "Z"
                }
                args = args[..<1].extend(args[2..])
            }
        }
        JIRL => {
            let rd = assert_as<Reg>(inst.args[0])
            let rj = assert_as<Reg>(inst.args[1])
            let regno = (rj as uint16) & 31
            let off = (assert_as<OffsetSimm>(inst.args[2])).imm
            if rd == R0 and rj == R1 and off == 0 {
                return fmt::sprintf("RET")
            } else if rd == R0 and off == 0 {
                return fmt::sprintf("JMP (R%d)", regno)
            } else if rd == R0 {
                return fmt::sprintf("JMP %d(R%d)", off, regno)
            }
            return fmt::sprintf("CALL (R%d)", regno)
        }
        LD_B | LD_H | LD_W | LD_D | LD_BU | LD_HU | LD_WU | LL_W | LL_D | ST_B | ST_H | ST_W | ST_D | SC_W | SC_D | FLD_S | FLD_D | FST_S | FST_D => {
            let mutable off: int32 = 0
            when inst.args[2] is {
                Simm16 as a => {
                    off = signum_conv_int32(a.imm as int32, a.width)
                }
                Simm32 as a => {
                    off = signum_conv_int32(a.imm as int32, a.width) >> 2
                }
            }
            let iop = strings::to_upper(inst.op.string())
            if strings::has_prefix(iop, "L") or strings::has_prefix(iop, "FL") {
                return fmt::sprintf("%s %d(%s), %s", op, off, args[1], args[0])
            }
            return fmt::sprintf("%s %s, %d(%s)", op, args[0], off, args[1])
        }
        LDX_B | LDX_H | LDX_W | LDX_D | LDX_BU | LDX_HU | LDX_WU | FLDX_S | FLDX_D | STX_B | STX_H | STX_W | STX_D | FSTX_S | FSTX_D => {
            let iop = strings::to_upper(inst.op.string())
            if strings::has_prefix(iop, "L") or strings::has_prefix(iop, "FL") {
                return fmt::sprintf("%s (%s)(%s), %s", op, args[1], args[2], args[0])
            }
            return fmt::sprintf("%s %s, (%s)(%s)", op, args[0], args[1], args[2])
        }
        AMADD_B | AMADD_D | AMADD_DB_B | AMADD_DB_D | AMADD_DB_H | AMADD_DB_W | AMADD_H | AMADD_W | AMAND_D | AMAND_DB_D | AMAND_DB_W | AMAND_W | AMCAS_B | AMCAS_D | AMCAS_DB_B | AMCAS_DB_D | AMCAS_DB_H | AMCAS_DB_W | AMCAS_H | AMCAS_W | AMMAX_D | AMMAX_DB_D | AMMAX_DB_DU | AMMAX_DB_W | AMMAX_DB_WU | AMMAX_DU | AMMAX_W | AMMAX_WU | AMMIN_D | AMMIN_DB_D | AMMIN_DB_DU | AMMIN_DB_W | AMMIN_DB_WU | AMMIN_DU | AMMIN_W | AMMIN_WU | AMOR_D | AMOR_DB_D | AMOR_DB_W | AMOR_W | AMSWAP_B | AMSWAP_D | AMSWAP_DB_B | AMSWAP_DB_D | AMSWAP_DB_H | AMSWAP_DB_W | AMSWAP_H | AMSWAP_W | AMXOR_D | AMXOR_DB_D | AMXOR_DB_W | AMXOR_W => {
            return fmt::sprintf("%s %s, (%s), %s", op, args[1], args[2], args[0])
        }
        _ => {
            {
                let mutable i = 0
                let mutable j = args.length() - 1
                while i < j {
                    (args[i], args[j]) = (args[j], args[i])
                    (i, j) = (i + 1, j - 1)
                }
            }
            when args.length() is {
                0 | 1 => {
                    if inst.op != B and inst.op != BL {
                        return op
                    }
                }
                3 => {
                    when inst.args[0] is {
                        Reg as a0 => {
                            let rj = assert_as<Reg>(inst.args[1])
                            if a0 == rj and a0 != R0 {
                                args = args[0..<2]
                            }
                        }
                    }
                    when inst.op is {
                        SUB_W | SUB_D | ADDI_W | ADDI_D | ORI => {
                            let rj = assert_as<Reg>(inst.args[1])
                            if rj == R0 {
                                args = args[0..<1].extend(args[2..])
                                if inst.op == SUB_W {
                                    op = "NEGW"
                                } else if inst.op == SUB_D {
                                    op = "NEGV"
                                } else {
                                    op = "MOVW"
                                }
                            }
                        }
                        ANDI => {
                            let ui12 = assert_as<Uimm>(inst.args[2])
                            if ui12.imm == 0xff as uint32 {
                                op = "MOVBU"
                                args = args[1..]
                            } else if ui12.imm == 0 and assert_as<Reg>(inst.args[0]) == R0 and assert_as<Reg>(inst.args[1]) == R0 {
                                return "NOOP"
                            }
                        }
                        SLL_W | OR => {
                            let rk = assert_as<Reg>(inst.args[2])
                            if rk == R0 {
                                args = args[1..]
                                if inst.op == SLL_W {
                                    op = "MOVW"
                                } else {
                                    op = "MOVV"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if args != nil {
        op += " " + strings::join(args, ", ")
    }
    return op
}

function plan9_arg(inst: &Inst, pc: uint64, symname: (uint64) -> (string, uint64), arg: Arg) -> string {
    when arg is {
        Reg as a => {
            let regenum = a as uint16
            let regno = (a as uint16) & 0x1f
            if regenum >= R0 as uint16 and regenum <= R31 as uint16 {
                return fmt::sprintf("R%d", regno)
            } else {
                return fmt::sprintf("F%d", regno)
            }
        }
        Fcsr as a => {
            let regno = (a as uint8) & 0x1f
            return fmt::sprintf("FCSR%d", regno)
        }
        Fcc as a => {
            let regno = (a as uint8) & 0x1f
            return fmt::sprintf("FCC%d", regno)
        }
        Uimm as a => {
            return fmt::sprintf("$%d", a.imm)
        }
        Simm16 as a => {
            let si16 = signum_conv_int32(a.imm as int32, a.width)
            return fmt::sprintf("$%d", si16)
        }
        Simm32 as a => {
            let si32 = signum_conv_int32(a.imm, a.width)
            return fmt::sprintf("$%d", si32)
        }
        OffsetSimm as a => {
            let offs = offs_conv_int32(a.imm, a.width)
            if inst.op == B or inst.op == BL {
                let addr = (pc as int64) + (a.imm as int64)
                {
                    let (s, base) = symname(addr as uint64)
                    if s != "" and addr as uint64 == base {
                        return fmt::sprintf("%s(SB)", s)
                    }
                }
            }
            return fmt::sprintf("%d(PC)", offs >> 2)
        }
        SaSimm as a => {
            return fmt::sprintf("$%d", a)
        }
        CodeSimm as a => {
            return fmt::sprintf("$%d", a)
        }
    }
    return strings::to_upper(arg.string())
}

function signum_conv_int32(imm: int32, width: uint8) -> int32 {
    let active = ((1 << width) as uint32) - 1
    let mutable signum = (imm as uint32) & active
    if (signum >> (width - 1)) & 0x1 == 1 {
        signum |= ~active
    }
    return signum as int32
}

function offs_conv_int32(imm: int32, width: uint8) -> int32 {
    let rel_width = width + 2
    return signum_conv_int32(imm, rel_width)
}

let plan9_op_map = {
    ADD_W: "ADD",
    ADD_D: "ADDV",
    SUB_W: "SUB",
    SUB_D: "SUBV",
    ADDI_W: "ADD",
    ADDI_D: "ADDV",
    LU12_I_W: "LU12IW",
    LU32_I_D: "LU32ID",
    LU52_I_D: "LU52ID",
    SLT: "SGT",
    SLTU: "SGTU",
    SLTI: "SGT",
    SLTUI: "SGTU",
    PCADDU12_I: "PCADDU12I",
    PCALAU12_I: "PCALAU12I",
    AND: "AND",
    OR: "OR",
    NOR: "NOR",
    XOR: "XOR",
    ANDI: "AND",
    ORI: "OR",
    XORI: "XOR",
    MUL_W: "MUL",
    MULH_W: "MULH",
    MULH_WU: "MULHU",
    MUL_D: "MULV",
    MULH_D: "MULHV",
    MULH_DU: "MULHVU",
    DIV_W: "DIV",
    DIV_WU: "DIVU",
    DIV_D: "DIVV",
    DIV_DU: "DIVVU",
    MOD_W: "REM",
    MOD_WU: "REMU",
    MOD_D: "REMV",
    MOD_DU: "REMVU",
    SLL_W: "SLL",
    SRL_W: "SRL",
    SRA_W: "SRA",
    ROTR_W: "ROTR",
    SLL_D: "SLLV",
    SRL_D: "SRLV",
    SRA_D: "SRAV",
    ROTR_D: "ROTRV",
    SLLI_W: "SLL",
    SRLI_W: "SRL",
    SRAI_W: "SRA",
    ROTRI_W: "ROTR",
    SLLI_D: "SLLV",
    SRLI_D: "SRLV",
    SRAI_D: "SRAV",
    ROTRI_D: "ROTRV",
    EXT_W_B: "?",
    EXT_W_H: "?",
    BITREV_W: "BITREVW",
    BITREV_D: "BITREVV",
    CLO_W: "CLOW",
    CLO_D: "CLOV",
    CLZ_W: "CLZW",
    CLZ_D: "CLZV",
    CTO_W: "CTOW",
    CTO_D: "CTOV",
    CTZ_W: "CTZW",
    CTZ_D: "CTZV",
    REVB_2_H: "REVB2H",
    REVB_2_W: "REVB2W",
    REVB_4_H: "REVB4H",
    REVB_D: "REVBV",
    BSTRPICK_W: "BSTRPICKW",
    BSTRPICK_D: "BSTRPICKV",
    BSTRINS_W: "BSTRINSW",
    BSTRINS_D: "BSTRINSV",
    MASKEQZ: "MASKEQZ",
    MASKNEZ: "MASKNEZ",
    BCNEZ: "BFPT",
    BCEQZ: "BFPF",
    BEQ: "BEQ",
    BNE: "BNE",
    BEQZ: "BEQ",
    BNEZ: "BNE",
    BLT: "BLT",
    BLTU: "BLTU",
    BGE: "BGE",
    BGEU: "BGEU",
    B: "JMP",
    BL: "CALL",
    LD_B: "MOVB",
    LD_H: "MOVH",
    LD_W: "MOVW",
    LD_D: "MOVV",
    LD_BU: "MOVBU",
    LD_HU: "MOVHU",
    LD_WU: "MOVWU",
    ST_B: "MOVB",
    ST_H: "MOVH",
    ST_W: "MOVW",
    ST_D: "MOVV",
    LDX_B: "MOVB",
    LDX_BU: "MOVBU",
    LDX_D: "MOVV",
    LDX_H: "MOVH",
    LDX_HU: "MOVHU",
    LDX_W: "MOVW",
    LDX_WU: "MOVWU",
    STX_B: "MOVB",
    STX_D: "MOVV",
    STX_H: "MOVH",
    STX_W: "MOVW",
    AMADD_B: "AMADDB",
    AMADD_D: "AMADDV",
    AMADD_DB_B: "AMADDDBB",
    AMADD_DB_D: "AMADDDBV",
    AMADD_DB_H: "AMADDDBH",
    AMADD_DB_W: "AMADDDBW",
    AMADD_H: "AMADDH",
    AMADD_W: "AMADDW",
    AMAND_D: "AMANDV",
    AMAND_DB_D: "AMANDDBV",
    AMAND_DB_W: "AMANDDBW",
    AMAND_W: "AMANDW",
    AMCAS_B: "AMCASB",
    AMCAS_D: "AMCASV",
    AMCAS_DB_B: "AMCASDBB",
    AMCAS_DB_D: "AMCASDBV",
    AMCAS_DB_H: "AMCASDBH",
    AMCAS_DB_W: "AMCASDBW",
    AMCAS_H: "AMCASH",
    AMCAS_W: "AMCASW",
    AMMAX_D: "AMMAXV",
    AMMAX_DB_D: "AMMAXDBV",
    AMMAX_DB_DU: "AMMAXDBVU",
    AMMAX_DB_W: "AMMAXDBW",
    AMMAX_DB_WU: "AMMAXDBWU",
    AMMAX_DU: "AMMAXVU",
    AMMAX_W: "AMMAXW",
    AMMAX_WU: "AMMAXWU",
    AMMIN_D: "AMMINV",
    AMMIN_DB_D: "AMMINDBV",
    AMMIN_DB_DU: "AMMINDBVU",
    AMMIN_DB_W: "AMMINDBW",
    AMMIN_DB_WU: "AMMINDBWU",
    AMMIN_DU: "AMMINVU",
    AMMIN_W: "AMMINW",
    AMMIN_WU: "AMMINWU",
    AMOR_D: "AMORV",
    AMOR_DB_D: "AMORDBV",
    AMOR_DB_W: "AMORDBW",
    AMOR_W: "AMORW",
    AMSWAP_B: "AMSWAPB",
    AMSWAP_D: "AMSWAPV",
    AMSWAP_DB_B: "AMSWAPDBB",
    AMSWAP_DB_D: "AMSWAPDBV",
    AMSWAP_DB_H: "AMSWAPDBH",
    AMSWAP_DB_W: "AMSWAPDBW",
    AMSWAP_H: "AMSWAPH",
    AMSWAP_W: "AMSWAPW",
    AMXOR_D: "AMXORV",
    AMXOR_DB_D: "AMXORDBV",
    AMXOR_DB_W: "AMXORDBW",
    AMXOR_W: "AMXORW",
    LL_W: "LL",
    LL_D: "LLV",
    SC_W: "SC",
    SC_D: "SCV",
    CRCC_W_B_W: "CRCCWBW",
    CRCC_W_D_W: "CRCCWVW",
    CRCC_W_H_W: "CRCCWHW",
    CRCC_W_W_W: "CRCCWWW",
    CRC_W_B_W: "CRCWBW",
    CRC_W_D_W: "CRCWVW",
    CRC_W_H_W: "CRCWHW",
    CRC_W_W_W: "CRCWWW",
    DBAR: "DBAR",
    SYSCALL: "SYSCALL",
    BREAK: "BREAK",
    RDTIMEL_W: "RDTIMELW",
    RDTIMEH_W: "RDTIMEHW",
    RDTIME_D: "RDTIMED",
    CPUCFG: "CPUCFG",
    FADD_S: "ADDF",
    FADD_D: "ADDD",
    FSUB_S: "SUBF",
    FSUB_D: "SUBD",
    FMUL_S: "MULF",
    FMUL_D: "MULD",
    FDIV_S: "DIVF",
    FDIV_D: "DIVD",
    FMSUB_S: "FMSUBF",
    FMSUB_D: "FMSUBD",
    FMADD_S: "FMADDF",
    FMADD_D: "FMADDD",
    FNMADD_S: "FNMADDF",
    FNMADD_D: "FNMADDD",
    FNMSUB_S: "FNMSUBF",
    FNMSUB_D: "FNMSUBD",
    FABS_S: "ABSF",
    FABS_D: "ABSD",
    FNEG_S: "NEGF",
    FNEG_D: "NEGD",
    FSQRT_S: "SQRTF",
    FSQRT_D: "SQRTD",
    FCOPYSIGN_S: "FCOPYSGF",
    FCOPYSIGN_D: "FCOPYSGD",
    FMAX_S: "FMAXF",
    FMAX_D: "FMAXD",
    FMIN_S: "FMINF",
    FMIN_D: "FMIND",
    FCLASS_S: "FCLASSF",
    FCLASS_D: "FCLASSD",
    FCMP_CEQ_S: "CMPEQF",
    FCMP_CEQ_D: "CMPEQD",
    FCMP_SLE_S: "CMPGEF",
    FCMP_SLE_D: "CMPGED",
    FCMP_SLT_S: "CMPGTF",
    FCMP_SLT_D: "CMPGTD",
    FCVT_D_S: "MOVFD",
    FCVT_S_D: "MOVDF",
    FFINT_S_W: "FFINTFW",
    FFINT_S_L: "FFINTFV",
    FFINT_D_W: "FFINTDW",
    FFINT_D_L: "FFINTDV",
    FTINTRM_L_D: "FTINTRMVD",
    FTINTRM_L_S: "FTINTRMVF",
    FTINTRM_W_D: "FTINTRMWD",
    FTINTRM_W_S: "FTINTRMWF",
    FTINTRNE_L_D: "FTINTRNEVD",
    FTINTRNE_L_S: "FTINTRNEVF",
    FTINTRNE_W_D: "FTINTRNEWD",
    FTINTRNE_W_S: "FTINTRNEWF",
    FTINTRP_L_D: "FTINTRPVD",
    FTINTRP_L_S: "FTINTRPVF",
    FTINTRP_W_D: "FTINTRPWD",
    FTINTRP_W_S: "FTINTRPWF",
    FTINTRZ_L_D: "FTINTRZVD",
    FTINTRZ_L_S: "FTINTRZVF",
    FTINTRZ_W_D: "FTINTRZWD",
    FTINTRZ_W_S: "FTINTRZWF",
    FTINT_L_D: "FTINTVD",
    FTINT_L_S: "FTINTVF",
    FTINT_W_D: "FTINTWD",
    FTINT_W_S: "FTINTWF",
    FRINT_S: "FRINTS",
    FRINT_D: "FRINTD",
    FMOV_S: "MOVF",
    FMOV_D: "MOVD",
    MOVGR2_FR_W: "MOVW",
    MOVGR2_FR_D: "MOVV",
    MOVFR2_GR_S: "MOVW",
    MOVFR2_GR_D: "MOVV",
    MOVGR2_CF: "MOVV",
    MOVCF2_GR: "MOVV",
    MOVFCSR2_GR: "MOVV",
    MOVGR2_FCSR: "MOVV",
    MOVFR2_CF: "MOVV",
    MOVCF2_FR: "MOVV",
    FLD_S: "MOVF",
    FLD_D: "MOVD",
    FST_S: "MOVF",
    FST_D: "MOVD",
    FLDX_S: "MOVF",
    FLDX_D: "MOVD",
    FSTX_S: "MOVF",
    FSTX_D: "MOVD",
}
