// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/WasmOps.go
module main

import strings

let reg_names_wasm = [
    "R0", "R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8", "R9", "R10", "R11", "R12", "R13",
    "R14", "R15", "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11",
    "F12", "F13", "F14", "F15", "F16", "F17", "F18", "F19", "F20", "F21", "F22", "F23", "F24",
    "F25", "F26", "F27", "F28", "F29", "F30", "F31", "V0", "V1", "V2", "V3", "V4", "V5", "V6",
    "V7", "V8", "V9", "V10", "V11", "V12", "V13", "V14", "V15", "SP", "g", "SB"
]

function init() {
    let mutable num = ({string: integer})::new()
    for (i, name) in reg_names_wasm {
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
    let gp = build_reg("R0 R1 R2 R3 R4 R5 R6 R7 R8 R9 R10 R11 R12 R13 R14 R15")
    let fp32 = build_reg("F0 F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12 F13 F14 F15")
    let fp64 = build_reg("F16 F17 F18 F19 F20 F21 F22 F23 F24 F25 F26 F27 F28 F29 F30 F31")
    let v128 = build_reg("V0 V1 V2 V3 V4 V5 V6 V7 V8 V9 V10 V11 V12 V13 V14 V15")
    let gpsp = gp.union(build_reg("SP"))
    let gpspsb = gpsp.union(build_reg("SB"))
    let caller_save = gp.union(fp32).union(fp64).union(v128).union(build_reg("g"))
    let gp01 = RegInfo { inputs: nil, outputs: [gp] }
    let gp11 = RegInfo { inputs: [gpsp], outputs: [gp] }
    let gp21 = RegInfo { inputs: [gpsp, gpsp], outputs: [gp] }
    let gp31 = RegInfo { inputs: [gpsp, gpsp, gpsp], outputs: [gp] }
    let fp32_01 = RegInfo { inputs: nil, outputs: [fp32] }
    let fp32_11 = RegInfo { inputs: [fp32], outputs: [fp32] }
    let fp32_21 = RegInfo { inputs: [fp32, fp32], outputs: [fp32] }
    let fp32_21gp = RegInfo { inputs: [fp32, fp32], outputs: [gp] }
    let fp64_01 = RegInfo { inputs: nil, outputs: [fp64] }
    let fp64_11 = RegInfo { inputs: [fp64], outputs: [fp64] }
    let fp64_21 = RegInfo { inputs: [fp64, fp64], outputs: [fp64] }
    let fp64_21gp = RegInfo { inputs: [fp64, fp64], outputs: [gp] }
    let gpload = RegInfo { inputs: [gpspsb, RegMask {}], outputs: [gp] }
    let gpstore = RegInfo { inputs: [gpspsb, gpsp, RegMask {}] }
    let fp32load = RegInfo { inputs: [gpspsb, RegMask {}], outputs: [fp32] }
    let fp32store = RegInfo { inputs: [gpspsb, fp32, RegMask {}] }
    let fp64load = RegInfo { inputs: [gpspsb, RegMask {}], outputs: [fp64] }
    let fp64store = RegInfo { inputs: [gpspsb, fp64, RegMask {}] }
    let v01 = RegInfo { inputs: nil, outputs: [v128] }
    let vload = RegInfo { inputs: [gpspsb, RegMask {}], outputs: [v128] }
    let vstore = RegInfo { inputs: [gpspsb, v128, RegMask {}] }
    let v11 = RegInfo { inputs: [v128], outputs: [v128] }
    let v21 = RegInfo { inputs: [v128, v128], outputs: [v128] }
    let v31 = RegInfo { inputs: [v128, v128, v128], outputs: [v128] }
    let v11gp = RegInfo { inputs: [v128], outputs: [gp] }
    let v11fp32 = RegInfo { inputs: [v128], outputs: [fp32] }
    let v11fp64 = RegInfo { inputs: [v128], outputs: [fp64] }
    let v2gpv = RegInfo { inputs: [v128, v128, gp], outputs: [v128] }
    let v1gpv = RegInfo { inputs: [v128, gp], outputs: [v128] }
    let v1fp32v = RegInfo { inputs: [v128, fp32], outputs: [v128] }
    let v1fp64v = RegInfo { inputs: [v128, fp64], outputs: [v128] }
    let gpv = RegInfo { inputs: [gp], outputs: [v128] }
    let fp32v = RegInfo { inputs: [fp32], outputs: [v128] }
    let fp64v = RegInfo { inputs: [fp64], outputs: [v128] }
    let mutable wasm_ops: [OpData] = [OpData { name: "LoweredStaticCall", arg_length: 1, reg: RegInfo { clobbers: caller_save }, aux: "CallOff", call: true }, OpData {
        name: "LoweredTailCall",
        arg_length: 1,
        reg: RegInfo { clobbers: caller_save },
        aux: "CallOff",
        call: true,
        tail_call: true,
    }, OpData {
        name: "LoweredTailCallInter",
        arg_length: 2,
        reg: RegInfo { inputs: [gp], clobbers: caller_save },
        aux: "CallOff",
        call: true,
        tail_call: true,
    }, OpData {
        name: "LoweredClosureCall",
        arg_length: 3,
        reg: RegInfo { inputs: [gp, gp, RegMask {}], clobbers: caller_save },
        aux: "CallOff",
        call: true,
    }, OpData {
        name: "LoweredInterCall",
        arg_length: 2,
        reg: RegInfo { inputs: [gp], clobbers: caller_save },
        aux: "CallOff",
        call: true,
    }, OpData {
        name: "LoweredAddr",
        arg_length: 1,
        reg: gp11,
        aux: "SymOff",
        rematerializeable: true,
        sym_effect: "Addr",
        early_ok: true,
    }, OpData {
        name: "LoweredMove",
        arg_length: 3,
        reg: RegInfo { inputs: [gp, gp] },
        aux: "Int64",
        addr_sink_arg0: true,
        addr_sink_arg1: true,
    }, OpData { name: "LoweredZero", arg_length: 2, reg: RegInfo { inputs: [gp] }, aux: "Int64", addr_sink_arg0: true }, OpData { name: "LoweredGetClosurePtr", reg: gp01 }, OpData { name: "LoweredGetCallerPC", reg: gp01, rematerializeable: true }, OpData { name: "LoweredGetCallerSP", arg_length: 1, reg: gp01, rematerializeable: true }, OpData {
        name: "LoweredNilCheck",
        arg_length: 2,
        reg: RegInfo { inputs: [gp] },
        nil_check: true,
        fault_on_nil_arg0: true,
    }, OpData { name: "LoweredWB", arg_length: 1, reg: RegInfo { clobbers: caller_save, outputs: [gp] }, aux: "Int64" }, OpData { name: "LoweredConvert", arg_length: 2, reg: RegInfo { inputs: [gp], outputs: [gp] } }, OpData { name: "Select", asm: "Select", arg_length: 3, reg: gp31, early_ok: true }, OpData { name: "SelectV", asm: "Select", arg_length: 3, reg: v2gpv, early_ok: true }, OpData {
        name: "I64Load8U",
        asm: "I64Load8U",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "UInt8",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load8S",
        asm: "I64Load8S",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "Int8",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load16U",
        asm: "I64Load16U",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "UInt16",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load16S",
        asm: "I64Load16S",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "Int16",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load32U",
        asm: "I64Load32U",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "UInt32",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load32S",
        asm: "I64Load32S",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "Int32",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Load",
        asm: "I64Load",
        arg_length: 2,
        reg: gpload,
        aux: "Int64",
        typ: "UInt64",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Store8",
        asm: "I64Store8",
        arg_length: 3,
        reg: gpstore,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Store16",
        asm: "I64Store16",
        arg_length: 3,
        reg: gpstore,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Store32",
        asm: "I64Store32",
        arg_length: 3,
        reg: gpstore,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "I64Store",
        asm: "I64Store",
        arg_length: 3,
        reg: gpstore,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "F32Load",
        asm: "F32Load",
        arg_length: 2,
        reg: fp32load,
        aux: "Int64",
        typ: "Float32",
        addr_sink_arg0: true,
    }, OpData {
        name: "F64Load",
        asm: "F64Load",
        arg_length: 2,
        reg: fp64load,
        aux: "Int64",
        typ: "Float64",
        addr_sink_arg0: true,
    }, OpData {
        name: "F32Store",
        asm: "F32Store",
        arg_length: 3,
        reg: fp32store,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData {
        name: "F64Store",
        asm: "F64Store",
        arg_length: 3,
        reg: fp64store,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData { name: "I64Const", reg: gp01, aux: "Int64", rematerializeable: true, typ: "Int64", early_ok: true }, OpData { name: "F32Const", reg: fp32_01, aux: "Float32", rematerializeable: true, typ: "Float32", early_ok: true }, OpData { name: "F64Const", reg: fp64_01, aux: "Float64", rematerializeable: true, typ: "Float64", early_ok: true }, OpData { name: "V128Load", asm: "V128Load", arg_length: 2, reg: vload, aux: "Int64", typ: "V128", addr_sink_arg0: true }, OpData {
        name: "V128Store",
        asm: "V128Store",
        arg_length: 3,
        reg: vstore,
        aux: "Int64",
        typ: "Mem",
        addr_sink_arg0: true,
    }, OpData { name: "V128Zero", arg_length: 0, reg: v01, asm: "V128Const", typ: "V128" }, OpData { name: "I64Eqz", asm: "I64Eqz", arg_length: 1, reg: gp11, typ: "Bool", early_ok: true }, OpData { name: "I64Eq", asm: "I64Eq", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64Ne", asm: "I64Ne", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64LtS", asm: "I64LtS", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64LtU", asm: "I64LtU", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64GtS", asm: "I64GtS", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64GtU", asm: "I64GtU", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64LeS", asm: "I64LeS", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64LeU", asm: "I64LeU", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64GeS", asm: "I64GeS", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "I64GeU", asm: "I64GeU", arg_length: 2, reg: gp21, typ: "Bool", early_ok: true }, OpData { name: "F32Eq", asm: "F32Eq", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F32Ne", asm: "F32Ne", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F32Lt", asm: "F32Lt", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F32Gt", asm: "F32Gt", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F32Le", asm: "F32Le", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F32Ge", asm: "F32Ge", arg_length: 2, reg: fp32_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Eq", asm: "F64Eq", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Ne", asm: "F64Ne", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Lt", asm: "F64Lt", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Gt", asm: "F64Gt", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Le", asm: "F64Le", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "F64Ge", asm: "F64Ge", arg_length: 2, reg: fp64_21gp, typ: "Bool", early_ok: true }, OpData { name: "I64Add", asm: "I64Add", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64AddConst", asm: "I64Add", arg_length: 1, reg: gp11, aux: "Int64", typ: "Int64", early_ok: true }, OpData { name: "I64Sub", asm: "I64Sub", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64Mul", asm: "I64Mul", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64DivS", asm: "I64DivS", arg_length: 2, reg: gp21, typ: "Int64" }, OpData { name: "I64DivU", asm: "I64DivU", arg_length: 2, reg: gp21, typ: "Int64" }, OpData { name: "I64RemS", asm: "I64RemS", arg_length: 2, reg: gp21, typ: "Int64" }, OpData { name: "I64RemU", asm: "I64RemU", arg_length: 2, reg: gp21, typ: "Int64" }, OpData { name: "I64And", asm: "I64And", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64Or", asm: "I64Or", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64Xor", asm: "I64Xor", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64Shl", asm: "I64Shl", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64ShrS", asm: "I64ShrS", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64ShrU", asm: "I64ShrU", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "F32Neg", asm: "F32Neg", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Add", asm: "F32Add", arg_length: 2, reg: fp32_21, typ: "Float32", early_ok: true }, OpData { name: "F32Sub", asm: "F32Sub", arg_length: 2, reg: fp32_21, typ: "Float32", early_ok: true }, OpData { name: "F32Mul", asm: "F32Mul", arg_length: 2, reg: fp32_21, typ: "Float32", early_ok: true }, OpData { name: "F32Div", asm: "F32Div", arg_length: 2, reg: fp32_21, typ: "Float32", early_ok: true }, OpData { name: "F64Neg", asm: "F64Neg", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Add", asm: "F64Add", arg_length: 2, reg: fp64_21, typ: "Float64", early_ok: true }, OpData { name: "F64Sub", asm: "F64Sub", arg_length: 2, reg: fp64_21, typ: "Float64", early_ok: true }, OpData { name: "F64Mul", asm: "F64Mul", arg_length: 2, reg: fp64_21, typ: "Float64", early_ok: true }, OpData { name: "F64Div", asm: "F64Div", arg_length: 2, reg: fp64_21, typ: "Float64", early_ok: true }, OpData {
        name: "I64TruncSatF64S",
        asm: "I64TruncSatF64S",
        arg_length: 1,
        reg: RegInfo { inputs: [fp64], outputs: [gp] },
        typ: "Int64",
        early_ok: true,
    }, OpData {
        name: "I64TruncSatF64U",
        asm: "I64TruncSatF64U",
        arg_length: 1,
        reg: RegInfo { inputs: [fp64], outputs: [gp] },
        typ: "Int64",
        early_ok: true,
    }, OpData {
        name: "I64TruncSatF32S",
        asm: "I64TruncSatF32S",
        arg_length: 1,
        reg: RegInfo { inputs: [fp32], outputs: [gp] },
        typ: "Int64",
        early_ok: true,
    }, OpData {
        name: "I64TruncSatF32U",
        asm: "I64TruncSatF32U",
        arg_length: 1,
        reg: RegInfo { inputs: [fp32], outputs: [gp] },
        typ: "Int64",
        early_ok: true,
    }, OpData {
        name: "F32ConvertI64S",
        asm: "F32ConvertI64S",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [fp32] },
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "F32ConvertI64U",
        asm: "F32ConvertI64U",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [fp32] },
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "F64ConvertI64S",
        asm: "F64ConvertI64S",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [fp64] },
        typ: "Float64",
        early_ok: true,
    }, OpData {
        name: "F64ConvertI64U",
        asm: "F64ConvertI64U",
        arg_length: 1,
        reg: RegInfo { inputs: [gp], outputs: [fp64] },
        typ: "Float64",
        early_ok: true,
    }, OpData {
        name: "F32DemoteF64",
        asm: "F32DemoteF64",
        arg_length: 1,
        reg: RegInfo { inputs: [fp64], outputs: [fp32] },
        typ: "Float32",
        early_ok: true,
    }, OpData {
        name: "F64PromoteF32",
        asm: "F64PromoteF32",
        arg_length: 1,
        reg: RegInfo { inputs: [fp32], outputs: [fp64] },
        typ: "Float64",
        early_ok: true,
    }, OpData { name: "I64Extend8S", asm: "I64Extend8S", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }, OpData { name: "I64Extend16S", asm: "I64Extend16S", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }, OpData { name: "I64Extend32S", asm: "I64Extend32S", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }, OpData { name: "F32Sqrt", asm: "F32Sqrt", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Trunc", asm: "F32Trunc", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Ceil", asm: "F32Ceil", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Floor", asm: "F32Floor", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Nearest", asm: "F32Nearest", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Abs", asm: "F32Abs", arg_length: 1, reg: fp32_11, typ: "Float32", early_ok: true }, OpData { name: "F32Copysign", asm: "F32Copysign", arg_length: 2, reg: fp32_21, typ: "Float32", early_ok: true }, OpData { name: "F64Sqrt", asm: "F64Sqrt", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Trunc", asm: "F64Trunc", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Ceil", asm: "F64Ceil", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Floor", asm: "F64Floor", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Nearest", asm: "F64Nearest", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Abs", asm: "F64Abs", arg_length: 1, reg: fp64_11, typ: "Float64", early_ok: true }, OpData { name: "F64Copysign", asm: "F64Copysign", arg_length: 2, reg: fp64_21, typ: "Float64", early_ok: true }, OpData { name: "I64Ctz", asm: "I64Ctz", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }, OpData { name: "I64Clz", asm: "I64Clz", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }, OpData { name: "I32Rotl", asm: "I32Rotl", arg_length: 2, reg: gp21, typ: "Int32", early_ok: true }, OpData { name: "I64Rotl", asm: "I64Rotl", arg_length: 2, reg: gp21, typ: "Int64", early_ok: true }, OpData { name: "I64Popcnt", asm: "I64Popcnt", arg_length: 1, reg: gp11, typ: "Int64", early_ok: true }]
    wasm_ops = wasm_ops.extend(simd_wasm_ops(vload, vstore, v11, v21, v31, v11gp, v11fp32, v11fp64, v1gpv, v1fp32v, v1fp64v, gpv, fp32v, fp64v))
    archs = archs.appending(Arch {
        name_field: "Wasm",
        pkg: "cmd/internal/obj/wasm",
        genfile: "../../wasm/ssa.go",
        gen_sim_dfile: "../../wasm/simdssa.go",
        ops: wasm_ops,
        blocks: nil,
        regnames: reg_names_wasm,
        gpregmask: gp,
        fpregmask: fp32.union(fp64),
        simdregmask: v128,
        fp32regmask: fp32,
        fp64regmask: fp64,
        framepointerreg: -1,
        linkreg: -1,
    })
}
