// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/RISCV64Ops.go
module main

import fmt

const RISCV64_REG_G = 27

const RISCV64_REG_CTXT = 26

const RISCV64_REG_LR = 1

const RISCV64_REG_SP = 2

const RISCV64_REG_GP = 3

const RISCV64_REG_TP = 4

const RISCV64_REG_TMP = 31

const RISCV64_REG_ZERO = 0

function riscv64_reg_name(r: integer) -> string {
    when {
        r == RISCV64_REG_G => {
            return "g"
        }
        r == RISCV64_REG_SP => {
            return "SP"
        }
        0 <= r and r <= 31 => {
            return fmt::sprintf("X%d", r)
        }
        32 <= r and r <= 63 => {
            return fmt::sprintf("F%d", r - 32)
        }
        _ => {
            panic(fmt::sprintf("unknown register %d", r))
        }
    }
}

function init() {
    let mutable reg_names_riscv64: [string] = nil
    let mutable gp_mask = RegMask {}
    let mutable fp_mask = RegMask {}
    let mutable gpg_mask = RegMask {}
    let mutable gpsp_mask = RegMask {}
    let mutable gpspsb_mask = RegMask {}
    let mutable gpspsbg_mask = RegMask {}
    let mutable first16_mask = RegMask {}
    let mutable reg_named = ({string: RegMask})::new()
    let addreg = function(r: integer, mutable name: string) -> RegMask {
        let mask = reg_mask_at(reg_names_riscv64.length() as uint)
        if name == "" {
            name = riscv64_reg_name(r)
        }
        reg_names_riscv64 = reg_names_riscv64.appending(name)
        reg_named[name] = mask
        return mask
    }
    {
        let mutable r = 0
        while r <= 31 {
            if r == RISCV64_REG_LR {
                r += 1
                continue
            }
            let mask = addreg(r, "")
            when r is {
                RISCV64_REG_ZERO | RISCV64_REG_GP | RISCV64_REG_TP | RISCV64_REG_TMP => {
                }
                RISCV64_REG_G => {
                    gpg_mask = gpg_mask.union(mask)
                    gpspsbg_mask = gpspsbg_mask.union(mask)
                }
                RISCV64_REG_SP => {
                    gpsp_mask = gpsp_mask.union(mask)
                    gpspsb_mask = gpspsb_mask.union(mask)
                    gpspsbg_mask = gpspsbg_mask.union(mask)
                }
                _ => {
                    gp_mask = gp_mask.union(mask)
                    gpg_mask = gpg_mask.union(mask)
                    gpsp_mask = gpsp_mask.union(mask)
                    gpspsb_mask = gpspsb_mask.union(mask)
                    gpspsbg_mask = gpspsbg_mask.union(mask)
                    if r >= 5 and r < 5 + 16 {
                        first16_mask = first16_mask.union(mask)
                    }
                }
            }
            r += 1
        }
    }
    {
        let mutable r = 32
        while r <= 63 {
            let mask = addreg(r, "")
            fp_mask = fp_mask.union(mask)
            r += 1
        }
    }
    let mask = addreg(-1, "SB")
    gpspsb_mask = gpspsb_mask.union(mask)
    gpspsbg_mask = gpspsbg_mask.union(mask)
    if reg_names_riscv64.length() > 64 {
        panic("Too many RISCV64 registers")
    }
    let reg_ctxt = reg_named["X26"]
    let caller_save = gp_mask.union(fp_mask).union(reg_named["g"])
    let r5to_r6 = reg_named["X5"].union(reg_named["X6"])
    let reg_x5 = reg_named["X5"]
    let gpstore = RegInfo { inputs: [gpspsb_mask, gpsp_mask, RegMask {}] }
    let gpstore0 = RegInfo { inputs: [gpspsb_mask] }
    let gp01 = RegInfo { outputs: [gp_mask] }
    let gp11 = RegInfo { inputs: [gp_mask], outputs: [gp_mask] }
    let gp21 = RegInfo { inputs: [gp_mask, gp_mask], outputs: [gp_mask] }
    let gp22 = RegInfo { inputs: [gp_mask, gp_mask], outputs: [gp_mask, gp_mask] }
    let gpload = RegInfo { inputs: [gpspsb_mask, RegMask {}], outputs: [gp_mask] }
    let gp11sb = RegInfo { inputs: [gpspsb_mask], outputs: [gp_mask] }
    let gpxchg = RegInfo { inputs: [gpspsbg_mask, gpg_mask], outputs: [gp_mask] }
    let gpcas = RegInfo { inputs: [gpspsbg_mask, gpg_mask, gpg_mask], outputs: [gp_mask] }
    let gpatomic = RegInfo { inputs: [gpspsbg_mask, gpg_mask] }
    let fp01 = RegInfo { outputs: [fp_mask] }
    let fp11 = RegInfo { inputs: [fp_mask], outputs: [fp_mask] }
    let fp21 = RegInfo { inputs: [fp_mask, fp_mask], outputs: [fp_mask] }
    let fp31 = RegInfo { inputs: [fp_mask, fp_mask, fp_mask], outputs: [fp_mask] }
    let gpfp = RegInfo { inputs: [gp_mask], outputs: [fp_mask] }
    let fpgp = RegInfo { inputs: [fp_mask], outputs: [gp_mask] }
    let fpstore = RegInfo { inputs: [gpspsb_mask, fp_mask, RegMask {}] }
    let fpload = RegInfo { inputs: [gpspsb_mask, RegMask {}], outputs: [fp_mask] }
    let fp2gp = RegInfo { inputs: [fp_mask, fp_mask], outputs: [gp_mask] }
    let call = RegInfo { clobbers: caller_save }
    let call_closure = RegInfo { inputs: [gpsp_mask.minus(reg_x5), reg_ctxt, RegMask {}], clobbers: caller_save }
    let call_inter = RegInfo { inputs: [gp_mask.minus(reg_x5)], clobbers: caller_save }
    let riscv64ops: [OpData] = [OpData { name: "ADD", arg_length: 2, reg: gp21, asm: "ADD", commutative: true, early_ok: true }, OpData { name: "ADDI", arg_length: 1, reg: gp11sb, asm: "ADDI", aux: "Int64", early_ok: true }, OpData { name: "ADDIW", arg_length: 1, reg: gp11, asm: "ADDIW", aux: "Int64", early_ok: true }, OpData { name: "NEG", arg_length: 1, reg: gp11, asm: "NEG", early_ok: true }, OpData { name: "NEGW", arg_length: 1, reg: gp11, asm: "NEGW", early_ok: true }, OpData { name: "SUB", arg_length: 2, reg: gp21, asm: "SUB", early_ok: true }, OpData { name: "SUBW", arg_length: 2, reg: gp21, asm: "SUBW", early_ok: true }, OpData { name: "MUL", arg_length: 2, reg: gp21, asm: "MUL", commutative: true, typ: "Int64", early_ok: true }, OpData { name: "MULW", arg_length: 2, reg: gp21, asm: "MULW", commutative: true, typ: "Int32", early_ok: true }, OpData { name: "MULH", arg_length: 2, reg: gp21, asm: "MULH", commutative: true, typ: "Int64", early_ok: true }, OpData { name: "MULHU", arg_length: 2, reg: gp21, asm: "MULHU", commutative: true, typ: "UInt64", early_ok: true }, OpData { name: "LoweredMuluhilo", arg_length: 2, reg: gp22, result_not_in_args: true, early_ok: true }, OpData { name: "LoweredMuluover", arg_length: 2, reg: gp22, result_not_in_args: true, early_ok: true }, OpData { name: "DIV", arg_length: 2, reg: gp21, asm: "DIV", typ: "Int64", early_ok: true }, OpData { name: "DIVU", arg_length: 2, reg: gp21, asm: "DIVU", typ: "UInt64", early_ok: true }, OpData { name: "DIVW", arg_length: 2, reg: gp21, asm: "DIVW", typ: "Int32", early_ok: true }, OpData { name: "DIVUW", arg_length: 2, reg: gp21, asm: "DIVUW", typ: "UInt32", early_ok: true }, OpData { name: "REM", arg_length: 2, reg: gp21, asm: "REM", typ: "Int64", early_ok: true }, OpData { name: "REMU", arg_length: 2, reg: gp21, asm: "REMU", typ: "UInt64", early_ok: true }, OpData { name: "REMW", arg_length: 2, reg: gp21, asm: "REMW", typ: "Int32", early_ok: true }, OpData { name: "REMUW", arg_length: 2, reg: gp21, asm: "REMUW", typ: "UInt32", early_ok: true }, OpData {
        name: "MOVaddr",
        arg_length: 1,
        reg: gp11sb,
        asm: "MOV",
        aux: "SymOff",
        rematerializeable: true,
        sym_effect: "Addr",
        early_ok: true,
    }, OpData {
        name: "MOVDconst",
        reg: gp01,
        asm: "MOV",
        typ: "UInt64",
        aux: "Int64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVDconst",
        reg: fp01,
        asm: "MOVD",
        typ: "Float64",
        aux: "Float64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVFconst",
        reg: fp01,
        asm: "MOVF",
        typ: "Float32",
        aux: "Float32",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "MOVBload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVB",
        aux: "SymOff",
        typ: "Int8",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVH",
        aux: "SymOff",
        typ: "Int16",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVW",
        aux: "SymOff",
        typ: "Int32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDload",
        arg_length: 2,
        reg: gpload,
        asm: "MOV",
        aux: "SymOff",
        typ: "Int64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBUload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVBU",
        aux: "SymOff",
        typ: "UInt8",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHUload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVHU",
        aux: "SymOff",
        typ: "UInt16",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWUload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVWU",
        aux: "SymOff",
        typ: "UInt32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVB",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVH",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVW",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOV",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBstorezero",
        arg_length: 2,
        reg: gpstore0,
        aux: "SymOff",
        asm: "MOVB",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHstorezero",
        arg_length: 2,
        reg: gpstore0,
        aux: "SymOff",
        asm: "MOVH",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstorezero",
        arg_length: 2,
        reg: gpstore0,
        aux: "SymOff",
        asm: "MOVW",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDstorezero",
        arg_length: 2,
        reg: gpstore0,
        aux: "SymOff",
        asm: "MOV",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData { name: "MOVDreg", arg_length: 1, reg: gp11, asm: "MOV", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWUreg", arg_length: 1, reg: gp11, asm: "MOVWU", early_ok: true }, OpData {
        name: "MOVDnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp_mask], outputs: [gp_mask] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "SLL", arg_length: 2, reg: gp21, asm: "SLL", early_ok: true }, OpData { name: "SLLW", arg_length: 2, reg: gp21, asm: "SLLW", early_ok: true }, OpData { name: "SRA", arg_length: 2, reg: gp21, asm: "SRA", early_ok: true }, OpData { name: "SRAW", arg_length: 2, reg: gp21, asm: "SRAW", early_ok: true }, OpData { name: "SRL", arg_length: 2, reg: gp21, asm: "SRL", early_ok: true }, OpData { name: "SRLW", arg_length: 2, reg: gp21, asm: "SRLW", early_ok: true }, OpData { name: "SLLI", arg_length: 1, reg: gp11, asm: "SLLI", aux: "Int64", early_ok: true }, OpData { name: "SLLIW", arg_length: 1, reg: gp11, asm: "SLLIW", aux: "Int64", early_ok: true }, OpData { name: "SRAI", arg_length: 1, reg: gp11, asm: "SRAI", aux: "Int64", early_ok: true }, OpData { name: "SRAIW", arg_length: 1, reg: gp11, asm: "SRAIW", aux: "Int64", early_ok: true }, OpData { name: "SRLI", arg_length: 1, reg: gp11, asm: "SRLI", aux: "Int64", early_ok: true }, OpData { name: "SRLIW", arg_length: 1, reg: gp11, asm: "SRLIW", aux: "Int64", early_ok: true }, OpData { name: "SH1ADD", arg_length: 2, reg: gp21, asm: "SH1ADD", early_ok: true }, OpData { name: "SH2ADD", arg_length: 2, reg: gp21, asm: "SH2ADD", early_ok: true }, OpData { name: "SH3ADD", arg_length: 2, reg: gp21, asm: "SH3ADD", early_ok: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDN", arg_length: 2, reg: gp21, asm: "ANDN", early_ok: true }, OpData { name: "ANDI", arg_length: 1, reg: gp11, asm: "ANDI", aux: "Int64", early_ok: true }, OpData { name: "CLZ", arg_length: 1, reg: gp11, asm: "CLZ", early_ok: true }, OpData { name: "CLZW", arg_length: 1, reg: gp11, asm: "CLZW", early_ok: true }, OpData { name: "CPOP", arg_length: 1, reg: gp11, asm: "CPOP" }, OpData { name: "CPOPW", arg_length: 1, reg: gp11, asm: "CPOPW" }, OpData { name: "CTZ", arg_length: 1, reg: gp11, asm: "CTZ", early_ok: true }, OpData { name: "CTZW", arg_length: 1, reg: gp11, asm: "CTZW", early_ok: true }, OpData { name: "NOT", arg_length: 1, reg: gp11, asm: "NOT", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "OR", commutative: true, early_ok: true }, OpData { name: "ORN", arg_length: 2, reg: gp21, asm: "ORN", early_ok: true }, OpData { name: "ORI", arg_length: 1, reg: gp11, asm: "ORI", aux: "Int64", early_ok: true }, OpData { name: "REV8", arg_length: 1, reg: gp11, asm: "REV8", early_ok: true }, OpData { name: "ROL", arg_length: 2, reg: gp21, asm: "ROL", early_ok: true }, OpData { name: "ROLW", arg_length: 2, reg: gp21, asm: "ROLW", early_ok: true }, OpData { name: "ROR", arg_length: 2, reg: gp21, asm: "ROR", early_ok: true }, OpData { name: "RORI", arg_length: 1, reg: gp11, asm: "RORI", aux: "Int64", early_ok: true }, OpData { name: "RORIW", arg_length: 1, reg: gp11, asm: "RORIW", aux: "Int64", early_ok: true }, OpData { name: "RORW", arg_length: 2, reg: gp21, asm: "RORW", early_ok: true }, OpData { name: "XNOR", arg_length: 2, reg: gp21, asm: "XNOR", commutative: true, early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "XOR", commutative: true, early_ok: true }, OpData { name: "XORI", arg_length: 1, reg: gp11, asm: "XORI", aux: "Int64", early_ok: true }, OpData { name: "MIN", arg_length: 2, reg: gp21, asm: "MIN", commutative: true, early_ok: true }, OpData { name: "MAX", arg_length: 2, reg: gp21, asm: "MAX", commutative: true, early_ok: true }, OpData { name: "MINU", arg_length: 2, reg: gp21, asm: "MINU", commutative: true, early_ok: true }, OpData { name: "MAXU", arg_length: 2, reg: gp21, asm: "MAXU", commutative: true, early_ok: true }, OpData { name: "SEQZ", arg_length: 1, reg: gp11, asm: "SEQZ", early_ok: true }, OpData { name: "SNEZ", arg_length: 1, reg: gp11, asm: "SNEZ", early_ok: true }, OpData { name: "SLT", arg_length: 2, reg: gp21, asm: "SLT", early_ok: true }, OpData { name: "SLTI", arg_length: 1, reg: gp11, asm: "SLTI", aux: "Int64", early_ok: true }, OpData { name: "SLTU", arg_length: 2, reg: gp21, asm: "SLTU", early_ok: true }, OpData { name: "SLTIU", arg_length: 1, reg: gp11, asm: "SLTIU", aux: "Int64", early_ok: true }, OpData { name: "LoweredRound32F", arg_length: 1, reg: fp11, result_in_arg0: true, early_ok: true }, OpData { name: "LoweredRound64F", arg_length: 1, reg: fp11, result_in_arg0: true, early_ok: true }, OpData { name: "CALLstatic", arg_length: -1, reg: call, aux: "CallOff", call: true }, OpData { name: "CALLtail", arg_length: -1, reg: call, aux: "CallOff", call: true, tail_call: true }, OpData { name: "CALLtailinter", arg_length: -1, reg: call_inter, aux: "CallOff", call: true, tail_call: true }, OpData { name: "CALLclosure", arg_length: -1, reg: call_closure, aux: "CallOff", call: true }, OpData { name: "CALLinter", arg_length: -1, reg: call_inter, aux: "CallOff", call: true }, OpData {
        name: "LoweredZero",
        aux: "SizeAndAlign",
        typ: "Mem",
        arg_length: 2,
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
        reg: RegInfo { inputs: [gp_mask] },
    }, OpData {
        name: "LoweredZeroLoop",
        aux: "SizeAndAlign",
        typ: "Mem",
        arg_length: 2,
        need_int_temp: true,
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
        reg: RegInfo { inputs: [gp_mask], clobbers_arg0: true },
    }, OpData {
        name: "LoweredMove",
        aux: "SizeAndAlign",
        arg_length: 3,
        reg: RegInfo { inputs: [gp_mask.minus(reg_named["X5"]), gp_mask.minus(reg_named["X5"])], clobbers: reg_named["X5"] },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMoveLoop",
        aux: "SizeAndAlign",
        arg_length: 3,
        reg: RegInfo {
            inputs: [gp_mask.minus(r5to_r6), gp_mask.minus(r5to_r6)],
            clobbers: r5to_r6,
            clobbers_arg0: true,
            clobbers_arg1: true,
        },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "LoweredAtomicLoad8", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad32", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad64", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicStore8", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore32", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore64", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData {
        name: "LoweredAtomicExchange32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAdd32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAdd64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas32",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas64",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAnd32",
        arg_length: 3,
        reg: gpatomic,
        asm: "AMOANDW",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr32",
        arg_length: 3,
        reg: gpatomic,
        asm: "AMOORW",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredNilCheck",
        arg_length: 2,
        fault_on_nil_arg0: true,
        nil_check: true,
        reg: RegInfo { inputs: [gpsp_mask] },
    }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [reg_ctxt] } }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(gp_mask.union(reg_named["g"])).union(reg_named["X1"]), outputs: [reg_named["X24"]] },
        clobber_flags: true,
        aux: "Int64",
    }, OpData { name: "LoweredPubBarrier", arg_length: 1, asm: "FENCE", has_side_effects: true }, OpData {
        name: "LoweredPanicBoundsRR",
        arg_length: 3,
        aux: "Int64",
        reg: RegInfo { inputs: [first16_mask, first16_mask] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsRC",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first16_mask] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsCR",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first16_mask] },
        typ: "Mem",
        call: true,
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData { name: "FADDS", arg_length: 2, reg: fp21, asm: "FADDS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FSUBS", arg_length: 2, reg: fp21, asm: "FSUBS", commutative: false, typ: "Float32", early_ok: true }, OpData { name: "FMULS", arg_length: 2, reg: fp21, asm: "FMULS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FDIVS", arg_length: 2, reg: fp21, asm: "FDIVS", commutative: false, typ: "Float32", early_ok: true }, OpData { name: "FMADDS", arg_length: 3, reg: fp31, asm: "FMADDS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FMSUBS", arg_length: 3, reg: fp31, asm: "FMSUBS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FNMADDS", arg_length: 3, reg: fp31, asm: "FNMADDS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FNMSUBS", arg_length: 3, reg: fp31, asm: "FNMSUBS", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FSQRTS", arg_length: 1, reg: fp11, asm: "FSQRTS", typ: "Float32", early_ok: true }, OpData { name: "FABSS", arg_length: 1, reg: fp11, asm: "FABSS", typ: "Float32", early_ok: true }, OpData { name: "FNEGS", arg_length: 1, reg: fp11, asm: "FNEGS", typ: "Float32", early_ok: true }, OpData { name: "FMVSX", arg_length: 1, reg: gpfp, asm: "FMVSX", typ: "Float32", early_ok: true }, OpData { name: "FMVXS", arg_length: 1, reg: fpgp, asm: "FMVXS", typ: "Int32", early_ok: true }, OpData { name: "FCVTSW", arg_length: 1, reg: gpfp, asm: "FCVTSW", typ: "Float32", early_ok: true }, OpData { name: "FCVTSL", arg_length: 1, reg: gpfp, asm: "FCVTSL", typ: "Float32", early_ok: true }, OpData { name: "FCVTWS", arg_length: 1, reg: fpgp, asm: "FCVTWS", typ: "Int32", early_ok: true }, OpData { name: "FCVTLS", arg_length: 1, reg: fpgp, asm: "FCVTLS", typ: "Int64", early_ok: true }, OpData {
        name: "FMOVWload",
        arg_length: 2,
        reg: fpload,
        asm: "MOVF",
        aux: "SymOff",
        typ: "Float32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVWstore",
        arg_length: 3,
        reg: fpstore,
        asm: "MOVF",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData { name: "FEQS", arg_length: 2, reg: fp2gp, asm: "FEQS", commutative: true, early_ok: true }, OpData { name: "FNES", arg_length: 2, reg: fp2gp, asm: "FNES", commutative: true, early_ok: true }, OpData { name: "FLTS", arg_length: 2, reg: fp2gp, asm: "FLTS", early_ok: true }, OpData { name: "FLES", arg_length: 2, reg: fp2gp, asm: "FLES", early_ok: true }, OpData {
        name: "LoweredFMAXS",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMAXS",
        commutative: true,
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "LoweredFMINS",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMINS",
        commutative: true,
        typ: "Float32",
        early_ok: true,
    }, OpData { name: "FADDD", arg_length: 2, reg: fp21, asm: "FADDD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FSUBD", arg_length: 2, reg: fp21, asm: "FSUBD", commutative: false, typ: "Float64", early_ok: true }, OpData { name: "FMULD", arg_length: 2, reg: fp21, asm: "FMULD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FDIVD", arg_length: 2, reg: fp21, asm: "FDIVD", commutative: false, typ: "Float64", early_ok: true }, OpData { name: "FMADDD", arg_length: 3, reg: fp31, asm: "FMADDD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FMSUBD", arg_length: 3, reg: fp31, asm: "FMSUBD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FNMADDD", arg_length: 3, reg: fp31, asm: "FNMADDD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FNMSUBD", arg_length: 3, reg: fp31, asm: "FNMSUBD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FSQRTD", arg_length: 1, reg: fp11, asm: "FSQRTD", typ: "Float64", early_ok: true }, OpData { name: "FNEGD", arg_length: 1, reg: fp11, asm: "FNEGD", typ: "Float64", early_ok: true }, OpData { name: "FABSD", arg_length: 1, reg: fp11, asm: "FABSD", typ: "Float64", early_ok: true }, OpData { name: "FSGNJD", arg_length: 2, reg: fp21, asm: "FSGNJD", typ: "Float64", early_ok: true }, OpData { name: "FMVDX", arg_length: 1, reg: gpfp, asm: "FMVDX", typ: "Float64", early_ok: true }, OpData { name: "FMVXD", arg_length: 1, reg: fpgp, asm: "FMVXD", typ: "Int64", early_ok: true }, OpData { name: "FCVTDW", arg_length: 1, reg: gpfp, asm: "FCVTDW", typ: "Float64", early_ok: true }, OpData { name: "FCVTDL", arg_length: 1, reg: gpfp, asm: "FCVTDL", typ: "Float64", early_ok: true }, OpData { name: "FCVTWD", arg_length: 1, reg: fpgp, asm: "FCVTWD", typ: "Int32", early_ok: true }, OpData { name: "FCVTLD", arg_length: 1, reg: fpgp, asm: "FCVTLD", typ: "Int64", early_ok: true }, OpData { name: "FCVTDS", arg_length: 1, reg: fp11, asm: "FCVTDS", typ: "Float64", early_ok: true }, OpData { name: "FCVTSD", arg_length: 1, reg: fp11, asm: "FCVTSD", typ: "Float32", early_ok: true }, OpData {
        name: "FMOVDload",
        arg_length: 2,
        reg: fpload,
        asm: "MOVD",
        aux: "SymOff",
        typ: "Float64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
    }, OpData {
        name: "FMOVDstore",
        arg_length: 3,
        reg: fpstore,
        asm: "MOVD",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
    }, OpData { name: "FEQD", arg_length: 2, reg: fp2gp, asm: "FEQD", commutative: true, early_ok: true }, OpData { name: "FNED", arg_length: 2, reg: fp2gp, asm: "FNED", commutative: true, early_ok: true }, OpData { name: "FLTD", arg_length: 2, reg: fp2gp, asm: "FLTD", early_ok: true }, OpData { name: "FLED", arg_length: 2, reg: fp2gp, asm: "FLED", early_ok: true }, OpData {
        name: "LoweredFMIND",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMIND",
        commutative: true,
        typ: "Float64",
        early_ok: true,
    }, OpData {
        name: "LoweredFMAXD",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMAXD",
        commutative: true,
        typ: "Float64",
        early_ok: true,
    }, OpData { name: "FCLASSS", arg_length: 1, reg: fpgp, asm: "FCLASSS", typ: "Int64", early_ok: true }, OpData { name: "FCLASSD", arg_length: 1, reg: fpgp, asm: "FCLASSD", typ: "Int64", early_ok: true }, OpData { name: "CZEROEQZ", arg_length: 2, reg: gp21, asm: "CZEROEQZ" }, OpData { name: "CZERONEZ", arg_length: 2, reg: gp21, asm: "CZERONEZ" }]
    let riscv64blocks: [BlockData] = [
        BlockData { name: "BEQ", controls: 2 }, BlockData { name: "BNE", controls: 2 },
        BlockData { name: "BLT", controls: 2 }, BlockData { name: "BGE", controls: 2 },
        BlockData { name: "BLTU", controls: 2 }, BlockData { name: "BGEU", controls: 2 },
        BlockData { name: "BEQZ", controls: 1 }, BlockData { name: "BNEZ", controls: 1 },
        BlockData { name: "BLEZ", controls: 1 }, BlockData { name: "BGEZ", controls: 1 },
        BlockData { name: "BLTZ", controls: 1 }, BlockData { name: "BGTZ", controls: 1 }
    ]
    archs = archs.appending(Arch {
        name_field: "RISCV64",
        pkg: "cmd/internal/obj/riscv",
        genfile: "../../riscv64/ssa.go",
        ops: riscv64ops,
        blocks: riscv64blocks,
        regnames: reg_names_riscv64,
        gpregmask: gp_mask,
        fpregmask: fp_mask,
        framepointerreg: -1,
        param_int_reg_names: "X10 X11 X12 X13 X14 X15 X16 X17 X8 X9 X18 X19 X20 X21 X22 X23",
        param_float_reg_names: "F10 F11 F12 F13 F14 F15 F16 F17 F8 F9 F18 F19 F20 F21 F22 F23",
    })
}
