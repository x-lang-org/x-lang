// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/PPC64Ops.go
module main

import strings

let reg_names_ppc64 = [
    "R0", "SP", "SB", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
    "R14", "R15", "R16", "R17", "R18", "R19", "R20", "R21", "R22", "R23", "R24", "R25", "R26",
    "R27", "R28", "R29", "g", "R31", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8",
    "F9", "F10", "F11", "F12", "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21",
    "F22", "F23", "F24", "F25", "F26", "F27", "F28", "F29", "F30", "XER"
]

function init() {
    if reg_names_ppc64.length() > 64 {
        panic("too many registers")
    }
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_ppc64 {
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
    let gp = build_reg("R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R14 R15 R16 R17 R18 R19 R20 R21 R22 R23 R24 R25 R26 R27 R28 R29")
    let fp = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15 F16 F17 F18 F19 F20 F21 F22 F23 F24 F25 F26 F27 F28 F29 F30")
    let sp = build_reg("SP")
    let sb = build_reg("SB")
    let gr = build_reg("g")
    let xer = build_reg("XER")
    let tmp = build_reg("R31")
    let ctxt = build_reg("R11")
    let callptr = build_reg("R12")
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp] }
    let xergp = RegInfo { inputs: [xer], outputs: [gp], clobbers: xer }
    let gp11cxer = RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp], clobbers: xer }
    let gp11xer = RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp, xer] }
    let gp1xer1xer = RegInfo { inputs: [gp.union(sp).union(sb), xer], outputs: [gp, xer], clobbers: xer }
    let gp21 = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)], outputs: [gp] }
    let gp21a0 = RegInfo { inputs: [gp, gp.union(sp).union(sb)], outputs: [gp] }
    let gp21cxer = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)], outputs: [gp], clobbers: xer }
    let gp21xer = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)], outputs: [gp, xer], clobbers: xer }
    let gp2xer1xer = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb), xer], outputs: [gp, xer], clobbers: xer }
    let gp31 = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb), gp.union(sp).union(sb)], outputs: [gp] }
    let gp1cr = RegInfo { inputs: [gp.union(sp).union(sb)] }
    let gp2cr = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)] }
    let crgp = RegInfo { inputs: nil, outputs: [gp] }
    let crgp11 = RegInfo { inputs: [gp], outputs: [gp] }
    let crgp21 = RegInfo { inputs: [gp, gp], outputs: [gp] }
    let gpload = RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp] }
    let gploadidx = RegInfo { inputs: [gp.union(sp).union(sb), gp], outputs: [gp] }
    let prefreg = RegInfo { inputs: [gp.union(sp).union(sb)] }
    let gpstore = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)] }
    let gpstoreidx = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb), gp.union(sp).union(sb)] }
    let gpstorezero = RegInfo { inputs: [gp.union(sp).union(sb)] }
    let gpxchg = RegInfo { inputs: [gp.union(sp).union(sb), gp], outputs: [gp] }
    let gpcas = RegInfo { inputs: [gp.union(sp).union(sb), gp, gp], outputs: [gp] }
    let fp01 = RegInfo { inputs: nil, outputs: [fp] }
    let fp11 = RegInfo { inputs: [fp], outputs: [fp] }
    let fpgp = RegInfo { inputs: [fp], outputs: [gp] }
    let gpfp = RegInfo { inputs: [gp], outputs: [fp] }
    let fp21 = RegInfo { inputs: [fp, fp], outputs: [fp] }
    let fp31 = RegInfo { inputs: [fp, fp, fp], outputs: [fp] }
    let fp2cr = RegInfo { inputs: [fp, fp] }
    let fpload = RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [fp] }
    let fploadidx = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb)], outputs: [fp] }
    let fpstore = RegInfo { inputs: [gp.union(sp).union(sb), fp] }
    let fpstoreidx = RegInfo { inputs: [gp.union(sp).union(sb), gp.union(sp).union(sb), fp] }
    let caller_save = gp.union(fp).union(gr).union(xer) as RegMask
    let first7 = build_reg("R3 R4 R5 R6 R7 R8 R9")
    let ops: [OpData] = [OpData { name: "ADD", arg_length: 2, reg: gp21, asm: "ADD", commutative: true, early_ok: true }, OpData { name: "ADDCC", arg_length: 2, reg: gp21, asm: "ADDCC", commutative: true, typ: "(Int,Flags)" }, OpData { name: "ADDconst", arg_length: 1, reg: gp11, asm: "ADD", aux: "Int64", early_ok: true }, OpData { name: "ADDCCconst", arg_length: 1, reg: gp11cxer, asm: "ADDCCC", aux: "Int64", typ: "(Int,Flags)" }, OpData { name: "FADD", arg_length: 2, reg: fp21, asm: "FADD", commutative: true, early_ok: true }, OpData { name: "FADDS", arg_length: 2, reg: fp21, asm: "FADDS", commutative: true, early_ok: true }, OpData { name: "SUB", arg_length: 2, reg: gp21, asm: "SUB", early_ok: true }, OpData { name: "SUBCC", arg_length: 2, reg: gp21, asm: "SUBCC", typ: "(Int,Flags)" }, OpData { name: "SUBFCconst", arg_length: 1, reg: gp11cxer, asm: "SUBC", aux: "Int64" }, OpData { name: "FSUB", arg_length: 2, reg: fp21, asm: "FSUB", early_ok: true }, OpData { name: "FSUBS", arg_length: 2, reg: fp21, asm: "FSUBS", early_ok: true }, OpData { name: "XSMINJDP", arg_length: 2, reg: fp21, asm: "XSMINJDP", early_ok: true }, OpData { name: "XSMAXJDP", arg_length: 2, reg: fp21, asm: "XSMAXJDP", early_ok: true }, OpData { name: "MULLD", arg_length: 2, reg: gp21, asm: "MULLD", typ: "Int64", commutative: true, early_ok: true }, OpData { name: "MULLW", arg_length: 2, reg: gp21, asm: "MULLW", typ: "Int32", commutative: true, early_ok: true }, OpData { name: "MULLDconst", arg_length: 1, reg: gp11, asm: "MULLD", aux: "Int32", typ: "Int64", early_ok: true }, OpData { name: "MULLWconst", arg_length: 1, reg: gp11, asm: "MULLW", aux: "Int32", typ: "Int64", early_ok: true }, OpData { name: "MADDLD", arg_length: 3, reg: gp31, asm: "MADDLD", typ: "Int64", early_ok: true }, OpData { name: "MULHD", arg_length: 2, reg: gp21, asm: "MULHD", commutative: true, early_ok: true }, OpData { name: "MULHW", arg_length: 2, reg: gp21, asm: "MULHW", commutative: true, early_ok: true }, OpData { name: "MULHDU", arg_length: 2, reg: gp21, asm: "MULHDU", commutative: true, early_ok: true }, OpData { name: "MULHDUCC", arg_length: 2, reg: gp21, asm: "MULHDUCC", commutative: true, typ: "(Int64,Flags)" }, OpData { name: "MULHWU", arg_length: 2, reg: gp21, asm: "MULHWU", commutative: true, early_ok: true }, OpData { name: "FMUL", arg_length: 2, reg: fp21, asm: "FMUL", commutative: true, early_ok: true }, OpData { name: "FMULS", arg_length: 2, reg: fp21, asm: "FMULS", commutative: true, early_ok: true }, OpData { name: "FMADD", arg_length: 3, reg: fp31, asm: "FMADD", early_ok: true }, OpData { name: "FMADDS", arg_length: 3, reg: fp31, asm: "FMADDS", early_ok: true }, OpData { name: "FMSUB", arg_length: 3, reg: fp31, asm: "FMSUB", early_ok: true }, OpData { name: "FMSUBS", arg_length: 3, reg: fp31, asm: "FMSUBS", early_ok: true }, OpData { name: "SRAD", arg_length: 2, reg: gp21cxer, asm: "SRAD", early_ok: true }, OpData { name: "SRAW", arg_length: 2, reg: gp21cxer, asm: "SRAW", early_ok: true }, OpData { name: "SRD", arg_length: 2, reg: gp21, asm: "SRD", early_ok: true }, OpData { name: "SRW", arg_length: 2, reg: gp21, asm: "SRW", early_ok: true }, OpData { name: "SLD", arg_length: 2, reg: gp21, asm: "SLD", early_ok: true }, OpData { name: "SLW", arg_length: 2, reg: gp21, asm: "SLW", early_ok: true }, OpData { name: "ROTL", arg_length: 2, reg: gp21, asm: "ROTL", early_ok: true }, OpData { name: "ROTLW", arg_length: 2, reg: gp21, asm: "ROTLW", early_ok: true }, OpData { name: "CLRLSLWI", arg_length: 1, reg: gp11, asm: "CLRLSLWI", aux: "Int32", early_ok: true }, OpData { name: "CLRLSLDI", arg_length: 1, reg: gp11, asm: "CLRLSLDI", aux: "Int32", early_ok: true }, OpData { name: "ADDC", arg_length: 2, reg: gp21xer, asm: "ADDC", commutative: true, typ: "(UInt64, UInt64)" }, OpData { name: "SUBC", arg_length: 2, reg: gp21xer, asm: "SUBC", typ: "(UInt64, UInt64)" }, OpData { name: "ADDCconst", arg_length: 1, reg: gp11xer, asm: "ADDC", typ: "(UInt64, UInt64)", aux: "Int64" }, OpData { name: "SUBCconst", arg_length: 1, reg: gp11xer, asm: "SUBC", typ: "(UInt64, UInt64)", aux: "Int64" }, OpData { name: "ADDE", arg_length: 3, reg: gp2xer1xer, asm: "ADDE", typ: "(UInt64, UInt64)", commutative: true }, OpData { name: "ADDZE", arg_length: 2, reg: gp1xer1xer, asm: "ADDZE", typ: "(UInt64, UInt64)" }, OpData { name: "SUBE", arg_length: 3, reg: gp2xer1xer, asm: "SUBE", typ: "(UInt64, UInt64)" }, OpData { name: "ADDZEzero", arg_length: 1, reg: xergp, asm: "ADDZE", typ: "UInt64", early_ok: true }, OpData { name: "SUBZEzero", arg_length: 1, reg: xergp, asm: "SUBZE", typ: "UInt64", early_ok: true }, OpData { name: "SRADconst", arg_length: 1, reg: gp11cxer, asm: "SRAD", aux: "Int64", early_ok: true }, OpData { name: "SRAWconst", arg_length: 1, reg: gp11cxer, asm: "SRAW", aux: "Int64", early_ok: true }, OpData { name: "SRDconst", arg_length: 1, reg: gp11, asm: "SRD", aux: "Int64", early_ok: true }, OpData { name: "SRWconst", arg_length: 1, reg: gp11, asm: "SRW", aux: "Int64", early_ok: true }, OpData { name: "SLDconst", arg_length: 1, reg: gp11, asm: "SLD", aux: "Int64", early_ok: true }, OpData { name: "SLWconst", arg_length: 1, reg: gp11, asm: "SLW", aux: "Int64", early_ok: true }, OpData { name: "ROTLconst", arg_length: 1, reg: gp11, asm: "ROTL", aux: "Int64", early_ok: true }, OpData { name: "ROTLWconst", arg_length: 1, reg: gp11, asm: "ROTLW", aux: "Int64", early_ok: true }, OpData { name: "EXTSWSLconst", arg_length: 1, reg: gp11, asm: "EXTSWSLI", aux: "Int64", early_ok: true }, OpData { name: "RLWINM", arg_length: 1, reg: gp11, asm: "RLWNM", aux: "Int64", early_ok: true }, OpData { name: "RLWNM", arg_length: 2, reg: gp21, asm: "RLWNM", aux: "Int64", early_ok: true }, OpData { name: "RLWMI", arg_length: 2, reg: gp21a0, asm: "RLWMI", aux: "Int64", result_in_arg0: true, early_ok: true }, OpData { name: "RLDICL", arg_length: 1, reg: gp11, asm: "RLDICL", aux: "Int64", early_ok: true }, OpData { name: "RLDICLCC", arg_length: 1, reg: gp11, asm: "RLDICLCC", aux: "Int64", typ: "(Int, Flags)" }, OpData { name: "RLDICR", arg_length: 1, reg: gp11, asm: "RLDICR", aux: "Int64", early_ok: true }, OpData { name: "CNTLZD", arg_length: 1, reg: gp11, asm: "CNTLZD", early_ok: true }, OpData { name: "CNTLZDCC", arg_length: 1, reg: gp11, asm: "CNTLZDCC", typ: "(Int, Flags)" }, OpData { name: "CNTLZW", arg_length: 1, reg: gp11, asm: "CNTLZW", early_ok: true }, OpData { name: "CNTTZD", arg_length: 1, reg: gp11, asm: "CNTTZD", early_ok: true }, OpData { name: "CNTTZW", arg_length: 1, reg: gp11, asm: "CNTTZW", early_ok: true }, OpData { name: "POPCNTD", arg_length: 1, reg: gp11, asm: "POPCNTD", early_ok: true }, OpData { name: "POPCNTW", arg_length: 1, reg: gp11, asm: "POPCNTW", early_ok: true }, OpData { name: "POPCNTB", arg_length: 1, reg: gp11, asm: "POPCNTB", early_ok: true }, OpData { name: "FDIV", arg_length: 2, reg: fp21, asm: "FDIV", early_ok: true }, OpData { name: "FDIVS", arg_length: 2, reg: fp21, asm: "FDIVS", early_ok: true }, OpData { name: "DIVD", arg_length: 2, reg: gp21, asm: "DIVD", typ: "Int64" }, OpData { name: "DIVW", arg_length: 2, reg: gp21, asm: "DIVW", typ: "Int32" }, OpData { name: "DIVDU", arg_length: 2, reg: gp21, asm: "DIVDU", typ: "Int64" }, OpData { name: "DIVWU", arg_length: 2, reg: gp21, asm: "DIVWU", typ: "Int32" }, OpData { name: "MODUD", arg_length: 2, reg: gp21, asm: "MODUD", typ: "UInt64" }, OpData { name: "MODSD", arg_length: 2, reg: gp21, asm: "MODSD", typ: "Int64" }, OpData { name: "MODUW", arg_length: 2, reg: gp21, asm: "MODUW", typ: "UInt32" }, OpData { name: "MODSW", arg_length: 2, reg: gp21, asm: "MODSW", typ: "Int32" }, OpData { name: "FCTIDZ", arg_length: 1, reg: fp11, asm: "FCTIDZ", typ: "Float64", early_ok: true }, OpData { name: "FCTIWZ", arg_length: 1, reg: fp11, asm: "FCTIWZ", typ: "Float64", early_ok: true }, OpData { name: "FCFID", arg_length: 1, reg: fp11, asm: "FCFID", typ: "Float64", early_ok: true }, OpData { name: "FCFIDS", arg_length: 1, reg: fp11, asm: "FCFIDS", typ: "Float32", early_ok: true }, OpData { name: "FRSP", arg_length: 1, reg: fp11, asm: "FRSP", typ: "Float64", early_ok: true }, OpData { name: "MFVSRD", arg_length: 1, reg: fpgp, asm: "MFVSRD", typ: "Int64", early_ok: true }, OpData { name: "MTVSRD", arg_length: 1, reg: gpfp, asm: "MTVSRD", typ: "Float64", early_ok: true }, OpData { name: "AND", arg_length: 2, reg: gp21, asm: "AND", commutative: true, early_ok: true }, OpData { name: "ANDN", arg_length: 2, reg: gp21, asm: "ANDN", early_ok: true }, OpData { name: "ANDNCC", arg_length: 2, reg: gp21, asm: "ANDNCC", typ: "(Int64,Flags)" }, OpData { name: "ANDCC", arg_length: 2, reg: gp21, asm: "ANDCC", commutative: true, typ: "(Int64,Flags)" }, OpData { name: "OR", arg_length: 2, reg: gp21, asm: "OR", commutative: true, early_ok: true }, OpData { name: "ORN", arg_length: 2, reg: gp21, asm: "ORN", early_ok: true }, OpData { name: "ORCC", arg_length: 2, reg: gp21, asm: "ORCC", commutative: true, typ: "(Int,Flags)" }, OpData { name: "NOR", arg_length: 2, reg: gp21, asm: "NOR", commutative: true, early_ok: true }, OpData { name: "NORCC", arg_length: 2, reg: gp21, asm: "NORCC", commutative: true, typ: "(Int,Flags)" }, OpData { name: "XOR", arg_length: 2, reg: gp21, asm: "XOR", typ: "Int64", commutative: true, early_ok: true }, OpData { name: "XORCC", arg_length: 2, reg: gp21, asm: "XORCC", commutative: true, typ: "(Int,Flags)" }, OpData { name: "EQV", arg_length: 2, reg: gp21, asm: "EQV", typ: "Int64", commutative: true, early_ok: true }, OpData { name: "NEG", arg_length: 1, reg: gp11, asm: "NEG", early_ok: true }, OpData { name: "NEGCC", arg_length: 1, reg: gp11, asm: "NEGCC", typ: "(Int,Flags)" }, OpData { name: "BRD", arg_length: 1, reg: gp11, asm: "BRD", early_ok: true }, OpData { name: "BRW", arg_length: 1, reg: gp11, asm: "BRW", early_ok: true }, OpData { name: "BRH", arg_length: 1, reg: gp11, asm: "BRH", early_ok: true }, OpData { name: "FNEG", arg_length: 1, reg: fp11, asm: "FNEG", early_ok: true }, OpData { name: "FSQRT", arg_length: 1, reg: fp11, asm: "FSQRT", early_ok: true }, OpData { name: "FSQRTS", arg_length: 1, reg: fp11, asm: "FSQRTS", early_ok: true }, OpData { name: "FFLOOR", arg_length: 1, reg: fp11, asm: "FRIM", early_ok: true }, OpData { name: "FCEIL", arg_length: 1, reg: fp11, asm: "FRIP", early_ok: true }, OpData { name: "FTRUNC", arg_length: 1, reg: fp11, asm: "FRIZ", early_ok: true }, OpData { name: "FROUND", arg_length: 1, reg: fp11, asm: "FRIN", early_ok: true }, OpData { name: "FABS", arg_length: 1, reg: fp11, asm: "FABS", early_ok: true }, OpData { name: "FNABS", arg_length: 1, reg: fp11, asm: "FNABS", early_ok: true }, OpData { name: "FCPSGN", arg_length: 2, reg: fp21, asm: "FCPSGN", early_ok: true }, OpData { name: "ORconst", arg_length: 1, reg: gp11, asm: "OR", aux: "Int64", early_ok: true }, OpData { name: "XORconst", arg_length: 1, reg: gp11, asm: "XOR", aux: "Int64", early_ok: true }, OpData {
        name: "ANDCCconst",
        arg_length: 1,
        reg: RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp] },
        asm: "ANDCC",
        aux: "Int64",
        typ: "(Int,Flags)",
        early_ok: true,
    }, OpData {
        name: "ANDconst",
        arg_length: 1,
        reg: RegInfo { inputs: [gp.union(sp).union(sb)], outputs: [gp] },
        clobber_flags: true,
        asm: "ANDCC",
        aux: "Int64",
        typ: "Int",
        early_ok: true,
    }, OpData { name: "MOVBreg", arg_length: 1, reg: gp11, asm: "MOVB", typ: "Int64", early_ok: true }, OpData { name: "MOVBZreg", arg_length: 1, reg: gp11, asm: "MOVBZ", typ: "Int64", early_ok: true }, OpData { name: "MOVHreg", arg_length: 1, reg: gp11, asm: "MOVH", typ: "Int64", early_ok: true }, OpData { name: "MOVHZreg", arg_length: 1, reg: gp11, asm: "MOVHZ", typ: "Int64", early_ok: true }, OpData { name: "MOVWreg", arg_length: 1, reg: gp11, asm: "MOVW", typ: "Int64", early_ok: true }, OpData { name: "MOVWZreg", arg_length: 1, reg: gp11, asm: "MOVWZ", typ: "Int64", early_ok: true }, OpData {
        name: "MOVBZload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVBZ",
        aux: "SymOff",
        typ: "UInt8",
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
        name: "MOVHZload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVHZ",
        aux: "SymOff",
        typ: "UInt16",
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
        name: "MOVWZload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVWZ",
        aux: "SymOff",
        typ: "UInt32",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVD",
        aux: "SymOff",
        typ: "Int64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDBRload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVDBR",
        typ: "UInt64",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWBRload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVWBR",
        typ: "UInt32",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHBRload",
        arg_length: 2,
        reg: gpload,
        asm: "MOVHBR",
        typ: "UInt16",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBZloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVBZ",
        typ: "UInt8",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVH",
        typ: "Int16",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHZloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVHZ",
        typ: "UInt16",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVW",
        typ: "Int32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWZloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVWZ",
        typ: "UInt32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVDloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVD",
        typ: "Int64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHBRloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVHBR",
        typ: "Int16",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWBRloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVWBR",
        typ: "Int32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVDBRloadidx",
        arg_length: 3,
        reg: gploadidx,
        asm: "MOVDBR",
        typ: "Int64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVDloadidx",
        arg_length: 3,
        reg: fploadidx,
        asm: "FMOVD",
        typ: "Float64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "FMOVSloadidx",
        arg_length: 3,
        reg: fploadidx,
        asm: "FMOVS",
        typ: "Float32",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "DCBT", arg_length: 2, aux: "Int64", reg: prefreg, asm: "DCBT", has_side_effects: true }, OpData {
        name: "MOVDBRstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVDBR",
        typ: "Mem",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWBRstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVWBR",
        typ: "Mem",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHBRstore",
        arg_length: 3,
        reg: gpstore,
        asm: "MOVHBR",
        typ: "Mem",
        fault_on_nil_arg0: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVDload",
        arg_length: 2,
        reg: fpload,
        asm: "FMOVD",
        aux: "SymOff",
        typ: "Float64",
        fault_on_nil_arg0: true,
        sym_effect: "Read",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVSload",
        arg_length: 2,
        reg: fpload,
        asm: "FMOVS",
        aux: "SymOff",
        typ: "Float32",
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
        asm: "MOVD",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVDstore",
        arg_length: 3,
        reg: fpstore,
        asm: "FMOVD",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "FMOVSstore",
        arg_length: 3,
        reg: fpstore,
        asm: "FMOVS",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVBstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVB",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVH",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVW",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVDstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVD",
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
    }, OpData {
        name: "FMOVSstoreidx",
        arg_length: 4,
        reg: fpstoreidx,
        asm: "FMOVS",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVHBRstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVHBR",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVWBRstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVWBR",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVDBRstoreidx",
        arg_length: 4,
        reg: gpstoreidx,
        asm: "MOVDBR",
        typ: "Mem",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "MOVBstorezero",
        arg_length: 2,
        reg: gpstorezero,
        asm: "MOVB",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVHstorezero",
        arg_length: 2,
        reg: gpstorezero,
        asm: "MOVH",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVWstorezero",
        arg_length: 2,
        reg: gpstorezero,
        asm: "MOVW",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDstorezero",
        arg_length: 2,
        reg: gpstorezero,
        asm: "MOVD",
        aux: "SymOff",
        typ: "Mem",
        fault_on_nil_arg0: true,
        sym_effect: "Write",
        addr_sink_arg0: true,
    }, OpData {
        name: "MOVDaddr",
        arg_length: 1,
        reg: RegInfo { inputs: [sp.union(sb).union(gp)], outputs: [gp] },
        aux: "SymOff",
        asm: "MOVD",
        rematerializeable: true,
        sym_effect: "Addr",
        early_ok: true,
    }, OpData {
        name: "MOVDconst",
        arg_length: 0,
        reg: gp01,
        aux: "Int64",
        asm: "MOVD",
        typ: "Int64",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVDconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float64",
        asm: "FMOVD",
        rematerializeable: true,
        early_ok: true,
    }, OpData {
        name: "FMOVSconst",
        arg_length: 0,
        reg: fp01,
        aux: "Float32",
        asm: "FMOVS",
        rematerializeable: true,
        early_ok: true,
    }, OpData { name: "FCMPU", arg_length: 2, reg: fp2cr, asm: "FCMPU", typ: "Flags" }, OpData { name: "CMP", arg_length: 2, reg: gp2cr, asm: "CMP", typ: "Flags" }, OpData { name: "CMPU", arg_length: 2, reg: gp2cr, asm: "CMPU", typ: "Flags" }, OpData { name: "CMPW", arg_length: 2, reg: gp2cr, asm: "CMPW", typ: "Flags" }, OpData { name: "CMPWU", arg_length: 2, reg: gp2cr, asm: "CMPWU", typ: "Flags" }, OpData { name: "CMPconst", arg_length: 1, reg: gp1cr, asm: "CMP", aux: "Int64", typ: "Flags" }, OpData { name: "CMPUconst", arg_length: 1, reg: gp1cr, asm: "CMPU", aux: "Int64", typ: "Flags" }, OpData { name: "CMPWconst", arg_length: 1, reg: gp1cr, asm: "CMPW", aux: "Int32", typ: "Flags" }, OpData { name: "CMPWUconst", arg_length: 1, reg: gp1cr, asm: "CMPWU", aux: "Int32", typ: "Flags" }, OpData { name: "ISEL", arg_length: 3, reg: crgp21, asm: "ISEL", aux: "Int32", typ: "Int32", early_ok: true }, OpData { name: "ISELZ", arg_length: 2, reg: crgp11, asm: "ISEL", aux: "Int32", early_ok: true }, OpData { name: "SETBC", arg_length: 1, reg: crgp, asm: "SETBC", aux: "Int32", typ: "Int32", early_ok: true }, OpData { name: "SETBCR", arg_length: 1, reg: crgp, asm: "SETBCR", aux: "Int32", typ: "Int32", early_ok: true }, OpData { name: "Equal", arg_length: 1, reg: crgp }, OpData { name: "NotEqual", arg_length: 1, reg: crgp }, OpData { name: "LessThan", arg_length: 1, reg: crgp }, OpData { name: "FLessThan", arg_length: 1, reg: crgp }, OpData { name: "LessEqual", arg_length: 1, reg: crgp }, OpData { name: "FLessEqual", arg_length: 1, reg: crgp }, OpData { name: "GreaterThan", arg_length: 1, reg: crgp }, OpData { name: "FGreaterThan", arg_length: 1, reg: crgp }, OpData { name: "GreaterEqual", arg_length: 1, reg: crgp }, OpData { name: "FGreaterEqual", arg_length: 1, reg: crgp }, OpData { name: "LoweredGetClosurePtr", reg: RegInfo { outputs: [ctxt] }, zero_width: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredNilCheck",
        arg_length: 2,
        reg: RegInfo { inputs: [gp.union(sp).union(sb)], clobbers: tmp },
        clobber_flags: true,
        nil_check: true,
        fault_on_nil_arg0: true,
    }, OpData { name: "LoweredRound32F", arg_length: 1, reg: fp11, result_in_arg0: true, zero_width: true }, OpData { name: "LoweredRound64F", arg_length: 1, reg: fp11, result_in_arg0: true, zero_width: true }, OpData {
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
        reg: RegInfo { inputs: [callptr], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
        tail_call: true,
    }, OpData {
        name: "CALLclosure",
        arg_length: -1,
        reg: RegInfo { inputs: [callptr, ctxt, RegMask {}], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "CALLinter",
        arg_length: -1,
        reg: RegInfo { inputs: [callptr], clobbers: caller_save },
        aux: "CallOff",
        clobber_flags: true,
        call: true,
    }, OpData {
        name: "LoweredZero",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [build_reg("R20")], clobbers: build_reg("R20") },
        clobber_flags: true,
        typ: "Mem",
        fault_on_nil_arg0: true,
        unsafe_point: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredZeroShort",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [gp] },
        typ: "Mem",
        fault_on_nil_arg0: true,
        unsafe_point: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredQuadZeroShort",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [gp] },
        typ: "Mem",
        fault_on_nil_arg0: true,
        unsafe_point: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredQuadZero",
        aux: "Int64",
        arg_length: 2,
        reg: RegInfo { inputs: [build_reg("R20")], clobbers: build_reg("R20") },
        clobber_flags: true,
        typ: "Mem",
        fault_on_nil_arg0: true,
        unsafe_point: true,
        addr_sink_arg0: true,
    }, OpData {
        name: "LoweredMove",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R20"), build_reg("R21")], clobbers: build_reg("R20 R21") },
        clobber_flags: true,
        typ: "Mem",
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        unsafe_point: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredMoveShort",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [gp, gp] },
        typ: "Mem",
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        unsafe_point: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredQuadMove",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [build_reg("R20"), build_reg("R21")], clobbers: build_reg("R20 R21") },
        clobber_flags: true,
        typ: "Mem",
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        unsafe_point: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredQuadMoveShort",
        aux: "Int64",
        arg_length: 3,
        reg: RegInfo { inputs: [gp, gp] },
        typ: "Mem",
        fault_on_nil_arg0: true,
        fault_on_nil_arg1: true,
        unsafe_point: true,
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData {
        name: "LoweredAtomicStore8",
        arg_length: 3,
        reg: gpstore,
        typ: "Mem",
        aux: "Int64",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicStore32",
        arg_length: 3,
        reg: gpstore,
        typ: "Mem",
        aux: "Int64",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicStore64",
        arg_length: 3,
        reg: gpstore,
        typ: "Mem",
        aux: "Int64",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicLoad8",
        arg_length: 2,
        reg: gpload,
        typ: "UInt8",
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
    }, OpData {
        name: "LoweredAtomicLoad32",
        arg_length: 2,
        reg: gpload,
        typ: "UInt32",
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
    }, OpData {
        name: "LoweredAtomicLoad64",
        arg_length: 2,
        reg: gpload,
        typ: "Int64",
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
    }, OpData {
        name: "LoweredAtomicLoadPtr",
        arg_length: 2,
        reg: gpload,
        typ: "Int64",
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
    }, OpData {
        name: "LoweredAtomicAdd32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAdd64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange8",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange32",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicExchange64",
        arg_length: 3,
        reg: gpxchg,
        result_not_in_args: true,
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicCas64",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicCas32",
        arg_length: 4,
        reg: gpcas,
        result_not_in_args: true,
        aux: "Int64",
        clobber_flags: true,
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd8",
        arg_length: 3,
        reg: gpstore,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicAnd32",
        arg_length: 3,
        reg: gpstore,
        asm: "AND",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr8",
        arg_length: 3,
        reg: gpstore,
        asm: "OR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredAtomicOr32",
        arg_length: 3,
        reg: gpstore,
        asm: "OR",
        fault_on_nil_arg0: true,
        has_side_effects: true,
    }, OpData {
        name: "LoweredWB",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save.minus(build_reg("R0 R3 R4 R5 R6 R7 R8 R9 R10 R14 R15 R16 R17 R20 R21 g")).union(build_reg("R31")), outputs: [build_reg("R29")] },
        clobber_flags: true,
        aux: "Int64",
    }, OpData { name: "LoweredPubBarrier", arg_length: 1, asm: "LWSYNC", has_side_effects: true }, OpData {
        name: "LoweredPanicBoundsRR",
        arg_length: 3,
        aux: "Int64",
        reg: RegInfo { inputs: [first7, first7] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsRC",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first7] },
        typ: "Mem",
        call: true,
    }, OpData {
        name: "LoweredPanicBoundsCR",
        arg_length: 2,
        aux: "PanicBoundsC",
        reg: RegInfo { inputs: [first7] },
        typ: "Mem",
        call: true,
    }, OpData { name: "LoweredPanicBoundsCC", arg_length: 1, aux: "PanicBoundsCC", reg: RegInfo {}, typ: "Mem", call: true }, OpData { name: "InvertFlags", arg_length: 1 }, OpData { name: "FlagEQ" }, OpData { name: "FlagLT" }, OpData { name: "FlagGT" }]
    let blocks: [BlockData] = [
        BlockData { name: "EQ", controls: 1 }, BlockData { name: "NE", controls: 1 },
        BlockData { name: "LT", controls: 1 }, BlockData { name: "LE", controls: 1 },
        BlockData { name: "GT", controls: 1 }, BlockData { name: "GE", controls: 1 },
        BlockData { name: "FLT", controls: 1 }, BlockData { name: "FLE", controls: 1 },
        BlockData { name: "FGT", controls: 1 }, BlockData { name: "FGE", controls: 1 }
    ]
    archs = archs.appending(Arch {
        name_field: "PPC64",
        pkg: "cmd/internal/obj/ppc64",
        genfile: "../../ppc64/ssa.go",
        ops: ops,
        blocks: blocks,
        regnames: reg_names_ppc64,
        param_int_reg_names: "R3 R4 R5 R6 R7 R8 R9 R10 R14 R15 R16 R17",
        param_float_reg_names: "F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12",
        gpregmask: gp,
        fpregmask: fp,
        specialregmask: xer,
        framepointerreg: -1,
        linkreg: -1,
    })
}
