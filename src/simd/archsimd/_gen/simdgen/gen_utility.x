// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/simd/archsimd/_gen/simdgen/gen_utility.x
module main

import bufio
import bytes
import fmt
import go.format
import log
import os
import path.filepath
import reflect
import slices
import sort
import strings
import text.template
import unicode

function template_of(temp: string, name: string) -> &template::Template {
    let (t, err) = template::new(name).parse(temp)
    if err != nil {
        panic(fmt::errorf("failed to parse template %s: %w", name, err))
    }
    return t
}

function create_path(goroot: string, file: string) -> (&os::File, Error) {
    let fp = filepath::join(goroot, file)
    let dir = filepath::dir(fp)
    let mutable err = os::mkdir_all(dir, 0o755)
    if err != nil {
        return (nil, fmt::errorf("failed to create directory %s: %w", dir, err))
    }
    let (f, _re_0_1) = os::create(fp)
    err = _re_0_1
    if err != nil {
        return (nil, fmt::errorf("failed to create file %s: %w", fp, err))
    }
    return (f, nil)
}

function format_write_and_close(mutable out: &bytes::Buffer, goroot: string, file: string) {
    let (b, err) = format::source(out.bytes())
    if err != nil {
        fmt::fprintf(os::stderr, "%v\n", err)
        fmt::fprintf(os::stderr, "%s\n", number_lines(out.bytes()))
        fmt::fprintf(os::stderr, "%v\n", err)
        panic(err)
    } else {
        write_and_close(b, goroot, file)
    }
}

function write_and_close(b: [byte], goroot: string, file: string) {
    let (mutable ofile, err) = create_path(goroot, file)
    if err != nil {
        panic(err)
    }
    ofile.write(b)
    ofile.close()
}

// number_lines takes a slice of bytes, and returns a string where each line
// is numbered, starting from 1.
function number_lines(data: [byte]) -> string {
    let mutable buf = bytes::Buffer {}
    let r = bytes::new_reader(data)
    let mutable s = bufio::new_scanner(r)
    {
        let mutable i = 1
        while s.scan() {
            fmt::fprintf(&buf, "%d: %s\n", i, s.text())
            i += 1
        }
    }
    return buf.string()
}

type InShape = uint8

type OutShape = uint8

type MaskShape = uint8

type ImmShape = uint8

type MemShape = uint8

export const INVALID_IN: InShape = 0

export const PURE_VREG_IN: InShape = 1

export const ONE_KMASK_IN: InShape = 2

export const ONE_IMM_IN: InShape = 3

export const ONE_KMASK_IMM_IN: InShape = 4

export const PURE_KMASK_IN: InShape = 5

export const VLIST_IN: InShape = 6

export const INVALID_OUT: OutShape = 0

export const NO_OUT: OutShape = 1

export const ONE_VREG_OUT: OutShape = 2

export const ONE_GREG_OUT: OutShape = 3

export const ONE_KMASK_OUT: OutShape = 4

export const ONE_VREG_OUT_AT_IN: OutShape = 5

export const ONE_VREG_OUT_SCALAR: OutShape = 6

export const INVALID_MASK: MaskShape = 0

export const NO_MASK: MaskShape = 1

export const ONE_MASK: MaskShape = 2

export const ALL_MASKS: MaskShape = 3

export const INVALID_IMM: ImmShape = 0

export const NO_IMM: ImmShape = 1

export const CONST_IMM: ImmShape = 2

export const VAR_IMM: ImmShape = 3

export const CONST_VAR_IMM: ImmShape = 4

export const VAR_IMM_LIM: ImmShape = 5

export const INVALID_MEM: MemShape = 0

export const NO_MEM: MemShape = 1

export const VREG_MEM_IN: MemShape = 2

// opShape returns the several integers describing the shape of the operation,
// and modified versions of the op:
// opNoImm is op with its inputs excluding the const imm.
// This function does not modify op.
function (op: &Operation).shape() -> (InShape, OutShape, MaskShape, ImmShape, Operation, string) {
    let mutable shape_in: InShape = 0
    let mutable shape_out: OutShape = 0
    let mutable mask_type: MaskShape = 0
    let mutable imm_type: ImmShape = 0
    let mutable op_no_imm = Operation {}
    let mutable imm_op_idx: string = ""
    if op.raw_operation.out.length() > 1 {
        panic(fmt::errorf("simdgen only supports 1 output: %s", op))
    }
    let mutable output_reg: integer = 0
    if op.raw_operation.out.length() == 1 {
        output_reg = op.raw_operation.out[0].asm_pos
        if op.raw_operation.out[0].class == "vreg" {
            shape_out = ONE_VREG_OUT
            if op.raw_operation.out[0].treat_like_a_scalar_of_size != nil {
                shape_out = ONE_VREG_OUT_SCALAR
            }
        } else if op.raw_operation.out[0].class == "greg" {
            shape_out = ONE_GREG_OUT
            if op.raw_operation.out[0].treat_like_a_scalar_of_size != nil {
                shape_out = ONE_VREG_OUT_SCALAR
            }
        } else if op.raw_operation.out[0].class == "mask" {
            shape_out = ONE_KMASK_OUT
        } else {
            panic(fmt::errorf("simdgen only supports output of class vreg or mask: %s", op))
        }
    } else {
        shape_out = NO_OUT
        panic(fmt::errorf("simdgen only supports 1 output: %s", op))
    }
    let mutable has_imm = false
    let mutable imm_asm_pos = -1
    let mutable mask_count = 0
    let mutable has_vreg = false
    let mutable has_list_in = false
    for in in op.in {
        if in.list_number != nil {
            has_list_in = true
        }
        if in.asm_pos == output_reg {
            if shape_out != ONE_VREG_OUT_AT_IN and in.asm_pos == 0 and in.class == "vreg" {
                shape_out = ONE_VREG_OUT_AT_IN
            } else if in.class != "immediate" {
                panic(fmt::errorf("simdgen only supports output and input sharing the same position case of \"the first input is vreg and the only output\": %s", op))
            }
        }
        if in.class == "immediate" {
            if *in.bits != 8 {
                panic(fmt::errorf("simdgen only supports immediates of 8 bits: %s", op))
            }
            has_imm = true
            imm_asm_pos = in.asm_pos
            if imm_asm_pos == output_reg {
                imm_op_idx += "Out"
            }
        } else if in.class == "mask" {
            mask_count += 1
        } else {
            if imm_asm_pos == in.asm_pos {
                imm_op_idx += fmt::sprintf("In%d", in.asm_pos)
            }
            has_vreg = true
        }
    }
    op_no_imm = *op
    let remove_imm = function(mutable o: &Operation) {
        o.in = o.in[1..]
        if o.in[0].class == "immediate" {
            o.in = o.in[1..]
        }
    }
    if has_imm {
        remove_imm(&op_no_imm)
        if op.in[0].const != nil {
            if op.in[0].imm_offset != nil {
                imm_type = CONST_VAR_IMM
            } else {
                imm_type = CONST_IMM
            }
        } else if op.in[0].imm_offset != nil {
            if op.in[0].imm_max != nil {
                imm_type = VAR_IMM_LIM
            } else {
                imm_type = VAR_IMM
            }
        } else {
            panic(fmt::errorf("simdgen requires imm to have at least one of ImmOffset or Const set: %s", op))
        }
    } else {
        imm_type = NO_IMM
    }
    if mask_count == 0 {
        mask_type = NO_MASK
    } else {
        mask_type = ONE_MASK
    }
    let check_pure_mask = function() -> boolean {
        if has_imm {
            panic(fmt::errorf("simdgen does not support immediates in pure mask operations: %s", op))
        }
        if has_vreg {
            panic(fmt::errorf("simdgen does not support more than 1 mask in non-pure mask operations: %s", op))
        }
        return false
    }
    if not has_imm and mask_count == 0 {
        shape_in = PURE_VREG_IN
        if has_list_in {
            shape_in = VLIST_IN
        }
    } else if not has_imm and mask_count > 0 {
        if mask_count == 1 {
            shape_in = ONE_KMASK_IN
        } else {
            if check_pure_mask() {
                return (shape_in, shape_out, mask_type, imm_type, op_no_imm, imm_op_idx)
            }
            shape_in = PURE_KMASK_IN
            mask_type = ALL_MASKS
        }
    } else if has_imm and mask_count == 0 {
        shape_in = ONE_IMM_IN
    } else {
        if mask_count == 1 {
            shape_in = ONE_KMASK_IMM_IN
        } else {
            check_pure_mask()
            return (shape_in, shape_out, mask_type, imm_type, op_no_imm, imm_op_idx)
        }
    }
    return (shape_in, shape_out, mask_type, imm_type, op_no_imm, imm_op_idx)
}

// Operation.reg_shape returns a string representation of the register shape.
function (mutable op: &Operation).reg_shape(mem: MemShape) -> (string, Error) {
    let (_, _, _, _, g_op, _) = op.shape()
    let mutable reg_info: string = ""
    let mutable fixed_name: string = ""
    let mutable v_reg_in_cnt: integer = 0
    let mutable g_reg_in_cnt: integer = 0
    let mutable k_mask_in_cnt: integer = 0
    let mutable v_reg_out_cnt: integer = 0
    let mutable g_reg_out_cnt: integer = 0
    let mutable k_mask_out_cnt: integer = 0
    let mutable mem_in_cnt: integer = 0
    let mutable mem_out_cnt: integer = 0
    for (i, in) in g_op.in {
        when in.class is {
            "vreg" => {
                v_reg_in_cnt += 1
            }
            "greg" => {
                g_reg_in_cnt += 1
            }
            "mask" => {
                k_mask_in_cnt += 1
            }
            "memory" => {
                if mem != VREG_MEM_IN {
                    panic("simdgen only knows VregMemIn in regShape")
                }
                mem_in_cnt += 1
                v_reg_in_cnt += 1
            }
        }
        if in.fixed_reg != nil {
            fixed_name = fmt::sprintf("%sAtIn%d", *in.fixed_reg, i)
        }
    }
    for (i, out) in g_op.raw_operation.out {
        if out.class == "vreg" or out.overwrite_class != nil {
            v_reg_out_cnt += 1
        } else if out.class == "greg" {
            g_reg_out_cnt += 1
        } else if out.class == "mask" {
            k_mask_out_cnt += 1
        } else if out.class == "memory" {
            if mem != VREG_MEM_IN {
                panic("simdgen only knows VregMemIn in regShape")
            }
            v_reg_out_cnt += 1
            mem_out_cnt += 1
        }
        if out.fixed_reg != nil {
            fixed_name = fmt::sprintf("%sAtIn%d", *out.fixed_reg, i)
        }
    }
    let mutable in_regs: string = ""
    let mutable in_masks: string = ""
    let mutable out_regs: string = ""
    let mutable out_masks: string = ""
    let rm_abbrev = function(s: string, i: integer) -> string {
        if i == 0 {
            return ""
        }
        if i == 1 {
            return s
        }
        return fmt::sprintf("%s%d", s, i)
    }
    in_regs = rm_abbrev("v", v_reg_in_cnt)
    in_regs += rm_abbrev("gp", g_reg_in_cnt)
    in_masks = rm_abbrev("k", k_mask_in_cnt)
    out_regs = rm_abbrev("v", v_reg_out_cnt)
    out_regs += rm_abbrev("gp", g_reg_out_cnt)
    out_masks = rm_abbrev("k", k_mask_out_cnt)
    if k_mask_in_cnt == 0 and k_mask_out_cnt == 0 and g_reg_in_cnt == 0 and g_reg_out_cnt == 0 {
        reg_info = fmt::sprintf("v%d%d", v_reg_in_cnt, v_reg_out_cnt)
    } else if k_mask_in_cnt == 0 and k_mask_out_cnt == 0 {
        reg_info = fmt::sprintf("%s%s", in_regs, out_regs)
    } else {
        reg_info = fmt::sprintf("%s%s%s%s", in_regs, in_masks, out_regs, out_masks)
    }
    if mem_in_cnt > 0 {
        if mem_in_cnt == 1 {
            reg_info += "load"
        } else {
            panic("simdgen does not understand more than 1 mem op as of now")
        }
    }
    if mem_out_cnt > 0 {
        panic("simdgen does not understand memory as output as of now")
    }
    reg_info += fixed_name
    return (reg_info, nil)
}

// Operation.sort_operand sorts op.In by putting immediates first, then vreg, and mask the last.
// TODO: verify that this is a safe assumption of the prog structure.
// from my observation looks like in asm, imms are always the first,
// masks are always the last, with vreg in between.
function (op: &Operation).sort_operand() {
    let priority: {string: integer} = { "immediate": 0, "vreg": 1, "greg": 1, "mask": 2 }
    sort::slice_stable(op.in, function(i: integer, j: integer) -> boolean {
        let pi = priority[op.in[i].class]
        let pj = priority[op.in[j].class]
        if pi != pj {
            return pi < pj
        }
        return op.in[i].asm_pos < op.in[j].asm_pos
    })
}

// Operation.adjust_asm adjusts the asm to make it align with Go's assembler.
function (mutable op: &Operation).adjust_asm() {
    if op.raw_operation.asm == "VCVTTPD2DQ" or op.raw_operation.asm == "VCVTTPD2UDQ" or op.raw_operation.asm == "VCVTQQ2PS" or op.raw_operation.asm == "VCVTUQQ2PS" or op.raw_operation.asm == "VCVTPD2PS" {
        when *op.in[0].bits is {
            128 => {
                op.raw_operation.asm += "X"
            }
            256 => {
                op.raw_operation.asm += "Y"
            }
        }
    }
}

// Operation.go_normal_type returns the Go type name for the result of an Op that
// does not return a vector, i.e., that returns a result in a general
// register.  Currently there's only one family of Ops in Go's simd library
// that does this (GetElem), and so this is specialized to work for that,
// but the problem (mismatch between hardware register width and Go type
// width) seems likely to recur if there are any other cases.
function (op: Operation).go_normal_type() -> string {
    if op.go == "GetElem" {
        let mutable at = 0
        if op.in[at].class == "immediate" {
            at += 1
        }
        return fmt::sprintf("%s%d", *op.raw_operation.out[0].base, *op.in[at].elem_bits)
    }
    panic(fmt::errorf("Implement goNormalType for %v", op))
}

// Operation.ssa_type returns the string for the type reference in SSA generation,
// for example in the intrinsics generating template.
export function (op: Operation).ssa_type() -> string {
    if op.raw_operation.out[0].class == "greg" {
        return fmt::sprintf("types.Types[types.T%s]", strings::to_upper(op.go_normal_type()))
    }
    return fmt::sprintf("types.TypeVec%d", *op.raw_operation.out[0].bits)
}

// Operation.go_type returns the Go type returned by this operation (relative to the simd package),
// for example "int32" or "Int8x16".  This is used in a template.
export function (op: Operation).go_type() -> string {
    if op.raw_operation.out[0].class == "greg" {
        return op.go_normal_type()
    }
    return *op.raw_operation.out[0].go
}

// Operation.imm_name returns the name to use for an operation's immediate operand.
// This can be overridden in the yaml with "name" on an operand,
// otherwise, for now, "constant"
export function (op: Operation).imm_name() -> string {
    return op.op0_name("constant")
}

export function (op: Operation).imm_type() -> string {
    if strings::contains(op.go, "Shift") or strings::contains(op.go, "Rotate") {
        return "uint64"
    }
    return "uint8"
}

export function (o: Operand).op_name(s: string) -> string {
    {
        let n = o.name
        if n != nil {
            return *n
        }
    }
    if o.class == "mask" {
        return "mask"
    }
    return s
}

export function (o: Operand).op_name_and_type(s: string) -> string {
    return o.op_name(s) + " " + *o.go
}

// Operation.go_exported returns [Go] with first character capitalized.
export function (op: Operation).go_exported() -> string {
    return capitalize_first(op.go)
}

// Operation.documentation_exported returns [Documentation] with method name capitalized.
export function (op: Operation).documentation_exported() -> string {
    return strings::replace_all(op.documentation, op.go, op.go_exported())
}

// Operation.op0_name returns the name to use for the 0 operand,
// if any is present, otherwise the parameter is used.
export function (op: Operation).op0_name(s: string) -> string {
    return op.in[0].op_name(s)
}

// Operation.op1_name returns the name to use for the 1 operand,
// if any is present, otherwise the parameter is used.
export function (op: Operation).op1_name(s: string) -> string {
    return op.in[1].op_name(s)
}

// Operation.op2_name returns the name to use for the 2 operand,
// if any is present, otherwise the parameter is used.
export function (op: Operation).op2_name(s: string) -> string {
    return op.in[2].op_name(s)
}

// Operation.op3_name returns the name to use for the 3 operand,
// if any is present, otherwise the parameter is used.
export function (op: Operation).op3_name(s: string) -> string {
    return op.in[3].op_name(s)
}

// Operation.op0_name_and_type returns the name and type to use for
// the 0 operand, if a name is provided, otherwise
// the parameter value is used as the default.
export function (op: Operation).op0_name_and_type(s: string) -> string {
    return op.in[0].op_name_and_type(s)
}

// Operation.op1_name_and_type returns the name and type to use for
// the 1 operand, if a name is provided, otherwise
// the parameter value is used as the default.
export function (op: Operation).op1_name_and_type(s: string) -> string {
    return op.in[1].op_name_and_type(s)
}

// Operation.op2_name_and_type returns the name and type to use for
// the 2 operand, if a name is provided, otherwise
// the parameter value is used as the default.
export function (op: Operation).op2_name_and_type(s: string) -> string {
    return op.in[2].op_name_and_type(s)
}

// Operation.op3_name_and_type returns the name and type to use for
// the 3 operand, if a name is provided, otherwise
// the parameter value is used as the default.
export function (op: Operation).op3_name_and_type(s: string) -> string {
    return op.in[3].op_name_and_type(s)
}

// Operation.op4_name_and_type returns the name and type to use for
// the 4 operand, if a name is provided, otherwise
// the parameter value is used as the default.
export function (op: Operation).op4_name_and_type(s: string) -> string {
    return op.in[4].op_name_and_type(s)
}

let imm_classes: [string] = ["BAD0Imm", "BAD1Imm", "op1Imm", "op2Imm", "op3Imm", "op4Imm"]

let classes: [string] = ["BAD0", "op1", "op2", "op3", "op4"]

// classify_op returns a classification string, modified operation, and perhaps error based
// on the stub and intrinsic shape for the operation.
// The classification string is in the regular expression set "op[1234](Imm(8)?)?(_<order>)?"
// where the "<order>" suffix is optionally attached to the Operation in its input yaml.
// The classification string is used to select a template or a clause of a template
// for intrinsics declaration and the ssagen intrinisics glue code in the compiler.
function classify_op(mutable op: Operation) -> (string, Operation, Error) {
    let (_, _, _, imm_type, g_op, _) = op.shape()
    let mutable class_val: string = ""
    if imm_type == VAR_IMM or imm_type == VAR_IMM_LIM or imm_type == CONST_VAR_IMM {
        {
            let l = op.in.length()
            when l is {
                1 => {
                    return ("", op, fmt::errorf("simdgen does not recognize this operation of only immediate input: %s", op))
                }
                2 | 3 | 4 | 5 => {
                    if imm_type == VAR_IMM_LIM {
                        if op.in.length() - g_op.in.length() == 2 {
                            class_val = imm_classes[l - 1]
                        } else {
                            class_val = imm_classes[l]
                        }
                    } else {
                        class_val = imm_classes[l] + "8"
                    }
                }
                _ => {
                    return ("", op, fmt::errorf("simdgen does not recognize this operation of input length %d: %s", op.in.length(), op))
                }
            }
        }
        {
            let order = op.raw_operation.operand_order
            if order != nil {
                class_val += "_" + *order
            }
        }
        return (class_val, op, nil)
    } else {
        {
            let l = g_op.in.length()
            when l is {
                1 | 2 | 3 | 4 => {
                    class_val = classes[l]
                }
                _ => {
                    return ("", op, fmt::errorf("simdgen does not recognize this operation of input length %d: %s", op.in.length(), op))
                }
            }
        }
        {
            let order = op.raw_operation.operand_order
            if order != nil {
                class_val += "_" + *order
            }
        }
        return (class_val, g_op, nil)
    }
}

function check_vec_as_scalar(op: Operation) -> (integer, Error) {
    let mutable idx: integer = 0
    let mutable err: Error = nil
    idx = -1
    let mutable s_size = 0
    for (i, o) in op.in {
        if o.treat_like_a_scalar_of_size != nil {
            if idx == -1 {
                idx = i
                s_size = *o.treat_like_a_scalar_of_size
                if s_size == 0 and current_arch().arch == "arm64" {
                    s_size = *o.elem_bits
                }
            } else {
                err = fmt::errorf("simdgen only supports one TreatLikeAScalarOfSize in the arg list: %s", op)
                return (idx, err)
            }
        }
    }
    if idx >= 0 {
        if s_size != 8 and s_size != 16 and s_size != 32 and s_size != 64 {
            err = fmt::errorf("simdgen does not recognize this uint size: %d, %s", s_size, op)
            return (idx, err)
        }
    }
    return (idx, err)
}

function rewrite_vec_as_scalar_reg_info(op: Operation, mutable reg_info: string) -> (string, Error) {
    let (idx, err) = check_vec_as_scalar(op)
    if err != nil {
        return ("", err)
    }
    if idx != -1 {
        if reg_info == "v21" {
            reg_info = "vfpv"
        } else if reg_info == "v2kv" {
            reg_info = "vfpkv"
        } else if reg_info == "v31" {
            reg_info = "v2fpv"
        } else if reg_info == "v3kv" {
            reg_info = "v2fpkv"
        } else if reg_info == "v21ResultInArg0ImmOutIn1" {
            reg_info = "vfpvResultInArg0ImmOutIn1"
        } else {
            return ("", fmt::errorf("simdgen does not recognize uses of treatLikeAScalarOfSize with op regShape %s in op: %s", reg_info, op))
        }
    }
    return (reg_info, nil)
}

function rewrite_last_vreg_to_mem(mutable op: Operation) -> Operation {
    let mutable new_in = ([Operand])::with_length(op.in.length())
    let mutable last_vreg_idx = -1
    for i in 0..<op.in.length() {
        new_in[i] = op.in[i]
        if op.in[i].class == "vreg" {
            last_vreg_idx = i
        }
    }
    if last_vreg_idx == -1 {
        panic("simdgen cannot find one vreg in the mem op vreg original")
    }
    new_in[last_vreg_idx].class = "memory"
    op.in = new_in
    return op
}

// dedup is deduping operations in the full structure level.
function dedup(ops: [Operation]) -> [Operation] {
    let mutable deduped: [Operation] = nil
    for op in ops {
        let mutable seen = false
        for dop in deduped {
            if reflect::deep_equal(op, dop) {
                seen = true
                break
            }
        }
        if not seen {
            deduped = deduped.appending(op)
        }
    }
    return deduped
}

export function (op: Operation).generic_name() -> string {
    if op.raw_operation.operand_order != nil {
        when *op.raw_operation.operand_order is {
            "21Type1" | "231Type1" => {
                return op.go + *op.in[1].go
            }
        }
    }
    if op.in[0].class == "immediate" {
        if op.in[1].class == "immediate" {
            return op.go + *op.in[2].go
        }
        return op.go + *op.in[1].go
    }
    return op.go + *op.in[0].go
}

// dedup_godef is deduping operations in `Op.go`+[*Op.In[0].Go] level.
// By deduping, it means picking the least advanced architecture that satisfy the requirement:
// AVX512 will be least preferred.
// If FlagNoDedup is set, it will report the duplicates to the console.
function dedup_godef(ops: [Operation]) -> ([Operation], Error) {
    let mutable seen = ({string: [Operation]})::new()
    for op in ops {
        let (_, _, _, _, g_op, _) = op.shape()
        let g_n = g_op.generic_name()
        seen[g_n] = seen[g_n].appending(op)
    }
    if *flag_report_dup {
        for (g_name, dup) in seen {
            if dup.length() > 1 {
                log::printf("Duplicate for %s:\n", g_name)
                for op in dup {
                    log::printf("%s\n", op)
                }
            }
        }
        return (ops, nil)
    }
    let is_avx512 = function(op: Operation) -> boolean {
        return strings::contains(op.raw_operation.cpu_feature, "AVX512")
    }
    let mutable deduped = ([Operation])::with_length(0)
    for dup in seen.values() {
        if dup.length() > 1 {
            slices::sort_func(dup, function(i: Operation, j: Operation) -> integer {
                if not is_avx512(i) and is_avx512(j) {
                    return -1
                }
                if is_avx512(i) and not is_avx512(j) {
                    return 1
                }
                if i.raw_operation.cpu_feature != j.raw_operation.cpu_feature {
                    return strings::compare(i.raw_operation.cpu_feature, j.raw_operation.cpu_feature)
                }
                if i.raw_operation.mem_features != nil and j.raw_operation.mem_features == nil {
                    return -1
                }
                if i.raw_operation.mem_features == nil and j.raw_operation.mem_features != nil {
                    return 1
                }
                if i.raw_operation.commutative != j.raw_operation.commutative {
                    if j.raw_operation.commutative {
                        return -1
                    }
                    return 1
                }
                return 0
            })
        }
        deduped = deduped.appending(dup[0])
    }
    slices::sort_func(deduped, compare_operations)
    return (deduped, nil)
}

// Copy op.ConstImm to op.In[0].Const
// This is a hack to reduce the size of defs we need for const imm operations.
function copy_const_imm(ops: [Operation]) -> Error {
    for op in ops {
        if op.raw_operation.const_imm == nil {
            continue
        }
        let (_, _, _, imm_type, _, _) = op.shape()
        if imm_type == CONST_IMM or imm_type == CONST_VAR_IMM {
            op.in[0].const = op.raw_operation.const_imm
            if op.in[0].name != nil and *op.in[0].name == "@" {
                op.in[0].imm_offset = nil
            }
        }
    }
    return nil
}

function capitalize_first(s: string) -> string {
    if s == "" {
        return ""
    }
    let mutable r = s as [character]
    r[0] = unicode::to_upper(r[0])
    return r as string
}

// overwrite corrects some errors due to:
// - The XED data is wrong
// - Go's SIMD API requirement, for example AVX2 compares should also produce masks.
// This rewrite has strict constraints, please see the error message.
// These constraints are also explointed in `write_simd_rules`, `write_simd_machine_ops`
// and `write_simdssa`, please be careful when updating these constraints.
function overwrite(ops: [Operation]) -> Error {
    let mutable has_class_overwrite = false
    let overwrite = function(mutable op: [Operand], idx: integer, o: Operation) -> Error {
        if op[idx].overwrite_element_bits != nil {
            if op[idx].elem_bits == nil {
                panic(fmt::errorf("ElemBits is nil at operand %d of %v", idx, o))
            }
            *op[idx].elem_bits = *op[idx].overwrite_element_bits
            *op[idx].lanes = *op[idx].bits / *op[idx].elem_bits
            *op[idx].go = fmt::sprintf("%s%dx%d", capitalize_first(*op[idx].base), *op[idx].elem_bits, *op[idx].lanes)
        }
        if current_arch().arch == "arm64" and op[idx].overwrite_class != nil and *op[idx].overwrite_class == "greg" {
            if op[idx].overwrite_base == nil {
                panic(fmt::errorf("simdgen: [OverwriteClass] must be set together with [OverwriteBase]: %s", op[idx]))
            }
            let o_base = *op[idx].overwrite_base
            let o_class = *op[idx].overwrite_class
            if o_base != "float" {
                panic(fmt::errorf("simdgen: [Class] overwrite must set [OverwriteBase] to float: %s", op[idx]))
            }
            if op[idx].class != "vreg" {
                panic(fmt::errorf("simdgen: [Class] overwrite must be overwriting [Class] from vreg: %s", op[idx]))
            }
            has_class_overwrite = true
            *op[idx].base = o_base
            op[idx].class = o_class
            *op[idx].go = fmt::sprintf("float%d", *op[idx].elem_bits)
        } else if op[idx].overwrite_class != nil {
            if op[idx].overwrite_base == nil {
                panic(fmt::errorf("simdgen: [OverwriteClass] must be set together with [OverwriteBase]: %s", op[idx]))
            }
            let o_base = *op[idx].overwrite_base
            let o_class = *op[idx].overwrite_class
            if o_class != "mask" {
                panic(fmt::errorf("simdgen: [Class] overwrite only supports overwriting to mask: %s", op[idx]))
            }
            if o_base != "int" {
                panic(fmt::errorf("simdgen: [Class] overwrite must set [OverwriteBase] to int: %s", op[idx]))
            }
            if op[idx].class != "vreg" {
                panic(fmt::errorf("simdgen: [Class] overwrite must be overwriting [Class] from vreg: %s", op[idx]))
            }
            has_class_overwrite = true
            *op[idx].base = o_base
            op[idx].class = o_class
            *op[idx].go = fmt::sprintf("Mask%dx%d", *op[idx].elem_bits, *op[idx].lanes)
        } else if op[idx].overwrite_base != nil {
            let o_base = *op[idx].overwrite_base
            *op[idx].go = strings::replace_all(*op[idx].go, capitalize_first(*op[idx].base), capitalize_first(o_base))
            if op[idx].class == "greg" {
                *op[idx].go = strings::replace_all(*op[idx].go, *op[idx].base, o_base)
            }
            *op[idx].base = o_base
        } else if op[idx].overwrite_bits != nil {
            if op[idx].class != "greg" {
                panic(fmt::errorf("simdgen: [OverwriteBits] is only supported for greg int: %s", op[idx]))
            }
            *op[idx].bits = *op[idx].overwrite_bits
            *op[idx].go = fmt::sprintf("%s%d", *op[idx].base, *op[idx].bits)
        }
        return nil
    }
    for (i, o) in ops {
        has_class_overwrite = false
        for j in 0..<ops[i].in.length() {
            {
                let err = overwrite(ops[i].in, j, o)
                if err != nil {
                    return err
                }
            }
            if has_class_overwrite {
                return fmt::errorf("simdgen does not support [OverwriteClass] in inputs: %s", ops[i])
            }
        }
        for j in 0..<ops[i].raw_operation.out.length() {
            {
                let err = overwrite(ops[i].raw_operation.out, j, o)
                if err != nil {
                    return err
                }
            }
        }
        if has_class_overwrite {
            for in in ops[i].in {
                if in.class == "mask" {
                    return fmt::errorf("simdgen only supports [OverwriteClass] for operations without mask inputs")
                }
            }
        }
    }
    return nil
}

// report_xed_inconsistency reports potential XED inconsistencies.
// We can add more fields to `Operation` to enable more checks and implement it here.
// Supported checks:
// [NameAndSizeCheck]: NAME[BWDQ] should set the elemBits accordingly.
// This check is useful to find inconsistencies, then we can add overwrite fields to
// those defs to correct them manually.
function report_xed_inconsistency(ops: [Operation]) -> Error {
    for o in ops {
        if o.raw_operation.name_and_size_check != nil {
            let suffix_size_map: {byte: integer} = { 'B': 8, 'W': 16, 'D': 32, 'Q': 64 }
            let check_operand = function(opr: Operand) -> Error {
                if opr.elem_bits == nil {
                    return fmt::errorf("simdgen expects elemBits to be set when performing NameAndSizeCheck")
                }
                {
                    let (v, ok) = suffix_size_map[o.raw_operation.asm[o.raw_operation.asm.length() - 1]]
                    if not ok {
                        return fmt::errorf("simdgen expects asm to end with [BWDQ] when performing NameAndSizeCheck")
                    } else {
                        if v != *opr.elem_bits {
                            return fmt::errorf("simdgen finds NameAndSizeCheck inconsistency in def: %s", o)
                        }
                    }
                }
                return nil
            }
            for in in o.in {
                if in.class != "vreg" and in.class != "mask" {
                    continue
                }
                if in.treat_like_a_scalar_of_size != nil {
                    continue
                }
                {
                    let err = check_operand(in)
                    if err != nil {
                        return err
                    }
                }
            }
            for out in o.raw_operation.out {
                {
                    let err = check_operand(out)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
    return nil
}

function (o: &Operation).has_masked_merging(mask_type: MaskShape, out_type: OutShape) -> boolean {
    if o.raw_operation.special_lower != nil {
        let (mutable ok, _, _) = parse_asm_rule(*o.raw_operation.special_lower)
        if not ok {
            (ok, _, _) = parse_args_match_rule(*o.raw_operation.special_lower)
            if not ok {
                return false
            }
        }
    }
    return o.raw_operation.operand_order == nil and mask_type == ONE_MASK and out_type == ONE_VREG_OUT and o.raw_operation.in_variant.length() == 1 and not strings::contains(o.raw_operation.asm, "BLEND") and not strings::contains(o.raw_operation.asm, "VMOVDQU")
}

function get_vbcst_data(s: string) -> (string, string) {
    let (feat1, feat2, found) = strings::cut(s, ";")
    if not found or not strings::has_prefix(feat1, "feat1=") or not strings::has_prefix(feat2, "feat2=") {
        panic(fmt::sprintf("unexpected format for vbcst data: %s", s))
    }
    return (strings::trim_prefix(feat1, "feat1="), strings::trim_prefix(feat2, "feat2="))
}

export function (o: Operation).string() -> string {
    return pprints(o)
}

export function (op: Operand).string() -> string {
    return pprints(op)
}

// hi_half_op_name constructs the SSA machine op name for a hi-half "2" variant.
// For example: hiHalfAsm="VSHRN2", arrangement="4S" → "VSHRN2_4S".
function hi_half_op_name(hi_half_asm: string, g_op: Operation) -> string {
    return hi_half_asm + "_" + *g_op.raw_operation.arrangement
}

// hiHalfRegShape derives the regShape for hi-half "2" variant ops from the base regShape.
// For narrow "2": the "2" variant has an extra destination input (resultInArg0),
// so vreg input count increases by 1 (e.g., "v11Imm" → "v21Imm").
// For long "2": same shape as base.
function hi_half_reg_shape2(base_reg_shape: string, kind: string) -> string {
    if kind == "narrow" {
        if base_reg_shape.length() > 2 and base_reg_shape[0] == 'v' {
            let in_cnt = (base_reg_shape[1] - '0') as integer
            let out_cnt = (base_reg_shape[2] - '0') as integer
            let rest = base_reg_shape[3..]
            return fmt::sprintf("v%d%d%s", in_cnt + 1, out_cnt, rest)
        }
        panic(fmt::sprintf("hiHalfRegShape2: unexpected regShape %q for narrow kind", base_reg_shape))
    }
    return base_reg_shape
}

// hi_half_lowering_reg_shape computes the lowering dispatch regShape for a hi-half operation.
// Base ops get a suffix like "Narrow" or "Long" appended to their standard regShape.
// "2" variant ops get a derived regShape + "2" suffix.
function hi_half_lowering_reg_shape(mutable base_reg_shape: string, kind: string, is_variant2: boolean) -> string {
    let mutable suffix = capitalize_first(kind)
    if is_variant2 {
        suffix += "2"
        base_reg_shape = hi_half_reg_shape2(base_reg_shape, kind)
    }
    return base_reg_shape + suffix
}
