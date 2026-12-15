// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/simd/archsimd/_gen/simdgen/godefs.x
module main

import fmt
import log
import math.rand.v2 as rand
import regexp
import slices
import strconv
import strings
import unicode
import simd.archsimd._gen.unify

export struct Operation {
    export raw_operation: RawOperation,
    export go: string,
    export documentation: string,
    export in: [Operand],
}

// RawOperation is the unifier representation of an `Operation`. It is
// translated into a more parsed form after unifier decoding.
struct RawOperation {
    export go: string,
    export go_arch: string,
    export asm: string,
    export arrangement: &string,
    export operand_order: &string,
    export special_lower: &string,
    export hi_half_asm: &string,
    export in: [Operand],
    export in_variant: [Operand],
    export out: [Operand],
    export mem_features: &string,
    export mem_features_data: &string,
    export commutative: boolean,
    export cpu_feature: string,
    export zeroing: &boolean,
    export documentation: &string,
    export add_doc: &string,
    export const_imm: &string,
    export name_and_size_check: &boolean,
    export no_types: &string,
    export no_generic_ops: &string,
    export ssa_variant: &string,
    export hide_mask_methods: &boolean,
}

export function (o: &Operation).is_masked() -> boolean {
    if o.raw_operation.in_variant.length() == 0 {
        return false
    }
    if o.raw_operation.in_variant.length() == 1 and o.raw_operation.in_variant[0].class == "mask" {
        return true
    }
    panic(fmt::errorf("unknown inVariant"))
}

export function (mutable o: &Operation).skip_masked_method() -> boolean {
    if o.raw_operation.hide_mask_methods == nil {
        return false
    }
    if *o.raw_operation.hide_mask_methods and o.is_masked() {
        return true
    }
    return false
}

// Operation.hi_half_kind returns "narrow" or "long" based on whether the operation narrows or widens its elements.
// Returns "" if HiHalfAsm is nil or classification is ambiguous.
function (o: &Operation).hi_half_kind() -> string {
    if o.raw_operation.hi_half_asm == nil {
        return ""
    }
    let mutable in_elem_bits: &integer = nil
    let mutable out_elem_bits: &integer = nil
    for i in 0..<o.in.length() {
        if o.in[i].class == "vreg" and o.in[i].elem_bits != nil {
            in_elem_bits = o.in[i].elem_bits
            break
        }
    }
    for i in 0..<o.raw_operation.out.length() {
        if o.raw_operation.out[i].class == "vreg" and o.raw_operation.out[i].elem_bits != nil {
            out_elem_bits = o.raw_operation.out[i].elem_bits
            break
        }
    }
    if in_elem_bits == nil or out_elem_bits == nil {
        return ""
    }
    if *out_elem_bits < *in_elem_bits {
        return "narrow"
    }
    if *out_elem_bits > *in_elem_bits {
        return "long"
    }
    return ""
}

let mutable re_for_name = regexp::must_compile("\\bNAME\\b")

export function (mutable o: &Operation).decode_unified(mutable v: &unify::Value) -> Error {
    {
        let err = v.decode(&o.raw_operation)
        if err != nil {
            return err
        }
    }
    let is_masked = o.is_masked()
    o.go = o.raw_operation.go
    if is_masked {
        o.go += "Masked"
    }
    if o.raw_operation.documentation != nil {
        o.documentation = *o.raw_operation.documentation
    } else {
        o.documentation = "// UNDOCUMENTED"
    }
    o.documentation = re_for_name.replace_all_string(o.documentation, o.go)
    if is_masked {
        o.documentation += "\n//\n// This operation is applied selectively under a write mask."
        if unicode::is_upper((o.go as [character])[0]) {
            let mutable true_val = "true"
            o.raw_operation.no_generic_ops = &true_val
            o.raw_operation.no_types = &true_val
        }
    }
    if o.raw_operation.add_doc != nil {
        o.documentation += "\n" + re_for_name.replace_all_string(*o.raw_operation.add_doc, o.go)
    }
    o.in = o.raw_operation.in.extend(o.raw_operation.in_variant)
    if o.raw_operation.hi_half_asm != nil and o.hi_half_kind() == "long" {
        let mutable vreg_ins = 0
        for in in o.in {
            if in.class == "vreg" {
                vreg_ins += 1
            }
        }
        when vreg_ins is {
            2 => {
                o.documentation += "\n// For the high-indexed elements, use HiToLo:\n//\n//\tx.HiToLo()." + o.go + "(y.HiToLo())"
            }
            1 => {
                o.documentation += "\n// For the high-indexed elements, use HiToLo:\n//\n//\tx.HiToLo()." + o.go + "(...)"
            }
        }
    }
    if o.in.length() > 0 and o.raw_operation.out.length() > 0 {
        let in_lanes = o.in[0].lanes
        let out_lanes = o.raw_operation.out[0].lanes
        if in_lanes != nil and out_lanes != nil and *in_lanes < *out_lanes {
            if (strings::contains(o.go, "Saturate") or strings::contains(o.go, "TruncTo")) and not strings::contains(o.go, "Concat") {
                o.documentation += "\n// Results are packed to low elements in the returned vector, its upper elements are zeroed."
            }
        }
    }
    return nil
}

export function (o: &Operation).vector_width() -> integer {
    let out = o.raw_operation.out[0]
    if out.class == "vreg" {
        return *out.bits
    } else if out.class == "greg" or out.class == "mask" {
        for i in 0..<o.in.length() {
            if o.in[i].class == "vreg" {
                return *o.in[i].bits
            }
        }
    }
    panic(fmt::errorf("Figure out what the vector width is for %v and implement it", *o))
}

// Right now simdgen computes the machine op name for most instructions
// as $Name$OutputSize, by this denotation, these instructions are "overloaded".
// for example:
// (Uint16x8) ConvertToInt8
// (Uint16x16) ConvertToInt8
// are both VPMOVWB128.
// To make them distinguishable we need to append the input size to them as well.
// TODO: document them well in the generated code.
let demoting_convert_ops: {string: boolean} = {
    "VPMOVQD128": true,
    "VPMOVSQD128": true,
    "VPMOVUSQD128": true,
    "VPMOVQW128": true,
    "VPMOVSQW128": true,
    "VPMOVUSQW128": true,
    "VPMOVDW128": true,
    "VPMOVSDW128": true,
    "VPMOVUSDW128": true,
    "VPMOVQB128": true,
    "VPMOVSQB128": true,
    "VPMOVUSQB128": true,
    "VPMOVDB128": true,
    "VPMOVSDB128": true,
    "VPMOVUSDB128": true,
    "VPMOVWB128": true,
    "VPMOVSWB128": true,
    "VPMOVUSWB128": true,
    "VPMOVQDMasked128": true,
    "VPMOVSQDMasked128": true,
    "VPMOVUSQDMasked128": true,
    "VPMOVQWMasked128": true,
    "VPMOVSQWMasked128": true,
    "VPMOVUSQWMasked128": true,
    "VPMOVDWMasked128": true,
    "VPMOVSDWMasked128": true,
    "VPMOVUSDWMasked128": true,
    "VPMOVQBMasked128": true,
    "VPMOVSQBMasked128": true,
    "VPMOVUSQBMasked128": true,
    "VPMOVDBMasked128": true,
    "VPMOVSDBMasked128": true,
    "VPMOVUSDBMasked128": true,
    "VPMOVWBMasked128": true,
    "VPMOVSWBMasked128": true,
    "VPMOVUSWBMasked128": true,
}

function machine_op_name(mask_type: MaskShape, mutable g_op: Operation) -> string {
    let mutable asm = g_op.raw_operation.asm
    if mask_type == ONE_MASK {
        asm += "Masked"
    }
    if g_op.raw_operation.arrangement != nil and *g_op.raw_operation.arrangement != "" {
        asm = fmt::sprintf("%s%s", asm, *g_op.raw_operation.arrangement)
    } else {
        asm = fmt::sprintf("%s%d", asm, g_op.vector_width())
    }
    if g_op.raw_operation.ssa_variant != nil {
        asm += *g_op.raw_operation.ssa_variant
    }
    if demoting_convert_ops[asm] {
        asm = fmt::sprintf("%s_%d", asm, *g_op.in[0].bits)
    }
    return asm
}

function compare_string_pointers(x: &string, y: &string) -> integer {
    if x != nil and y != nil {
        return compare_natural(*x, *y)
    }
    if x == nil and y == nil {
        return 0
    }
    if x == nil {
        return -1
    }
    return 1
}

function compare_int_pointers(x: &integer, y: &integer) -> integer {
    if x != nil and y != nil {
        return *x - *y
    }
    if x == nil and y == nil {
        return 0
    }
    if x == nil {
        return -1
    }
    return 1
}

function compare_operations(x: Operation, y: Operation) -> integer {
    {
        let c = compare_natural(x.go, y.go)
        if c != 0 {
            return c
        }
    }
    let mutable x_in = x.in
    let mutable y_in = y.in
    if x_in.length() > y_in.length() and x_in[x_in.length() - 1].class == "mask" {
        x_in = x_in[..<x_in.length() - 1]
    } else if x_in.length() < y_in.length() and y_in[y_in.length() - 1].class == "mask" {
        y_in = y_in[..<y_in.length() - 1]
    }
    if x_in.length() < y_in.length() {
        return -1
    }
    if x_in.length() > y_in.length() {
        return 1
    }
    if x.raw_operation.out.length() < y.raw_operation.out.length() {
        return -1
    }
    if x.raw_operation.out.length() > y.raw_operation.out.length() {
        return 1
    }
    for i in 0..<x_in.length() {
        let ox = &x_in[i]
        let oy = &y_in[i]
        {
            let c = compare_operands(ox, oy)
            if c != 0 {
                return c
            }
        }
    }
    return 0
}

function compare_operands(x: &Operand, y: &Operand) -> integer {
    {
        let c = compare_natural(x.class, y.class)
        if c != 0 {
            return c
        }
    }
    if x.class == "immediate" {
        return compare_string_pointers(x.imm_offset, y.imm_offset)
    } else {
        {
            let c = compare_string_pointers(x.base, y.base)
            if c != 0 {
                return c
            }
        }
        {
            let c = compare_int_pointers(x.elem_bits, y.elem_bits)
            if c != 0 {
                return c
            }
        }
        {
            let c = compare_int_pointers(x.bits, y.bits)
            if c != 0 {
                return c
            }
        }
        {
            let c = compare_int_pointers(x.list_number, y.list_number)
            if c != 0 {
                return c
            }
        }
        return 0
    }
}

export struct Operand {
    export class: string,
    export go: &string,
    export asm_pos: integer,
    export base: &string,
    export elem_bits: &integer,
    export bits: &integer,
    export const: &string,
    export imm_offset: &string,
    export imm_max: &integer,
    export name: &string,
    export lanes: &integer,
    export treat_like_a_scalar_of_size: &integer,
    export overwrite_class: &string,
    export overwrite_base: &string,
    export overwrite_element_bits: &integer,
    export overwrite_bits: &integer,
    export fixed_reg: &string,
    export list_number: &integer,
}

// is_digit returns true if the byte is an ASCII digit.
function is_digit(b: byte) -> boolean {
    return b >= '0' and b <= '9'
}

// compare_natural performs a "natural sort" comparison of two strings.
// It compares non-digit sections lexicographically and digit sections
// numerically.  In the case of string-unequal "equal" strings like
// "a01b" and "a1b", strings.Compare breaks the tie.
// It returns:
// -1 if s1 < s2
// 0 if s1 == s2
// +1 if s1 > s2
function compare_natural(s1: string, s2: string) -> integer {
    let mutable i = 0
    let mutable j = 0
    let len1 = s1.length()
    let len2 = s2.length()
    while i < len1 and j < len2 {
        if is_digit(s1[i]) and is_digit(s2[j]) {
            let num_start1 = i
            while i < len1 and is_digit(s1[i]) {
                i += 1
            }
            let (num1, _) = strconv::atoi(s1[num_start1..<i])
            let num_start2 = j
            while j < len2 and is_digit(s2[j]) {
                j += 1
            }
            let (num2, _) = strconv::atoi(s2[num_start2..<j])
            if num1 < num2 {
                return -1
            }
            if num1 > num2 {
                return 1
            }
            {
                let ln1 = i - num_start1
                let ln2 = j - num_start2
                if ln1 != ln2 {
                    return ln1 - ln2
                }
            }
        } else {
            if s1[i] < s2[j] {
                return -1
            }
            if s1[i] > s2[j] {
                return 1
            }
            i += 1
            j += 1
        }
    }
    return strings::compare(s1, s2)
}

// generated_header returns the architecture-specific header for generated files.
function generated_header() -> string {
    return current_arch().generated_header
}

function write_go_defs(path: string, cl: unify::Closure) -> Error {
    let mutable ops: [Operation] = nil
    for def in cl.all() {
        let mutable op = Operation {}
        if not def.exact() {
            continue
        }
        {
            let err = def.decode(&op)
            if err != nil {
                log::println(err.error())
                log::println(def)
                continue
            }
        }
        op.sort_operand()
        op.adjust_asm()
        ops = ops.appending(op)
    }
    rand::shuffle(ops.length(), function(i: integer, j: integer) {
        (ops[i], ops[j]) = (ops[j], ops[i])
    })
    slices::sort_func(ops, compare_operations)
    let mutable deduped = dedup(ops)
    slices::sort_func(deduped, compare_operations)
    if *verbose {
        log::printf("dedup len: %d, ops len: %d\n", deduped.length(), ops.length())
    }
    let mutable err: Error = nil
    {
        err = overwrite(deduped)
        if err != nil {
            return err
        }
    }
    if *verbose {
        log::printf("dedup len: %d\n", deduped.length())
    }
    if not (*flag_no_dedup) {
        {
            (deduped, err) = dedup_godef(deduped)
            if err != nil {
                return err
            }
        }
    }
    if *verbose {
        log::printf("dedup len: %d\n", deduped.length())
    }
    if not (*flag_no_const_imm_porting) {
        {
            err = copy_const_imm(deduped)
            if err != nil {
                return err
            }
        }
    }
    if *verbose {
        log::printf("dedup len: %d\n", deduped.length())
    }
    report_xed_inconsistency(deduped)
    slices::sort_func(deduped, compare_operations)
    let type_map = parse_simd_types(deduped)
    let arch_info = current_arch()
    let arch_lower = arch_info.arch
    let arch_upper = arch_info.arch_upper
    format_write_and_close(write_simd_types(type_map), path, "src/" + SIMD_PACKAGE + "/types_" + arch_lower + ".go")
    if arch_lower == "amd64" {
        format_write_and_close(write_simd_features(deduped), path, "src/" + SIMD_PACKAGE + "/cpu.go")
    }
    let (f, f_i) = write_simd_stubs(deduped, type_map, arch_lower == "amd64")
    format_write_and_close(f, path, "src/" + SIMD_PACKAGE + "/ops_" + arch_lower + ".go")
    format_write_and_close(f_i, path, "src/" + SIMD_PACKAGE + "/ops_internal_" + arch_lower + ".go")
    format_write_and_close(write_simd_intrinsics(deduped, type_map), path, "src/cmd/compile/internal/ssagen/simd" + arch_upper + "intrinsics.go")
    const SIMD_GENERIC_OPS_FILE = "src/cmd/compile/internal/ssa/_gen/simdgenericOps.go"
    format_write_and_close(write_simd_generic_ops(deduped, path + "/" + SIMD_GENERIC_OPS_FILE), path, SIMD_GENERIC_OPS_FILE)
    format_write_and_close(write_simd_machine_ops(deduped), path, "src/cmd/compile/internal/ssa/_gen/simd" + arch_upper + "ops.go")
    format_write_and_close(write_simdssa(deduped), path, "src/cmd/compile/internal/" + arch_lower + "/simdssa.go")
    write_and_close(write_simd_rules(deduped).bytes(), path, "src/cmd/compile/internal/ssa/_gen/simd" + arch_upper + ".rules")
    return nil
}
