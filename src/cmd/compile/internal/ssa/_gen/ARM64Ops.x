// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/ARM64Ops.go
module main

import strings

// Note: registers not used in regalloc are not included in this list,
// so that regmask stays within int64
// Be careful when hand coding regmasks.
let reg_names_arm64 = [
    "R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
    "R14", "R15", "R16", "R17", "R19", "R20", "R21", "R22", "R23", "R24", "R25", "R26", "g",
    "R29", "R30", "ZERO", "SP", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9",
    "F10", "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21", "F22",
    "F23", "F24", "F25", "F26", "F27", "F28", "F29", "F30", "F31", "SB"
]

function init() {
    if reg_names_arm64.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_arm64 {
        num[name] = i
    }
    let build_reg = function(s: string) -> RegMask {
        let mutable m = RegMask {}
        for r in strings::split(s, " ") {
            {
                let (n, ok) = num[r]
                if ok {
                    m = m.add_reg(n as uint)
                    continue
                }
            }
            panic("register " + r + " not found")
        }
        return m
    }
    let gp = build_reg("R0 R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R19 R20 R21 R22 R23 R24 R25 R26 R30")
    let gpg = gp.union(build_reg("g"))
    let gpsp = gp.union(build_reg("SP"))
    let gpspg = gpg.union(build_reg("SP"))
    let gpspsbg = gpspg.union(build_reg("SB"))
    let fp = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15 F16 F17 F18 F19 F20 F21 F22 F23 F24 F25 F26 F27 F28 F29 F30 F31")
    let caller_save = gp.union(fp).union(build_reg("g"))
    let r25 = build_reg("R25")
    let r24to25 = build_reg("R24 R25")
    let f16to17 = build_reg("F16 F17")
    let rz = build_reg("ZERO")
    let first16 = build_reg("R0 R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp0flags1 = RegInfo { inputs: [RegMask {}], outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11sp = RegInfo { inputs: [gpspg], outputs: [gp] }
    let gp1flags = RegInfo { inputs: [gpg] }
    let gp1flagsflags = RegInfo { inputs: [gpg] }
    let gp1flags1 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11flags = RegInfo { inputs: [gpg], outputs: [gp, RegMask {}] }
    let gp21 = RegInfo { inputs: [gpg, gpg], outputs: [gp] }
    let gp21nog = RegInfo { inputs: [gp, gp], outputs: [gp] }
    let gp21flags = RegInfo { inputs: [gp, gp], outputs: [gp, RegMask {}] }
    let gp2flags = RegInfo { inputs: [gpg, gpg] }
    let gp2flagsflags = RegInfo { inputs: [gpg, gpg] }
    let gp2flags1 = RegInfo { inputs: [gp, gp], outputs: [gp] }
    let gp2flags1flags = RegInfo { inputs: [gp, gp, RegMask {}], outputs: [gp, RegMask {}] }
    let gp2load = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gp31 = RegInfo { inputs: [gpg, gpg, gpg], outputs: [gp] }
    let gpload = RegInfo { inputs: [gpspsbg], outputs: [gp] }
    let gpload2 = RegInfo { inputs: [gpspsbg], outputs: [gpg, gpg] }
    let gpstore = RegInfo { inputs: [gpspsbg, gpg.union(rz)] }
    let gpstore2 = RegInfo { inputs: [gpspsbg, gpg.union(rz), gpg.union(rz)] }
    let gpxchg = RegInfo { inputs: [gpspsbg, gpg.union(rz)], outputs: [gp] }
    let gpcas = RegInfo { inputs: [gpspsbg, gpg.union(rz), gpg.union(rz)], outputs: [gp] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp] }
    let fpgpfp = RegInfo { inputs: [fp, gp], outputs: [fp] }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp] }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp31 = RegInfo { inputs: [fp, fp, fp], outputs: [fp] }
    let fp2flags = RegInfo { inputs: [fp, fp] }
    let fp1flags = RegInfo { inputs: [fp] }
    let fpload = RegInfo { inputs: [gpspsbg], outputs: [fp] }
    let fpload2 = RegInfo { inputs: [gpspsbg], outputs: [fp, fp] }
    let fp2load = RegInfo { inputs: [gpspsbg, gpg], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gpspsbg, fp] }
    let fpstoreidx = RegInfo { inputs: [gpspsbg, gpg, fp] }
    let fpstore2 = RegInfo { inputs: [gpspsbg, fp, fp] }
    let readflags = RegInfo { inputs: nil, outputs: [gp] }
    let prefreg = RegInfo { inputs: [gpspsbg] }
    let ops: [OpData] = [OpData { name: "ADCSflags", arg_length: 3, reg: gp2flags1flags, typ: "(UInt64,Flags)", asm: "ADCS", commutative: true }, OpData { name: "ADCzerocarry", arg_length: 1, reg: gp0flags1, typ: "UInt64", asm: "ADC", early_ok: true }, OpData { name: "ADD", arg_length: 2, reg: gp21, asm: "ADD", commutative: true, early_ok: true }, OpData { name: "ADDconst", arg_length: 1, reg: gp11sp, asm: "ADD", aux: "Int64", early_ok: true }, OpData { name: "ADDSconstflags", arg_length: 1, reg: gp11flags, typ: "(UInt64,Flags)", asm: "ADDS", aux: "Int64" }, OpData { name: "ADDSflags", arg_length: 2, reg: gp21flags, typ: "(UInt64,Flags)", asm: "ADDS", commutative: true }, OpData { name: "SUB", arg_length: 2, reg: gp21, asm: "SUB", early_ok: true }, OpData { name: "SUBconst", arg_length: 1, reg: gp11, asm: "SUB", aux: "Int64", early_ok: true }, OpData { name: "SBCSflags", arg_length: 3, reg: gp2flags1flags, typ: "(UInt64,Flags)", asm: "SBCS" }, OpData { name: "SUBSflags", arg_length: 2, reg: gp21flags, typ: "(UInt64,Flags)", asm: "SUBS" }, OpData { name: "MUL", arg_length: 2, reg: gp21, asm: "MUL", commutative: true, early_ok: true }, OpData { name: "MULW", arg_length: 2, reg: gp21, asm: "MULW", commutative: true, early_ok: true }, OpData { name: "MNEG", arg_length: 2, reg: gp21, asm: "MNEG", commutative: true, early_ok: true }, OpData { name: "MNEGW", arg_length: 2, reg: gp21, asm: "MNEGW", commutative: true, early_ok: true }, OpData { name: "MULH", arg_length: 2, reg: gp21, asm: "SMULH", commutative: true, early_ok: true }, OpData { name: "UMULH", arg_length: 2, reg: gp21, asm: "UMULH", commutative: true, early_ok: true }, OpData { name: "MULL", arg_length: 2, reg: gp21, asm: "SMULL", commutative: true, early_ok: true }, OpData { name: "UMULL", arg_length: 2, reg: gp21, asm: "UMULL", commutative: true, early_ok: true }, OpData { name: "DIV", arg_length: 2, reg: gp21, asm: "SDIV", early_ok: true }, OpData { name: "UDIV", arg_length: 2, reg: gp21, asm: "UDIV", early_ok: true }, OpData { name: "DIVW", arg_length: 2, reg: gp21, asm: "SDIVW", early_ok: true }, OpData { name: "UDIVW", arg_length: 2, reg: gp21, asm: "UDIVW", early_ok: true }, OpData { name: "MOD", arg_length: 2, reg: gp21, asm: "REM", early_ok: true }, OpData { name: "UMOD", arg_length: 2, reg: gp21, asm: "UREM", early_ok: true }, OpData { name: "MODW", arg_length: 2, reg: gp21, asm: "REMW", early_ok: true }, OpData { name: "UMODW", arg_length: 2, reg: gp21, asm: "UREMW", early_ok: true }, OpData { name: "FADDS", arg_length: 2, reg: fp21, asm: "FADDS", commutative: true, early_ok: true }, OpData { name: "FADDD", arg_length: 2, reg: fp21, asm: "FADDD", commutative: true, early_ok: true }, OpData { name: "FSUBS", arg_length: 2, reg: fp21, asm: "FSUBS", early_ok: true }, OpData { name: "FSUBD", arg_length: 2, reg: fp21, asm: "FSUBD", early_ok: true }, OpData { name: "FMULS", arg_length: 2, reg: fp21, asm: "FMULS", commutative: true, early_ok: true }, OpData { name: "FMULD", arg_length: 2, reg: fp21, asm: "FMULD", commutative: true, early_ok: true }, OpData { name: "FNMULS", arg_length: 2, reg: fp21, asm: "FNMULS", commutative: true, early_ok: true }, OpData { name: "FNMULD", arg_length: 2, reg: fp21, asm: "FNMULD", commutative: true, early_ok: true }, OpData { name: "FDIVS", arg_length: 2, reg: fp21, asm: "FDIVS", early_ok: true }, OpData { name: "FDIVD", arg_length: 2, reg: fp21, asm: "FDIVD", early_ok: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDconst", arg_length: 1, reg: gp11, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "ORR", commutative: true, early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "ORR", aux: "Int64", early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "EOR", commutative: true, early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "EOR", aux: "Int64", early_ok: true }, OpData { name: "BIC", arg_length: 2, reg: gp21, asm: "BIC", early_ok: true }, OpData { name: "EON", arg_length: 2, reg: gp21, asm: "EON", early_ok: true }, OpData { name: "ORN", arg_length: 2, reg: gp21, asm: "ORN", early_ok: true }, OpData { name: "MVN", arg_length: 1, reg: gp11, asm: "MVN", early_ok: true }, OpData { name: "NEG", arg_length: 1, reg: gp11, asm: "NEG", early_ok: true }, OpData { name: "NEGSflags", arg_length: 1, reg: gp11flags, typ: "(UInt64,Flags)", asm: "NEGS" }, OpData { name: "NGCzerocarry", arg_length: 1, reg: gp0flags1, typ: "UInt64", asm: "NGC", early_ok: true }, OpData { name: "FABSD", arg_length: 1, reg: fp11, asm: "FABSD", early_ok: true }, OpData { name: "FABSS", arg_length: 1, reg: fp11, asm: "FABSS", early_ok: true }, OpData { name: "FNEGS", arg_length: 1, reg: fp11, asm: "FNEGS", early_ok: true }, OpData { name: "FNEGD", arg_length: 1, reg: fp11, asm: "FNEGD", early_ok: true }, OpData { name: "FSQRTD", arg_length: 1, reg: fp11, asm: "FSQRTD", early_ok: true }, OpData { name: "FSQRTS", arg_length: 1, reg: fp11, asm: "FSQRTS", early_ok: true }, OpData { name: "FMIND", arg_length: 2, reg: fp21, asm: "FMIND", early_ok: true }, OpData { name: "FMINS", arg_length: 2, reg: fp21, asm: "FMINS", early_ok: true }, OpData { name: "FMAXD", arg_length: 2, reg: fp21, asm: "FMAXD", early_ok: true }, OpData { name: "FMAXS", arg_length: 2, reg: fp21, asm: "FMAXS", early_ok: true }, OpData { name: "REV", arg_length: 1, reg: gp11, asm: "REV", early_ok: true }, OpData { name: "REVW", arg_length: 1, reg: gp11, asm: "REVW", early_ok: true }, OpData { name: "REV16", arg_length: 1, reg: gp11, asm: "REV16", early_ok: true }, OpData { name: "REV16W", arg_length: 1, reg: gp11, asm: "REV16W", early_ok: true }, OpData { name: "RBIT", arg_length: 1, reg: gp11, asm: "RBIT", early_ok: true }, OpData { name: "RBITW", arg_length: 1, reg: gp11, asm: "RBITW", early_ok: true }, OpData { name: "CLZ", arg_length: 1, reg: gp11, asm: "CLZ", early_ok: true }, OpData { name: "CLZW", arg_length: 1, reg: gp11, asm: "CLZW", early_ok: true }, OpData { name: "VCNT", arg_length: 1, reg: fp11, asm: "VCNT", early_ok: true }, OpData { name: "VUADDLV", arg_length: 1, reg: fp11, asm: "VUADDLV", early_ok: true }, OpData { name: "LoweredRound32F", arg_length: 1, reg: fp11, result_in_arg0: true, zero_width: true, early_ok: true }, OpData { name: "LoweredRound64F", arg_length: 1, reg: fp11, result_in_arg0: true, zero_width: true, early_ok: true }, OpData { name: "FMADDS", arg_length: 3, reg: fp31, asm: "FMADDS", early_ok: true }, OpData { name: "FMADDD", arg_length: 3, reg: fp31, asm: "FMADDD", early_ok: true }, OpData { name: "FNMADDS", arg_length: 3, reg: fp31, asm: "FNMADDS", early_ok: true }, OpData { name: "FNMADDD", arg_length: 3, reg: fp31, asm: "FNMADDD", early_ok: true }, OpData { name: "FMSUBS", arg_length: 3, reg: fp31, asm: "FMSUBS", early_ok: true }, OpData { name: "FMSUBD", arg_length: 3, reg: fp31, asm: "FMSUBD", early_ok: true }, OpData { name: "FNMSUBS", arg_length: 3, reg: fp31, asm: "FNMSUBS", early_ok: true }, OpData { name: "FNMSUBD", arg_length: 3, reg: fp31, asm: "FNMSUBD", early_ok: true }, OpData { name: "MADD", arg_length: 3, reg: gp31, asm: "MADD", early_ok: true }, OpData { name: "MADDW", arg_length: 3, reg: gp31, asm: "MADDW", early_ok: true }, OpData { name: "MSUB", arg_length: 3, reg: gp31, asm: "MSUB", early_ok: true }, OpData { name: "MSUBW", arg_length: 3, reg: gp31, asm: "MSUBW", early_ok: true }, OpData { name: "SLL", arg_length: 2, reg: gp21, asm: "LSL", early_ok: true }, OpData { name: "SLLconst", arg_length: 1, reg: gp11, asm: "LSL", aux: "Int64", early_ok: true }, OpData { name: "SRL", arg_length: 2, reg: gp21, asm: "LSR", early_ok: true }, OpData { name: "SRLconst", arg_length: 1, reg: gp11, asm: "LSR", aux: "Int64", early_ok: true }, OpData { name: "SRA", arg_length: 2, reg: gp21, asm: "ASR", early_ok: true }, OpData { name: "SRAconst", arg_length: 1, reg: gp11, asm: "ASR", aux: "Int64", early_ok: true }, OpData { name: "ROR", arg_length: 2, reg: gp21, asm: "ROR", early_ok: true }, OpData { name: "RORW", arg_length: 2, reg: gp21, asm: "RORW", early_ok: true }, OpData { name: "RORconst", arg_length: 1, reg: gp11, asm: "ROR", aux: "Int64", early_ok: true }, OpData { name: "RORWconst", arg_length: 1, reg: gp11, asm: "RORW", aux: "Int64", early_ok: true }, OpData { name: "EXTRconst", arg_length: 2, reg: gp21, asm: "EXTR", aux: "Int64", early_ok: true }, OpData { name: "EXTRWconst", arg_length: 2, reg: gp21, asm: "EXTRW", aux: "Int64", early_ok: true }, OpData { name: "CMP", arg_length: 2, reg: gp2flags, asm: "CMP", typ: "Flags" }, OpData { name: "CMPconst", arg_length: 1, reg: gp1flags, asm: "CMP", aux: "Int64", typ: "Flags" }, OpData { name: "CMPW", arg_length: 2, reg: gp2flags, asm: "CMPW", typ: "Flags" }, OpData { name: "CMPWconst", arg_length: 1, reg: gp1flags, asm: "CMPW", aux: "Int32", typ: "Flags" }, OpData { name: "CMN", arg_length: 2, reg: gp2flags, asm: "CMN", typ: "Flags", commutative: true }, OpData { name: "CMNconst", arg_length: 1, reg: gp1flags, asm: "CMN", aux: "Int64", typ: "Flags" }, OpData { name: "CMNW", arg_length: 2, reg: gp2flags, asm: "CMNW", typ: "Flags", commutative: true }, OpData { name: "CMNWconst", arg_length: 1, reg: gp1flags, asm: "CMNW", aux: "Int32", typ: "Flags" }, OpData { name: "TST", arg_length: 2, reg: gp2flags, asm: "TST", typ: "Flags", commutative: true }, OpData { name: "TSTconst", arg_length: 1, reg: gp1flags, asm: "TST", aux: "Int64", typ: "Flags" }, OpData { name: "TSTW", arg_length: 2, reg: gp2flags, asm: "TSTW", typ: "Flags", commutative: true }, OpData { name: "TSTWconst", arg_length: 1, reg: gp1flags, asm: "TSTW", aux: "Int32", typ: "Flags" }, OpData { name: "FCMPS", arg_length: 2, reg: fp2flags, asm: "FCMPS", typ: "Flags" }, OpData { name: "FCMPD", arg_length: 2, reg: fp2flags, asm: "FCMPD", typ: "Flags" }, OpData { name: "FCMPS0", arg_length: 1, reg: fp1flags, asm: "FCMPS", typ: "Flags" }, OpData { name: "FCMPD0", arg_length: 1, reg: fp1flags, asm: "FCMPD", typ: "Flags" }, OpData { name: "MVNshiftLL", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int64", early_ok: true }, OpData { name: "MVNshiftRL", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int64", early_ok: true }, OpData { name: "MVNshiftRA", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int64", early_ok: true }, OpData { name: "MVNshiftRO", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int64", early_ok: true }, OpData { name: "NEGshiftLL", arg_length: 1, reg: gp11, asm: "NEG", aux: "Int64", early_ok: true }, OpData { name: "NEGshiftRL", arg_length: 1, reg: gp11, asm: "NEG", aux: "Int64", early_ok: true }, OpData { name: "NEGshiftRA", arg_length: 1, reg: gp11, asm: "NEG", aux: "Int64", early_ok: true }, OpData { name: "ADDshiftLL", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int64", early_ok: true }, OpData { name: "ADDshiftRL", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int64", early_ok: true }, OpData { name: "ADDshiftRA", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int64", early_ok: true }, OpData { name: "SUBshiftLL", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int64", early_ok: true }, OpData { name: "SUBshiftRL", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int64", early_ok: true }, OpData { name: "SUBshiftRA", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int64", early_ok: true }, OpData { name: "ANDshiftLL", arg_length: 2, reg: gp21, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "ANDshiftRL", arg_length: 2, reg: gp21, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "ANDshiftRA", arg_length: 2, reg: gp21, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "ANDshiftRO", arg_length: 2, reg: gp21, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "ORshiftLL", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int64", early_ok: true }, OpData { name: "ORshiftRL", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int64", early_ok: true }, OpData { name: "ORshiftRA", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int64", early_ok: true }, OpData { name: "ORshiftRO", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int64", early_ok: true }, OpData { name: "XORshiftLL", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int64", early_ok: true }, OpData { name: "XORshiftRL", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int64", early_ok: true }, OpData { name: "XORshiftRA", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int64", early_ok: true }, OpData { name: "XORshiftRO", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int64", early_ok: true }, OpData { name: "BICshiftLL", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int64", early_ok: true }, OpData { name: "BICshiftRL", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int64", early_ok: true }, OpData { name: "BICshiftRA", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int64", early_ok: true }, OpData { name: "BICshiftRO", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int64", early_ok: true }, OpData { name: "EONshiftLL", arg_length: 2, reg: gp21, asm: "EON", aux: "Int64", early_ok: true }, OpData { name: "EONshiftRL", arg_length: 2, reg: gp21, asm: "EON", aux: "Int64", early_ok: true }, OpData { name: "EONshiftRA", arg_length: 2, reg: gp21, asm: "EON", aux: "Int64", early_ok: true }, OpData { name: "EONshiftRO", arg_length: 2, reg: gp21, asm: "EON", aux: "Int64", early_ok: true }, OpData { name: "ORNshiftLL", arg_length: 2, reg: gp21, asm: "ORN", aux: "Int64", early_ok: true }, OpData { name: "ORNshiftRL", arg_length: 2, reg: gp21, asm: "ORN", aux: "Int64", early_ok: true }, OpData { name: "ORNshiftRA", arg_length: 2, reg: gp21, asm: "ORN", aux: "Int64", early_ok: true }, OpData { name: "ORNshiftRO", arg_length: 2, reg: gp21, asm: "ORN", aux: "Int64", early_ok: true }, OpData { name: "CMPshiftLL", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int64", typ: "Flags" }, OpData { name: "CMPshiftRL", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int64", typ: "Flags" }, OpData { name: "CMPshiftRA", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int64", typ: "Flags" }, OpData { name: "CMNshiftLL", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int64", typ: "Flags" }, OpData { name: "CMNshiftRL", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int64", typ: "Flags" }, OpData { name: "CMNshiftRA", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int64", typ: "Flags" }, OpData { name: "TSTshiftLL", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int64", typ: "Flags" }, OpData { name: "TSTshiftRL", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int64", typ: "Flags" }, OpData { name: "TSTshiftRA", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int64", typ: "Flags" }, OpData { name: "TSTshiftRO", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int64", typ: "Flags" }, OpData {
        name: "BFI",
        arg_length: 2,
        reg: gp21nog,
        asm: "BFI",
        aux: "ARM64BitField",
        result_in_arg0: true,
        early_ok: true,
    }, OpData {
        name: "BFXIL",
        arg_length: 2,
        reg: gp21nog,
        asm: "BFXIL",
        aux: "ARM64BitField",
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "SBFIZ", arg_length: 1, reg: gp11, asm: "SBFIZ", aux: "ARM64BitField", early_ok: true }, OpData { name: "SBFX", arg_length: 1, reg: gp11, asm: "SBFX", aux: "ARM64BitField", early_ok: true }, OpData { name: "UBFIZ", arg_length: 1, reg: gp11, asm: "UBFIZ", aux: "ARM64BitField", early_ok: true }, OpData { name: "UBFX", arg_length: 1, reg: gp11, asm: "UBFX", aux: "ARM64BitField", early_ok: true }, OpData {
        name: "MOVDconst",
        arg_length: 0,
        reg: gp01,
        aux: "Int64",
        asm: "MOVD",
        typ: "UInt64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVSconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float64",
        asm: "FMOVS",
        typ: "Float32",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVDconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float64",
        asm: "FMOVD",
        typ: "Float64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "MOVDaddr",
        arg_length: 1,
        reg: RegInfo { inputs: [build_reg("SP").union(build_reg("SB"))], outputs: [gp] },
        aux: "SymOff",
        asm: "MOVD",
        rematerializeable: true,
        sym_effect: "Addr",
        early_ok: true,
    }, OpData {
        name: "MOVBload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVB",
        typ: "Int8",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBUload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVBU",
        typ: "UInt8",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVH",
        typ: "Int16",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHUload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVHU",
        typ: "UInt16",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVW",
        typ: "Int32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWUload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVWU",
        typ: "UInt32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVD",
        typ: "UInt64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVSload",
        arg_length: 2,
        reg: fpload,
        aux: "SymOff",
        asm: "FMOVS",
        typ: "Float32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVDload",
        arg_length: 2,
        reg: fpload,
        aux: "SymOff",
        asm: "FMOVD",
        typ: "Float64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVQload",
        arg_length: 2,
        reg: fpload,
        aux: "SymOff",
        asm: "FMOVQ",
        typ: "Vec128",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "LDP",
        arg_length: 2,
        reg: gpload2,
        aux: "SymOff",
        asm: "LDP",
        typ: "(UInt64,UInt64)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "LDPW",
        arg_length: 2,
        reg: gpload2,
        aux: "SymOff",
        asm: "LDPW",
        typ: "(UInt32,UInt32)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "LDPSW",
        arg_length: 2,
        reg: gpload2,
        aux: "SymOff",
        asm: "LDPSW",
        typ: "(Int32,Int32)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FLDPD",
        arg_length: 2,
        reg: fpload2,
        aux: "SymOff",
        asm: "FLDPD",
        typ: "(Float64,Float64)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FLDPS",
        arg_length: 2,
        reg: fpload2,
        aux: "SymOff",
        asm: "FLDPS",
        typ: "(Float32,Float32)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FLDPQ",
        arg_length: 2,
        reg: fpload2,
        aux: "SymOff",
        asm: "FLDPQ",
        typ: "(Vec128,Vec128)",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVD",
        typ: "UInt64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVW",
        typ: "Int32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWUloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVWU",
        typ: "UInt32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVH",
        typ: "Int16",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHUloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVHU",
        typ: "UInt16",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVBloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVB",
        typ: "Int8",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVBUloadidx",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVBU",
        typ: "UInt8",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVSloadidx",
        arg_length: 3,
        reg: fp2load,
        asm: "FMOVS",
        typ: "Float32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVDloadidx",
        arg_length: 3,
        reg: fp2load,
        asm: "FMOVD",
        typ: "Float64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "MOVHloadidx2", arg_length: 3, reg: gp2load, asm: "MOVH", typ: "Int16", addr_sink_arg0: true }, OpData { name: "MOVHUloadidx2", arg_length: 3, reg: gp2load, asm: "MOVHU", typ: "UInt16", addr_sink_arg0: true }, OpData { name: "MOVWloadidx4", arg_length: 3, reg: gp2load, asm: "MOVW", typ: "Int32", addr_sink_arg0: true }, OpData { name: "MOVWUloadidx4", arg_length: 3, reg: gp2load, asm: "MOVWU", typ: "UInt32", addr_sink_arg0: true }, OpData { name: "MOVDloadidx8", arg_length: 3, reg: gp2load, asm: "MOVD", typ: "UInt64", addr_sink_arg0: true }, OpData { name: "FMOVSloadidx4", arg_length: 3, reg: fp2load, asm: "FMOVS", typ: "Float32", addr_sink_arg0: true }, OpData { name: "FMOVDloadidx8", arg_length: 3, reg: fp2load, asm: "FMOVD", typ: "Float64", addr_sink_arg0: true }, OpData {
        name: "MOVBstore",
        arg_length: 3,
        reg: gpstore,
        aux: "SymOff",
        asm: "MOVB",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHstore",
        arg_length: 3,
        reg: gpstore,
        aux: "SymOff",
        asm: "MOVH",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstore",
        arg_length: 3,
        reg: gpstore,
        aux: "SymOff",
        asm: "MOVW",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDstore",
        arg_length: 3,
        reg: gpstore,
        aux: "SymOff",
        asm: "MOVD",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVSstore",
        arg_length: 3,
        reg: fpstore,
        aux: "SymOff",
        asm: "FMOVS",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVDstore",
        arg_length: 3,
        reg: fpstore,
        aux: "SymOff",
        asm: "FMOVD",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVQstore",
        arg_length: 3,
        reg: fpstore,
        aux: "SymOff",
        asm: "FMOVQ",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "STP",
        arg_length: 4,
        reg: gpstore2,
        aux: "SymOff",
        asm: "STP",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "STPW",
        arg_length: 4,
        reg: gpstore2,
        aux: "SymOff",
        asm: "STPW",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FSTPD",
        arg_length: 4,
        reg: fpstore2,
        aux: "SymOff",
        asm: "FSTPD",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FSTPS",
        arg_length: 4,
        reg: fpstore2,
        aux: "SymOff",
        asm: "FSTPS",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FSTPQ",
        arg_length: 4,
        reg: fpstore2,
        aux: "SymOff",
        asm: "FSTPQ",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBstoreidx",
        arg_length: 4,
        reg: gpstore2,
        asm: "MOVB",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHstoreidx",
        arg_length: 4,
        reg: gpstore2,
        asm: "MOVH",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWstoreidx",
        arg_length: 4,
        reg: gpstore2,
        asm: "MOVW",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVDstoreidx",
        arg_length: 4,
        reg: gpstore2,
        asm: "MOVD",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVSstoreidx",
        arg_length: 4,
        reg: fpstoreidx,
        asm: "FMOVS",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVDstoreidx",
        arg_length: 4,
        reg: fpstoreidx,
        asm: "FMOVD",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "MOVHstoreidx2", arg_length: 4, reg: gpstore2, asm: "MOVH", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVWstoreidx4", arg_length: 4, reg: gpstore2, asm: "MOVW", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVDstoreidx8", arg_length: 4, reg: gpstore2, asm: "MOVD", typ: "Mem", addr_sink_arg0: true }, OpData { name: "FMOVSstoreidx4", arg_length: 4, reg: fpstoreidx, asm: "FMOVS", typ: "Mem", addr_sink_arg0: true }, OpData { name: "FMOVDstoreidx8", arg_length: 4, reg: fpstoreidx, asm: "FMOVD", typ: "Mem", addr_sink_arg0: true }, OpData { name: "FMOVDgpfp", arg_length: 1, reg: gpfp, asm: "FMOVD", early_ok: true }, OpData { name: "FMOVDfpgp", arg_length: 1, reg: fpgp, asm: "FMOVD", early_ok: true }, OpData { name: "FMOVSgpfp", arg_length: 1, reg: gpfp, asm: "FMOVS", early_ok: true }, OpData { name: "FMOVSfpgp", arg_length: 1, reg: fpgp, asm: "FMOVS", early_ok: true }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData { name: "MOVWUreg", arg_length: 1, reg: gp11, asm: "MOVWU", early_ok: true }, OpData { name: "MOVDreg", arg_length: 1, reg: gp11, asm: "MOVD", early_ok: true }, OpData {
        name: "MOVDnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [gp] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "SCVTFWS", arg_length: 1, reg: gpfp, asm: "SCVTFWS", early_ok: true }, OpData { name: "SCVTFWD", arg_length: 1, reg: gpfp, asm: "SCVTFWD", early_ok: true }, OpData { name: "UCVTFWS", arg_length: 1, reg: gpfp, asm: "UCVTFWS", early_ok: true }, OpData { name: "UCVTFWD", arg_length: 1, reg: gpfp, asm: "UCVTFWD", early_ok: true }, OpData { name: "SCVTFS", arg_length: 1, reg: gpfp, asm: "SCVTFS", early_ok: true }, OpData { name: "SCVTFD", arg_length: 1, reg: gpfp, asm: "SCVTFD", early_ok: true }, OpData { name: "UCVTFS", arg_length: 1, reg: gpfp, asm: "UCVTFS", early_ok: true }, OpData { name: "UCVTFD", arg_length: 1, reg: gpfp, asm: "UCVTFD", early_ok: true }, OpData { name: "FCVTZSSW", arg_length: 1, reg: fpgp, asm: "FCVTZSSW", early_ok: true }, OpData { name: "FCVTZSDW", arg_length: 1, reg: fpgp, asm: "FCVTZSDW", early_ok: true }, OpData { name: "FCVTZUSW", arg_length: 1, reg: fpgp, asm: "FCVTZUSW", early_ok: true }, OpData { name: "FCVTZUDW", arg_length: 1, reg: fpgp, asm: "FCVTZUDW", early_ok: true }, OpData { name: "FCVTZSS", arg_length: 1, reg: fpgp, asm: "FCVTZSS", early_ok: true }, OpData { name: "FCVTZSD", arg_length: 1, reg: fpgp, asm: "FCVTZSD", early_ok: true }, OpData { name: "FCVTZUS", arg_length: 1, reg: fpgp, asm: "FCVTZUS", early_ok: true }, OpData { name: "FCVTZUD", arg_length: 1, reg: fpgp, asm: "FCVTZUD", early_ok: true }, OpData { name: "FCVTSD", arg_length: 1, reg: fp11, asm: "FCVTSD", early_ok: true }, OpData { name: "FCVTDS", arg_length: 1, reg: fp11, asm: "FCVTDS", early_ok: true }, OpData { name: "FRINTAD", arg_length: 1, reg: fp11, asm: "FRINTAD", early_ok: true }, OpData { name: "FRINTMD", arg_length: 1, reg: fp11, asm: "FRINTMD", early_ok: true }, OpData { name: "FRINTND", arg_length: 1, reg: fp11, asm: "FRINTND", early_ok: true }, OpData { name: "FRINTPD", arg_length: 1, reg: fp11, asm: "FRINTPD", early_ok: true }, OpData { name: "FRINTZD", arg_length: 1, reg: fp11, asm: "FRINTZD", early_ok: true }, OpData { name: "FRINTAS", arg_length: 1, reg: fp11, asm: "FRINTAS", early_ok: true }, OpData { name: "FRINTMS", arg_length: 1, reg: fp11, asm: "FRINTMS", early_ok: true }, OpData { name: "FRINTNS", arg_length: 1, reg: fp11, asm: "FRINTNS", early_ok: true }, OpData { name: "FRINTPS", arg_length: 1, reg: fp11, asm: "FRINTPS", early_ok: true }, OpData { name: "FRINTZS", arg_length: 1, reg: fp11, asm: "FRINTZS", early_ok: true }, OpData { name: "CSEL", arg_length: 3, reg: gp2flags1, asm: "CSEL", aux: "CCop", early_ok: true }, OpData { name: "CSEL0", arg_length: 2, reg: gp1flags1, asm: "CSEL", aux: "CCop", early_ok: true }, OpData { name: "CSINC", arg_length: 3, reg: gp2flags1, asm: "CSINC", aux: "CCop", early_ok: true }, OpData { name: "CSINV", arg_length: 3, reg: gp2flags1, asm: "CSINV", aux: "CCop", early_ok: true }, OpData { name: "CSNEG", arg_length: 3, reg: gp2flags1, asm: "CSNEG", aux: "CCop", early_ok: true }, OpData { name: "CSETM", arg_length: 1, reg: readflags, asm: "CSETM", aux: "CCop", early_ok: true }, OpData { name: "CCMP", arg_length: 3, reg: gp2flagsflags, asm: "CCMP", aux: "ARM64ConditionalParams", typ: "Flags" }, OpData { name: "CCMN", arg_length: 3, reg: gp2flagsflags, asm: "CCMN", aux: "ARM64ConditionalParams", typ: "Flags" }, OpData {
        name: "CCMPconst",
        arg_length: 2,
        reg: gp1flagsflags,
        asm: "CCMP",
        aux: "ARM64ConditionalParams",
        typ: "Flags",
    }, OpData {
        name: "CCMNconst",
        arg_length: 2,
        reg: gp1flagsflags,
        asm: "CCMN",
        aux: "ARM64ConditionalParams",
        typ: "Flags",
    }, OpData { name: "CCMPW", arg_length: 3, reg: gp2flagsflags, asm: "CCMPW", aux: "ARM64ConditionalParams", typ: "Flags" }, OpData { name: "CCMNW", arg_length: 3, reg: gp2flagsflags, asm: "CCMNW", aux: "ARM64ConditionalParams", typ: "Flags" }, OpData {
        name: "CCMPWconst",
        arg_length: 2,
        reg: gp1flagsflags,
        asm: "CCMPW",
        aux: "ARM64ConditionalParams",
        typ: "Flags",
    }, OpData {
        name: "CCMNWconst",
        arg_length: 2,
        reg: gp1flagsflags,
        asm: "CCMNW",
        aux: "ARM64ConditionalParams",
        typ: "Flags",
    }, OpData {
        name: "CALLstatic",
        arg_length: -1,
        reg: RegInfo { clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "CALLtail",
        arg_length: -1,
        reg: RegInfo { clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
        tail_call: true,
    }, OpData {
        name: "CALLtailinter",
        arg_length: -1,
        reg: RegInfo { inputs: [gp], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
        tail_call: true,
    }, OpData {
        name: "CALLclosure",
        arg_length: -1,
        reg: RegInfo { inputs: [gpsp, build_reg("R26"), RegMask {}], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "CALLinter",
        arg_length: -1,
        reg: RegInfo { inputs: [gp], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "LoweredNilCheck",
        arg_length: 2,
        reg: RegInfo { inputs: [gpg] },
        nil_check: true,
        fault_on_nil_arg0: true,
    }, OpData {
        name: "LoweredMemEq",
        arg_length: 4,
        reg: RegInfo { inputs: [build_reg("R0"), build_reg("R1"), build_reg("R2")], outputs: [build_reg("R0")], clobbers: caller_save },
        typ: "Bool",
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        clobber_flags: true,
        call: true,
    }, OpData { name: "Equal", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThan", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterThan", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThanU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessEqualU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterThanU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqualU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThanF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessEqualF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterThanF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqualF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotLessThanF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotLessEqualF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotGreaterThanF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotGreaterEqualF", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThanNoov", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqualNoov", arg_length: 1, reg: readflags, early_ok: true }, OpData {
        name: "LoweredZero",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [gp] },
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredZeroLoop",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [gp], clobbers_arg0: true },
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredMove",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [gp.minus(r25), gp.minus(r25)], clobbers: r25.union(f16to17) },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMoveLoop",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo {
            inputs: [gp.minus(r24to25), gp.minus(r24to25)],
            clobbers: r24to25.union(f16to17),
            clobbers_arg0: true,
            clobbers_arg1: true,
        },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [build_reg("R26")] }, zero_width: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData { name: "FlagConstant", aux: "FlagConstant" }, OpData { name: "InvertFlags", arg_length: 1 }, OpData { name: "LDAR", arg_length: 2, reg: gpload, asm: "LDAR", fault_on_nil_arg0: true }, OpData { name: "LDARB", arg_length: 2, reg: gpload, asm: "LDARB", fault_on_nil_arg0: true }, OpData { name: "LDARW", arg_length: 2, reg: gpload, asm: "LDARW", fault_on_nil_arg0: true }, OpData { name: "STLRB", arg_length: 3, reg: gpstore, asm: "STLRB", fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "STLR", arg_length: 3, reg: gpstore, asm: "STLR", fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "STLRW", arg_length: 3, reg: gpstore, asm: "STLRW", fault_on_nil_arg0: true, has_side_effects: true }, OpData {
        name: "LoweredAtomicExchange64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicExchange32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicExchange8",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicExchange64Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange32Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange8Variant",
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
        name: "LoweredAtomicAdd32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAdd64Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAdd32Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicCas64",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas32",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas64Variant",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas32Variant",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAnd8",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicOr8",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "ORR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicAnd64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicOr64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "ORR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicAnd32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicOr32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        asm: "ORR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
        need_int_temp: true,
    }, OpData {
        name: "LoweredAtomicAnd8Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicOr8Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd64Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicOr64Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd32Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicOr32Variant",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(gpg).union(build_reg("R16 R17 R30")), outputs: [build_reg("R25")] },
        clobber_flags: true,
        aux: "Int64",
    }, OpData {
        name: "LoweredPanicBoundsRR",
        arg_length: 3,
        aux: "Int64",
        reg: RegInfo { inputs: [first16, first16] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsRC",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first16] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsCR",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first16] },
        typ: "Mem",
        call: true,
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData { name: "PRFM", arg_length: 2, aux: "Int64", reg: prefreg, asm: "PRFM", has_side_effects: true }, OpData { name: "DMB", arg_length: 1, aux: "Int64", asm: "DMB", has_side_effects: true }, OpData { name: "ZERO", zero_width: true, fixed_reg: true, early_ok: true }, OpData {
        name: "VMOVI16B",
        arg_length: 0,
        reg: fp01,
        asm: "VMOVI",
        aux: "UInt8",
        commutative: false,
        typ: "Vec128",
        result_in_arg0: false,
    }]
    let blocks: [BlockData] = [
        BlockData { name: "EQ", controls: 1 }, BlockData { name: "NE", controls: 1 },
        BlockData { name: "LT", controls: 1 }, BlockData { name: "LE", controls: 1 },
        BlockData { name: "GT", controls: 1 }, BlockData { name: "GE", controls: 1 },
        BlockData { name: "ULT", controls: 1 }, BlockData { name: "ULE", controls: 1 },
        BlockData { name: "UGT", controls: 1 }, BlockData { name: "UGE", controls: 1 },
        BlockData { name: "Z", controls: 1 }, BlockData { name: "NZ", controls: 1 },
        BlockData { name: "ZW", controls: 1 }, BlockData { name: "NZW", controls: 1 },
        BlockData { name: "TBZ", controls: 1, aux: "Int64" },
        BlockData { name: "TBNZ", controls: 1, aux: "Int64" },
        BlockData { name: "FLT", controls: 1 }, BlockData { name: "FLE", controls: 1 },
        BlockData { name: "FGT", controls: 1 }, BlockData { name: "FGE", controls: 1 },
        BlockData { name: "LTnoov", controls: 1 }, BlockData { name: "LEnoov", controls: 1 },
        BlockData { name: "GTnoov", controls: 1 }, BlockData { name: "GEnoov", controls: 1 },
        BlockData { name: "JUMPTABLE", controls: 2, aux: "Sym" }
    ]
    archs = archs.appending(Arch {
        name_field: "ARM64",
        pkg: "cmd/internal/obj/arm64",
        genfile: "../../arm64/ssa.go",
        gen_sim_dfile: "../../arm64/simdssa.go",
        ops: ops.extend(simd_arm64_ops(fp11, fp21, fp31, fpgp, fpgpfp, fp21)),
        blocks: blocks,
        regnames: reg_names_arm64,
        param_int_reg_names: "R0 R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15",
        param_float_reg_names: "F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15",
        gpregmask: gp,
        fpregmask: fp,
        simdregmask: fp,
        framepointerreg: -1,
        linkreg: num["R30"] as int8,
    })
}
