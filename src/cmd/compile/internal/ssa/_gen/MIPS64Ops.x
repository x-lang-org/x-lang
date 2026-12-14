// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/MIPS64Ops.go
module main

import strings

// Note: registers not used in regalloc are not included in this list,
// so that regmask stays within int64
// Be careful when hand coding regmasks.
let reg_names_mips64 = [
    "ZERO", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
    "R14", "R15", "R16", "R17", "R18", "R19", "R20", "R21", "R22", "R24", "R25", "SP", "g",
    "R31", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
    "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21", "F22", "F23", "F24", "F25",
    "F26", "F27", "F28", "F29", "F30", "F31", "HI", "LO", "SB"
]

function init() {
    if reg_names_mips64.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_mips64 {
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
    let gp = build_reg("R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R18 R19 R20 R21 R22 R24 R25 R31")
    let gpg = gp.union(build_reg("g"))
    let gpsp = gp.union(build_reg("SP"))
    let gpspg = gpg.union(build_reg("SP"))
    let gpspsbg = gpspg.union(build_reg("SB"))
    let fp = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15 F16 F17 F18 F19 F20 F21 F22 F23 F24 F25 F26 F27 F28 F29 F30 F31")
    let lo = build_reg("LO")
    let hi = build_reg("HI")
    let caller_save = gp.union(fp).union(lo).union(hi).union(build_reg("g"))
    let first16 = build_reg("R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16")
    let rz = build_reg("ZERO")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11sp = RegInfo { inputs: [gpspg], outputs: [gp] }
    let gp21 = RegInfo { inputs: [gpg, gpg.union(rz)], outputs: [gp] }
    let gp22clobbershilo = RegInfo { inputs: [gpg, gpg], outputs: [gp, gp], clobbers: hi.union(lo) }
    let gpload = RegInfo { inputs: [gpspsbg], outputs: [gp] }
    let gpstore = RegInfo { inputs: [gpspsbg, gpg.union(rz)] }
    let gpstore0 = RegInfo { inputs: [gpspsbg] }
    let gpxchg = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gpcas = RegInfo { inputs: [gpspsbg, gpg, gpg], outputs: [gp] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp] }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp] }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp2flags = RegInfo { inputs: [fp, fp] }
    let fpload = RegInfo { inputs: [gpspsbg], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gpspsbg, fp] }
    let readflags = RegInfo { inputs: nil, outputs: [gp] }
    let ops: [OpData] = [OpData { name: "ADDV", arg_length: 2, reg: gp21, asm: "ADDVU", commutative: true, early_ok: true }, OpData { name: "ADDVconst", arg_length: 1, reg: gp11sp, asm: "ADDVU", aux: "Int64", early_ok: true }, OpData { name: "SUBV", arg_length: 2, reg: gp21, asm: "SUBVU", early_ok: true }, OpData { name: "SUBVconst", arg_length: 1, reg: gp11, asm: "SUBVU", aux: "Int64", early_ok: true }, OpData {
        name: "MULV",
        arg_length: 2,
        reg: gp22clobbershilo,
        asm: "MULV",
        commutative: true,
        typ: "(Int64,Int64)",
        early_ok: true,
    }, OpData {
        name: "MULVU",
        arg_length: 2,
        reg: gp22clobbershilo,
        asm: "MULVU",
        commutative: true,
        typ: "(UInt64,UInt64)",
        early_ok: true,
    }, OpData { name: "DIVV", arg_length: 2, reg: gp22clobbershilo, asm: "DIVV", typ: "(Int64,Int64)" }, OpData { name: "DIVVU", arg_length: 2, reg: gp22clobbershilo, asm: "DIVVU", typ: "(UInt64,UInt64)" }, OpData { name: "ADDF", arg_length: 2, reg: fp21, asm: "ADDF", commutative: true, early_ok: true }, OpData { name: "ADDD", arg_length: 2, reg: fp21, asm: "ADDD", commutative: true, early_ok: true }, OpData { name: "SUBF", arg_length: 2, reg: fp21, asm: "SUBF", early_ok: true }, OpData { name: "SUBD", arg_length: 2, reg: fp21, asm: "SUBD", early_ok: true }, OpData { name: "MULF", arg_length: 2, reg: fp21, asm: "MULF", commutative: true, early_ok: true }, OpData { name: "MULD", arg_length: 2, reg: fp21, asm: "MULD", commutative: true, early_ok: true }, OpData { name: "DIVF", arg_length: 2, reg: fp21, asm: "DIVF", early_ok: true }, OpData { name: "DIVD", arg_length: 2, reg: fp21, asm: "DIVD", early_ok: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDconst", arg_length: 1, reg: gp11, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "OR", commutative: true, early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "OR", aux: "Int64", early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "XOR", commutative: true, typ: "UInt64", early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "XOR", aux: "Int64", typ: "UInt64", early_ok: true }, OpData { name: "NOR", arg_length: 2, reg: gp21, asm: "NOR", commutative: true, early_ok: true }, OpData { name: "NEGV", arg_length: 1, reg: gp11, early_ok: true }, OpData { name: "NEGF", arg_length: 1, reg: fp11, asm: "NEGF", early_ok: true }, OpData { name: "NEGD", arg_length: 1, reg: fp11, asm: "NEGD", early_ok: true }, OpData { name: "ABSF", arg_length: 1, reg: fp11, asm: "ABSF", early_ok: true }, OpData { name: "ABSD", arg_length: 1, reg: fp11, asm: "ABSD", early_ok: true }, OpData { name: "SQRTD", arg_length: 1, reg: fp11, asm: "SQRTD", early_ok: true }, OpData { name: "SQRTF", arg_length: 1, reg: fp11, asm: "SQRTF", early_ok: true }, OpData { name: "SLLV", arg_length: 2, reg: gp21, asm: "SLLV", early_ok: true }, OpData { name: "SLLVconst", arg_length: 1, reg: gp11, asm: "SLLV", aux: "Int64", early_ok: true }, OpData { name: "SRLV", arg_length: 2, reg: gp21, asm: "SRLV", early_ok: true }, OpData { name: "SRLVconst", arg_length: 1, reg: gp11, asm: "SRLV", aux: "Int64", early_ok: true }, OpData { name: "SRAV", arg_length: 2, reg: gp21, asm: "SRAV", early_ok: true }, OpData { name: "SRAVconst", arg_length: 1, reg: gp11, asm: "SRAV", aux: "Int64", early_ok: true }, OpData { name: "SGT", arg_length: 2, reg: gp21, asm: "SGT", typ: "Bool", early_ok: true }, OpData { name: "SGTconst", arg_length: 1, reg: gp11, asm: "SGT", aux: "Int64", typ: "Bool", early_ok: true }, OpData { name: "SGTU", arg_length: 2, reg: gp21, asm: "SGTU", typ: "Bool", early_ok: true }, OpData { name: "SGTUconst", arg_length: 1, reg: gp11, asm: "SGTU", aux: "Int64", typ: "Bool", early_ok: true }, OpData { name: "CMPEQF", arg_length: 2, reg: fp2flags, asm: "CMPEQF", typ: "Flags" }, OpData { name: "CMPEQD", arg_length: 2, reg: fp2flags, asm: "CMPEQD", typ: "Flags" }, OpData { name: "CMPGEF", arg_length: 2, reg: fp2flags, asm: "CMPGEF", typ: "Flags" }, OpData { name: "CMPGED", arg_length: 2, reg: fp2flags, asm: "CMPGED", typ: "Flags" }, OpData { name: "CMPGTF", arg_length: 2, reg: fp2flags, asm: "CMPGTF", typ: "Flags" }, OpData { name: "CMPGTD", arg_length: 2, reg: fp2flags, asm: "CMPGTD", typ: "Flags" }, OpData {
        name: "MOVVconst",
        arg_length: 0,
        reg: gp01,
        aux: "Int64",
        asm: "MOVV",
        typ: "UInt64",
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
        name: "MOVVaddr",
        arg_length: 1,
        reg: RegInfo { inputs: [build_reg("SP").union(build_reg("SB"))], outputs: [gp] },
        aux: "SymOff",
        asm: "MOVV",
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
        name: "MOVVload",
        arg_length: 2,
        reg: gpload,
        aux: "SymOff",
        asm: "MOVV",
        typ: "UInt64",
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
        name: "MOVVstore",
        arg_length: 3,
        reg: gpstore,
        aux: "SymOff",
        asm: "MOVV",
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
    }, OpData { name: "ZERO", zero_width: true, fixed_reg: true, early_ok: true }, OpData { name: "MOVWfpgp", arg_length: 1, reg: fpgp, asm: "MOVW", early_ok: true }, OpData { name: "MOVWgpfp", arg_length: 1, reg: gpfp, asm: "MOVW", early_ok: true }, OpData { name: "MOVVfpgp", arg_length: 1, reg: fpgp, asm: "MOVV", early_ok: true }, OpData { name: "MOVVgpfp", arg_length: 1, reg: gpfp, asm: "MOVV", early_ok: true }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData { name: "MOVWUreg", arg_length: 1, reg: gp11, asm: "MOVWU", early_ok: true }, OpData { name: "MOVVreg", arg_length: 1, reg: gp11, asm: "MOVV", early_ok: true }, OpData {
        name: "MOVVnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [gp] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "MOVWF", arg_length: 1, reg: fp11, asm: "MOVWF", early_ok: true }, OpData { name: "MOVWD", arg_length: 1, reg: fp11, asm: "MOVWD", early_ok: true }, OpData { name: "MOVVF", arg_length: 1, reg: fp11, asm: "MOVVF", early_ok: true }, OpData { name: "MOVVD", arg_length: 1, reg: fp11, asm: "MOVVD", early_ok: true }, OpData { name: "TRUNCFW", arg_length: 1, reg: fp11, asm: "TRUNCFW", early_ok: true }, OpData { name: "TRUNCDW", arg_length: 1, reg: fp11, asm: "TRUNCDW", early_ok: true }, OpData { name: "TRUNCFV", arg_length: 1, reg: fp11, asm: "TRUNCFV", early_ok: true }, OpData { name: "TRUNCDV", arg_length: 1, reg: fp11, asm: "TRUNCDV", early_ok: true }, OpData { name: "MOVFD", arg_length: 1, reg: fp11, asm: "MOVFD", early_ok: true }, OpData { name: "MOVDF", arg_length: 1, reg: fp11, asm: "MOVDF", early_ok: true }, OpData {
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
        reg: RegInfo { inputs: [gpsp, build_reg("R22"), RegMask {}], clobbers: caller_save },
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
        name: "DUFFZERO",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [gp], clobbers: build_reg("R1 R31") },
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "DUFFCOPY",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R2"), build_reg("R1")], clobbers: build_reg("R1 R2 R31") },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredZero",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R1"), gp], clobbers: build_reg("R1") },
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
    }, OpData {
        name: "LoweredAtomicAnd32",
        arg_length: 3,
        reg: gpstore,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicOr32",
        arg_length: 3,
        reg: gpstore,
        asm: "OR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData { name: "LoweredAtomicLoad8", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad32", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad64", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicStore8", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore32", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore64", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData {
        name: "LoweredAtomicStorezero32",
        arg_length: 2,
        reg: gpstore0,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicStorezero64",
        arg_length: 2,
        reg: gpstore0,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicExchange64",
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
        name: "LoweredAtomicAdd64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAddconst32",
        arg_length: 2,
        reg: RegInfo { inputs: [gpspsbg], outputs: [gp] },
        aux: "Int32",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAddconst64",
        arg_length: 2,
        reg: RegInfo { inputs: [gpspsbg], outputs: [gp] },
        aux: "Int64",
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
        name: "LoweredNilCheck",
        arg_length: 2,
        reg: RegInfo { inputs: [gpg] },
        nil_check: true,
        fault_on_nil_arg0: true,
    }, OpData { name: "FPFlagTrue", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "FPFlagFalse", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [build_reg("R22")] }, zero_width: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(gpg).union(build_reg("R31")), outputs: [build_reg("R25")] },
        clobber_flags: true,
        aux: "Int64",
    }, OpData { name: "LoweredPubBarrier", arg_length: 1, asm: "SYNC", has_side_effects: true }, OpData {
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
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }]
    let blocks: [BlockData] = [
        BlockData { name: "EQ", controls: 1 }, BlockData { name: "NE", controls: 1 },
        BlockData { name: "LTZ", controls: 1 }, BlockData { name: "LEZ", controls: 1 },
        BlockData { name: "GTZ", controls: 1 }, BlockData { name: "GEZ", controls: 1 },
        BlockData { name: "FPT", controls: 1 }, BlockData { name: "FPF", controls: 1 }
    ]
    archs = archs.appending(Arch {
        name_field: "MIPS64",
        pkg: "cmd/internal/obj/mips",
        genfile: "../../mips64/ssa.go",
        ops: ops,
        blocks: blocks,
        regnames: reg_names_mips64,
        gpregmask: gp,
        fpregmask: fp,
        specialregmask: hi.union(lo),
        framepointerreg: -1,
        linkreg: num["R31"] as int8,
    })
}
