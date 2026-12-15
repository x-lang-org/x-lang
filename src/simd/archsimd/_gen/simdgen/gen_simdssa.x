// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/simd/archsimd/_gen/simdgen/gen_simdssa.x
module main

import bytes
import fmt
import log
import sort
import strings
import text.template

let mutable ssa_templates = template::must(template::new("simdSSA").parse("{{define \"header\"}}{{.GeneratedHeader}}\npackage {{.Arch}}\n\nimport (\n\t\"cmd/compile/internal/ssa\"\n\t\"cmd/compile/internal/ssagen\"\n\t\"cmd/internal/obj\"\n\t\"cmd/internal/obj/{{.ObjArch}}\"\n)\n\nfunc ssaGenSIMDValue(s *ssagen.State, v *ssa.Value) bool {\n\tvar p *obj.Prog\n\tswitch v.Op {{\"{\"}}{{end}}\n{{define \"case\"}}\n\tcase {{.Cases}}:\n\t\tp = {{.Helper}}(s, v{{if .Arrangement}}, {{.Arrangement}}{{end}})\n{{end}}\n{{define \"footer\"}}\n\tdefault:\n\t\t// Unknown reg shape\n\t\treturn false\n\t}\n{{end}}\n{{define \"zeroing\"}}\n\t// Masked operation are always compiled with zeroing.\n\tswitch v.Op {\n\tcase {{.}}:\n\t\tx86.ParseSuffix(p, \"Z\")\n\t}\n{{end}}\n{{define \"ending\"}}\n\t// Ensure p is marked as used (may not be used in all generated code paths)\n\t_ = p\n\treturn true\n}\n{{end}}"))

struct TplSSAData {
    export cases: string,
    export helper: string,
    export arrangement: string,
}

struct TplSSAHeader {
    export arch: string,
    export obj_arch: string,
    export generated_header: string,
}

// get_arrangement_from_op extracts the arrangement constant from an SSA op name for ARM64.
// For example, "ssa.OpARM64VFADD4S" returns "arm64.ARNG_4S".
function get_arrangement_from_op(arch_info: ArchInfo, case_str: string) -> string {
    for a in arch_info.arrangements {
        if strings::contains(case_str, a) {
            return arch_info.arch + ".ARNG_" + a
        }
    }
    return ""
}

// write_simdssa generates the ssa to prog lowering codes and writes it to simdssa.go
// within the specified directory.
function write_simdssa(ops: [Operation]) -> &bytes::Buffer {
    let arch_info = current_arch()
    let mutable zeroing_mask: [string] = nil
    let reg_info_keys = arch_info.reg_info_keys
    let mutable reg_info_set = ({string: [string]})::new()
    for key in reg_info_keys {
        reg_info_set[key] = ([string])::with_length(0)
    }
    let mutable seen = ({string: struct {}})::new()
    let mutable all_unseen = ({string: [Operation]})::new()
    let mutable all_unseen_case_str = ({string: [string]})::new()
    let compute_base_reg_shape = function(mutable op: Operation, mem: MemShape, shape_in: InShape, shape_out: OutShape, imm_op_arg: string, imm_type: ImmShape) -> (string, Error) {
        let (mutable reg_shape, mutable err) = op.reg_shape(mem)
        if err != nil {
            return ("", err)
        }
        if reg_shape == "v01load" {
            reg_shape = "vload"
        }
        if shape_out == ONE_VREG_OUT_AT_IN {
            reg_shape += "ResultInArg0"
        } else if shape_out == ONE_VREG_OUT_SCALAR {
            reg_shape += "Scalar"
        }
        if shape_in == ONE_IMM_IN or shape_in == ONE_KMASK_IMM_IN {
            if imm_op_arg != "" {
                reg_shape += "Imm"
                reg_shape += imm_op_arg
            } else if imm_type == VAR_IMM_LIM {
                reg_shape += "Imm"
            } else {
                reg_shape += "Imm8"
            }
        }
        if shape_in == VLIST_IN {
            reg_shape += "List"
        }
        (reg_shape, err) = rewrite_vec_as_scalar_reg_info(op, reg_shape)
        if err != nil {
            return ("", err)
        }
        return (reg_shape, nil)
    }
    let register_reg_shape = function(reg_shape: string, case_str: string, op: Operation) {
        {
            let (_, ok) = reg_info_set[reg_shape]
            if not ok {
                all_unseen[reg_shape] = all_unseen[reg_shape].appending(op)
                all_unseen_case_str[reg_shape] = all_unseen_case_str[reg_shape].appending(case_str)
            }
        }
        reg_info_set[reg_shape] = reg_info_set[reg_shape].appending(case_str)
    }
    let classify_op = function(mutable op: Operation, mask_type: MaskShape, shape_in: InShape, shape_out: OutShape, case_str: string, mem: MemShape, imm_op_arg: string, imm_type: ImmShape) -> Error {
        let (mutable reg_shape, mutable err) = compute_base_reg_shape(op, mem, shape_in, shape_out, imm_op_arg, imm_type)
        if err != nil {
            return err
        }
        if op.raw_operation.hi_half_asm != nil {
            let kind = op.hi_half_kind()
            if kind != "" {
                reg_shape += capitalize_first(kind)
            }
        }
        register_reg_shape(reg_shape, case_str, op)
        if mem == NO_MEM and op.has_masked_merging(mask_type, shape_out) {
            let mutable reg_shape_merging = reg_shape
            if shape_out != ONE_VREG_OUT_AT_IN {
                let new_in = ([Operand])::with_length_and_capacity(op.in.length(), op.in.length() + 1)
                new_in.copy_from(op.in)
                op.in = new_in
                op.in = op.in.appending(op.raw_operation.out[0])
                op.sort_operand()
                (reg_shape_merging, err) = op.reg_shape(mem)
                reg_shape_merging += "ResultInArg0"
            }
            if err != nil {
                return err
            }
            register_reg_shape(reg_shape_merging, case_str + "Merging", op)
        }
        return nil
    }
    let classify_hi_half_op = function(mutable op: Operation, kind: string, case_str: string, imm_op_arg: string, imm_type: ImmShape) -> Error {
        let (shape_in, shape_out, _, _, _, _) = op.shape()
        let (mutable reg_shape, err) = compute_base_reg_shape(op, NO_MEM, shape_in, shape_out, imm_op_arg, imm_type)
        if err != nil {
            return err
        }
        reg_shape = hi_half_lowering_reg_shape(reg_shape, kind, true)
        register_reg_shape(reg_shape, case_str, op)
        return nil
    }
    for op in ops {
        let (shape_in, shape_out, mask_type, imm_type, g_op, imm_op_arg) = op.shape()
        let asm = machine_op_name(mask_type, g_op)
        {
            let (_, ok) = seen[asm]
            if ok {
                continue
            }
        }
        seen[asm] = struct {}
        let case_str = fmt::sprintf("ssa.Op%s%s", arch_info.arch_upper, asm)
        let mutable is_zero_masking = false
        if shape_in == ONE_KMASK_IN or shape_in == ONE_KMASK_IMM_IN {
            if g_op.raw_operation.zeroing == nil or *g_op.raw_operation.zeroing {
                zeroing_mask = zeroing_mask.appending(case_str)
                is_zero_masking = true
            }
        }
        {
            let err = classify_op(op, mask_type, shape_in, shape_out, case_str, NO_MEM, imm_op_arg, imm_type)
            if err != nil {
                panic(err)
            }
        }
        if g_op.raw_operation.hi_half_asm != nil {
            let kind = op.hi_half_kind()
            if kind != "" {
                let asm2 = hi_half_op_name(*g_op.raw_operation.hi_half_asm, g_op)
                let case_str2 = fmt::sprintf("ssa.Op%s%s", arch_info.arch_upper, asm2)
                {
                    let (_, ok2) = seen[asm2]
                    if not ok2 {
                        seen[asm2] = struct {}
                        {
                            let err = classify_hi_half_op(op, kind, case_str2, imm_op_arg, imm_type)
                            if err != nil {
                                panic(err)
                            }
                        }
                    }
                }
            }
        }
        if op.raw_operation.mem_features != nil and *op.raw_operation.mem_features == "vbcst" {
            op = rewrite_last_vreg_to_mem(op)
            {
                let err = classify_op(op, mask_type, shape_in, shape_out, case_str + "load", VREG_MEM_IN, imm_op_arg, imm_type)
                if err != nil {
                    if *verbose {
                        log::printf("Seen error: %e", err)
                    }
                } else if is_zero_masking {
                    zeroing_mask = zeroing_mask.appending(case_str + "load")
                }
            }
        }
    }
    if all_unseen.length() != 0 {
        let mutable all_keys = ([string])::with_length(0)
        for k in all_unseen.keys() {
            all_keys = all_keys.appending(k)
        }
        panic(fmt::errorf("unsupported register constraint for prog, please update gen_simdssa.go and amd64/ssa.go: %+v\nAll keys: %v\n, cases: %v\n", all_unseen, all_keys, all_unseen_case_str))
    }
    let buffer = &bytes::Buffer {}
    let header_data = TplSSAHeader { arch: arch_info.arch, obj_arch: arch_info.obj_arch, generated_header: arch_info.generated_header }
    {
        let err = ssa_templates.execute_template(buffer, "header", header_data)
        if err != nil {
            panic(fmt::errorf("failed to execute header template: %w", err))
        }
    }
    for reg_shape in reg_info_keys {
        let cases = reg_info_set[reg_shape]
        if cases.length() == 0 {
            continue
        }
        let mutable arrangement_groups = ({string: [string]})::new()
        for case_str in cases {
            let arrangement = get_arrangement_from_op(arch_info, case_str)
            arrangement_groups[arrangement] = arrangement_groups[arrangement].appending(case_str)
        }
        let mutable arrangements: [string] = nil
        for arrangement in arrangement_groups.keys() {
            arrangements = arrangements.appending(arrangement)
        }
        sort::strings(arrangements)
        for arrangement in arrangements {
            let group_cases = arrangement_groups[arrangement]
            let mutable data = TplSSAData { cases: strings::join(group_cases, ",\n\t\t"), helper: "simd" + capitalize_first(reg_shape) }
            if arrangement != "" {
                data.arrangement = arrangement
            }
            {
                let err = ssa_templates.execute_template(buffer, "case", data)
                if err != nil {
                    panic(fmt::errorf("failed to execute case template for %s: %w", reg_shape, err))
                }
            }
        }
    }
    {
        let err = ssa_templates.execute_template(buffer, "footer", nil)
        if err != nil {
            panic(fmt::errorf("failed to execute footer template: %w", err))
        }
    }
    if zeroing_mask.length() != 0 {
        {
            let err = ssa_templates.execute_template(buffer, "zeroing", strings::join(zeroing_mask, ",\n\t\t"))
            if err != nil {
                panic(fmt::errorf("failed to execute footer template: %w", err))
            }
        }
    }
    {
        let err = ssa_templates.execute_template(buffer, "ending", header_data)
        if err != nil {
            panic(fmt::errorf("failed to execute ending template: %w", err))
        }
    }
    return buffer
}
