// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/simd/archsimd/_gen/wasmgen/main.x
module main

import bytes
import flag
import fmt
import log
import os
import path.filepath
import slices
import strings
import text.template
import unicode
import simd.archsimd._gen.sgutil

let gorootsrc = flag::string_val("gorootsrc", "../../../../../src", "root of destination directory, normally GOROOT/src")

let mutable gen_types_file = flag::string_val("types", "GOROOTSRC/simd/archsimd/types_wasm.go", "output file for simd types (e.g. types_wasm.go)")

let mutable gen_ops_file = flag::string_val("ops", "GOROOTSRC/simd/archsimd/ops_wasm.go", "output file for simd ops (e.g. ops_wasm.go)")

let mutable gen_ssa_ops_file = flag::string_val("ssaops", "GOROOTSRC/cmd/compile/internal/ssa/_gen/simdWasmops.go", "output file for ssa ops (e.g. simdWasmops.go)")

let mutable gen_gen_ops_file = flag::string_val("genops", "GOROOTSRC/cmd/compile/internal/ssa/_gen/simdgenericOps.go", "output file for generic ssa ops (e.g. simdgenericOps.go)")

let mutable gen_ssa_rules_file = flag::string_val("ssarules", "GOROOTSRC/cmd/compile/internal/ssa/_gen/simdWasm.rules", "output file for ssa rules (e.g. simdWasm.rules)")

let mutable gen_wasm_ssa_file = flag::string_val("wasmssa", "GOROOTSRC/cmd/compile/internal/wasm/simdssa.go", "output file for wasm ssa (e.g. simdssa.go)")

let mutable gen_intrinsics_file = flag::string_val("intrinsics", "GOROOTSRC/cmd/compile/internal/ssagen/simdWasmintrinsics.go", "output file for intrinsics (e.g. simdWasmintrinsics.go)")

let list = flag::bool_val("list", false, "list all the opcodes")

struct SimdType {
    export name: string,
    export elem: string,
    export count: integer,
    export elem_size: integer,
    export unsigned: boolean,
    export float: boolean,
    export methods: {string: &WasmOp},
    export int_shaped: &SimdType,
    export uint_shaped: &SimdType,
}

export function (t: &SimdType).elem_bits() -> integer {
    return t.elem_size
}

export function (t: &SimdType).half_count() -> integer {
    return t.count / 2
}

export function (t: &SimdType).twice_count() -> integer {
    return t.count * 2
}

export function (t: &SimdType).name_() -> string {
    return t.name
}

export function (t: &SimdType).article() -> string {
    if t.elem[0] == 'i' {
        return "an"
    }
    return "a"
}

export function (a: &SimdType).compare(b: &SimdType) -> integer {
    if a.name == b.name {
        return 0
    }
    {
        let d = a.elem_size - b.elem_size
        if d != 0 {
            return d
        }
    }
    {
        let d = a.count - b.count
        if d != 0 {
            return d
        }
    }
    let ao = strings::index("iIuUfFmM", a.name[..<1])
    let bo = strings::index("iIuUfFmM", b.name[..<1])
    if ao == -1 or bo == -1 {
        panic(fmt::errorf("a.Elem=%s, b.Elem=%s, unexpected first characters (should be in \"iIuUfFmM\")", a.elem, b.elem))
    }
    return ao - bo
}

// SimdType.wasm_u_name returns the Capitalized wasm type name e.g. I64x2
export function (s: &SimdType).wasm_u_name() -> string {
    let mutable t = s.name[..<1]
    if t == "U" {
        t = "I"
    }
    return fmt::sprintf("%s%dx%d", t, s.elem_size, s.count)
}

// WasmUName returns the uncapitalized wasm type name e.g. i64x2
export function (s: &SimdType).wasm_l_name() -> string {
    let mutable t = s.elem[..<1]
    if t == "u" {
        t = "i"
    }
    return fmt::sprintf("%s%dx%d", t, s.elem_size, s.count)
}

export function capitalize_first(s: string) -> string {
    return strings::to_upper(s[..<1]) + s[1..]
}

export function (s: &SimdType).mask_for() -> &SimdType {
    return mask_for[s]
}

// SimdType.widen_elements doubles the width of the elements, and changes the type
export function (s: &SimdType).widen_elements(new_stem: string) -> string {
    return fmt::sprintf("%s%dx%d", new_stem, s.elem_size * 2, s.count / 2)
}

// SimdType.shrink_elements halves the width of the elements, and changes their type
export function (s: &SimdType).shrink_elements(new_stem: string) -> string {
    return fmt::sprintf("%s%dx%d", new_stem, s.elem_size / 2, s.count * 2)
}

export function (s: &SimdType).int_for() -> &SimdType {
    if s.int_shaped == nil {
        return s
    }
    return s.int_shaped
}

export function (s: &SimdType).uint_for() -> &SimdType {
    if s.uint_shaped == nil {
        return s
    }
    return s.uint_shaped
}

export function (s: &SimdType).string() -> string {
    return s.name
}

export function (s: &SimdType).is_mask() -> boolean {
    return s.name[0] == 'M'
}

function (u: &SimdType).set_uint_shaped(mutable s: &SimdType) -> &SimdType {
    s.uint_shaped = u
    return u
}

const PKG = "simd/archsimd"

let vi8 = &SimdType {
    name: "Int8x16",
    elem: "int8",
    count: 16,
    elem_size: 8,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: nil,
    uint_shaped: nil,
}

let vi16 = &SimdType {
    name: "Int16x8",
    elem: "int16",
    count: 8,
    elem_size: 16,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: nil,
    uint_shaped: nil,
}

let vi32 = &SimdType {
    name: "Int32x4",
    elem: "int32",
    count: 4,
    elem_size: 32,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: nil,
    uint_shaped: nil,
}

let vi64 = &SimdType {
    name: "Int64x2",
    elem: "int64",
    count: 2,
    elem_size: 64,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: nil,
    uint_shaped: nil,
}

let vu8 = (&SimdType {
    name: "Uint8x16",
    elem: "uint8",
    count: 16,
    elem_size: 8,
    unsigned: true,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi8,
    uint_shaped: nil,
}).set_uint_shaped(vi8)

let vu16 = (&SimdType {
    name: "Uint16x8",
    elem: "uint16",
    count: 8,
    elem_size: 16,
    unsigned: true,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi16,
    uint_shaped: nil,
}).set_uint_shaped(vi16)

let vu32 = (&SimdType {
    name: "Uint32x4",
    elem: "uint32",
    count: 4,
    elem_size: 32,
    unsigned: true,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi32,
    uint_shaped: nil,
}).set_uint_shaped(vi32)

let vu64 = (&SimdType {
    name: "Uint64x2",
    elem: "uint64",
    count: 2,
    elem_size: 64,
    unsigned: true,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi64,
    uint_shaped: nil,
}).set_uint_shaped(vi64)

let vf32 = &SimdType {
    name: "Float32x4",
    elem: "float32",
    count: 4,
    elem_size: 32,
    unsigned: false,
    float: true,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi32,
    uint_shaped: vu32,
}

let vf64 = &SimdType {
    name: "Float64x2",
    elem: "float64",
    count: 2,
    elem_size: 64,
    unsigned: false,
    float: true,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi64,
    uint_shaped: vu64,
}

let vm8 = &SimdType {
    name: "Mask8x16",
    elem: "int8",
    count: 16,
    elem_size: 8,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi8,
    uint_shaped: vu8,
}

let vm16 = &SimdType {
    name: "Mask16x8",
    elem: "int16",
    count: 8,
    elem_size: 16,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi16,
    uint_shaped: vu16,
}

let vm32 = &SimdType {
    name: "Mask32x4",
    elem: "int32",
    count: 4,
    elem_size: 32,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi32,
    uint_shaped: vu32,
}

let vm64 = &SimdType {
    name: "Mask64x2",
    elem: "int64",
    count: 2,
    elem_size: 64,
    unsigned: false,
    float: false,
    methods: ({string: &WasmOp})::new(),
    int_shaped: vi64,
    uint_shaped: vu64,
}

let mask_for: {&SimdType: &SimdType} = {
    vm8: vm8,
    vi8: vm8,
    vu8: vm8,
    vm16: vm16,
    vi16: vm16,
    vu16: vm16,
    vm32: vm32,
    vi32: vm32,
    vu32: vm32,
    vf32: vm32,
    vm64: vm64,
    vi64: vm64,
    vu64: vm64,
    vf64: vm64,
}

export type OpFlags = uint16

export const IS_CONST: OpFlags = 1

export const IS_LOAD: OpFlags = 2

export const IS_STORE: OpFlags = 4

export const IS_SHIFT: OpFlags = 8

export const IS_SPLAT: OpFlags = 16

export const IS_BITWISE: OpFlags = 32

export const IS_RELATION: OpFlags = 64

export const IS_TEST: OpFlags = 128

export const IS_EXTRACT: OpFlags = 256

export const IS_COMMUTATIVE: OpFlags = 512

export const IS_CONVERSION: OpFlags = 1024

export const NAME_HAS_FORMAT: OpFlags = 2048

export const NON_SIGNED: OpFlags = 4096

export const EMULATED_RULE: OpFlags = 8192

export function (o: OpFlags).one_string() -> string {
    when o is {
        IS_CONST => {
            return "IsConst"
        }
        IS_LOAD => {
            return "IsLoad"
        }
        IS_STORE => {
            return "IsStore"
        }
        IS_SHIFT => {
            return "IsShift"
        }
        IS_SPLAT => {
            return "IsSplat"
        }
        IS_BITWISE => {
            return "IsBitwise"
        }
        IS_RELATION => {
            return "IsRelation"
        }
        IS_TEST => {
            return "IsTest"
        }
        IS_EXTRACT => {
            return "IsExtract"
        }
        IS_COMMUTATIVE => {
            return "IsCommutative"
        }
        IS_CONVERSION => {
            return "IsConversion"
        }
        NAME_HAS_FORMAT => {
            return "NameHasFormat"
        }
        NON_SIGNED => {
            return "NonSigned"
        }
        EMULATED_RULE => {
            return "RmulatedRule"
        }
    }
    return fmt::sprintf("0x%x", o)
}

let all_flags: [OpFlags] = [
    IS_CONST, IS_LOAD, IS_STORE, IS_SHIFT, IS_SPLAT, IS_BITWISE, IS_RELATION, IS_TEST,
    IS_EXTRACT, IS_COMMUTATIVE, IS_CONVERSION, NAME_HAS_FORMAT, NON_SIGNED, EMULATED_RULE
]

export function (o: OpFlags).string() -> string {
    let mutable sep = ""
    let mutable ret = ""
    for x in all_flags {
        if x & o != 0 {
            ret += sep + x.one_string()
            sep = "+"
        }
    }
    return ret
}

// WasmOp represents a WebAssembly SIMD instruction.
struct WasmOp {
    t_field: &SimdType,
    op_field: string,
    arg_count_field: integer,
    arg_type_field: string,
    result_type_field: string,
    op_flags_field: OpFlags,
    doc: string,
    imm_range_field: uint8,
    imm_name_field: string,
    arg1_name_field: string,
    arg2_name_field: string,
}

export function (mutable o: &WasmOp).string() -> string {
    return fmt::sprintf("t=%s, op=%s, arity=%d, Method=%s, ArgType=%s, ResultType=%s, GenOp=%s, SsaWasmOp=%s, AsmOp=%s, WasmInstruction=%s, ImmRange=%d, ImmName=%s, Flags=%s", o.type().name, o.op(), o.arg_count(), o.method(), o.arg_type(), o.result_type(), o.ssa_gen_op(), o.ssa_wasm_op(), o.asm_op(), o.wasm_instruction(), o.imm_range(), o.imm_name(), o.op_flags())
}

function compare_wasm_ops(mutable a: &WasmOp, mutable b: &WasmOp) -> integer {
    let am = a.nu_method()
    let bm = b.nu_method()
    {
        let cmp = strings::compare(am, bm)
        if cmp != 0 {
            return cmp
        }
    }
    {
        let cmp = a.t_field.compare(b.t_field)
        if cmp != 0 {
            return cmp
        }
    }
    return strings::compare(a.op_field, b.op_field)
}

export function (o: &WasmOp).type() -> &SimdType {
    return o.t_field
}

export function (o: &WasmOp).arg_count() -> integer {
    return o.arg_count_field
}

export function (o: &WasmOp).op_flags() -> OpFlags {
    return o.op_flags_field
}

export function (o: &WasmOp).flag(f: OpFlags) -> boolean {
    return o.op_flags_field & f != 0
}

export function (o: &WasmOp).imm_range() -> uint8 {
    return o.imm_range_field
}

export function (o: &WasmOp).imm_name() -> string {
    if o.imm_name_field == "" {
        return "_"
    }
    return o.imm_name_field
}

function snake_to_camel(s: string) -> string {
    let mutable capnext = true
    let mutable result = ""
    for c in s {
        if c == '_' {
            capnext = true
            continue
        }
        if '0' <= c and c <= '9' {
            capnext = true
        } else {
            if capnext {
                c = unicode::to_upper(c)
                capnext = false
            }
        }
        result += c as string
    }
    return result
}

// WasmOp.op returns the snakeToCamel version of the WASM operation,
// e.g. return_call_indirect
export function (o: &WasmOp).op() -> string {
    return snake_to_camel(o.op_field)
}

export function (o: &WasmOp).t() -> &SimdType {
    return o.t_field
}

// Sub, AddSaturated
// this appears in the Go API declaration files and in the intrinsic registration files.
export function (mutable o: &WasmOp).method() -> string {
    let goname = gonames[o.op_field]
    if o.flag(NAME_HAS_FORMAT) {
        let count = o.t().count / 2
        let x = strings::index(o.result_type(), "x")
        let typ = o.result_type()[..<x]
        return fmt::sprintf(goname, count, typ)
    }
    if goname.length() >= 1 {
        if goname.length() == 1 {
            return ""
        }
        return goname
    }
    return snake_to_camel(o.op_field)
}

export function (mutable o: &WasmOp).nu_method() -> string {
    let mutable s = o.method()
    if s != "" and s[0] == '_' {
        s = s[1..]
    }
    return s
}

export function (mutable o: &WasmOp).ssa_result_type() -> string {
    if o.flag(IS_TEST) {
        return "Bool"
    }
    return "Vec128"
}

export function (mutable o: &WasmOp).reg_info() -> string {
    if o.arg_type_field == "" {
        if o.result_type_field == "" {
            when o.arg_count_field is {
                1 => {
                    return "v11"
                }
                2 => {
                    return "v21"
                }
                3 => {
                    return "v31"
                }
            }
        } else if o.flag(IS_CONVERSION) {
            if o.arg_count_field == 1 {
                return "v11"
            } else if o.arg_count_field == 2 {
                return "v21"
            }
        } else {
            if o.arg_count_field == 1 {
                if o.result_type_field[0] == 'i' or o.result_type_field[0] == 'u' {
                    return "v11gp"
                }
                if o.result_type_field == "float32" {
                    return "v11fp32"
                }
                if o.result_type_field == "float64" {
                    return "v11fp64"
                }
            }
        }
    } else if o.arg_count_field == 2 {
        if o.arg_type_field[0] == 'i' or o.arg_type_field[0] == 'u' {
            return "v1gpv"
        } else if o.arg_type_field == "float32" {
            return "v1fp32v"
        } else if o.arg_type_field == "float64" {
            return "v1fp64v"
        }
    } else if o.arg_count_field == 3 {
        return "v31"
    } else if o.flag(IS_SPLAT) {
        if o.arg_type_field[0] == 'i' {
            return "gpv"
        } else if o.arg_type_field == "float32" {
            return "fp32v"
        } else {
            return "fp64v"
        }
    }
    panic("RegInfo not implemented for " + o.string())
}

export function (mutable o: &WasmOp).defines_generic() -> boolean {
    return o.method() != "" and not o.t().is_mask() and not o.flag(NON_SIGNED)
}

// SubInt8x16
export function (mutable o: &WasmOp).ssa_gen_op() -> string {
    let mutable m = o.method()
    if m == "" {
        return ""
    }
    if m[0] == '_' {
        m = m[1..]
    }
    let mutable t = o.t()
    if t.is_mask() or o.flag(NON_SIGNED) {
        t = t.int_shaped
    }
    if strings::has_prefix(o.op_field, "RotateAll") {
        m += "Var"
    }
    let r = m + t.name
    return r
}

// WasmOp.conversion_corrected_op separates the s/u suffix from the operation
// for example input "foo_s" -> returns "foo", "_s", "S"
function (o: &WasmOp).conversion_corrected_op() -> (string, string, string) {
    let mutable op: string = ""
    let mutable lower_suffix: string = ""
    let mutable upper_suffix: string = ""
    op = o.op_field
    if strings::has_suffix(op, "_s") {
        op = op[..<op.length() - 2]
        upper_suffix = "S"
        lower_suffix = "_s"
    } else if strings::has_suffix(op, "_u") {
        op = op[..<op.length() - 2]
        upper_suffix = "U"
        lower_suffix = "_u"
    }
    return (op, lower_suffix, upper_suffix)
}

// WasmOp.ssa_wasm_op returns the name of the WASM-specific SSA Op
// examples: I8x16Sub, I64x2ExtendLowI32x4U
export function (mutable o: &WasmOp).ssa_wasm_op() -> string {
    let mutable oop = o.op()
    if oop == "BitSelect" {
        oop = "Bitselect"
    } else if oop == "Shuffle" {
        oop += "16"
    }
    if o.flag(IS_BITWISE) {
        return "V128" + oop
    }
    if o.flag(IS_CONVERSION) {
        let (mutable op, _, suffix) = o.conversion_corrected_op()
        op = snake_to_camel(op)
        return capitalize_first(wasm_result_type(o.result_type())) + op + o.t().wasm_u_name() + suffix
    }
    let r = o.t().wasm_u_name() + oop
    return r
}

function wasm_result_type(mutable s: string) -> string {
    let ti = strings::index(s, "t")
    if s[ti - 1] == 'n' {
        s = "i" + s[ti + 1..]
    } else {
        s = "f" + s[ti + 1..]
    }
    return s
}

// WasmOp.wasm_instruction returns the from-the-Wasm-spec assembler instruction
// examples: i8x16.sub, i64x2.extend_low.i32x4_u
export function (mutable o: &WasmOp).wasm_instruction() -> string {
    let oop = o.op_field
    if o.flag(IS_BITWISE) {
        return "v128" + "." + oop
    }
    if o.flag(IS_CONVERSION) {
        let (op, suffix, _) = o.conversion_corrected_op()
        return wasm_result_type(o.result_type()) + "." + op + "_" + o.t().wasm_l_name() + suffix
    }
    let r = o.t().wasm_l_name() + "." + oop
    return r
}

export function (mutable o: &WasmOp).rcvr_type() -> string {
    return o.t().name
}

export function (o: &WasmOp).arg2_name() -> string {
    {
        let n = o.arg2_name_field
        if n != "" {
            return n
        }
    }
    return "z"
}

export function (o: &WasmOp).arg1_name() -> string {
    {
        let n = o.arg1_name_field
        if n != "" {
            return n
        }
    }
    return "y"
}

// v128
export function (mutable o: &WasmOp).result_type() -> string {
    if o.flag(IS_RELATION) {
        return o.t().mask_for().name
    }
    if o.result_type_field == "" {
        return o.t().name
    }
    return o.result_type_field
}

export function (mutable o: &WasmOp).arg_type() -> string {
    if o.arg_type_field == "" {
        return o.t().name
    }
    return o.arg_type_field
}

// I8x16Sub -- no need to prefix the "A", that is handled by the SSA rules generator
export function (mutable o: &WasmOp).asm_op() -> string {
    let r = o.ssa_wasm_op()
    return r
}

let all_types: [&SimdType] = [vi8, vi16, vi32, vi64, vu8, vu16, vu32, vu64, vf32, vf64]

let signed: [&SimdType] = [vi8, vi16, vi32, vi64]

let unsigned: [&SimdType] = [vu8, vu16, vu32, vu64]

let ints: [&SimdType] = [vi8, vi16, vi32, vi64, vu8, vu16, vu32, vu64]

let floats: [&SimdType] = [vf32, vf64]

let sle16: [&SimdType] = [vi8, vi16]

let ule16: [&SimdType] = [vu8, vu16]

let ige16: [&SimdType] = [vi16, vi32, vi64, vu16, vu32, vu64]

let nge32: [&SimdType] = [vi32, vi64, vu32, vu64, vf32, vf64]

let sle32: [&SimdType] = [vi8, vi16, vi32]

let ule32: [&SimdType] = [vu8, vu16, vu32]

let ieq32: [&SimdType] = [vi32, vu32]

let masks: [&SimdType] = [vm8, vm16, vm32, vm64]

let iv_1 = ["not"]

let iv_2 = ["and", "andnot", "or", "xor"]

let v_3 = ["bitSelect"]

let v_t = ["any_true"]

let s_1 = ["abs", "neg"]

let f_1 = ["abs", "neg", "sqrt", "ceil", "floor", "trunc", "nearest"]

let i8_1 = ["popcnt"]

let i_2 = ["add", "sub"]

let sle16_2 = ["add_sat_s", "sub_sat_s"]

let ule16_2 = ["add_sat_u", "sub_sat_u", "avgr_u"]

let ige16_2 = ["mul"]

let s16_2 = ["q15mulr_sat_s", "relaxed_q15mulr_s"]

let sle32_2 = ["min_s", "max_s"]

let ule32_2 = ["min_u", "max_u"]

let f_2 = ["add", "sub", "mul", "div", "min", "max", "pmin", "pmax", "relaxed_min", "relaxed_max"]

let i_3 = ["relaxed_laneselect"]

let f_3 = ["relaxed_madd", "relaxed_nmadd"]

let i_t = ["all_true"]

let i_r = ["eq", "ne"]

let s_r = ["lt_s", "gt_s", "le_s", "ge_s"]

let ule32_r = ["lt_u", "gt_u", "le_u", "ge_u"]

let f_r = ["eq", "ne", "lt", "gt", "le", "ge"]

// TODO see if semantics can be derived from spec.
let i8_swiz = ["swizzle"]

let i8_shuf = ["shuffle"]

// shift ops; integer arg, vector result
let u_s = ["shl", "shr_u"]

let s_s = ["shl", "shr_s"]

let sle16_q1 = ["extadd_pairwise_s"]

let ule16_q1 = ["extadd_pairwise_u"]

let s_q2 = ["extmul_low_s", "extmul_high_s"]

let u_q2 = ["extmul_low_u", "extmul_high_u"]

let s16_q2 = ["dot_s"]

let s8_q2 = ["relaxed_dot_s"]

let s8_q3 = ["relaxed_dot_add_s"]

// extend_{u,s} widen integers x2; convert_halfs widen integers to floats x2
// naming, to match amd64, is
// ExtendLo<N>To<Type> where result type is <Type>x<N>
let extend_u = ["extend_low_u", "extend_high_u"]

let extend_s = ["extend_low_s", "extend_high_s"]

let convert_low_u = ["convert_low_u"]

let convert_low_s = ["convert_low_s"]

// In same size, 32 bit integer to float.
let convert_s = ["convert_s"]

let convert_u = ["convert_u"]

let f_c = ["trunc_sat_s", "trunc_sat_u"]

let f32_c = ["promote_low"]

let f64_c = ["demote_zero"]

// these have an immediate operand, and return an element_type operand
let nge32_x = ["extract_lane"]

let sle16_x = ["extract_lane_s"]

let ule16_x = ["extract_lane_u"]

// has an immediate operand, and an element type operand
let n_x = ["replace_lane"]

let rotates = ["RotateAllLeft", "RotateAllRight"]

// Some operations are renamed, and some are not directly present as an intrinsic
// or generic SIMD operation.  A name beginning "_" means the intrinsic begins with
// that underscore and there must be an emulation written in terms of that intrinsic.
let gonames: {string: string} = {
    "any_true": "-",
    "add_sat_s": "AddSaturated",
    "add_sat_u": "AddSaturated",
    "sub_sat_s": "SubSaturated",
    "sub_sat_u": "SubSaturated",
    "andnot": "AndNot",
    "nearest": "Round",
    "popcnt": "OnesCount",
    "avgr_u": "Average",
    "eq": "Equal",
    "ne": "NotEqual",
    "le": "LessEqual",
    "ge": "GreaterEqual",
    "lt": "Less",
    "gt": "Greater",
    "le_s": "LessEqual",
    "ge_s": "GreaterEqual",
    "lt_s": "Less",
    "gt_s": "Greater",
    "le_u": "LessEqual",
    "ge_u": "GreaterEqual",
    "lt_u": "Less",
    "gt_u": "Greater",
    "relaxed_madd": "-",
    "shl": "ShiftAllLeft",
    "extract_lane": "GetElem",
    "extract_lane_s": "GetElem",
    "extract_lane_u": "GetElem",
    "replace_lane": "SetElem",
    "bitselect": "BitSelect",
    "min_s": "Min",
    "max_s": "Max",
    "min_u": "Min",
    "max_u": "Max",
    "shr_u": "ShiftAllRight",
    "shr_s": "ShiftAllRight",
    "q15mulr_sat_s": "?",
    "relaxed_q15mulr_s": "?",
    "pmin": "-",
    "pmax": "-",
    "relaxed_min": "-",
    "relaxed_max": "-",
    "relaxed_nmadd": "-",
    "all_true": "?",
    "extadd_pairwise_s": "?",
    "extadd_pairwise_u": "?",
    "extmul_low_s": "MulWidenLo",
    "extmul_low_u": "MulWidenLo",
    "extmul_high_s": "MulWidenHi",
    "extmul_high_u": "MulWidenHi",
    "dot_s": "?",
    "relaxed_dot_s": "?",
    "extend_low_s": "ExtendLo%dTo%s",
    "extend_high_s": "ExtendHi%dTo%s",
    "extend_low_u": "ExtendLo%dTo%s",
    "extend_high_u": "ExtendHi%dTo%s",
    "convert_s": "ConvertToFloat32",
    "convert_u": "ConvertToFloat32",
    "trunc_sat_s": "ConvertToInt32",
    "trunc_sat_u": "ConvertToUint32",
    "convert_low_s": "ConvertLo2ToFloat64",
    "convert_low_u": "ConvertLo2ToFloat64",
    "swizzle": "LookupOrZero",
    "splat": "Broadcast",
}

function init_wasm_ops() {
    let is_bitwise = function(s: string, _: &SimdType) -> OpFlags {
        return IS_BITWISE
    }
    let is_test = function(s: string, _: &SimdType) -> OpFlags {
        if s == "any_true" {
            return IS_BITWISE | IS_TEST
        }
        return IS_TEST
    }
    let bin_bitwise = function(s: string, t: &SimdType) -> OpFlags {
        if s == "andnot" {
            return IS_BITWISE
        }
        return IS_BITWISE | IS_COMMUTATIVE
    }
    let un_shape = function(s: string, t: &SimdType) -> OpFlags {
        return 0
    }
    let bin_shape = function(s: string, t: &SimdType) -> OpFlags {
        if not t.float and t.int_shaped != nil {
            if s == "add" {
                return IS_COMMUTATIVE | NON_SIGNED
            }
            if s == "sub" {
                return NON_SIGNED
            }
        }
        if strings::has_prefix(s, "sub") or s == "div" {
            return 0
        }
        return IS_COMMUTATIVE
    }
    let is_mask = function(s: string, t: &SimdType) -> OpFlags {
        let mutable flags = IS_RELATION
        if s == "eq" or s == "ne" {
            flags |= NON_SIGNED
        } else {
            flags |= IS_BITWISE
        }
        if s == "ne" or s == "eq" or s == "and" or s == "or" or s == "xor" {
            flags |= IS_COMMUTATIVE
        }
        return flags
    }
    let is_relation = function(s: string, t: &SimdType) -> OpFlags {
        let mutable flags = IS_RELATION
        if s == "ne" or s == "eq" or s == "and" or s == "or" or s == "xor" {
            flags |= IS_COMMUTATIVE
        }
        return flags
    }
    let bit_select = function(mutable op: &WasmOp) {
        op.op_flags_field = IS_BITWISE
        op.arg2_name_field = "cond"
    }
    add_wasm_ops(ints, iv_1, 1, is_bitwise)
    add_wasm_ops(ints, iv_2, 2, bin_bitwise)
    add_wasm_ops_detail(ints, v_3, 3, bit_select)
    add_wasm_ops(all_types, v_t, 1, is_test)
    add_wasm_ops(signed, s_1, 1, un_shape)
    add_wasm_ops(floats, f_1, 1, un_shape)
    add_wasm_ops([vi8], i8_1, 1, nil)
    add_wasm_ops(ints, i_2, 2, bin_shape)
    add_wasm_ops(sle16, sle16_2, 2, bin_shape)
    add_wasm_ops(ule16, ule16_2, 2, bin_shape)
    add_wasm_ops(ige16, ige16_2, 2, bin_shape)
    add_wasm_ops([vi16], s16_2, 2, nil)
    add_wasm_ops(sle32, sle32_2, 2, bin_shape)
    add_wasm_ops(ule32, ule32_2, 2, bin_shape)
    add_wasm_ops(floats, f_2, 2, bin_shape)
    add_wasm_ops(ints, i_t, 1, is_test)
    add_wasm_ops(ints, i_r, 2, is_relation)
    add_wasm_ops(signed, s_r, 2, is_relation)
    add_wasm_ops(ule32, ule32_r, 2, is_relation)
    add_wasm_ops(floats, f_r, 2, is_relation)
    add_wasm_ops_detail([vi8], i8_swiz, 2, function(mutable op: &WasmOp) {
        op.arg1_name_field = "i"
    })
    add_wasm_ops(masks, iv_2, 2, is_mask)
    let extract_immediate = function(mutable op: &WasmOp) {
        op.result_type_field = op.t_field.elem
        op.imm_range_field = op.t_field.count as uint8
        op.imm_name_field = "index"
    }
    add_wasm_ops_detail(nge32, nge32_x, 1, extract_immediate)
    add_wasm_ops_detail(sle16, sle16_x, 1, extract_immediate)
    add_wasm_ops_detail(ule16, ule16_x, 1, extract_immediate)
    let replace_immediate = function(mutable op: &WasmOp) {
        op.arg_type_field = op.t_field.elem
        op.imm_range_field = op.t_field.count as uint8
        op.imm_name_field = "index"
    }
    add_wasm_ops_detail(all_types, n_x, 2, replace_immediate)
    let shift = function(mutable op: &WasmOp) {
        op.arg_type_field = "uint64"
        op.op_flags_field = IS_SHIFT
    }
    add_wasm_ops_detail(signed, s_s, 2, shift)
    add_wasm_ops_detail(unsigned, u_s, 2, shift)
    let splat = function(mutable op: &WasmOp) {
        op.op_flags_field = IS_SPLAT
        op.arg_type_field = op.t_field.elem
        op.result_type_field = op.t_field.name
        if op.arg_type_field[0] == 'u' {
            op.op_flags_field |= NON_SIGNED
        }
    }
    add_wasm_ops_detail(all_types, ["splat"], 1, splat)
    let extend_half = function(mutable op: &WasmOp) {
        let mutable t = op.t_field
        op.op_flags_field = IS_CONVERSION | NAME_HAS_FORMAT
        let mutable stem = "Int"
        if op.op_field[op.op_field.length() - 1] == 'u' {
            stem = "Uint"
        }
        op.result_type_field = t.widen_elements(stem)
    }
    let mul_half = function(mutable op: &WasmOp) {
        let mutable t = op.t_field
        op.op_flags_field = IS_CONVERSION | IS_COMMUTATIVE
        let mutable stem = "Int"
        if op.op_field[op.op_field.length() - 1] == 'u' {
            stem = "Uint"
        }
        op.result_type_field = t.widen_elements(stem)
    }
    let convert_half = function(mutable op: &WasmOp) {
        op.op_flags_field = IS_CONVERSION
        op.result_type_field = "Float64x2"
    }
    let convert = function(mutable op: &WasmOp) {
        op.op_flags_field = IS_CONVERSION
        op.result_type_field = "Float32x4"
    }
    let trunc_sat = function(mutable op: &WasmOp) {
        op.op_flags_field = IS_CONVERSION
        if op.op_field == "trunc_sat_s" {
            op.result_type_field = "Int32x4"
        } else {
            op.result_type_field = "Uint32x4"
        }
    }
    let rotate = function(mutable op: &WasmOp) {
        op.op_flags_field = EMULATED_RULE | IS_SHIFT
        op.arg_type_field = "uint64"
        op.arg1_name_field = "shift"
    }
    add_wasm_ops_detail(ule32, extend_u, 1, extend_half)
    add_wasm_ops_detail(sle32, extend_s, 1, extend_half)
    add_wasm_ops_detail([vi32], convert_low_s, 1, convert_half)
    add_wasm_ops_detail([vu32], convert_low_u, 1, convert_half)
    add_wasm_ops_detail([vi32], convert_s, 1, convert)
    add_wasm_ops_detail([vu32], convert_u, 1, convert)
    add_wasm_ops_detail([vf32], f_c, 1, trunc_sat)
    add_wasm_ops_detail(sle32, s_q2, 2, mul_half)
    add_wasm_ops_detail(ule32, u_q2, 2, mul_half)
    add_wasm_ops_detail(ints, rotates, 2, rotate)
    slices::sort_func(wasm_ops, compare_wasm_ops)
    {
        let mutable i = 1
        while i < wasm_ops.length() {
            let c = compare_wasm_ops(wasm_ops[i - 1], wasm_ops[i])
            if c >= 0 {
                let d = compare_wasm_ops(wasm_ops[i - 1], wasm_ops[i])
                fmt::printf("Two wasm ops compared out of order, c=%d, \n%v\n%v\n", d, wasm_ops[i - 1], wasm_ops[i])
            }
            i += 1
        }
    }
}

let mutable wasm_ops = ([&WasmOp])::with_length(0)

// Given a slice of simd types and a slice of operations with the specified argCount,
// add the resulting wasm operations to wasmOps.  after is a function that applies
// operation-specific customization to the generated wasmOp.
function add_wasm_ops_detail(types: [&SimdType], ops: [string], arg_count: integer, after: (&WasmOp) -> unit) {
    for t in types {
        for o in ops {
            let op = &WasmOp { t_field: t, op_field: o, arg_count_field: arg_count }
            after(op)
            if t.methods[o] != nil {
                panic("Double addition of method " + o + " for " + t.name)
            }
            t.methods[o] = op
            wasm_ops = wasm_ops.appending(op)
        }
    }
}

// Given a slice of simd types and a slice of operatinos with the specified argCount,
// add the resulting wasm operations to wasmOps.  flags is an optional function that
// adjusts the flags of the WasmOp.
function add_wasm_ops(types: [&SimdType], ops: [string], arg_count: integer, flags: (string, &SimdType) -> OpFlags) {
    add_wasm_ops_detail(types, ops, arg_count, function(mutable op: &WasmOp) {
        if flags == nil {
            return
        }
        op.op_flags_field = flags(op.op_field, op.t())
    })
}

function must(err: Error) {
    if err != nil {
        panic(err)
    }
}

function must_val<T>(v: T, err: Error) -> T {
    if err != nil {
        panic(err)
    }
    return v
}

function main() {
    flag::parse()
    init_wasm_ops()
    if *list {
        for i in 0..<wasm_ops.length() {
            fmt::println(wasm_ops[i])
        }
        return
    }
    *gen_types_file = must_val(filepath::abs(strings::replace_all(*gen_types_file, "GOROOTSRC", *gorootsrc)))
    *gen_ops_file = must_val(filepath::abs(strings::replace_all(*gen_ops_file, "GOROOTSRC", *gorootsrc)))
    *gen_ssa_ops_file = must_val(filepath::abs(strings::replace_all(*gen_ssa_ops_file, "GOROOTSRC", *gorootsrc)))
    *gen_gen_ops_file = must_val(filepath::abs(strings::replace_all(*gen_gen_ops_file, "GOROOTSRC", *gorootsrc)))
    *gen_ssa_rules_file = must_val(filepath::abs(strings::replace_all(*gen_ssa_rules_file, "GOROOTSRC", *gorootsrc)))
    *gen_wasm_ssa_file = must_val(filepath::abs(strings::replace_all(*gen_wasm_ssa_file, "GOROOTSRC", *gorootsrc)))
    *gen_intrinsics_file = must_val(filepath::abs(strings::replace_all(*gen_intrinsics_file, "GOROOTSRC", *gorootsrc)))
    log::println("types file =", *gen_types_file)
    log::println("ops file =", *gen_ops_file)
    log::println("ssa ops file =", *gen_ssa_ops_file)
    log::println("ssa generic ops file =", *gen_gen_ops_file)
    log::println("ssa rules file =", *gen_ssa_rules_file)
    log::println("ssa wasm ops file =", *gen_wasm_ssa_file)
    log::println("intrinsics file =", *gen_intrinsics_file)
    log::println("Generating WASM SIMD files...")
    sgutil::format_write_and_close(gen_types(), *gen_types_file)
    sgutil::format_write_and_close(gen_ops(), *gen_ops_file)
    sgutil::format_write_and_close(gen_ssa_ops(), *gen_ssa_ops_file)
    sgutil::format_write_and_close(gen_wasm_ssa(), *gen_wasm_ssa_file)
    sgutil::format_write_and_close(gen_intrinsics(), *gen_intrinsics_file)
    sgutil::format_write_and_close(gen_generics(), *gen_gen_ops_file)
    gen_ssa_rules()
}

function template_of(name: string, text: string) -> &template::Template {
    return template::must(template::new(name).parse(text))
}

let mutable load_decl = template_of("load from array", "\n// Load{{.Name}}Array loads {{.Article}} {{.Name}} from a [{{.Count}}]{{.Elem}}.\n//\n//go:noescape\nfunc Load{{.Name}}Array(y *[{{.Count}}]{{.Elem}}) {{.Name}}\n\n// Load{{.Name}} loads {{.Article}} {{.Name}} from a slice of at least {{.Count}} {{.Elem}}s.\nfunc Load{{.Name}}(s []{{.Elem}}) {{.Name}} {\n\treturn Load{{.Name}}Array((*[{{.Count}}]{{.Elem}})(s))\n}\n")

let mutable store_decl = template_of("store to array", "\n// StoreArray stores {{.Article}} {{.Name}} to a [{{.Count}}]{{.Elem}}.\n//\n//go:noescape\nfunc (x {{.Name}}) StoreArray(y *[{{.Count}}]{{.Elem}})\n\n// Store stores x into a slice of at least {{.Count}} {{.Elem}}s.\nfunc (x {{.Name}}) Store(s []{{.Elem}}) {\n\tx.StoreArray((*[{{.Count}}]{{.Elem}})(s))\n}\n")

let mutable splat_decl = template_of("broadcast an element", "\n// Broadcast{{.Name}} broadcasts {{.Article}} {{.Elem}} to all elements of {{.Article}} {{.Name}} vector.\nfunc Broadcast{{.Name}}(x {{.Elem}}) {{.Name}}\n")

let mutable type_decl = template_of("type decl", "\n// {{.Name}} is a 128-bit SIMD vector of {{.Count}} {{.Elem}}s.\ntype {{.Name}} struct {\n\t{{.Elem}}x{{.Count}} v128\n\tvals      [{{.Count}}]{{.Elem}}\n}\n")

let mutable mask_type_decl = template_of("type decl", "\n// {{.Name}} is a 128-bit SIMD mask of {{.Count}} {{.Elem}}s.\ntype {{.Name}} struct {\n\t{{.Elem}}x{{.Count}} v128\n\tvals      [{{.Count}}]{{.Elem}}\n}\n")

let mutable len_decl = template_of("len decl", "\n// Len returns the number of elements in {{.Article}} {{.Name}}.\nfunc (x {{.Name}}) Len() int { return {{.Count}} }\n")

function gen_types() -> &bytes::Buffer {
    let mutable f: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    fmt::fprintln(f, "// Code generated by 'wasmgen'; DO NOT EDIT.")
    fmt::fprintln(f)
    fmt::fprintln(f, "//go:build goexperiment.simd && wasm")
    fmt::fprintln(f)
    fmt::fprintln(f, "package archsimd")
    fmt::fprintln(f)
    fmt::fprintln(f, "// v128 is a tag type that tells the compiler that this is really 128-bit SIMD")
    fmt::fprintln(f, "type v128 struct {")
    fmt::fprintln(f, "\t_128 [0]func() // uncomparable")
    fmt::fprintln(f, "}")
    for t in all_types {
        type_decl.execute(f, t)
        len_decl.execute(f, t)
        load_decl.execute(f, t)
        store_decl.execute(f, t)
        splat_decl.execute(f, t)
    }
    for t in masks {
        mask_type_decl.execute(f, t)
    }
    return f
}

let doc_for_op: {string: string} = {
    "Add": " returns the result of adding x and y, elementwise.",
    "Sub": " returns the result of subtracting y from x, elementwise.",
    "Mul": " returns the result of multiplying x and y, elementwise.",
    "Div": " returns the result of dividing x by y, elementwise.",
    "Neg": " returns the elementwise negation of x.",
    "Abs": " returns the elementwise absolute value of x.",
    "Sqrt": " returns the elementwise square root of x.",
    "Not": " returns the bitwise NOT of x.",
    "And": " returns the bitwise AND of x and y.",
    "Or": " returns the bitwise OR of x and y.",
    "Xor": " returns the bitwise XOR of x and y.",
    "AndNot": " returns the bitwise AND NOT of x and y (x & ^y).",
    "Min": " returns the elementwise minimum of x and y.",
    "Max": " returns the elementwise maximum of x and y.",
    "Round": " returns the elementwise nearest integer, rounding ties to even.",
    "OnesCount": " returns the elementwise population count (number of bits set).",
    "Average": " returns the elementwise average of unsigned integers in x and y.",
    "Equal": " returns true if x equals y, elementwise.",
    "NotEqual": " returns true if x does not equal y, elementwise.",
    "Less": " returns true if x is less than y, elementwise.",
    "Greater": " returns true if x is greater than y, elementwise.",
    "LessEqual": " returns true if x is less than or equal to y, elementwise.",
    "GreaterEqual": " returns true if x is greater than or equal to y, elementwise.",
    "MulAdd": " returns the elementwise multiply-add of x, y, and z.",
    "ShiftAllLeft": " returns the elementwise left shift of x by y bits.",
    "ShiftAllRight": " returns the elementwise right shift of x by y bits.",
    "Ceil": " returns the elementwise ceiling of x.",
    "Floor": " returns the elementwise floor of x.",
    "Trunc": " returns the elementwise truncation of x.",
    "BitSelect": " returns the bitwise selection if mask[i] then x[i] else y[i]",
    "GetElem": " gets the lane value at the given index.",
    "SetElem": " sets the lane at the given index to y.",
    "TruncSatS": " returns the elementwise saturating signed conversion to integer.",
    "TruncSatU": " returns the elementwise saturating unsigned conversion to integer.",
    "PromoteLow": " promotes the lower half elements of x to double width values.",
    "DemoteZero": " demotes elements of x to half width values in lower elements of result, with zeroes in the upper elements",
    "ConvertToFloat32": " converts elements of x to Float32x4.",
    "ConvertToInt32": " converts elements of x to Int32x4.",
    "ConvertToUint32": " converts elements of x to Uint32x4.",
    "ConvertLo2ToFloat64": " converts the first two elements of x to Float64x2.",
    "MulWidenHi": " returns the doubled-width product of respective elements of the upper halves of x and y.\n//\n//\tResult[i] = x[i+{{.Type.HalfCount}}] * y[i+{{.Type.HalfCount}}], for 0 <= i < {{.Type.HalfCount}} == |x|/2.",
    "MulWidenLo": " returns the doubled-width product of respective elements of the lower halves of x and y.\n//\n//\tResult[i] = x[i] * y[i], for 0 <= i < {{.Type.HalfCount}} == |x|/2.",
    "ExtendLo8ToInt16": " extends the lower 8 elements of x to 16-bit integers.",
    "ExtendLo16ToInt32": " extends the lower 4 elements of x to 32-bit integers.",
    "ExtendLo32ToInt64": " extends the lower 2 elements of x to 64-bit integers.",
    "ExtendHi8ToInt16": " extends the higher 8 elements of x to 16-bit integers.",
    "ExtendHi16ToInt32": " extends the higher 4 elements of x to 32-bit integers.",
    "ExtendHi32ToInt64": " extends the higher 2 elements of x to 64-bit integers.",
    "ExtendLo8ToUint16": " extends the lower 8 elements of x to 16-bit unsigned integers.",
    "ExtendLo16ToUint32": " extends the lower 4 elements of x to 32-bit unsigned integers.",
    "ExtendLo32ToUint64": " extends the lower 2 elements of x to 64-bit unsigned integers.",
    "ExtendHi8ToUint16": " extends the higher 8 elements of x to 16-bit unsigned integers.",
    "ExtendHi16ToUint32": " extends the higher 4 elements of x to 32-bit unsigned integers.",
    "ExtendHi32ToUint64": " extends the higher 2 elements of x to 64-bit unsigned integers.",
    "AddSaturated": " returns the result of adding x and y, saturating instead of overflowing, elementwise.",
    "SubSaturated": " returns the result of subtracting x and y, saturating instead of overflowing, elementwise.",
    "Shuffle": " returns the elements of y concatenated with z that are selected by elements of x",
    "LookupOrZero": " returns the elements of x as indexed by the elements of i. If an index is out of range, its result is 0.\n//\n//\tif 0 <= indices[i] && indices[i] < len(table) {\n//\t    result[i] = table[indices[i]]\n//\t} else {\n//\t    result[i] = 0\n//\t}",
    "RelaxedSwizzle": "",
    "RelaxedLaneselect": "",
}

export function (mutable w: &WasmOp).doc_rest() -> string {
    let m = w.method()
    let d = doc_for_op[m]
    if d == "" {
        return ""
    }
    let mutable buf = bytes::Buffer {}
    {
        let e = template_of(m, d).execute(&buf, w)
        if e != nil {
            panic(e)
        }
    }
    return buf.string()
}

let mutable un_op = template_of("unaryOp", "\n\t// {{.Method}}{{.DocRest}}\n\t//\n\t// Asm: {{.AsmOp}}\n\tfunc (x {{.RcvrType}}) {{.Method}}() {{.ResultType}}\n")

let mutable bin_op = template_of("binaryOp", "\n\t// {{.Method}}{{.DocRest}}\n\t//\n\t// Asm: {{.AsmOp}}\n\tfunc (x {{.RcvrType}}) {{.Method}}({{.Arg1Name}} {{.ArgType}}) {{.ResultType}}\n")

let mutable tern_op = template_of("ternaryOp", "\n\t// {{.Method}}{{.DocRest}}\n\t//\n\t// Asm: {{.AsmOp}}\n\tfunc (x {{.RcvrType}}) {{.Method}}(y {{.RcvrType}}, {{.Arg2Name}} {{.ArgType}}) {{.ResultType}}\n")

let mutable un_op_imm = template_of("unaryOpImm", "\n\t// {{.Method}}{{.DocRest}}\n\t//\n\t// Asm: {{.AsmOp}}\n\tfunc (x {{.RcvrType}}) {{.Method}}({{.ImmName}} uint8) {{.ResultType}}\n")

let mutable bin_op_imm = template_of("binaryOpImm", "\n\t// {{.Method}}{{.DocRest}}\n\t//\n\t// Asm: {{.AsmOp}}\n\tfunc (x {{.RcvrType}}) {{.Method}}({{.ImmName}} uint8, y {{.ArgType}}) {{.ResultType}}\n")

let mutable to_mask = template_of("toMask", "\n\t// ToMask translates {{.Article}} {{.From.Name}} vector to a {{.To.Name}} mask vector\n\t// zero becomes false, not-zero becomes true\n\tfunc (x {{.From.Name}}) ToMask() {{.To.Name}}\n")

let mutable from_mask = template_of("fromMask", "\n\t// To{{.To.Name}} translates a {{.From.Name}} mask vector to {{.Article}} {{.To.Name}} int vector\n\t// false becomes zero, true becomes -1\n\tfunc (x {{.From.Name}}) To{{.To.Name}}() {{.To.Name}}\n")

let mutable mask_merge_unsigned = template_of("maskMerge", "// Masked returns x but with elements zeroed where mask is false.\nfunc (x {{.Name}}) Masked(mask Mask{{.ElemSize}}x{{.Count}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}().ToBits()\n\treturn im.And(x)\n}\n\n// IfElse returns x but with elements set to y where mask is false.\nfunc (x {{.Name}}) IfElse(mask Mask{{.ElemSize}}x{{.Count}}, y {{.Name}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}().ToBits()\n\treturn x.BitSelect(y, im)\n}\n")

let mutable mask_merge_float = template_of("maskMerge", "// Masked returns x but with elements zeroed where mask is false.\nfunc (x {{.Name}}) Masked(mask Mask{{.ElemSize}}x{{.Count}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}().ToBits()\n\treturn im.And(x.ToBits()).BitsToFloat{{.ElemSize}}()\n}\n\n// IfElse returns x but with elements set to y where mask is false.\nfunc (x {{.Name}}) IfElse(mask Mask{{.ElemSize}}x{{.Count}}, y {{.Name}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}().ToBits()\n\tix := x.ToBits()\n\tiy := y.ToBits()\n\treturn ix.BitSelect(iy, im).BitsToFloat{{.ElemSize}}()\n}\n")

let mutable mask_merge_int = template_of("maskMergeInt", "// Masked returns x but with elements zeroed where mask is false.\nfunc (x {{.Name}}) Masked(mask Mask{{.ElemSize}}x{{.Count}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}()\n\treturn im.And(x)\n}\n\n// IfElse returns x but with elements set to y where mask is false.\nfunc (x {{.Name}}) IfElse(mask Mask{{.ElemSize}}x{{.Count}}, y {{.Name}}) {{.Name}} {\n\tim := mask.ToInt{{.ElemSize}}x{{.Count}}()\n\treturn x.BitSelect(y, im)\n}\n")

let mutable to_string = template_of("toString", "// String returns a string representation of SIMD vector x.\nfunc (x {{.Name}}) String() string {\n\tvar s [{{.Count}}]{{.Elem}}\n\tx.StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

let mutable mask_to_string = template_of("maskToString", "// String returns a string representation of SIMD mask x.\nfunc (x Mask{{.ElemSize}}x{{.Count}}) String() string {\n\tvar s [{{.Count}}]{{.Elem}}\n\tx.ToInt{{.ElemSize}}x{{.Count}}().Neg().StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

struct AsConversion {
    export from: &SimdType,
    export to: &SimdType,
    export article: string,
}

function for_all_as_conversions(f: (&SimdType, &SimdType) -> unit) {
    for from in all_types {
        for to in all_types {
            if from == to {
                continue
            }
            f(from, to)
        }
    }
}

function from_unsigned_to_floats(f: (&SimdType, &SimdType) -> unit) {
    for to in floats {
        let from = to.uint_for()
        f(from, to)
    }
}

function from_unsigned_to_ints(f: (&SimdType, &SimdType) -> unit) {
    for to in signed {
        let from = to.uint_for()
        f(from, to)
    }
}

function for_all_reshape(f: (&SimdType, &SimdType) -> unit) {
    for from in unsigned {
        for to in unsigned {
            if from == to {
                continue
            }
            f(from, to)
        }
    }
}

function gen_ops() -> &bytes::Buffer {
    let mutable f: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    fmt::fprintln(f, "// Code generated by 'wasmgen'; DO NOT EDIT.")
    fmt::fprintln(f)
    fmt::fprintln(f, "//go:build goexperiment.simd && wasm")
    fmt::fprintln(f)
    fmt::fprintln(f, "package archsimd")
    fmt::fprintln(f)
    for op in wasm_ops {
        if op.op_flags() & (IS_LOAD | IS_STORE | IS_SPLAT) != 0 {
            continue
        }
        if op.method() == "" {
            continue
        }
        if op.imm_range() > 0 {
            when op.arg_count() is {
                1 => {
                    un_op_imm.execute(f, op)
                }
                2 => {
                    bin_op_imm.execute(f, op)
                }
                _ => {
                    panic(fmt::errorf("Unexpected arg count %d for %v", op.arg_count(), op))
                }
            }
        } else {
            when op.arg_count() is {
                1 => {
                    un_op.execute(f, op)
                }
                2 => {
                    bin_op.execute(f, op)
                }
                3 => {
                    tern_op.execute(f, op)
                }
                _ => {
                    panic(fmt::errorf("Unexpected arg count %d for %v", op.arg_count(), op))
                }
            }
        }
    }
    for t in signed {
        to_mask.execute(f, &AsConversion { from: t, to: t.mask_for(), article: t.article() })
        from_mask.execute(f, &AsConversion { from: t.mask_for(), to: t, article: t.article() })
    }
    for t in all_types {
        if t.name[0] == 'I' {
            mask_merge_int.execute(f, t)
        } else if t.name[0] == 'F' {
            mask_merge_float.execute(f, t)
        } else {
            mask_merge_unsigned.execute(f, t)
        }
    }
    for t in all_types {
        to_string.execute(f, t)
    }
    for t in signed {
        mask_to_string.execute(f, t)
    }
    from_unsigned_to_floats(function(from: &SimdType, to: &SimdType) {
        sgutil::to_floats_dcl.execute(f, sgutil::conversion(from, to))
        sgutil::to_bits_dcl.execute(f, sgutil::conversion(to, from))
    })
    from_unsigned_to_ints(function(from: &SimdType, to: &SimdType) {
        sgutil::to_ints_dcl.execute(f, sgutil::conversion(from, to))
        sgutil::to_bits_dcl.execute(f, sgutil::conversion(to, from))
    })
    for_all_reshape(function(from: &SimdType, to: &SimdType) {
        sgutil::reshape_dcl.execute(f, sgutil::conversion(from, to))
    })
    return f
}

// genSSARules generates the definitions for WASM-specific SIMD SSA operations.
// The expected target directory is cmd/compile/internal/ssa/_gen
function gen_ssa_ops() -> &bytes::Buffer {
    let mutable f: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    fmt::fprintln(f, "// Code generated by 'wasmgen'; DO NOT EDIT.")
    fmt::fprintln(f)
    fmt::fprintln(f, "package main")
    fmt::fprintln(f)
    fmt::fprintln(f)
    fmt::fprintln(f, "func simdWasmOps(vload, vstore, v11, v21, v31, v11gp, v11fp32, v11fp64, v1gpv, v1fp32v, v1fp64v, gpv, fp32v, fp64v regInfo) []opData {")
    fmt::fprintln(f, "\treturn []opData{")
    let mutable done = ({string: string})::new()
    for op in wasm_ops {
        if op.flag(NON_SIGNED | EMULATED_RULE) {
            continue
        }
        let mutable to_print: string = ""
        let ssa_wasm_op = op.ssa_wasm_op()
        if op.imm_range() > 0 {
            to_print = fmt::sprintf("\t\t{name: \"%s\", argLength: %d, reg: %s, asm: \"%s\", aux: \"UInt8\", typ: \"%s\"},\n", ssa_wasm_op, op.arg_count(), op.reg_info(), op.asm_op(), op.ssa_result_type())
        } else if op.flag(IS_COMMUTATIVE) {
            to_print = fmt::sprintf("\t\t{name: \"%s\", argLength: %d, reg: %s, asm: \"%s\", commutative: true, typ: \"%s\"},\n", ssa_wasm_op, op.arg_count(), op.reg_info(), op.asm_op(), op.ssa_result_type())
        } else {
            to_print = fmt::sprintf("\t\t{name: \"%s\", argLength: %d, reg: %s, asm: \"%s\", typ: \"%s\"},\n", ssa_wasm_op, op.arg_count(), op.reg_info(), op.asm_op(), op.ssa_result_type())
        }
        {
            let old = done[ssa_wasm_op]
            if old != "" {
                if old != to_print {
                    panic(fmt::errorf("Second definition of SSA WASM Op %s differed: \nold: %s\nnew: %s\n", ssa_wasm_op, old, to_print))
                }
                continue
            }
        }
        done[ssa_wasm_op] = to_print
        fmt::fprint(f, to_print)
    }
    fmt::fprintln(f, "\t}")
    fmt::fprintln(f, "}")
    return f
}

// gen_ssa_rules generates the rules that convert SSA generic (SIMD) operations
// into WASM-specific SIMD SSA operations.
// The expected target directory is cmd/compile/internal/ssa/_gen
function gen_ssa_rules() {
    let (mutable f, err) = os::create(*gen_ssa_rules_file)
    if err != nil {
        log::fatal(err)
    }
    defer f.close()
    fmt::fprintln(f, "// Code generated by 'wasmgen'; DO NOT EDIT.")
    fmt::fprintln(f)
    for op in wasm_ops {
        if op.flag(NON_SIGNED) {
            continue
        }
        let g = op.ssa_gen_op()
        if g == "" {
            continue
        }
        if op.t().is_mask() {
            continue
        }
        when op.arg_count() is {
            1 | 2 | 3 => {
                let mutable wasm_op = op.ssa_wasm_op()
                if op.flag(IS_SHIFT) {
                    let mutable t = op.t()
                    let elem_size = t.elem_size
                    if op.op()[0] == 'S' {
                        fmt::fprintf(f, "(%s x d:(Const64 [c])) && uint64(c) < %d => (%s x (I64Const [c]))\n", g, elem_size, wasm_op)
                        fmt::fprintf(f, "(%s x d:(I64Const [c])) && uint64(c) < %d => (%s x d)\n", g, elem_size, wasm_op)
                        if op.op_field != "shr_s" {
                            fmt::fprintf(f, "// TODO need to do 'shiftIsBounded' for WASM SIMD Shifts\n")
                            fmt::fprintf(f, "(%s x y) => (SelectV (%s x y) (%s x x) (I64LtU y (I64Const [%d])))\n", g, wasm_op, t.methods["xor"].ssa_wasm_op(), elem_size)
                        } else {
                            fmt::fprintf(f, "// TODO need to do 'shiftIsBounded' for WASM SIMD Shifts\n")
                            fmt::fprintf(f, "(%s x y) => (SelectV (%s x y) (%s x (I64Const [%d])) (I64LtU y (I64Const [%d])))\n", g, wasm_op, wasm_op, elem_size - 1, elem_size)
                        }
                    } else {
                        let shl = t.uint_for().methods["shl"].ssa_wasm_op()
                        let shr = t.uint_for().methods["shr_u"].ssa_wasm_op()
                        let or_else = t.uint_for().methods["or"].ssa_wasm_op()
                        if strings::contains(op.op(), "Left") {
                            fmt::fprintf(f, "(%s x y) => (%s (%s x y) (%s x (I64Sub (I64Const [%d]) y)))\n", g, or_else, shl, shr, elem_size)
                        } else {
                            fmt::fprintf(f, "(%s x y) => (%s (%s x y) (%s x (I64Sub (I64Const [%d]) y)))\n", g, or_else, shr, shl, elem_size)
                        }
                    }
                    continue
                }
                if op.flag(NON_SIGNED) {
                    wasm_op = op.t().int_shaped.methods[op.op_field].ssa_wasm_op()
                }
                fmt::fprintf(f, "(%s ...) => (%s ...)\n", g, wasm_op)
                continue
            }
            _ => {
                panic("Haven't figured out SSA rule for " + op.string())
            }
        }
    }
}

// gen_wasm_ssa creates the file/function that converts SSA nodes for WASM SIMD operations
// into the appropriate assembly language.
// The expected target directory is cmd/compile/internal/wasm
function gen_wasm_ssa() -> &bytes::Buffer {
    let mutable f: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    fmt::fprintln(f, "// Code generated by 'wasmgen'; DO NOT EDIT.")
    fmt::fprintln(f)
    fmt::fprintln(f, "package wasm")
    fmt::fprintln(f)
    fmt::fprintln(f, "import (")
    fmt::fprintln(f, "\t\"cmd/compile/internal/ssa\"")
    fmt::fprintln(f, "\t\"cmd/compile/internal/ssagen\"")
    fmt::fprintln(f, "\t\"cmd/internal/obj\"")
    fmt::fprintln(f, "\t\"cmd/internal/obj/wasm\"")
    fmt::fprintln(f, ")")
    fmt::fprintln(f)
    fmt::fprintln(f, "func ssaGenSIMDValue(s *ssagen.State, v *ssa.Value, extend bool) bool {")
    fmt::fprintln(f, "\tswitch v.Op {")
    const NONE = 0
    const IMM1_64 = 1
    const IMM1_U = 2
    const IMM1_S = 3
    const IMM2_32 = 4
    const IMM2_64 = 5
    // splat operations
    const I32_V = 6
    const I64_V = 7
    const F32_V = 8
    const F64_V = 9
    const V = 10
    const VV = 11
    const V32 = 12
    const VVV = 13
    const OP = 14
    const DONE = 15
    struct ClassifiedOP {
        op: &WasmOp,
        class: integer,
    }
    let mutable ssagen_wasm_ops: [ClassifiedOP] = nil
    let classify = function(mutable op: &WasmOp) -> integer {
        if op.imm_range() > 0 {
            when op.arg_count() is {
                1 => {
                    if op.t().elem_size < 64 {
                        when op.t().elem[0] is {
                            'u' => {
                                return IMM1_U
                            }
                            'i' => {
                                return IMM1_S
                            }
                        }
                    }
                    return IMM1_64
                }
                2 => {
                    if op.t().elem_size < 64 and not op.t().float {
                        return IMM2_32
                    }
                    return IMM2_64
                }
            }
        } else {
            when op.arg_count() is {
                1 => {
                    if op.flag(IS_SPLAT) {
                        when op.arg_type() is {
                            "int8" | "int16" | "int32" => {
                                return I32_V
                            }
                            "int64" => {
                                return I64_V
                            }
                            "float32" => {
                                return F32_V
                            }
                            "float64" => {
                                return F64_V
                            }
                            _ => {
                                panic(fmt::errorf("op %s has unexpected splat arg type", op.string()))
                            }
                        }
                    }
                    return V
                }
                2 => {
                    {
                        let c = op.arg_type()[0]
                        if c == 'i' or c == 'u' {
                            return V32
                        } else {
                            return VV
                        }
                    }
                }
                3 => {
                    return VVV
                }
                _ => {
                    return OP
                }
            }
        }
        panic(fmt::errorf("op %s has class NONE", op.string()))
    }
    let mutable done = ({string: boolean})::new()
    for op in wasm_ops {
        if op.flag(NON_SIGNED | EMULATED_RULE) {
            continue
        }
        if done[op.ssa_wasm_op()] {
            continue
        }
        done[op.ssa_wasm_op()] = true
        ssagen_wasm_ops = ssagen_wasm_ops.appending(ClassifiedOP { op: op, class: classify(op) })
    }
    slices::sort_func(ssagen_wasm_ops, function(a: ClassifiedOP, b: ClassifiedOP) -> integer {
        {
            let c = a.class - b.class
            if c != 0 {
                return c
            }
        }
        return compare_wasm_ops(a.op, b.op)
    })
    ssagen_wasm_ops = ssagen_wasm_ops.appending(ClassifiedOP { op: nil, class: DONE })
    let mutable last_class = NONE
    let mutable last_cr = 0
    for (i, op) in ssagen_wasm_ops {
        if op.class != last_class {
            last_cr = i
            when last_class is {
                NONE => {
                }
                IMM1_64 => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tp := s.Prog(v.Op.Asm())\n\t\tp.To = obj.Addr{Type: obj.TYPE_CONST, Offset: v.AuxInt}\n")
                }
                IMM1_U => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tp := s.Prog(v.Op.Asm())\n\t\tp.To = obj.Addr{Type: obj.TYPE_CONST, Offset: v.AuxInt}\n")
                    fmt::fprintf(f, "\tif extend {\n\t\ts.Prog(wasm.AI64ExtendI32U)\n\t}\n")
                }
                IMM1_S => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tp := s.Prog(v.Op.Asm())\n\t\tp.To = obj.Addr{Type: obj.TYPE_CONST, Offset: v.AuxInt}\n")
                    fmt::fprintf(f, "\tif extend {\n\t\ts.Prog(wasm.AI64ExtendI32S)\n\t}\n")
                }
                IMM2_32 => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tgetValue32(s, v.Args[1])\n\t\tp := s.Prog(v.Op.Asm())\n\t\tp.To = obj.Addr{Type: obj.TYPE_CONST, Offset: v.AuxInt}\n")
                }
                IMM2_64 => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tgetValue64(s, v.Args[1])\n\t\tp := s.Prog(v.Op.Asm())\n\t\tp.To = obj.Addr{Type: obj.TYPE_CONST, Offset: v.AuxInt}\n")
                }
                I32_V => {
                    fmt::fprintf(f, "\t\tgetValue32(s, v.Args[0])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                I64_V => {
                    fmt::fprintf(f, "\t\tgetValue64(s, v.Args[0])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                F32_V => {
                    fmt::fprintf(f, "\t\tgetValueFxx(s, v.Args[0])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                F64_V => {
                    fmt::fprintf(f, "\t\tgetValueFxx(s, v.Args[0])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                V => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                VV => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tgetValue128(s, v.Args[1])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                V32 => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tgetValue32(s, v.Args[1])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                VVV => {
                    fmt::fprintf(f, "\t\tgetValue128(s, v.Args[0])\n\t\tgetValue128(s, v.Args[1])\n\t\tgetValue128(s, v.Args[2])\n\t\ts.Prog(v.Op.Asm())\n")
                }
                OP => {
                    fmt::fprintf(f, "\t\ts.Prog(v.Op.Asm())\n")
                }
            }
            if op.class == DONE {
                fmt::fprintln(f, "\n\tdefault:\n\t\treturn false\n\t}\n\treturn true\n}")
                return f
            }
            fmt::fprint(f, "case ")
            last_cr = i - 1
            last_class = op.class
        }
        let mutable sep = ","
        if op.class != ssagen_wasm_ops[i + 1].class {
            sep = ":"
        }
        fmt::fprintf(f, "ssa.OpWasm%s%s", op.op.ssa_wasm_op(), sep)
        if i >= last_cr + 3 {
            fmt::fprintln(f)
            last_cr = i
        }
    }
    return f
}

// gen_generics creates SSA generic ops that are implied by WASM SIMD instructions
// that were not previously implied by AMD64 SIMD instructions.
// The expected target directory is cmd/compile/internal/ssa/_gen
function gen_generics() -> &bytes::Buffer {
    let mutable new_ops: [sgutil::GenericOpsData] = nil
    for op in wasm_ops {
        if op.ssa_gen_op() == "" {
            continue
        }
        if not op.defines_generic() {
            continue
        }
        let new_op = sgutil::GenericOpsData {
            op_name: op.ssa_gen_op(),
            op_in_len: op.arg_count(),
            comm: op.flag(IS_COMMUTATIVE),
            has_aux: op.imm_range() > 0,
        }
        new_ops = new_ops.appending(new_op)
    }
    let buf = sgutil::merge_simd_generic_ops(new_ops, *gen_gen_ops_file, "wasm")
    return buf
}

// gen_intrinsics creates the function that registers all of the WASM SIMD intrinsics.
// The expected target directory is cmd/compile/internal/ssagen
function gen_intrinsics() -> &bytes::Buffer {
    let mutable f: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    fmt::fprint(f, "// Code generated by 'wasmgen'; DO NOT EDIT.\n\npackage ssagen\n\nimport (\n\t\"cmd/compile/internal/ir\"\n\t\"cmd/compile/internal/ssa\"\n\t\"cmd/compile/internal/types\"\n\t\"cmd/internal/sys\"\n)\n\nfunc initWasmSIMD() {\n\tmakeSimdOp1 := func(op ssa.Op) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\treturn s.newValue1(op, types.TypeVec128, args[0])\n\t\t}\n\t}\n\tmakeSimdOp2 := func(op ssa.Op) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\treturn s.newValue2(op, types.TypeVec128, args[0], args[1])\n\t\t}\n\t}\n\tmakeSimdOp3 := func(op ssa.Op) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\treturn s.newValue3(op, types.TypeVec128, args[0], args[1], args[2])\n\t\t}\n\t}\n\n\t// \"As\" is a type pun, just return the bits\n\tmakeAsOp := func() func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\treturn args[0]\n\t\t}\n\t}\n\n\t// converting to a mask is an not-equals comparison with zero, zero obtained by x XOR x.\n\tmakeToMask := func(op, xor ssa.Op) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\treturn s.newValue2(op, types.TypeVec128, args[0], s.newValue2(xor, n.Type(), args[0], args[0]))\n\t\t}\n\t}\n\n\tmakeSimdOp1Imm8 := func(op ssa.Op, immLimit uint64) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\tt := n.Type()\n\t\t\tif args[1].Op == ssa.OpConst8 && uint64(args[1].AuxInt) < immLimit {\n\t\t\t\treturn s.newValue1I(op, t, args[1].AuxInt, args[0])\n\t\t\t}\n\t\t\treturn immJumpTableN(s, args[1], n, immLimit, func(sNew *state, idx int) {\n\t\t\t\t// Encode as int8 due to requirement of AuxInt, check its comment for details.\n\t\t\t\ts.vars[n] = sNew.newValue1I(op, t, int64(int8(idx)), args[0])\n\t\t\t})\n\t\t}\n\t}\n\n\tmakeSimdOp2Imm8 := func(op ssa.Op, immLimit uint64) func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\treturn func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value {\n\t\t\tt := types.TypeVec128\n\t\t\tif args[1].Op == ssa.OpConst8 && uint64(args[1].AuxInt) < immLimit {\n\t\t\t\treturn s.newValue2I(op, t, args[1].AuxInt, args[0], args[2])\n\t\t\t}\n\t\t\treturn immJumpTableN(s, args[1], n, immLimit, func(sNew *state, idx int) {\n\t\t\t\t// Encode as int8 due to requirement of AuxInt, check its comment for details.\n\t\t\t\ts.vars[n] = sNew.newValue2I(op, t, int64(int8(idx)), args[0], args[2])\n\t\t\t})\n\t\t}\n\t}\n\n\taddWasmSIMD := func(pkg, fn string, builder func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value) {\n\t\tintrinsics.add(sys.ArchWasm, pkg, fn, builder)\n\t}\n\n")
    for op in wasm_ops {
        let type_name = op.rcvr_type()
        let func_name = op.method()
        let fullname = type_name + "." + func_name
        let g = op.ssa_gen_op()
        if g == "" or op.flag(IS_SPLAT) {
            continue
        }
        let gen_op = "ssa.Op" + g
        if op.imm_range() > 0 {
            when op.arg_count() is {
                1 => {
                    fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeSimdOp1Imm8(%s, %d))\n", PKG, fullname, gen_op, op.imm_range())
                }
                2 => {
                    fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeSimdOp2Imm8(%s, %d))\n", PKG, fullname, gen_op, op.imm_range())
                }
                _ => {
                    panic("unexpected wasm simd intrinsic " + op.string())
                }
            }
        } else {
            when op.arg_count() is {
                1 => {
                    fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeSimdOp1(%s))\n", PKG, fullname, gen_op)
                }
                2 => {
                    fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeSimdOp2(%s))\n", PKG, fullname, gen_op)
                }
                3 => {
                    fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\",makeSimdOp3(%s))\n", PKG, fullname, gen_op)
                }
                _ => {
                    panic("unexpected wasm simd intrinsic " + op.string())
                }
            }
        }
    }
    for t in signed {
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeToMask(%s, %s))\n", PKG, t.name + ".ToMask", "ssa.Op" + t.methods["ne"].ssa_gen_op(), "ssa.Op" + t.methods["xor"].ssa_gen_op())
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", makeAsOp())\n", PKG, t.mask_for().name + ".To" + t.name)
    }
    for t in all_types {
        let mutable u = t
        if t.unsigned {
            u = t.int_shaped
        }
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", simdLoad())\n", PKG, "Load" + t.name + "Array")
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", simdBroadcast(ssa.OpBroadcast%s))\n", PKG, "Broadcast" + t.name, u.name)
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\", simdStore())\n", PKG, t.name + ".StoreArray")
    }
    for_all_as_conversions(function(from: &SimdType, to: &SimdType) {
        let fullname = from.name + ".As" + to.name
        fmt::fprintf(f, "\taddWasmSIMD(\"%s\", \"%s\",makeAsOp())\n", PKG, fullname)
    })
    let wasm_type_dot_method_intrinsic = template_of("wasm bit pun intrinsic", "addWasmSIMD(\"" + PKG + "\", \"{{.TypeDotMethod}}\", makeAsOp())\n\t")
    from_unsigned_to_floats(function(from: &SimdType, to: &SimdType) {
        sgutil::conversion(from, to).execute_intrinsic_template_of_type_dot_method(f, wasm_type_dot_method_intrinsic)
    })
    from_unsigned_to_ints(function(from: &SimdType, to: &SimdType) {
        sgutil::conversion(from, to).execute_intrinsic_template_of_type_dot_method(f, wasm_type_dot_method_intrinsic)
    })
    for_all_reshape(function(from: &SimdType, to: &SimdType) {
        sgutil::conversion(from, to).execute_intrinsic_template_of_type_dot_method(f, wasm_type_dot_method_intrinsic)
    })
    fmt::fprintln(f, "}")
    return f
}
