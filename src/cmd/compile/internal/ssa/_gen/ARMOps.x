// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/ARMOps.go
module main

import strings

let reg_names_arm = [
    "R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "g", "R11", "R12", "SP", "R14",
    "R15", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
    "F13", "F14", "F15", "SB"
]

function init() {
    if reg_names_arm.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_arm {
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
    let gp = build_reg("R0 R1 R2 R3 R4 R5 R6 R7 R8 R9 R12 R14")
    let gpg = gp.union(build_reg("g"))
    let gpsp = gp.union(build_reg("SP"))
    let gpspg = gpg.union(build_reg("SP"))
    let gpspsbg = gpspg.union(build_reg("SB"))
    let fp = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15")
    let caller_save = gp.union(fp).union(build_reg("g"))
    let lr = build_reg("R14")
    let r0 = build_reg("R0")
    let r1 = build_reg("R1")
    let r2 = build_reg("R2")
    let r3 = build_reg("R3")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11carry = RegInfo { inputs: [gpg], outputs: [gp, RegMask {}] }
    let gp11sp = RegInfo { inputs: [gpspg], outputs: [gp] }
    let gp1flags = RegInfo { inputs: [gpg] }
    let gp1flags1 = RegInfo { inputs: [gp], outputs: [gp] }
    let gp21 = RegInfo { inputs: [gpg, gpg], outputs: [gp] }
    let gp21carry = RegInfo { inputs: [gpg, gpg], outputs: [gp, RegMask {}] }
    let gp2flags = RegInfo { inputs: [gpg, gpg] }
    let gp2flags1 = RegInfo { inputs: [gp, gp], outputs: [gp] }
    let gp2flags1carry = RegInfo { inputs: [gp, gp], outputs: [gp, RegMask {}] }
    let gp22 = RegInfo { inputs: [gpg, gpg], outputs: [gp, gp] }
    let gp31 = RegInfo { inputs: [gp, gp, gp], outputs: [gp] }
    let gp31carry = RegInfo { inputs: [gp, gp, gp], outputs: [gp, RegMask {}] }
    let gp3flags = RegInfo { inputs: [gp, gp, gp] }
    let gp3flags1 = RegInfo { inputs: [gp, gp, gp], outputs: [gp] }
    let gpload = RegInfo { inputs: [gpspsbg], outputs: [gp] }
    let gpstore = RegInfo { inputs: [gpspsbg, gpg] }
    let gp2load = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gp2store = RegInfo { inputs: [gpspsbg, gpg, gpg] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fp1flags = RegInfo { inputs: [fp] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp], clobbers: build_reg("F15") }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp], clobbers: build_reg("F15") }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp31 = RegInfo { inputs: [fp, fp, fp], outputs: [fp] }
    let fp2flags = RegInfo { inputs: [fp, fp] }
    let fpload = RegInfo { inputs: [gpspsbg], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gpspsbg, fp] }
    let readflags = RegInfo { inputs: nil, outputs: [gp] }
    let ops: [OpData] = [OpData { name: "ADD", arg_length: 2, reg: gp21, asm: "ADD", commutative: true, early_ok: true }, OpData { name: "ADDconst", arg_length: 1, reg: gp11sp, asm: "ADD", aux: "Int32", early_ok: true }, OpData { name: "SUB", arg_length: 2, reg: gp21, asm: "SUB", early_ok: true }, OpData { name: "SUBconst", arg_length: 1, reg: gp11, asm: "SUB", aux: "Int32", early_ok: true }, OpData { name: "RSB", arg_length: 2, reg: gp21, asm: "RSB", early_ok: true }, OpData { name: "RSBconst", arg_length: 1, reg: gp11, asm: "RSB", aux: "Int32", early_ok: true }, OpData { name: "MUL", arg_length: 2, reg: gp21, asm: "MUL", commutative: true, early_ok: true }, OpData { name: "HMUL", arg_length: 2, reg: gp21, asm: "MULL", commutative: true, early_ok: true }, OpData { name: "HMULU", arg_length: 2, reg: gp21, asm: "MULLU", commutative: true, early_ok: true }, OpData {
        name: "CALLudiv",
        arg_length: 2,
        reg: RegInfo { inputs: [build_reg("R1"), build_reg("R0")], outputs: [build_reg("R0"), build_reg("R1")], clobbers: build_reg("R2 R3 R12 R14") },
        clobber_flags: true,
        typ: "(UInt32,UInt32)",
        call: false,
    }, OpData { name: "ADDS", arg_length: 2, reg: gp21carry, asm: "ADD", commutative: true, early_ok: true }, OpData { name: "ADDSconst", arg_length: 1, reg: gp11carry, asm: "ADD", aux: "Int32", early_ok: true }, OpData { name: "ADC", arg_length: 3, reg: gp2flags1, asm: "ADC", commutative: true, early_ok: true }, OpData { name: "ADCconst", arg_length: 2, reg: gp1flags1, asm: "ADC", aux: "Int32", early_ok: true }, OpData { name: "ADCS", arg_length: 3, reg: gp2flags1carry, asm: "ADC", commutative: true }, OpData { name: "SUBS", arg_length: 2, reg: gp21carry, asm: "SUB" }, OpData { name: "SUBSconst", arg_length: 1, reg: gp11carry, asm: "SUB", aux: "Int32" }, OpData { name: "RSBSconst", arg_length: 1, reg: gp11carry, asm: "RSB", aux: "Int32" }, OpData { name: "SBC", arg_length: 3, reg: gp2flags1, asm: "SBC" }, OpData { name: "SBCconst", arg_length: 2, reg: gp1flags1, asm: "SBC", aux: "Int32" }, OpData { name: "RSCconst", arg_length: 2, reg: gp1flags1, asm: "RSC", aux: "Int32" }, OpData { name: "MULLU", arg_length: 2, reg: gp22, asm: "MULLU", commutative: true, early_ok: true }, OpData { name: "MULA", arg_length: 3, reg: gp31, asm: "MULA", early_ok: true }, OpData { name: "MULS", arg_length: 3, reg: gp31, asm: "MULS", early_ok: true }, OpData { name: "ADDF", arg_length: 2, reg: fp21, asm: "ADDF", commutative: true, early_ok: true }, OpData { name: "ADDD", arg_length: 2, reg: fp21, asm: "ADDD", commutative: true, early_ok: true }, OpData { name: "SUBF", arg_length: 2, reg: fp21, asm: "SUBF", early_ok: true }, OpData { name: "SUBD", arg_length: 2, reg: fp21, asm: "SUBD", early_ok: true }, OpData { name: "MULF", arg_length: 2, reg: fp21, asm: "MULF", commutative: true, early_ok: true }, OpData { name: "MULD", arg_length: 2, reg: fp21, asm: "MULD", commutative: true, early_ok: true }, OpData { name: "NMULF", arg_length: 2, reg: fp21, asm: "NMULF", commutative: true, early_ok: true }, OpData { name: "NMULD", arg_length: 2, reg: fp21, asm: "NMULD", commutative: true, early_ok: true }, OpData { name: "DIVF", arg_length: 2, reg: fp21, asm: "DIVF", early_ok: true }, OpData { name: "DIVD", arg_length: 2, reg: fp21, asm: "DIVD", early_ok: true }, OpData { name: "MULAF", arg_length: 3, reg: fp31, asm: "MULAF", result_in_arg0: true, early_ok: true }, OpData { name: "MULAD", arg_length: 3, reg: fp31, asm: "MULAD", result_in_arg0: true, early_ok: true }, OpData { name: "MULSF", arg_length: 3, reg: fp31, asm: "MULSF", result_in_arg0: true, early_ok: true }, OpData { name: "MULSD", arg_length: 3, reg: fp31, asm: "MULSD", result_in_arg0: true, early_ok: true }, OpData { name: "FMULAD", arg_length: 3, reg: fp31, asm: "FMULAD", result_in_arg0: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDconst", arg_length: 1, reg: gp11, asm: "AND", aux: "Int32", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "ORR", commutative: true, early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "ORR", aux: "Int32", early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "EOR", commutative: true, early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "EOR", aux: "Int32", early_ok: true }, OpData { name: "BIC", arg_length: 2, reg: gp21, asm: "BIC", early_ok: true }, OpData { name: "BICconst", arg_length: 1, reg: gp11, asm: "BIC", aux: "Int32", early_ok: true }, OpData { name: "BFX", arg_length: 1, reg: gp11, asm: "BFX", aux: "Int32", early_ok: true }, OpData { name: "BFXU", arg_length: 1, reg: gp11, asm: "BFXU", aux: "Int32", early_ok: true }, OpData { name: "MVN", arg_length: 1, reg: gp11, asm: "MVN", early_ok: true }, OpData { name: "NEGF", arg_length: 1, reg: fp11, asm: "NEGF", early_ok: true }, OpData { name: "NEGD", arg_length: 1, reg: fp11, asm: "NEGD", early_ok: true }, OpData { name: "SQRTD", arg_length: 1, reg: fp11, asm: "SQRTD", early_ok: true }, OpData { name: "SQRTF", arg_length: 1, reg: fp11, asm: "SQRTF", early_ok: true }, OpData { name: "ABSD", arg_length: 1, reg: fp11, asm: "ABSD", early_ok: true }, OpData { name: "CLZ", arg_length: 1, reg: gp11, asm: "CLZ", early_ok: true }, OpData { name: "REV", arg_length: 1, reg: gp11, asm: "REV", early_ok: true }, OpData { name: "REV16", arg_length: 1, reg: gp11, asm: "REV16", early_ok: true }, OpData { name: "RBIT", arg_length: 1, reg: gp11, asm: "RBIT", early_ok: true }, OpData { name: "SLL", arg_length: 2, reg: gp21, asm: "SLL", early_ok: true }, OpData { name: "SLLconst", arg_length: 1, reg: gp11, asm: "SLL", aux: "Int32", early_ok: true }, OpData { name: "SRL", arg_length: 2, reg: gp21, asm: "SRL", early_ok: true }, OpData { name: "SRLconst", arg_length: 1, reg: gp11, asm: "SRL", aux: "Int32", early_ok: true }, OpData { name: "SRA", arg_length: 2, reg: gp21, asm: "SRA", early_ok: true }, OpData { name: "SRAconst", arg_length: 1, reg: gp11, asm: "SRA", aux: "Int32", early_ok: true }, OpData { name: "SRR", arg_length: 2, reg: gp21, early_ok: true }, OpData { name: "SRRconst", arg_length: 1, reg: gp11, aux: "Int32", early_ok: true }, OpData { name: "ADDshiftLL", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int32", early_ok: true }, OpData { name: "ADDshiftRL", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int32", early_ok: true }, OpData { name: "ADDshiftRA", arg_length: 2, reg: gp21, asm: "ADD", aux: "Int32", early_ok: true }, OpData { name: "SUBshiftLL", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int32", early_ok: true }, OpData { name: "SUBshiftRL", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int32", early_ok: true }, OpData { name: "SUBshiftRA", arg_length: 2, reg: gp21, asm: "SUB", aux: "Int32", early_ok: true }, OpData { name: "RSBshiftLL", arg_length: 2, reg: gp21, asm: "RSB", aux: "Int32", early_ok: true }, OpData { name: "RSBshiftRL", arg_length: 2, reg: gp21, asm: "RSB", aux: "Int32", early_ok: true }, OpData { name: "RSBshiftRA", arg_length: 2, reg: gp21, asm: "RSB", aux: "Int32", early_ok: true }, OpData { name: "ANDshiftLL", arg_length: 2, reg: gp21, asm: "AND", aux: "Int32", early_ok: true }, OpData { name: "ANDshiftRL", arg_length: 2, reg: gp21, asm: "AND", aux: "Int32", early_ok: true }, OpData { name: "ANDshiftRA", arg_length: 2, reg: gp21, asm: "AND", aux: "Int32", early_ok: true }, OpData { name: "ORshiftLL", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int32", early_ok: true }, OpData { name: "ORshiftRL", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int32", early_ok: true }, OpData { name: "ORshiftRA", arg_length: 2, reg: gp21, asm: "ORR", aux: "Int32", early_ok: true }, OpData { name: "XORshiftLL", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int32", early_ok: true }, OpData { name: "XORshiftRL", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int32", early_ok: true }, OpData { name: "XORshiftRA", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int32", early_ok: true }, OpData { name: "XORshiftRR", arg_length: 2, reg: gp21, asm: "EOR", aux: "Int32", early_ok: true }, OpData { name: "BICshiftLL", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int32", early_ok: true }, OpData { name: "BICshiftRL", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int32", early_ok: true }, OpData { name: "BICshiftRA", arg_length: 2, reg: gp21, asm: "BIC", aux: "Int32", early_ok: true }, OpData { name: "MVNshiftLL", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int32", early_ok: true }, OpData { name: "MVNshiftRL", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int32", early_ok: true }, OpData { name: "MVNshiftRA", arg_length: 1, reg: gp11, asm: "MVN", aux: "Int32", early_ok: true }, OpData { name: "ADCshiftLL", arg_length: 3, reg: gp2flags1, asm: "ADC", aux: "Int32", early_ok: true }, OpData { name: "ADCshiftRL", arg_length: 3, reg: gp2flags1, asm: "ADC", aux: "Int32", early_ok: true }, OpData { name: "ADCshiftRA", arg_length: 3, reg: gp2flags1, asm: "ADC", aux: "Int32", early_ok: true }, OpData { name: "SBCshiftLL", arg_length: 3, reg: gp2flags1, asm: "SBC", aux: "Int32", early_ok: true }, OpData { name: "SBCshiftRL", arg_length: 3, reg: gp2flags1, asm: "SBC", aux: "Int32", early_ok: true }, OpData { name: "SBCshiftRA", arg_length: 3, reg: gp2flags1, asm: "SBC", aux: "Int32", early_ok: true }, OpData { name: "RSCshiftLL", arg_length: 3, reg: gp2flags1, asm: "RSC", aux: "Int32", early_ok: true }, OpData { name: "RSCshiftRL", arg_length: 3, reg: gp2flags1, asm: "RSC", aux: "Int32", early_ok: true }, OpData { name: "RSCshiftRA", arg_length: 3, reg: gp2flags1, asm: "RSC", aux: "Int32", early_ok: true }, OpData { name: "ADDSshiftLL", arg_length: 2, reg: gp21carry, asm: "ADD", aux: "Int32" }, OpData { name: "ADDSshiftRL", arg_length: 2, reg: gp21carry, asm: "ADD", aux: "Int32" }, OpData { name: "ADDSshiftRA", arg_length: 2, reg: gp21carry, asm: "ADD", aux: "Int32" }, OpData { name: "SUBSshiftLL", arg_length: 2, reg: gp21carry, asm: "SUB", aux: "Int32" }, OpData { name: "SUBSshiftRL", arg_length: 2, reg: gp21carry, asm: "SUB", aux: "Int32" }, OpData { name: "SUBSshiftRA", arg_length: 2, reg: gp21carry, asm: "SUB", aux: "Int32" }, OpData { name: "RSBSshiftLL", arg_length: 2, reg: gp21carry, asm: "RSB", aux: "Int32" }, OpData { name: "RSBSshiftRL", arg_length: 2, reg: gp21carry, asm: "RSB", aux: "Int32" }, OpData { name: "RSBSshiftRA", arg_length: 2, reg: gp21carry, asm: "RSB", aux: "Int32" }, OpData { name: "ADDshiftLLreg", arg_length: 3, reg: gp31, asm: "ADD", early_ok: true }, OpData { name: "ADDshiftRLreg", arg_length: 3, reg: gp31, asm: "ADD", early_ok: true }, OpData { name: "ADDshiftRAreg", arg_length: 3, reg: gp31, asm: "ADD", early_ok: true }, OpData { name: "SUBshiftLLreg", arg_length: 3, reg: gp31, asm: "SUB", early_ok: true }, OpData { name: "SUBshiftRLreg", arg_length: 3, reg: gp31, asm: "SUB", early_ok: true }, OpData { name: "SUBshiftRAreg", arg_length: 3, reg: gp31, asm: "SUB", early_ok: true }, OpData { name: "RSBshiftLLreg", arg_length: 3, reg: gp31, asm: "RSB", early_ok: true }, OpData { name: "RSBshiftRLreg", arg_length: 3, reg: gp31, asm: "RSB", early_ok: true }, OpData { name: "RSBshiftRAreg", arg_length: 3, reg: gp31, asm: "RSB", early_ok: true }, OpData { name: "ANDshiftLLreg", arg_length: 3, reg: gp31, asm: "AND", early_ok: true }, OpData { name: "ANDshiftRLreg", arg_length: 3, reg: gp31, asm: "AND", early_ok: true }, OpData { name: "ANDshiftRAreg", arg_length: 3, reg: gp31, asm: "AND", early_ok: true }, OpData { name: "ORshiftLLreg", arg_length: 3, reg: gp31, asm: "ORR", early_ok: true }, OpData { name: "ORshiftRLreg", arg_length: 3, reg: gp31, asm: "ORR", early_ok: true }, OpData { name: "ORshiftRAreg", arg_length: 3, reg: gp31, asm: "ORR", early_ok: true }, OpData { name: "XORshiftLLreg", arg_length: 3, reg: gp31, asm: "EOR", early_ok: true }, OpData { name: "XORshiftRLreg", arg_length: 3, reg: gp31, asm: "EOR", early_ok: true }, OpData { name: "XORshiftRAreg", arg_length: 3, reg: gp31, asm: "EOR", early_ok: true }, OpData { name: "BICshiftLLreg", arg_length: 3, reg: gp31, asm: "BIC", early_ok: true }, OpData { name: "BICshiftRLreg", arg_length: 3, reg: gp31, asm: "BIC", early_ok: true }, OpData { name: "BICshiftRAreg", arg_length: 3, reg: gp31, asm: "BIC", early_ok: true }, OpData { name: "MVNshiftLLreg", arg_length: 2, reg: gp21, asm: "MVN", early_ok: true }, OpData { name: "MVNshiftRLreg", arg_length: 2, reg: gp21, asm: "MVN", early_ok: true }, OpData { name: "MVNshiftRAreg", arg_length: 2, reg: gp21, asm: "MVN", early_ok: true }, OpData { name: "ADCshiftLLreg", arg_length: 4, reg: gp3flags1, asm: "ADC", early_ok: true }, OpData { name: "ADCshiftRLreg", arg_length: 4, reg: gp3flags1, asm: "ADC", early_ok: true }, OpData { name: "ADCshiftRAreg", arg_length: 4, reg: gp3flags1, asm: "ADC", early_ok: true }, OpData { name: "SBCshiftLLreg", arg_length: 4, reg: gp3flags1, asm: "SBC", early_ok: true }, OpData { name: "SBCshiftRLreg", arg_length: 4, reg: gp3flags1, asm: "SBC", early_ok: true }, OpData { name: "SBCshiftRAreg", arg_length: 4, reg: gp3flags1, asm: "SBC", early_ok: true }, OpData { name: "RSCshiftLLreg", arg_length: 4, reg: gp3flags1, asm: "RSC", early_ok: true }, OpData { name: "RSCshiftRLreg", arg_length: 4, reg: gp3flags1, asm: "RSC", early_ok: true }, OpData { name: "RSCshiftRAreg", arg_length: 4, reg: gp3flags1, asm: "RSC", early_ok: true }, OpData { name: "ADDSshiftLLreg", arg_length: 3, reg: gp31carry, asm: "ADD" }, OpData { name: "ADDSshiftRLreg", arg_length: 3, reg: gp31carry, asm: "ADD" }, OpData { name: "ADDSshiftRAreg", arg_length: 3, reg: gp31carry, asm: "ADD" }, OpData { name: "SUBSshiftLLreg", arg_length: 3, reg: gp31carry, asm: "SUB" }, OpData { name: "SUBSshiftRLreg", arg_length: 3, reg: gp31carry, asm: "SUB" }, OpData { name: "SUBSshiftRAreg", arg_length: 3, reg: gp31carry, asm: "SUB" }, OpData { name: "RSBSshiftLLreg", arg_length: 3, reg: gp31carry, asm: "RSB" }, OpData { name: "RSBSshiftRLreg", arg_length: 3, reg: gp31carry, asm: "RSB" }, OpData { name: "RSBSshiftRAreg", arg_length: 3, reg: gp31carry, asm: "RSB" }, OpData { name: "CMP", arg_length: 2, reg: gp2flags, asm: "CMP", typ: "Flags" }, OpData { name: "CMPconst", arg_length: 1, reg: gp1flags, asm: "CMP", aux: "Int32", typ: "Flags" }, OpData { name: "CMN", arg_length: 2, reg: gp2flags, asm: "CMN", typ: "Flags", commutative: true }, OpData { name: "CMNconst", arg_length: 1, reg: gp1flags, asm: "CMN", aux: "Int32", typ: "Flags" }, OpData { name: "TST", arg_length: 2, reg: gp2flags, asm: "TST", typ: "Flags", commutative: true }, OpData { name: "TSTconst", arg_length: 1, reg: gp1flags, asm: "TST", aux: "Int32", typ: "Flags" }, OpData { name: "TEQ", arg_length: 2, reg: gp2flags, asm: "TEQ", typ: "Flags", commutative: true }, OpData { name: "TEQconst", arg_length: 1, reg: gp1flags, asm: "TEQ", aux: "Int32", typ: "Flags" }, OpData { name: "CMPF", arg_length: 2, reg: fp2flags, asm: "CMPF", typ: "Flags" }, OpData { name: "CMPD", arg_length: 2, reg: fp2flags, asm: "CMPD", typ: "Flags" }, OpData { name: "CMPshiftLL", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int32", typ: "Flags" }, OpData { name: "CMPshiftRL", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int32", typ: "Flags" }, OpData { name: "CMPshiftRA", arg_length: 2, reg: gp2flags, asm: "CMP", aux: "Int32", typ: "Flags" }, OpData { name: "CMNshiftLL", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int32", typ: "Flags" }, OpData { name: "CMNshiftRL", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int32", typ: "Flags" }, OpData { name: "CMNshiftRA", arg_length: 2, reg: gp2flags, asm: "CMN", aux: "Int32", typ: "Flags" }, OpData { name: "TSTshiftLL", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int32", typ: "Flags" }, OpData { name: "TSTshiftRL", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int32", typ: "Flags" }, OpData { name: "TSTshiftRA", arg_length: 2, reg: gp2flags, asm: "TST", aux: "Int32", typ: "Flags" }, OpData { name: "TEQshiftLL", arg_length: 2, reg: gp2flags, asm: "TEQ", aux: "Int32", typ: "Flags" }, OpData { name: "TEQshiftRL", arg_length: 2, reg: gp2flags, asm: "TEQ", aux: "Int32", typ: "Flags" }, OpData { name: "TEQshiftRA", arg_length: 2, reg: gp2flags, asm: "TEQ", aux: "Int32", typ: "Flags" }, OpData { name: "CMPshiftLLreg", arg_length: 3, reg: gp3flags, asm: "CMP", typ: "Flags" }, OpData { name: "CMPshiftRLreg", arg_length: 3, reg: gp3flags, asm: "CMP", typ: "Flags" }, OpData { name: "CMPshiftRAreg", arg_length: 3, reg: gp3flags, asm: "CMP", typ: "Flags" }, OpData { name: "CMNshiftLLreg", arg_length: 3, reg: gp3flags, asm: "CMN", typ: "Flags" }, OpData { name: "CMNshiftRLreg", arg_length: 3, reg: gp3flags, asm: "CMN", typ: "Flags" }, OpData { name: "CMNshiftRAreg", arg_length: 3, reg: gp3flags, asm: "CMN", typ: "Flags" }, OpData { name: "TSTshiftLLreg", arg_length: 3, reg: gp3flags, asm: "TST", typ: "Flags" }, OpData { name: "TSTshiftRLreg", arg_length: 3, reg: gp3flags, asm: "TST", typ: "Flags" }, OpData { name: "TSTshiftRAreg", arg_length: 3, reg: gp3flags, asm: "TST", typ: "Flags" }, OpData { name: "TEQshiftLLreg", arg_length: 3, reg: gp3flags, asm: "TEQ", typ: "Flags" }, OpData { name: "TEQshiftRLreg", arg_length: 3, reg: gp3flags, asm: "TEQ", typ: "Flags" }, OpData { name: "TEQshiftRAreg", arg_length: 3, reg: gp3flags, asm: "TEQ", typ: "Flags" }, OpData { name: "CMPF0", arg_length: 1, reg: fp1flags, asm: "CMPF", typ: "Flags" }, OpData { name: "CMPD0", arg_length: 1, reg: fp1flags, asm: "CMPD", typ: "Flags" }, OpData {
        name: "MOVWconst",
        arg_length: 0,
        reg: gp01,
        aux: "Int32",
        asm: "MOVW",
        typ: "UInt32",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "MOVFconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float64",
        asm: "MOVF",
        typ: "Float32",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "MOVDconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float64",
        asm: "MOVD",
        typ: "Float64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "MOVWaddr",
        arg_length: 1,
        reg: RegInfo { inputs: [build_reg("SP").union(build_reg("SB"))], outputs: [gp] },
        aux: "SymOff",
        asm: "MOVW",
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
        typ: "UInt32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVFload",
        arg_length: 2,
        reg: fpload,
        aux: "SymOff",
        asm: "MOVF",
        typ: "Float32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDload",
        arg_length: 2,
        reg: fpload,
        aux: "SymOff",
        asm: "MOVD",
        typ: "Float64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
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
        name: "MOVFstore",
        arg_length: 3,
        reg: fpstore,
        aux: "SymOff",
        asm: "MOVF",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDstore",
        arg_length: 3,
        reg: fpstore,
        aux: "SymOff",
        asm: "MOVD",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData { name: "MOVWloadidx", arg_length: 3, reg: gp2load, asm: "MOVW", typ: "UInt32", addr_sink_arg0: true }, OpData {
        name: "MOVWloadshiftLL",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVW",
        aux: "Int32",
        typ: "UInt32",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWloadshiftRL",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVW",
        aux: "Int32",
        typ: "UInt32",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWloadshiftRA",
        arg_length: 3,
        reg: gp2load,
        asm: "MOVW",
        aux: "Int32",
        typ: "UInt32",
        addr_sink_arg0: true,
    }, OpData { name: "MOVBUloadidx", arg_length: 3, reg: gp2load, asm: "MOVBU", typ: "UInt8", addr_sink_arg0: true }, OpData { name: "MOVBloadidx", arg_length: 3, reg: gp2load, asm: "MOVB", typ: "Int8", addr_sink_arg0: true }, OpData { name: "MOVHUloadidx", arg_length: 3, reg: gp2load, asm: "MOVHU", typ: "UInt16", addr_sink_arg0: true }, OpData { name: "MOVHloadidx", arg_length: 3, reg: gp2load, asm: "MOVH", typ: "Int16", addr_sink_arg0: true }, OpData { name: "MOVWstoreidx", arg_length: 4, reg: gp2store, asm: "MOVW", typ: "Mem", addr_sink_arg0: true }, OpData {
        name: "MOVWstoreshiftLL",
        arg_length: 4,
        reg: gp2store,
        asm: "MOVW",
        aux: "Int32",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstoreshiftRL",
        arg_length: 4,
        reg: gp2store,
        asm: "MOVW",
        aux: "Int32",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstoreshiftRA",
        arg_length: 4,
        reg: gp2store,
        asm: "MOVW",
        aux: "Int32",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData { name: "MOVBstoreidx", arg_length: 4, reg: gp2store, asm: "MOVB", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVHstoreidx", arg_length: 4, reg: gp2store, asm: "MOVH", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVBS", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVHS", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData {
        name: "MOVWnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [gp] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "MOVWF", arg_length: 1, reg: gpfp, asm: "MOVWF", early_ok: true }, OpData { name: "MOVWD", arg_length: 1, reg: gpfp, asm: "MOVWD", early_ok: true }, OpData { name: "MOVWUF", arg_length: 1, reg: gpfp, asm: "MOVWF", early_ok: true }, OpData { name: "MOVWUD", arg_length: 1, reg: gpfp, asm: "MOVWD", early_ok: true }, OpData { name: "MOVFW", arg_length: 1, reg: fpgp, asm: "MOVFW", early_ok: true }, OpData { name: "MOVDW", arg_length: 1, reg: fpgp, asm: "MOVDW", early_ok: true }, OpData { name: "MOVFWU", arg_length: 1, reg: fpgp, asm: "MOVFW", early_ok: true }, OpData { name: "MOVDWU", arg_length: 1, reg: fpgp, asm: "MOVDW", early_ok: true }, OpData { name: "MOVFD", arg_length: 1, reg: fp11, asm: "MOVFD", early_ok: true }, OpData { name: "MOVDF", arg_length: 1, reg: fp11, asm: "MOVDF", early_ok: true }, OpData {
        name: "CMOVWHSconst",
        arg_length: 2,
        reg: gp1flags1,
        asm: "MOVW",
        aux: "Int32",
        result_in_arg0: true,
        early_ok: true,
    }, OpData {
        name: "CMOVWLSconst",
        arg_length: 2,
        reg: gp1flags1,
        asm: "MOVW",
        aux: "Int32",
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "SRAcond", arg_length: 3, reg: gp2flags1, asm: "SRA", early_ok: true }, OpData {
        name: "CALLstatic",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "CALLtail",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
        tail_call: true,
    }, OpData {
        name: "CALLtailinter",
        arg_length: 2,
        reg: RegInfo { inputs: [gp], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
        tail_call: true,
    }, OpData {
        name: "CALLclosure",
        arg_length: 3,
        reg: RegInfo { inputs: [gpsp, build_reg("R7"), RegMask {}], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "CALLinter",
        arg_length: 2,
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
    }, OpData { name: "Equal", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "NotEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThan", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterThan", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqual", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessThanU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LessEqualU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterThanU", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "GreaterEqualU", arg_length: 1, reg: readflags, early_ok: true }, OpData {
        name: "DUFFZERO",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R1"), build_reg("R0")], clobbers: build_reg("R1 R12 R14") },
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "DUFFCOPY",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R2"), build_reg("R1")], clobbers: build_reg("R0 R1 R2 R12 R14") },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredZero",
        aux: "Int64",
        arg_length: 4,
        reg: RegInfo { inputs: [build_reg("R1"), gp, gp], clobbers: build_reg("R1") },
        clobber_flags: true,
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMove",
        aux: "Int64",
        arg_length: 4,
        reg: RegInfo { inputs: [build_reg("R2"), build_reg("R1"), gp], clobbers: build_reg("R1 R2") },
        clobber_flags: true,
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [build_reg("R7")] }, zero_width: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredPanicBoundsRR",
        arg_length: 3,
        aux: "Int64",
        reg: RegInfo { inputs: [gp.minus(lr), gp.minus(lr)] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsRC",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [gp.minus(lr)] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsCR",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [gp.minus(lr)] },
        typ: "Mem",
        call: true,
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData {
        name: "LoweredPanicExtendRR",
        arg_length: 4,
        aux: "Int64",
        reg: RegInfo { inputs: [r0.union(r1).union(r2).union(r3), r0.union(r1).union(r2).union(r3), gp] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicExtendRC",
        arg_length: 3,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [r0.union(r1).union(r2).union(r3), r0.union(r1).union(r2).union(r3)] },
        typ: "Mem",
        call: true,
    }, OpData { name: "FlagConstant", aux: "FlagConstant" }, OpData { name: "InvertFlags", arg_length: 1 }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(gpg).union(build_reg("R12 R14")), outputs: [build_reg("R8")] },
        clobber_flags: true,
        aux: "Int64",
    }]
    let blocks: [BlockData] = [
        BlockData { name: "EQ", controls: 1 }, BlockData { name: "NE", controls: 1 },
        BlockData { name: "LT", controls: 1 }, BlockData { name: "LE", controls: 1 },
        BlockData { name: "GT", controls: 1 }, BlockData { name: "GE", controls: 1 },
        BlockData { name: "ULT", controls: 1 }, BlockData { name: "ULE", controls: 1 },
        BlockData { name: "UGT", controls: 1 }, BlockData { name: "UGE", controls: 1 },
        BlockData { name: "LTnoov", controls: 1 }, BlockData { name: "LEnoov", controls: 1 },
        BlockData { name: "GTnoov", controls: 1 }, BlockData { name: "GEnoov", controls: 1 }
    ]
    archs = archs.appending(Arch {
        name_field: "ARM",
        pkg: "cmd/internal/obj/arm",
        genfile: "../../arm/ssa.go",
        ops: ops,
        blocks: blocks,
        regnames: reg_names_arm,
        gpregmask: gp,
        fpregmask: fp,
        framepointerreg: -1,
        linkreg: num["R14"] as int8,
    })
}
