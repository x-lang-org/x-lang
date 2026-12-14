// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/MIPSOps.go
module main

import strings

// Note: registers not used in regalloc are not included in this list,
// so that regmask stays within int64
// Be careful when hand coding regmasks.
let reg_names_mips = [
    "R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
    "R14", "R15", "R16", "R17", "R18", "R19", "R20", "R21", "R22", "R24", "R25", "R28", "SP",
    "g", "R31", "F0", "F2", "F4", "F6", "F8", "F10", "F12", "F14", "F16", "F18", "F20", "F22",
    "F24", "F26", "F28", "F30", "HI", "LO", "SB"
]

function init() {
    if reg_names_mips.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_mips {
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
    let gp = build_reg("R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R18 R19 R20 R21 R22 R24 R25 R28 R31")
    let gpg = gp.union(build_reg("g"))
    let gpsp = gp.union(build_reg("SP"))
    let gpspg = gpg.union(build_reg("SP"))
    let gpspsbg = gpspg.union(build_reg("SB"))
    let fp = build_reg("F0 F2 F4 F6 F8 F10 F12 F14 F16 F18 F20 F22 F24 F26 F28 F30")
    let lo = build_reg("LO")
    let hi = build_reg("HI")
    let caller_save = gp.union(fp).union(lo).union(hi).union(build_reg("g"))
    let first16 = build_reg("R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16")
    let first4 = build_reg("R1 R2 R3 R4")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11sp = RegInfo { inputs: [gpspg], outputs: [gp] }
    let gp21 = RegInfo { inputs: [gpg, gpg], outputs: [gp] }
    let gp31 = RegInfo { inputs: [gp, gp, gp], outputs: [gp] }
    let gp22clobbershilo = RegInfo { inputs: [gpg, gpg], outputs: [gp, gp], clobbers: hi.union(lo) }
    let gpload = RegInfo { inputs: [gpspsbg], outputs: [gp] }
    let gpstore = RegInfo { inputs: [gpspsbg, gpg] }
    let gpxchg = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gpcas = RegInfo { inputs: [gpspsbg, gpg, gpg], outputs: [gp] }
    let gpstore0 = RegInfo { inputs: [gpspsbg] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp] }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp2flags = RegInfo { inputs: [fp, fp] }
    let fpload = RegInfo { inputs: [gpspsbg], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gpspsbg, fp] }
    let readflags = RegInfo { inputs: nil, outputs: [gp] }
    let ops: [OpData] = [OpData { name: "ADD", arg_length: 2, reg: gp21, asm: "ADDU", commutative: true, early_ok: true }, OpData { name: "ADDconst", arg_length: 1, reg: gp11sp, asm: "ADDU", aux: "Int32", early_ok: true }, OpData { name: "SUB", arg_length: 2, reg: gp21, asm: "SUBU", early_ok: true }, OpData { name: "SUBconst", arg_length: 1, reg: gp11, asm: "SUBU", aux: "Int32", early_ok: true }, OpData {
        name: "MUL",
        arg_length: 2,
        reg: RegInfo { inputs: [gpg, gpg], outputs: [gp], clobbers: hi.union(lo) },
        asm: "MUL",
        commutative: true,
        early_ok: true,
    }, OpData {
        name: "MULT",
        arg_length: 2,
        reg: gp22clobbershilo,
        asm: "MUL",
        commutative: true,
        typ: "(Int32,Int32)",
        early_ok: true,
    }, OpData {
        name: "MULTU",
        arg_length: 2,
        reg: gp22clobbershilo,
        asm: "MULU",
        commutative: true,
        typ: "(UInt32,UInt32)",
        early_ok: true,
    }, OpData { name: "DIV", arg_length: 2, reg: gp22clobbershilo, asm: "DIV", typ: "(Int32,Int32)" }, OpData { name: "DIVU", arg_length: 2, reg: gp22clobbershilo, asm: "DIVU", typ: "(UInt32,UInt32)" }, OpData { name: "ADDF", arg_length: 2, reg: fp21, asm: "ADDF", commutative: true, early_ok: true }, OpData { name: "ADDD", arg_length: 2, reg: fp21, asm: "ADDD", commutative: true, early_ok: true }, OpData { name: "SUBF", arg_length: 2, reg: fp21, asm: "SUBF", early_ok: true }, OpData { name: "SUBD", arg_length: 2, reg: fp21, asm: "SUBD", early_ok: true }, OpData { name: "MULF", arg_length: 2, reg: fp21, asm: "MULF", commutative: true, early_ok: true }, OpData { name: "MULD", arg_length: 2, reg: fp21, asm: "MULD", commutative: true, early_ok: true }, OpData { name: "DIVF", arg_length: 2, reg: fp21, asm: "DIVF", early_ok: true }, OpData { name: "DIVD", arg_length: 2, reg: fp21, asm: "DIVD", early_ok: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDconst", arg_length: 1, reg: gp11, asm: "AND", aux: "Int32", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "OR", commutative: true, early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "OR", aux: "Int32", early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "XOR", commutative: true, typ: "UInt32", early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "XOR", aux: "Int32", typ: "UInt32", early_ok: true }, OpData { name: "NOR", arg_length: 2, reg: gp21, asm: "NOR", commutative: true, early_ok: true }, OpData { name: "NEG", arg_length: 1, reg: gp11, early_ok: true }, OpData { name: "NEGF", arg_length: 1, reg: fp11, asm: "NEGF", early_ok: true }, OpData { name: "NEGD", arg_length: 1, reg: fp11, asm: "NEGD", early_ok: true }, OpData { name: "ABSD", arg_length: 1, reg: fp11, asm: "ABSD", early_ok: true }, OpData { name: "SQRTD", arg_length: 1, reg: fp11, asm: "SQRTD", early_ok: true }, OpData { name: "SQRTF", arg_length: 1, reg: fp11, asm: "SQRTF", early_ok: true }, OpData { name: "SLL", arg_length: 2, reg: gp21, asm: "SLL", early_ok: true }, OpData { name: "SLLconst", arg_length: 1, reg: gp11, asm: "SLL", aux: "Int32", early_ok: true }, OpData { name: "SRL", arg_length: 2, reg: gp21, asm: "SRL", early_ok: true }, OpData { name: "SRLconst", arg_length: 1, reg: gp11, asm: "SRL", aux: "Int32", early_ok: true }, OpData { name: "SRA", arg_length: 2, reg: gp21, asm: "SRA", early_ok: true }, OpData { name: "SRAconst", arg_length: 1, reg: gp11, asm: "SRA", aux: "Int32", early_ok: true }, OpData { name: "CLZ", arg_length: 1, reg: gp11, asm: "CLZ", early_ok: true }, OpData { name: "SGT", arg_length: 2, reg: gp21, asm: "SGT", typ: "Bool", early_ok: true }, OpData { name: "SGTconst", arg_length: 1, reg: gp11, asm: "SGT", aux: "Int32", typ: "Bool", early_ok: true }, OpData { name: "SGTzero", arg_length: 1, reg: gp11, asm: "SGT", typ: "Bool", early_ok: true }, OpData { name: "SGTU", arg_length: 2, reg: gp21, asm: "SGTU", typ: "Bool", early_ok: true }, OpData { name: "SGTUconst", arg_length: 1, reg: gp11, asm: "SGTU", aux: "Int32", typ: "Bool", early_ok: true }, OpData { name: "SGTUzero", arg_length: 1, reg: gp11, asm: "SGTU", typ: "Bool", early_ok: true }, OpData { name: "CMPEQF", arg_length: 2, reg: fp2flags, asm: "CMPEQF", typ: "Flags" }, OpData { name: "CMPEQD", arg_length: 2, reg: fp2flags, asm: "CMPEQD", typ: "Flags" }, OpData { name: "CMPGEF", arg_length: 2, reg: fp2flags, asm: "CMPGEF", typ: "Flags" }, OpData { name: "CMPGED", arg_length: 2, reg: fp2flags, asm: "CMPGED", typ: "Flags" }, OpData { name: "CMPGTF", arg_length: 2, reg: fp2flags, asm: "CMPGTF", typ: "Flags" }, OpData { name: "CMPGTD", arg_length: 2, reg: fp2flags, asm: "CMPGTD", typ: "Flags" }, OpData {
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
        aux: "Float32",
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
    }, OpData { name: "MOVWfpgp", arg_length: 1, reg: fpgp, asm: "MOVW", early_ok: true }, OpData { name: "MOVWgpfp", arg_length: 1, reg: gpfp, asm: "MOVW", early_ok: true }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData {
        name: "MOVWnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [gp] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "CMOVZ", arg_length: 3, reg: gp31, asm: "CMOVZ", result_in_arg0: true, early_ok: true }, OpData {
        name: "CMOVZzero",
        arg_length: 2,
        reg: RegInfo { inputs: [gp, gpg], outputs: [gp] },
        asm: "CMOVZ",
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "MOVWF", arg_length: 1, reg: fp11, asm: "MOVWF", early_ok: true }, OpData { name: "MOVWD", arg_length: 1, reg: fp11, asm: "MOVWD", early_ok: true }, OpData { name: "TRUNCFW", arg_length: 1, reg: fp11, asm: "TRUNCFW", early_ok: true }, OpData { name: "TRUNCDW", arg_length: 1, reg: fp11, asm: "TRUNCDW", early_ok: true }, OpData { name: "MOVFD", arg_length: 1, reg: fp11, asm: "MOVFD", early_ok: true }, OpData { name: "MOVDF", arg_length: 1, reg: fp11, asm: "MOVDF", early_ok: true }, OpData {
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
    }, OpData { name: "LoweredAtomicLoad8", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad32", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicStore8", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore32", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStorezero", arg_length: 2, reg: gpstore0, fault_on_nil_arg0: true, has_side_effects: true }, OpData {
        name: "LoweredAtomicExchange",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAdd",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAddconst",
        arg_length: 2,
        reg: RegInfo { inputs: [gpspsbg], outputs: [gp] },
        aux: "Int32",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAnd",
        arg_length: 3,
        reg: gpstore,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicOr",
        arg_length: 3,
        reg: gpstore,
        asm: "OR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredZero",
        aux: "Int32",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R1"), gp], clobbers: build_reg("R1") },
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMove",
        aux: "Int32",
        arg_length: 4,
        reg: RegInfo { inputs: [build_reg("R2"), build_reg("R1"), gp], clobbers: build_reg("R1 R2") },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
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
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData {
        name: "LoweredPanicExtendRR",
        arg_length: 4,
        aux: "Int64",
        reg: RegInfo { inputs: [first4, first4, first16] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicExtendRC",
        arg_length: 3,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first4, first4] },
        typ: "Mem",
        call: true,
    }]
    let blocks: [BlockData] = [
        BlockData { name: "EQ", controls: 1 }, BlockData { name: "NE", controls: 1 },
        BlockData { name: "LTZ", controls: 1 }, BlockData { name: "LEZ", controls: 1 },
        BlockData { name: "GTZ", controls: 1 }, BlockData { name: "GEZ", controls: 1 },
        BlockData { name: "FPT", controls: 1 }, BlockData { name: "FPF", controls: 1 }
    ]
    archs = archs.appending(Arch {
        name_field: "MIPS",
        pkg: "cmd/internal/obj/mips",
        genfile: "../../mips/ssa.go",
        ops: ops,
        blocks: blocks,
        regnames: reg_names_mips,
        gpregmask: gp,
        fpregmask: fp,
        specialregmask: hi.union(lo),
        framepointerreg: -1,
        linkreg: num["R31"] as int8,
    })
}
