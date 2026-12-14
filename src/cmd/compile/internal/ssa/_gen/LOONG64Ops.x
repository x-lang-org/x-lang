// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/LOONG64Ops.go
module main

import strings

// Note: registers not used in regalloc are not included in this list,
// so that regmask stays within int64
// Be careful when hand coding regmasks.
let reg_names_loong64 = [
    "ZERO", "R1", "SP", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13", "R14",
    "R15", "R16", "R17", "R18", "R19", "R20", "R21", "g", "R23", "R24", "R25", "R26", "R27",
    "R28", "R29", "R31", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10",
    "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21", "F22", "F23",
    "F24", "F25", "F26", "F27", "F28", "F29", "F30", "F31", "SB"
]

function init() {
    if reg_names_loong64.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_loong64 {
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
    let gp = build_reg("R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R18 R19 R20 R21 R23 R24 R25 R26 R27 R28 R29 R31")
    let gpg = gp.union(build_reg("g"))
    let gpsp = gp.union(build_reg("SP"))
    let gpspg = gpg.union(build_reg("SP"))
    let gpspsbg = gpspg.union(build_reg("SB"))
    let fp = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15 F16 F17 F18 F19 F20 F21 F22 F23 F24 F25 F26 F27 F28 F29 F30 F31")
    let caller_save = gp.union(fp).union(build_reg("g"))
    let first16 = build_reg("R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R18 R19")
    let rz = build_reg("ZERO")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpg], outputs: [gp] }
    let gp11sp = RegInfo { inputs: [gpspg], outputs: [gp] }
    let gp21 = RegInfo { inputs: [gpg, gpg.union(rz)], outputs: [gp] }
    let gpload = RegInfo { inputs: [gpspsbg], outputs: [gp] }
    let gp2load = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gpstore = RegInfo { inputs: [gpspsbg, gpg] }
    let gpstore2 = RegInfo { inputs: [gpspsbg, gpg, gpg.union(rz)] }
    let gpoldatom = RegInfo { inputs: [gpspsbg, gpg] }
    let gpxchg = RegInfo { inputs: [gpspsbg, gpg], outputs: [gp] }
    let gpcas = RegInfo { inputs: [gpspsbg, gpg, gpg], outputs: [gp] }
    let preldreg = RegInfo { inputs: [gpspg] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp31 = RegInfo { inputs: [fp, fp, fp], outputs: [fp] }
    let fp2flags = RegInfo { inputs: [fp, fp] }
    let fpload = RegInfo { inputs: [gpspsbg], outputs: [fp] }
    let fp2load = RegInfo { inputs: [gpspsbg, gpg], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gpspsbg, fp] }
    let fpstore2 = RegInfo { inputs: [gpspsbg, gpg, fp] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp] }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp] }
    let readflags = RegInfo { inputs: nil, outputs: [gp] }
    let ops: [OpData] = [OpData { name: "NEGV", arg_length: 1, reg: gp11, early_ok: true }, OpData { name: "NEGF", arg_length: 1, reg: fp11, asm: "NEGF", early_ok: true }, OpData { name: "NEGD", arg_length: 1, reg: fp11, asm: "NEGD", early_ok: true }, OpData { name: "SQRTD", arg_length: 1, reg: fp11, asm: "SQRTD", early_ok: true }, OpData { name: "SQRTF", arg_length: 1, reg: fp11, asm: "SQRTF", early_ok: true }, OpData { name: "ABSF", arg_length: 1, reg: fp11, asm: "ABSF", early_ok: true }, OpData { name: "ABSD", arg_length: 1, reg: fp11, asm: "ABSD", early_ok: true }, OpData { name: "CLZW", arg_length: 1, reg: gp11, asm: "CLZW", early_ok: true }, OpData { name: "CLZV", arg_length: 1, reg: gp11, asm: "CLZV", early_ok: true }, OpData { name: "CTZW", arg_length: 1, reg: gp11, asm: "CTZW", early_ok: true }, OpData { name: "CTZV", arg_length: 1, reg: gp11, asm: "CTZV", early_ok: true }, OpData { name: "REVB2H", arg_length: 1, reg: gp11, asm: "REVB2H", early_ok: true }, OpData { name: "REVB2W", arg_length: 1, reg: gp11, asm: "REVB2W", early_ok: true }, OpData { name: "REVB4H", arg_length: 1, reg: gp11, asm: "REVB4H", early_ok: true }, OpData { name: "REVBV", arg_length: 1, reg: gp11, asm: "REVBV", early_ok: true }, OpData { name: "BITREV4B", arg_length: 1, reg: gp11, asm: "BITREV4B", early_ok: true }, OpData { name: "BITREVW", arg_length: 1, reg: gp11, asm: "BITREVW", early_ok: true }, OpData { name: "BITREVV", arg_length: 1, reg: gp11, asm: "BITREVV", early_ok: true }, OpData { name: "VPCNT64", arg_length: 1, reg: fp11, asm: "VPCNTV" }, OpData { name: "VPCNT32", arg_length: 1, reg: fp11, asm: "VPCNTW" }, OpData { name: "VPCNT16", arg_length: 1, reg: fp11, asm: "VPCNTH" }, OpData { name: "ADDV", arg_length: 2, reg: gp21, asm: "ADDVU", commutative: true, early_ok: true }, OpData { name: "ADDVconst", arg_length: 1, reg: gp11sp, asm: "ADDVU", aux: "Int64", early_ok: true }, OpData { name: "ADDV16const", arg_length: 1, reg: gp11sp, asm: "ADDV16", aux: "Int64", early_ok: true }, OpData { name: "SUBV", arg_length: 2, reg: gp21, asm: "SUBVU", early_ok: true }, OpData { name: "SUBVconst", arg_length: 1, reg: gp11, asm: "SUBVU", aux: "Int64", early_ok: true }, OpData { name: "MULV", arg_length: 2, reg: gp21, asm: "MULV", commutative: true, typ: "Int64", early_ok: true }, OpData { name: "MULHV", arg_length: 2, reg: gp21, asm: "MULHV", commutative: true, typ: "Int64", early_ok: true }, OpData { name: "MULHVU", arg_length: 2, reg: gp21, asm: "MULHVU", commutative: true, typ: "UInt64", early_ok: true }, OpData { name: "MULH", arg_length: 2, reg: gp21, asm: "MULH", commutative: true, typ: "Int32", early_ok: true }, OpData { name: "MULHU", arg_length: 2, reg: gp21, asm: "MULHU", commutative: true, typ: "UInt32", early_ok: true }, OpData { name: "DIVV", arg_length: 2, reg: gp21, asm: "DIVV", typ: "Int64" }, OpData { name: "DIVVU", arg_length: 2, reg: gp21, asm: "DIVVU", typ: "UInt64" }, OpData { name: "REMV", arg_length: 2, reg: gp21, asm: "REMV", typ: "Int64" }, OpData { name: "REMVU", arg_length: 2, reg: gp21, asm: "REMVU", typ: "UInt64" }, OpData { name: "MULWVW", arg_length: 2, reg: gp21, asm: "MULWVW", commutative: true, early_ok: true }, OpData { name: "MULWVWU", arg_length: 2, reg: gp21, asm: "MULWVWU", commutative: true, early_ok: true }, OpData { name: "ADDF", arg_length: 2, reg: fp21, asm: "ADDF", commutative: true, early_ok: true }, OpData { name: "ADDD", arg_length: 2, reg: fp21, asm: "ADDD", commutative: true, early_ok: true }, OpData { name: "SUBF", arg_length: 2, reg: fp21, asm: "SUBF", early_ok: true }, OpData { name: "SUBD", arg_length: 2, reg: fp21, asm: "SUBD", early_ok: true }, OpData { name: "MULF", arg_length: 2, reg: fp21, asm: "MULF", commutative: true, early_ok: true }, OpData { name: "MULD", arg_length: 2, reg: fp21, asm: "MULD", commutative: true, early_ok: true }, OpData { name: "DIVF", arg_length: 2, reg: fp21, asm: "DIVF" }, OpData { name: "DIVD", arg_length: 2, reg: fp21, asm: "DIVD" }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDconst", arg_length: 1, reg: gp11, asm: "AND", aux: "Int64", early_ok: true }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "OR", commutative: true, early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "OR", aux: "Int64", early_ok: true }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "XOR", commutative: true, typ: "UInt64", early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "XOR", aux: "Int64", typ: "UInt64", early_ok: true }, OpData { name: "NOR", arg_length: 2, reg: gp21, asm: "NOR", commutative: true, early_ok: true }, OpData { name: "NORconst", arg_length: 1, reg: gp11, asm: "NOR", aux: "Int64", early_ok: true }, OpData { name: "ANDN", arg_length: 2, reg: gp21, asm: "ANDN", early_ok: true }, OpData { name: "ORN", arg_length: 2, reg: gp21, asm: "ORN", early_ok: true }, OpData { name: "FMADDF", arg_length: 3, reg: fp31, asm: "FMADDF", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FMADDD", arg_length: 3, reg: fp31, asm: "FMADDD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FMSUBF", arg_length: 3, reg: fp31, asm: "FMSUBF", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FMSUBD", arg_length: 3, reg: fp31, asm: "FMSUBD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FNMADDF", arg_length: 3, reg: fp31, asm: "FNMADDF", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FNMADDD", arg_length: 3, reg: fp31, asm: "FNMADDD", commutative: true, typ: "Float64", early_ok: true }, OpData { name: "FNMSUBF", arg_length: 3, reg: fp31, asm: "FNMSUBF", commutative: true, typ: "Float32", early_ok: true }, OpData { name: "FNMSUBD", arg_length: 3, reg: fp31, asm: "FNMSUBD", commutative: true, typ: "Float64", early_ok: true }, OpData {
        name: "FMINF",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMINF",
        commutative: true,
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "FMIND",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMIND",
        commutative: true,
        typ: "Float64",
        early_ok: true,
    }, OpData {
        name: "FMAXF",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMAXF",
        commutative: true,
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "FMAXD",
        arg_length: 2,
        reg: fp21,
        result_not_in_args: true,
        asm: "FMAXD",
        commutative: true,
        typ: "Float64",
        early_ok: true,
    }, OpData { name: "MASKEQZ", arg_length: 2, reg: gp21, asm: "MASKEQZ", early_ok: true }, OpData { name: "MASKNEZ", arg_length: 2, reg: gp21, asm: "MASKNEZ", early_ok: true }, OpData { name: "FCOPYSGD", arg_length: 2, reg: fp21, asm: "FCOPYSGD", early_ok: true }, OpData { name: "SLL", arg_length: 2, reg: gp21, asm: "SLL", early_ok: true }, OpData { name: "SLLV", arg_length: 2, reg: gp21, asm: "SLLV", early_ok: true }, OpData { name: "SLLconst", arg_length: 1, reg: gp11, asm: "SLL", aux: "Int64", early_ok: true }, OpData { name: "SLLVconst", arg_length: 1, reg: gp11, asm: "SLLV", aux: "Int64", early_ok: true }, OpData { name: "SRL", arg_length: 2, reg: gp21, asm: "SRL", early_ok: true }, OpData { name: "SRLV", arg_length: 2, reg: gp21, asm: "SRLV", early_ok: true }, OpData { name: "SRLconst", arg_length: 1, reg: gp11, asm: "SRL", aux: "Int64", early_ok: true }, OpData { name: "SRLVconst", arg_length: 1, reg: gp11, asm: "SRLV", aux: "Int64", early_ok: true }, OpData { name: "SRA", arg_length: 2, reg: gp21, asm: "SRA", early_ok: true }, OpData { name: "SRAV", arg_length: 2, reg: gp21, asm: "SRAV", early_ok: true }, OpData { name: "SRAconst", arg_length: 1, reg: gp11, asm: "SRA", aux: "Int64", early_ok: true }, OpData { name: "SRAVconst", arg_length: 1, reg: gp11, asm: "SRAV", aux: "Int64", early_ok: true }, OpData { name: "ROTR", arg_length: 2, reg: gp21, asm: "ROTR", early_ok: true }, OpData { name: "ROTRV", arg_length: 2, reg: gp21, asm: "ROTRV", early_ok: true }, OpData { name: "ROTRconst", arg_length: 1, reg: gp11, asm: "ROTR", aux: "Int64", early_ok: true }, OpData { name: "ROTRVconst", arg_length: 1, reg: gp11, asm: "ROTRV", aux: "Int64", early_ok: true }, OpData { name: "SGT", arg_length: 2, reg: gp21, asm: "SGT", typ: "Bool", early_ok: true }, OpData { name: "SGTconst", arg_length: 1, reg: gp11, asm: "SGT", aux: "Int64", typ: "Bool", early_ok: true }, OpData { name: "SGTU", arg_length: 2, reg: gp21, asm: "SGTU", typ: "Bool", early_ok: true }, OpData { name: "SGTUconst", arg_length: 1, reg: gp11, asm: "SGTU", aux: "Int64", typ: "Bool", early_ok: true }, OpData { name: "CMPEQF", arg_length: 2, reg: fp2flags, asm: "CMPEQF", typ: "Flags" }, OpData { name: "CMPEQD", arg_length: 2, reg: fp2flags, asm: "CMPEQD", typ: "Flags" }, OpData { name: "CMPGEF", arg_length: 2, reg: fp2flags, asm: "CMPGEF", typ: "Flags" }, OpData { name: "CMPGED", arg_length: 2, reg: fp2flags, asm: "CMPGED", typ: "Flags" }, OpData { name: "CMPGTF", arg_length: 2, reg: fp2flags, asm: "CMPGTF", typ: "Flags" }, OpData { name: "CMPGTD", arg_length: 2, reg: fp2flags, asm: "CMPGTD", typ: "Flags" }, OpData { name: "BSTRPICKW", arg_length: 1, reg: gp11, asm: "BSTRPICKW", aux: "Int64", early_ok: true }, OpData { name: "BSTRPICKV", arg_length: 1, reg: gp11, asm: "BSTRPICKV", aux: "Int64", early_ok: true }, OpData {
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
    }, OpData { name: "MOVVloadidx", arg_length: 3, reg: gp2load, asm: "MOVV", typ: "UInt64", addr_sink_arg0: true }, OpData { name: "MOVWloadidx", arg_length: 3, reg: gp2load, asm: "MOVW", typ: "Int32", addr_sink_arg0: true }, OpData { name: "MOVWUloadidx", arg_length: 3, reg: gp2load, asm: "MOVWU", typ: "UInt32", addr_sink_arg0: true }, OpData { name: "MOVHloadidx", arg_length: 3, reg: gp2load, asm: "MOVH", typ: "Int16", addr_sink_arg0: true }, OpData { name: "MOVHUloadidx", arg_length: 3, reg: gp2load, asm: "MOVHU", typ: "UInt16", addr_sink_arg0: true }, OpData { name: "MOVBloadidx", arg_length: 3, reg: gp2load, asm: "MOVB", typ: "Int8", addr_sink_arg0: true }, OpData { name: "MOVBUloadidx", arg_length: 3, reg: gp2load, asm: "MOVBU", typ: "UInt8", addr_sink_arg0: true }, OpData { name: "MOVFloadidx", arg_length: 3, reg: fp2load, asm: "MOVF", typ: "Float32", addr_sink_arg0: true }, OpData { name: "MOVDloadidx", arg_length: 3, reg: fp2load, asm: "MOVD", typ: "Float64", addr_sink_arg0: true }, OpData {
        name: "MOVBstore",
        arg_length: 3,
        reg: RegInfo { inputs: [gpspsbg, gpg.union(rz)] },
        aux: "SymOff",
        asm: "MOVB",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHstore",
        arg_length: 3,
        reg: RegInfo { inputs: [gpspsbg, gpg.union(rz)] },
        aux: "SymOff",
        asm: "MOVH",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstore",
        arg_length: 3,
        reg: RegInfo { inputs: [gpspsbg, gpg.union(rz)] },
        aux: "SymOff",
        asm: "MOVW",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVVstore",
        arg_length: 3,
        reg: RegInfo { inputs: [gpspsbg, gpg.union(rz)] },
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
    }, OpData { name: "MOVBstoreidx", arg_length: 4, reg: gpstore2, asm: "MOVB", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVHstoreidx", arg_length: 4, reg: gpstore2, asm: "MOVH", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVWstoreidx", arg_length: 4, reg: gpstore2, asm: "MOVW", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVVstoreidx", arg_length: 4, reg: gpstore2, asm: "MOVV", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVFstoreidx", arg_length: 4, reg: fpstore2, asm: "MOVF", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVDstoreidx", arg_length: 4, reg: fpstore2, asm: "MOVD", typ: "Mem", addr_sink_arg0: true }, OpData { name: "MOVWfpgp", arg_length: 1, reg: fpgp, asm: "MOVW", early_ok: true }, OpData { name: "MOVWgpfp", arg_length: 1, reg: gpfp, asm: "MOVW", early_ok: true }, OpData { name: "MOVVfpgp", arg_length: 1, reg: fpgp, asm: "MOVV", early_ok: true }, OpData { name: "MOVVgpfp", arg_length: 1, reg: gpfp, asm: "MOVV", early_ok: true }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", early_ok: true }, OpData { name: "MOVBUreg", arg_length: 1, reg: gp11, asm: "MOVBU", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", early_ok: true }, OpData { name: "MOVHUreg", arg_length: 1, reg: gp11, asm: "MOVHU", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", early_ok: true }, OpData { name: "MOVWUreg", arg_length: 1, reg: gp11, asm: "MOVWU", early_ok: true }, OpData { name: "MOVVreg", arg_length: 1, reg: gp11, asm: "MOVV", early_ok: true }, OpData {
        name: "MOVVnop",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [gp] },
        result_in_arg0: true,
        early_ok: true,
    }, OpData { name: "MOVWF", arg_length: 1, reg: fp11, asm: "MOVWF", early_ok: true }, OpData { name: "MOVWD", arg_length: 1, reg: fp11, asm: "MOVWD", early_ok: true }, OpData { name: "MOVVF", arg_length: 1, reg: fp11, asm: "MOVVF", early_ok: true }, OpData { name: "MOVVD", arg_length: 1, reg: fp11, asm: "MOVVD", early_ok: true }, OpData { name: "TRUNCFW", arg_length: 1, reg: fp11, asm: "TRUNCFW", early_ok: true }, OpData { name: "TRUNCDW", arg_length: 1, reg: fp11, asm: "TRUNCDW", early_ok: true }, OpData { name: "TRUNCFV", arg_length: 1, reg: fp11, asm: "TRUNCFV", early_ok: true }, OpData { name: "TRUNCDV", arg_length: 1, reg: fp11, asm: "TRUNCDV", early_ok: true }, OpData { name: "MOVFD", arg_length: 1, reg: fp11, asm: "MOVFD", early_ok: true }, OpData { name: "MOVDF", arg_length: 1, reg: fp11, asm: "MOVDF", early_ok: true }, OpData { name: "FRINTND", arg_length: 1, reg: fp11, asm: "VFRINTRNED" }, OpData { name: "FRINTMD", arg_length: 1, reg: fp11, asm: "VFRINTRMD" }, OpData { name: "FRINTPD", arg_length: 1, reg: fp11, asm: "VFRINTRPD" }, OpData { name: "FRINTZD", arg_length: 1, reg: fp11, asm: "VFRINTRZD" }, OpData { name: "LoweredRound32F", arg_length: 1, reg: fp11, result_in_arg0: true, early_ok: true }, OpData { name: "LoweredRound64F", arg_length: 1, reg: fp11, result_in_arg0: true, early_ok: true }, OpData {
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
        reg: RegInfo { inputs: [gpsp, build_reg("R29"), RegMask {}], clobbers: caller_save },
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
        reg: RegInfo { inputs: [gp], clobbers: build_reg("F31"), clobbers_arg0: true },
        fault_on_nil_arg0: true,
        need_int_temp: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredMove",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [gp.minus(build_reg("R23")), gp.minus(build_reg("R23"))], clobbers: build_reg("R23") },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMoveLoop",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo {
            inputs: [gp.minus(build_reg("R23 R24")), gp.minus(build_reg("R23 R24"))],
            clobbers: build_reg("R23 R24"),
            clobbers_arg0: true,
            clobbers_arg1: true,
        },
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "LoweredAtomicLoad8", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad32", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicLoad64", arg_length: 2, reg: gpload, fault_on_nil_arg0: true }, OpData { name: "LoweredAtomicStore8", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore32", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData { name: "LoweredAtomicStore64", arg_length: 3, reg: gpstore, fault_on_nil_arg0: true, has_side_effects: true }, OpData {
        name: "LoweredAtomicStore8Variant",
        arg_length: 3,
        reg: gpstore,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicStore32Variant",
        arg_length: 3,
        reg: gpstore,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicStore64Variant",
        arg_length: 3,
        reg: gpstore,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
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
        name: "LoweredAtomicExchange8Variant",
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
    }, OpData {
        name: "LoweredAtomicAdd64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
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
        name: "LoweredAtomicCas64Variant",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicCas32Variant",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
        unsafe_point: true,
    }, OpData {
        name: "LoweredAtomicAnd32",
        arg_length: 3,
        reg: gpoldatom,
        asm: "AMANDDBW",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr32",
        arg_length: 3,
        reg: gpoldatom,
        asm: "AMORDBW",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd32value",
        arg_length: 3,
        reg: gpxchg,
        asm: "AMANDDBW",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd64value",
        arg_length: 3,
        reg: gpxchg,
        asm: "AMANDDBV",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr32value",
        arg_length: 3,
        reg: gpxchg,
        asm: "AMORDBW",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr64value",
        arg_length: 3,
        reg: gpxchg,
        asm: "AMORDBV",
        result_not_in_args: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredNilCheck",
        arg_length: 2,
        reg: RegInfo { inputs: [gpg] },
        nil_check: true,
        fault_on_nil_arg0: true,
    }, OpData { name: "FPFlagTrue", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "FPFlagFalse", arg_length: 1, reg: readflags, early_ok: true }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [build_reg("R29")] }, zero_width: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(gpg).union(build_reg("R1")), outputs: [build_reg("R29")] },
        clobber_flags: true,
        aux: "Int64",
    }, OpData { name: "LoweredPubBarrier", arg_length: 1, asm: "DBAR", has_side_effects: true }, OpData {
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
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData { name: "PRELD", arg_length: 2, aux: "Int64", reg: preldreg, asm: "PRELD", has_side_effects: true }, OpData { name: "PRELDX", arg_length: 2, aux: "Int64", reg: preldreg, asm: "PRELDX", has_side_effects: true }, OpData { name: "ADDshiftLLV", arg_length: 2, aux: "Int64", reg: gp21, asm: "ALSLV", early_ok: true }, OpData { name: "ZERO", zero_width: true, fixed_reg: true, early_ok: true }]
    let blocks: [BlockData] = [
        BlockData { name: "EQZ", controls: 1 }, BlockData { name: "NEZ", controls: 1 },
        BlockData { name: "LTZ", controls: 1 }, BlockData { name: "LEZ", controls: 1 },
        BlockData { name: "GTZ", controls: 1 }, BlockData { name: "GEZ", controls: 1 },
        BlockData { name: "FPT", controls: 1 }, BlockData { name: "FPF", controls: 1 },
        BlockData { name: "BEQ", controls: 2 }, BlockData { name: "BNE", controls: 2 },
        BlockData { name: "BGE", controls: 2 }, BlockData { name: "BLT", controls: 2 },
        BlockData { name: "BGEU", controls: 2 }, BlockData { name: "BLTU", controls: 2 },
        BlockData { name: "JUMPTABLE", controls: 2, aux: "Sym" }
    ]
    archs = archs.appending(Arch {
        name_field: "LOONG64",
        pkg: "cmd/internal/obj/loong64",
        genfile: "../../loong64/ssa.go",
        ops: ops,
        blocks: blocks,
        regnames: reg_names_loong64,
        param_int_reg_names: "R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15 R16 R17 R18 R19",
        param_float_reg_names: "F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15",
        gpregmask: gp,
        fpregmask: fp,
        framepointerreg: -1,
        linkreg: num["R1"] as int8,
    })
}
