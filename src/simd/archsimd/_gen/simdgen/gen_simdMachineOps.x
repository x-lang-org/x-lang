// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/gen_simdMachineOps.go
module main

import bytes
import fmt
import log
import sort
import strings

const SIMD_MACHINE_OPS_TMPL = "\npackage main\n\nfunc simd{{.ArchUpper}}Ops({{.RegInfoParams}}) []opData {\n\treturn []opData{\n{{- range .OpsData }}\n\t\t{name: \"{{.OpName}}\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\",{{if .Comm}} commutative: true,{{end}} typ: \"{{.Type}}\"{{if .ResultInArg0}}, resultInArg0: true{{end}}},\n{{- end }}\n{{- range .OpsDataImm }}\n\t\t{name: \"{{.OpName}}\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\", aux: \"UInt8\",{{if .Comm}} commutative: true,{{end}} typ: \"{{.Type}}\"{{if .ResultInArg0}}, resultInArg0: true{{end}}},\n{{- end }}\n{{- range .OpsDataLoad}}\n\t\t{name: \"{{.OpName}}\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\",{{if .Comm}} commutative: true,{{end}} typ: \"{{.Type}}\", aux: \"SymOff\", symEffect: \"Read\"{{if .ResultInArg0}}, resultInArg0: true{{end}}},\n{{- end}}\n{{- range .OpsDataImmLoad}}\n\t\t{name: \"{{.OpName}}\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\",{{if .Comm}} commutative: true,{{end}} typ: \"{{.Type}}\", aux: \"SymValAndOff\", symEffect: \"Read\"{{if .ResultInArg0}}, resultInArg0: true{{end}}},\n{{- end}}\n{{- range .OpsDataMerging }}\n\t\t{name: \"{{.OpName}}Merging\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\", typ: \"{{.Type}}\", resultInArg0: true},\n{{- end }}\n{{- range .OpsDataImmMerging }}\n\t\t{name: \"{{.OpName}}Merging\", argLength: {{.OpInLen}}, reg: {{.RegInfo}}, asm: \"{{.Asm}}\", aux: \"UInt8\", typ: \"{{.Type}}\", resultInArg0: true},\n{{- end }}\n\t}\n}\n"

// write_simd_machine_ops generates the machine ops and writes it to simdAMD64ops.go
// within the specified directory.
function write_simd_machine_ops(ops: [Operation]) -> &bytes::Buffer {
    let mutable t = template_of(SIMD_MACHINE_OPS_TMPL, "simdAMD64Ops")
    let mutable buffer = &bytes::Buffer {}
    buffer.write_string(generated_header())
    struct OpData {
        export op_name: string,
        export asm: string,
        export op_in_len: integer,
        export reg_info: string,
        export comm: boolean,
        export type: string,
        export result_in_arg0: boolean,
    }
    struct MachineOpsData {
        export arch_upper: string,
        export reg_info_params: string,
        export ops_data: [OpData],
        export ops_data_imm: [OpData],
        export ops_data_load: [OpData],
        export ops_data_imm_load: [OpData],
        export ops_data_merging: [OpData],
        export ops_data_imm_merging: [OpData],
    }
    let arch_info = current_arch()
    let reg_info_set = arch_info.reg_info_set
    let mutable ops_data = ([OpData])::with_length(0)
    let mutable ops_data_imm = ([OpData])::with_length(0)
    let mutable ops_data_load = ([OpData])::with_length(0)
    let mutable ops_data_imm_load = ([OpData])::with_length(0)
    let mutable ops_data_merging = ([OpData])::with_length(0)
    let mutable ops_data_imm_merging = ([OpData])::with_length(0)
    let mutable best = ({string: Operation})::new()
    let mutable m_op_order: [string] = nil
    let count_overrides = function(s: [Operand]) -> integer {
        let mutable a = 0
        for o in s {
            if o.overwrite_base != nil {
                a += 1
            }
        }
        return a
    }
    for op in ops {
        let (_, _, mask_type, _, g_op, _) = op.shape()
        let asm = machine_op_name(mask_type, g_op)
        let (other, ok) = best[asm]
        if not ok {
            best[asm] = op
            m_op_order = m_op_order.appending(asm)
            continue
        }
        if not op.raw_operation.commutative and other.raw_operation.commutative {
            best[asm] = op
            continue
        }
        if count_overrides(op.in) + count_overrides(op.raw_operation.out) < count_overrides(other.in) + count_overrides(other.raw_operation.out) {
            best[asm] = op
        }
    }
    let mutable reg_info_errs = ([Error])::with_length(0)
    let mutable reg_info_missing = ({string: boolean})::with_capacity(0)
    for asm in m_op_order {
        let mutable op = best[asm]
        let (shape_in, shape_out, mask_type, _, mutable g_op, _) = op.shape()
        let make_reg_info = function(mutable op: Operation, mem: MemShape) -> (string, Error) {
            let (mutable reg_info, mutable err) = op.reg_shape(mem)
            if err != nil {
                panic(err)
            }
            (reg_info, err) = rewrite_vec_as_scalar_reg_info(op, reg_info)
            if err != nil {
                if mem == NO_MEM or mem == INVALID_MEM {
                    panic(err)
                }
                return ("", err)
            }
            if reg_info == "v01load" {
                reg_info = "vload"
            }
            if strings::contains(op.raw_operation.cpu_feature, "AVX512") {
                reg_info = strings::replace_all(reg_info, "v", "w")
            }
            {
                let (_, ok) = reg_info_set[reg_info]
                if not ok {
                    reg_info_errs = reg_info_errs.appending(fmt::errorf("unsupported register constraint, please update the template and AMD64Ops.go: %s.  Op is %s", reg_info, op))
                    reg_info_missing[reg_info] = true
                }
            }
            return (reg_info, nil)
        }
        let (reg_info, mutable err) = make_reg_info(op, NO_MEM)
        if err != nil {
            panic(err)
        }
        let mutable out_type: string = ""
        if shape_out == ONE_VREG_OUT or shape_out == ONE_VREG_OUT_AT_IN or shape_out == ONE_VREG_OUT_SCALAR or g_op.raw_operation.out[0].overwrite_class != nil {
            out_type = fmt::sprintf("Vec%d", *g_op.raw_operation.out[0].bits)
        } else if shape_out == ONE_GREG_OUT {
            out_type = g_op.go_type()
        } else if shape_out == ONE_KMASK_OUT {
            out_type = "Mask"
        } else {
            panic(fmt::errorf("simdgen does not recognize this output shape: %d", shape_out))
        }
        let mutable result_in_arg0 = false
        if shape_out == ONE_VREG_OUT_AT_IN {
            result_in_arg0 = true
        }
        let mutable mem_op_data: &OpData = nil
        let mutable reg_info_merging = reg_info
        let mutable has_merging = false
        if op.raw_operation.mem_features != nil and *op.raw_operation.mem_features == "vbcst" {
            let op_mem = rewrite_last_vreg_to_mem(op)
            let (reg_info, err) = make_reg_info(op_mem, VREG_MEM_IN)
            if err != nil {
                if *verbose {
                    log::printf("Seen error: %e", err)
                }
            } else {
                mem_op_data = &OpData {
                    op_name: asm + "load",
                    asm: g_op.raw_operation.asm,
                    op_in_len: g_op.in.length() + 1,
                    reg_info: reg_info,
                    comm: false,
                    type: out_type,
                    result_in_arg0: result_in_arg0,
                }
            }
        }
        has_merging = g_op.has_masked_merging(mask_type, shape_out)
        if has_merging and not result_in_arg0 {
            let new_in = ([Operand])::with_length_and_capacity(op.in.length(), op.in.length() + 1)
            new_in.copy_from(op.in)
            op.in = new_in
            op.in = op.in.appending(op.raw_operation.out[0])
            op.sort_operand()
            (reg_info_merging, err) = make_reg_info(op, NO_MEM)
            if err != nil {
                panic(err)
            }
        }
        if shape_in == ONE_IMM_IN or shape_in == ONE_KMASK_IMM_IN {
            ops_data_imm = ops_data_imm.appending(OpData {
                op_name: asm,
                asm: g_op.raw_operation.asm,
                op_in_len: g_op.in.length(),
                reg_info: reg_info,
                comm: g_op.raw_operation.commutative,
                type: out_type,
                result_in_arg0: result_in_arg0,
            })
            if mem_op_data != nil {
                if *op.raw_operation.mem_features != "vbcst" {
                    panic("simdgen only knows vbcst for mem ops for now")
                }
                ops_data_imm_load = ops_data_imm_load.appending(*mem_op_data)
            }
            if has_merging {
                let mutable merging_len = g_op.in.length()
                if not result_in_arg0 {
                    merging_len += 1
                }
                ops_data_imm_merging = ops_data_imm_merging.appending(OpData {
                    op_name: asm,
                    asm: g_op.raw_operation.asm,
                    op_in_len: merging_len,
                    reg_info: reg_info_merging,
                    comm: g_op.raw_operation.commutative,
                    type: out_type,
                    result_in_arg0: result_in_arg0,
                })
            }
        } else {
            ops_data = ops_data.appending(OpData {
                op_name: asm,
                asm: g_op.raw_operation.asm,
                op_in_len: g_op.in.length(),
                reg_info: reg_info,
                comm: g_op.raw_operation.commutative,
                type: out_type,
                result_in_arg0: result_in_arg0,
            })
            if mem_op_data != nil {
                if *op.raw_operation.mem_features != "vbcst" {
                    panic("simdgen only knows vbcst for mem ops for now")
                }
                ops_data_load = ops_data_load.appending(*mem_op_data)
            }
            if has_merging {
                let mutable merging_len = g_op.in.length()
                if not result_in_arg0 {
                    merging_len += 1
                }
                ops_data_merging = ops_data_merging.appending(OpData {
                    op_name: asm,
                    asm: g_op.raw_operation.asm,
                    op_in_len: merging_len,
                    reg_info: reg_info_merging,
                    comm: g_op.raw_operation.commutative,
                    type: out_type,
                    result_in_arg0: result_in_arg0,
                })
            }
        }
        if g_op.raw_operation.hi_half_asm != nil {
            let mutable ops_data_target = &ops_data
            if shape_in == ONE_IMM_IN or shape_in == ONE_KMASK_IMM_IN {
                ops_data_target = &ops_data_imm
            }
            let kind = op.hi_half_kind()
            let asm2_name = hi_half_op_name(*g_op.raw_operation.hi_half_asm, g_op)
            let mutable arg_len2 = g_op.in.length()
            let mutable reg_info2 = reg_info
            let mutable result_in_arg02 = false
            if kind == "narrow" {
                arg_len2 += 1
                reg_info2 = hi_half_reg_shape2(reg_info, kind)
                result_in_arg02 = true
            }
            {
                let (_, ok) = reg_info_set[reg_info2]
                if not ok {
                    reg_info_errs = reg_info_errs.appending(fmt::errorf("unsupported hi-half register constraint: %s for op %s", reg_info2, asm2_name))
                    reg_info_missing[reg_info2] = true
                } else {
                    *ops_data_target = (*ops_data_target).appending(OpData {
                        op_name: asm2_name,
                        asm: *g_op.raw_operation.hi_half_asm,
                        op_in_len: arg_len2,
                        reg_info: reg_info2,
                        comm: g_op.raw_operation.commutative,
                        type: out_type,
                        result_in_arg0: result_in_arg02,
                    })
                }
            }
        }
    }
    if reg_info_errs.length() != 0 {
        for e in reg_info_errs {
            log::printf("Errors: %e\n", e)
        }
        panic(fmt::errorf("these regInfo unseen: %v", reg_info_missing))
    }
    sort::slice(ops_data, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data[i].op_name, ops_data[j].op_name) < 0
    })
    sort::slice(ops_data_imm, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data_imm[i].op_name, ops_data_imm[j].op_name) < 0
    })
    sort::slice(ops_data_load, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data_load[i].op_name, ops_data_load[j].op_name) < 0
    })
    sort::slice(ops_data_imm_load, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data_imm_load[i].op_name, ops_data_imm_load[j].op_name) < 0
    })
    sort::slice(ops_data_merging, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data_merging[i].op_name, ops_data_merging[j].op_name) < 0
    })
    sort::slice(ops_data_imm_merging, function(i: integer, j: integer) -> boolean {
        return compare_natural(ops_data_imm_merging[i].op_name, ops_data_imm_merging[j].op_name) < 0
    })
    let err = t.execute(buffer, MachineOpsData {
        arch_upper: arch_info.arch_upper,
        reg_info_params: arch_info.reg_info_params,
        ops_data: ops_data,
        ops_data_imm: ops_data_imm,
        ops_data_load: ops_data_load,
        ops_data_imm_load: ops_data_imm_load,
        ops_data_merging: ops_data_merging,
        ops_data_imm_merging: ops_data_imm_merging,
    })
    if err != nil {
        panic(fmt::errorf("failed to execute template: %w", err))
    }
    return buffer
}
