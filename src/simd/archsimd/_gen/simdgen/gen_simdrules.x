// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/simd/archsimd/_gen/simdgen/gen_simdrules.x
module main

import bytes
import fmt
import slices
import strings
import text.template
import unicode
import simd.archsimd._gen.sgutil
import iter

struct TplRuleData {
    export tpl_name: string,
    export go_op: string,
    export go_type: string,
    export args: string,
    export asm: string,
    export args_out: string,
    export mask_in_convert: string,
    export mask_out_convert: string,
    export element_size: integer,
    export size: integer,
    export args_load_addr: string,
    export args_addr: string,
    export feat_check: string,
    export rule_cond: string,
    export rule_out: string,
    export rule_args: string,
    export rule: string,
}

// Helper type to make template map initialization less repetitive
// (and also remove a chance for errors.)
struct RuleTemplateMap {
    export insert_map: sgutil::InsertMap<string, &template::Template>,
}

export function (self_recv: &RuleTemplateMap).all() -> iter::Seq2<string, &template::Template> {
    return self_recv.insert_map.all()
}

export function (self_recv: &RuleTemplateMap).compare(a: string, b: string) -> integer {
    return self_recv.insert_map.compare(a, b)
}

export function (self_recv: &RuleTemplateMap).contains(key: string) -> boolean {
    return self_recv.insert_map.contains(key)
}

export function (self_recv: &RuleTemplateMap).get(key: string) -> &template::Template {
    return self_recv.insert_map.get(key)
}

export function (self_recv: &RuleTemplateMap).get_ok(key: string) -> (&template::Template, boolean) {
    return self_recv.insert_map.get_ok(key)
}

export function (self_recv: &RuleTemplateMap).keys() -> iter::Seq<string> {
    return self_recv.insert_map.keys()
}

export function (self_recv: &RuleTemplateMap).put(key: string, val: &template::Template) -> (&template::Template, boolean) {
    return self_recv.insert_map.put(key, val)
}

export function (self_recv: &RuleTemplateMap).values() -> iter::Seq<&template::Template> {
    return self_recv.insert_map.values()
}

// RuleTemplateMap.add creates a template named "name" after appending "// {{.TmplName}}\n" to the
// template, and returns the input so that additions may be chained.
// This helps make template initialization easy to order and easy to read.
export function (mutable rtm: &RuleTemplateMap).add(name: string, mutable templ: string) -> &RuleTemplateMap {
    templ += " // {{.TplName}}\n"
    let ct = sgutil::template_named(name, templ)
    rtm.insert_map.put(name, ct)
    return rtm
}

// ORDER MATTERS.  These should appear in most-to-least-specific order
// TODO: vregMemFeatCheck is not necessarily in the right place; there was an order,
// this was copied from it, but vregMemFeatCheck was not in it.  It's not clear
// it was ever used.
// It's also not clear that this is strictly most-to-least-specific?
let mutable rule_templates = (&RuleTemplateMap {}).add("masksftimm", "({{.Asm}} x (MOVQconst [c]) mask) => ({{.Asm}}const [amd64CapAVXShift(c)] x mask)").add("sftimm", "({{.Asm}} x (MOVQconst [c])) => ({{.Asm}}const [amd64CapAVXShift(c)] x)").add("maskInMaskOut", "({{.GoOp}}{{.GoType}} {{.Args}} mask) => ({{.MaskOutConvert}} ({{.Asm}} {{.ArgsOut}} ({{.MaskInConvert}} <types.TypeMask> mask)))").add("maskOut", "({{.GoOp}}{{.GoType}} {{.Args}}) => ({{.MaskOutConvert}} ({{.Asm}} {{.ArgsOut}}))").add("maskIn", "({{.GoOp}}{{.GoType}} {{.Args}} mask) => ({{.Asm}} {{.ArgsOut}} ({{.MaskInConvert}} <types.TypeMask> mask))").add("pureVreg", "({{.GoOp}}{{.GoType}} {{.Args}}) => ({{.Asm}} {{.ArgsOut}})").add("vregMem", "({{.Asm}} {{.ArgsLoadAddr}}) && canMergeLoad(v, l) && clobber(l) => ({{.Asm}}load {{.ArgsAddr}})").add("vregMemFeatCheck", "({{.Asm}} {{.ArgsLoadAddr}}) && {{.FeatCheck}} && canMergeLoad(v, l) && clobber(l) => ({{.Asm}}load {{.ArgsAddr}})").add("asmRule", "({{.Asm}} {{.Args}}) {{.RuleCond}} => {{.RuleOut}}").add("specialLower", "{{.Rule}}")

export function (d: TplRuleData).mask_optimization(asm_check: {string: boolean}) -> string {
    let mutable asm_no_mask = d.asm
    {
        let i = strings::index(asm_no_mask, "Masked")
        if i == -1 {
            return ""
        }
    }
    asm_no_mask = strings::replace_all(asm_no_mask, "Masked", "")
    if asm_check[asm_no_mask] == false {
        return ""
    }
    for nope in (([string]) { "VMOVDQU", "VPCOMPRESS", "VCOMPRESS", "VPEXPAND", "VEXPAND", "VPBLENDM", "VMOVUP" }) {
        if strings::has_prefix(asm_no_mask, nope) {
            return ""
        }
    }
    let mutable size = asm_no_mask[asm_no_mask.length() - 3..]
    if strings::has_suffix(asm_no_mask, "const") {
        let suf_len = "128const".length()
        size = asm_no_mask[asm_no_mask.length() - suf_len..][..<3]
    }
    when size is {
        "128" | "256" | "512" => {
        }
        _ => {
            panic("Unexpected operation size on " + d.asm)
        }
    }
    when d.element_size is {
        8 | 16 | 32 | 64 => {
        }
        _ => {
            panic(fmt::errorf("Unexpected operation width %d on %v", d.element_size, d.asm))
        }
    }
    return fmt::sprintf("(VMOVDQU%dMasked%s (%s %s) mask) => (%s %s mask)\n", d.element_size, size, asm_no_mask, d.args, d.asm, d.args)
}

function compare_tpl_rule_data(x: TplRuleData, y: TplRuleData) -> integer {
    {
        let c = compare_natural(x.go_op, y.go_op)
        if c != 0 {
            return c
        }
    }
    {
        let c = compare_natural(x.go_type, y.go_type)
        if c != 0 {
            return c
        }
    }
    {
        let c = compare_natural(x.args, y.args)
        if c != 0 {
            return c
        }
    }
    if x.tpl_name == y.tpl_name {
        return 0
    }
    return rule_templates.insert_map.compare(x.tpl_name, y.tpl_name)
}

// parse_asm_rule tries to parse given string as it would be asmRule:
// if <cond> => <out>
// Return false, "", "" if not matched, otherwise true, condition, rule output.
// For example:
// rule:"if a==0 => (VADD4S x y)" can be used to provide addional
// lowering for an instruction which doesn't support zero immediate encoding:
// (VUSRA4S [a] x y) && a==0 => (VADD4S x y)
function parse_asm_rule(rule: string) -> (boolean, string, string) {
    let arrow_index = strings::index(rule, "=>")
    if arrow_index == -1 {
        return (false, "", "")
    }
    let cond_part = rule[..<arrow_index]
    let out_part = rule[arrow_index + "=>".length()..]
    let mutable cond = strings::trim_prefix(cond_part, "if")
    if cond == cond_part or cond.length() == 0 or not unicode::is_space(cond[0] as character) {
        return (false, "", "")
    }
    cond = strings::trim_space(cond)
    let out = strings::trim_space(out_part)
    if cond == "" or out == "" {
        return (false, "", "")
    }
    return (true, cond, out)
}

// parse_args_match_rule tries to parse given string as it would be asmRule with custom arguments to match:
// match <args> [&& <cond>] => <out>
// earlymatch <args> [&& <cond>] => <out>
// Return false, "", "", "", false if not matched, otherwise true, args, cond, rule output, isEarly.
// For example:
// rule:"match [0] (VMOV%sins [0] _ (MOVDconst [c])) && uint64(c)<= 255 => (VMOVI%a [uint8(c)])" can be used to provide addional
// lowering for a broadcast to use immediate source:
// (VDUPSbcast [0] (VMOVSins [0] _ (MOVDconst [c]))) && uint64(c)<= 255 => (VMOVI4S [uint8(c)])
// The specifiers currently supported are only arm64-specific, it may be generalized in the expandFormatSpecifiers function in future.
// The "earlymatch" variant uses GoOp instead of Asm on the left-hand side, replacing the default lowering rule.
function parse_args_match_rule(rule: string) -> (boolean, boolean, string) {
    if strings::has_prefix(rule, "earlymatch ") {
        return (true, true, rule["earlymatch ".length()..])
    } else if strings::has_prefix(rule, "match ") {
        return (true, false, rule["match ".length()..])
    } else {
        return (false, false, rule)
    }
}

// expand_format_specifiers replaces format specifiers in s with concrete values
// derived from elemBits (the element size in bits for the current vector type).
// Supported specifiers:
// %s - lane size letter (B, H, S, D)
// %a - arrangement suffix (16B, 8H, 4S, 2D) for neon instructions
// %b - bits per lane (8, 16, 32, 64)
function expand_format_specifiers(mutable s: string, elem_bits: integer) -> string {
    let elem_letters: {integer: string} = { 8: "B", 16: "H", 32: "S", 64: "D" }
    let arrangements: {integer: string} = { 8: "16B", 16: "8H", 32: "4S", 64: "2D" }
    s = strings::replace_all(s, "%s", elem_letters[elem_bits])
    s = strings::replace_all(s, "%a", arrangements[elem_bits])
    s = strings::replace_all(s, "%b", fmt::sprintf("%d", elem_bits))
    return s
}

// write_simd_rules generates the lowering and rewrite rules for ssa and writes it to simdAMD64.rules
// within the specified directory.
function write_simd_rules(ops: [Operation]) -> &bytes::Buffer {
    let mutable buffer = &bytes::Buffer {}
    buffer.write_string(generated_header() + "\n")
    let mutable masked_merge_opts = ({string: string})::new()
    let s2n: {integer: string} = { 8: "B", 16: "W", 32: "D", 64: "Q" }
    let mutable asm_check = ({string: boolean})::new()
    let mutable sftimm_check = ({string: boolean})::new()
    let mutable all_data: [TplRuleData] = nil
    let mutable opt_data: [TplRuleData] = nil
    let mutable mem_opt_data: [TplRuleData] = nil
    let mutable mem_op_seen = ({string: boolean})::new()
    let mutable rule_done = ({string: struct {}})::new()
    for opr in ops {
        let (op_in_shape, op_out_shape, mask_type, imm_type, mutable g_op, _) = opr.shape()
        let asm = machine_op_name(mask_type, g_op)
        let mutable vreg_in_cnt = g_op.in.length()
        if mask_type == ONE_MASK {
            vreg_in_cnt -= 1
        }
        let mutable data = TplRuleData { go_op: g_op.go, asm: asm }
        if vreg_in_cnt == 1 {
            data.args = "x"
            data.args_out = data.args
        } else if vreg_in_cnt == 2 {
            data.args = "x y"
            data.args_out = data.args
        } else if vreg_in_cnt == 3 {
            data.args = "x y z"
            data.args_out = data.args
        } else {
            panic(fmt::errorf("simdgen does not support more than 3 vreg in inputs"))
        }
        if imm_type == CONST_IMM {
            data.args_out = fmt::sprintf("[%s] %s", *opr.in[0].const, data.args_out)
        } else if imm_type == VAR_IMM or imm_type == VAR_IMM_LIM {
            data.args = fmt::sprintf("[a] %s", data.args)
            data.args_out = fmt::sprintf("[a] %s", data.args_out)
        } else if imm_type == CONST_VAR_IMM {
            data.args = fmt::sprintf("[a] %s", data.args)
            data.args_out = fmt::sprintf("[a+%s] %s", *opr.in[0].const, data.args_out)
        }
        let go_type = function(op: Operation) -> string {
            if op.raw_operation.operand_order != nil {
                when *op.raw_operation.operand_order is {
                    "21Type1" | "231Type1" => {
                        return *op.in[1].go
                    }
                }
            }
            return *op.in[0].go
        }
        let mutable tpl_name: string = ""
        if op_out_shape == ONE_VREG_OUT or op_out_shape == ONE_VREG_OUT_AT_IN or op_out_shape == ONE_VREG_OUT_SCALAR or g_op.raw_operation.out[0].overwrite_class != nil {
            when op_in_shape is {
                ONE_IMM_IN => {
                    tpl_name = "pureVreg"
                    data.go_type = go_type(g_op)
                }
                PURE_VREG_IN | VLIST_IN => {
                    tpl_name = "pureVreg"
                    data.go_type = go_type(g_op)
                }
                ONE_KMASK_IMM_IN => {
                    tpl_name = "maskIn"
                    data.go_type = go_type(g_op)
                    let rear_idx = g_op.in.length() - 1
                    let width = *g_op.in[rear_idx].elem_bits
                    data.mask_in_convert = fmt::sprintf("VPMOVVec%dx%dToM", width, *g_op.in[rear_idx].lanes)
                    data.element_size = width
                }
                ONE_KMASK_IN => {
                    tpl_name = "maskIn"
                    data.go_type = go_type(g_op)
                    let rear_idx = g_op.in.length() - 1
                    let width = *g_op.in[rear_idx].elem_bits
                    data.mask_in_convert = fmt::sprintf("VPMOVVec%dx%dToM", width, *g_op.in[rear_idx].lanes)
                    data.element_size = width
                }
                PURE_KMASK_IN => {
                    panic(fmt::errorf("simdgen does not support pure k mask instructions, they should be generated by compiler optimizations"))
                }
            }
        } else if op_out_shape == ONE_GREG_OUT {
            tpl_name = "pureVreg"
            data.go_type = go_type(g_op)
        } else {
            data.mask_out_convert = fmt::sprintf("VPMOVMToVec%dx%d", *g_op.raw_operation.out[0].elem_bits, *g_op.in[0].lanes)
            when op_in_shape is {
                ONE_IMM_IN => {
                    tpl_name = "maskOut"
                    data.go_type = go_type(g_op)
                }
                PURE_VREG_IN => {
                    tpl_name = "maskOut"
                    data.go_type = go_type(g_op)
                }
                ONE_KMASK_IMM_IN => {
                    tpl_name = "maskInMaskOut"
                    data.go_type = go_type(g_op)
                    let rear_idx = g_op.in.length() - 1
                    data.mask_in_convert = fmt::sprintf("VPMOVVec%dx%dToM", *g_op.in[rear_idx].elem_bits, *g_op.in[rear_idx].lanes)
                }
                ONE_KMASK_IN => {
                    tpl_name = "maskInMaskOut"
                    data.go_type = go_type(g_op)
                    let rear_idx = g_op.in.length() - 1
                    data.mask_in_convert = fmt::sprintf("VPMOVVec%dx%dToM", *g_op.in[rear_idx].elem_bits, *g_op.in[rear_idx].lanes)
                }
                PURE_KMASK_IN => {
                    panic(fmt::errorf("simdgen does not support pure k mask instructions, they should be generated by compiler optimizations"))
                }
            }
        }
        if g_op.raw_operation.special_lower != nil {
            if *g_op.raw_operation.special_lower == "sftimm" {
                if not sftimm_check[data.asm] {
                    sftimm_check[data.asm] = true
                    let mutable sft_imm_data = data
                    if tpl_name == "maskIn" {
                        sft_imm_data.tpl_name = "masksftimm"
                    } else {
                        sft_imm_data.tpl_name = "sftimm"
                    }
                    all_data = all_data.appending(sft_imm_data)
                    asm_check[sft_imm_data.asm + "const"] = true
                }
            } else {
                {
                    let (ok, cond, out) = parse_asm_rule(*g_op.raw_operation.special_lower)
                    if ok {
                        {
                            let (_, done) = rule_done[data.asm]
                            if not done {
                                rule_done[data.asm] = struct {}
                                let mutable opt_data = data
                                opt_data.tpl_name = "asmRule"
                                opt_data.rule_cond = cond
                                if cond != "" {
                                    opt_data.rule_cond = "&& " + cond
                                }
                                opt_data.rule_out = out
                                if mask_type == ONE_MASK {
                                    opt_data.args += " mask"
                                }
                                all_data = all_data.appending(opt_data)
                            }
                        }
                    } else {
                        {
                            let (ok, is_early, rest) = parse_args_match_rule(*g_op.raw_operation.special_lower)
                            if ok {
                                let mutable key = data.asm
                                if is_early {
                                    key = data.go_op + data.go_type
                                }
                                {
                                    let (_, done) = rule_done[key]
                                    if not done {
                                        rule_done[key] = struct {}
                                        let mutable elem_bits = 0
                                        for in in g_op.in {
                                            if in.elem_bits != nil {
                                                elem_bits = *in.elem_bits
                                                break
                                            }
                                        }
                                        let mutable opt_data = data
                                        opt_data.rule = rest
                                        opt_data.rule = expand_format_specifiers(opt_data.rule, elem_bits)
                                        opt_data.tpl_name = "specialLower"
                                        opt_data.rule = strings::replace_all(opt_data.rule, "%g", opt_data.go_op + opt_data.go_type)
                                        opt_data.rule = strings::replace_all(opt_data.rule, "%h", opt_data.asm)
                                        all_data = all_data.appending(opt_data)
                                    }
                                }
                                if is_early {
                                    continue
                                }
                            } else {
                                panic("simdgen sees unknown special lower " + *g_op.raw_operation.special_lower + ", maybe implement it?")
                            }
                        }
                    }
                }
            }
        }
        if g_op.raw_operation.mem_features != nil and *g_op.raw_operation.mem_features == "vbcst" {
            let mutable selected = true
            for a in g_op.in {
                if a.treat_like_a_scalar_of_size != nil {
                    selected = false
                    break
                }
            }
            {
                let (_, ok) = mem_op_seen[data.asm]
                if ok {
                    selected = false
                }
            }
            if selected {
                mem_op_seen[data.asm] = true
                let last_vreg = g_op.in[vreg_in_cnt - 1]
                if last_vreg.class != "vreg" {
                    panic(fmt::errorf("simdgen expects vbcst replaced operand to be a vreg, but %v found", last_vreg))
                }
                let mutable mem_op_data = data
                let mutable orig_args = data.args[..<data.args.length() - 1]
                let mutable imm_arg = ""
                let mutable imm_arg_combine_off = " [off] "
                if imm_type != NO_IMM and imm_type != INVALID_IMM {
                    let (_, after, found) = strings::cut(orig_args, "]")
                    if found {
                        orig_args = after
                    }
                    imm_arg = "[c] "
                    imm_arg_combine_off = " [makeValAndOff(int32(uint8(c)),off)] "
                }
                mem_op_data.args_load_addr = imm_arg + orig_args + fmt::sprintf("l:(VMOVDQUload%d {sym} [off] ptr mem)", *last_vreg.bits)
                mem_op_data.args_addr = "{sym}" + imm_arg_combine_off + orig_args + "ptr"
                if mask_type == ONE_MASK {
                    mem_op_data.args_addr += " mask"
                    mem_op_data.args_load_addr += " mask"
                }
                mem_op_data.args_addr += " mem"
                if g_op.raw_operation.mem_features_data != nil {
                    let (_, feat2) = get_vbcst_data(*g_op.raw_operation.mem_features_data)
                    let known_feat_checks: {string: string} = {
                        "AVX": "v.Block.CPUfeatures.hasFeature(CPUavx)",
                        "AVX2": "v.Block.CPUfeatures.hasFeature(CPUavx2)",
                        "AVX512": "v.Block.CPUfeatures.hasFeature(CPUavx512)",
                    }
                    mem_op_data.feat_check = known_feat_checks[feat2]
                    mem_op_data.tpl_name = "vregMemFeatCheck"
                } else {
                    mem_op_data.tpl_name = "vregMem"
                }
                mem_opt_data = mem_opt_data.appending(mem_op_data)
                asm_check[mem_op_data.asm + "load"] = true
            }
        }
        if g_op.has_masked_merging(mask_type, op_out_shape) {
            let mask_elem = g_op.in[g_op.in.length() - 1]
            if mask_elem.bits == nil {
                panic("mask has no bits")
            }
            if mask_elem.elem_bits == nil {
                panic("mask has no elemBits")
            }
            if mask_elem.lanes == nil {
                panic("mask has no lanes")
            }
            when *mask_elem.bits is {
                128 | 256 => {
                    let no_mask_name = machine_op_name(NO_MASK, g_op)
                    let (rule_existing, ok) = masked_merge_opts[no_mask_name]
                    let rule = fmt::sprintf("(VPBLENDVB%d dst (%s %s) mask) && v.Block.CPUfeatures.hasFeature(CPUavx512) => (%sMerging dst %s (VPMOVVec%dx%dToM <types.TypeMask> mask))\n", *mask_elem.bits, no_mask_name, data.args, data.asm, data.args, *mask_elem.elem_bits, *mask_elem.lanes)
                    if ok and rule_existing != rule {
                        panic(fmt::sprintf("multiple masked merge rules for one op:\n%s\n%s\n", rule_existing, rule))
                    } else {
                        masked_merge_opts[no_mask_name] = rule
                    }
                }
                512 => {
                    let no_mask_name = machine_op_name(NO_MASK, g_op)
                    let (rule_existing, ok) = masked_merge_opts[no_mask_name]
                    let rule = fmt::sprintf("(VPBLENDM%sMasked%d dst (%s %s) mask) => (%sMerging dst %s mask)\n", s2n[*mask_elem.elem_bits], *mask_elem.bits, no_mask_name, data.args, data.asm, data.args)
                    if ok and rule_existing != rule {
                        panic(fmt::sprintf("multiple masked merge rules for one op:\n%s\n%s\n", rule_existing, rule))
                    } else {
                        masked_merge_opts[no_mask_name] = rule
                    }
                }
            }
        }
        if tpl_name == "pureVreg" and data.args == data.args_out {
            data.args = "..."
            data.args_out = "..."
        }
        data.tpl_name = tpl_name
        if (opr.raw_operation.no_generic_ops != nil and *opr.raw_operation.no_generic_ops == "true") or opr.skip_masked_method() {
            opt_data = opt_data.appending(data)
            continue
        }
        all_data = all_data.appending(data)
        asm_check[data.asm] = true
    }
    slices::sort_func(all_data, compare_tpl_rule_data)
    let hi_half_rules = generate_hi_half_folding_rules(ops)
    for rule in hi_half_rules {
        buffer.write_string(rule)
    }
    for data in all_data {
        let mutable tpl = rule_templates.insert_map.get(data.tpl_name)
        if tpl == nil {
            panic(fmt::errorf("template %s not found", data.tpl_name))
        }
        {
            let err = tpl.execute(buffer, data)
            if err != nil {
                panic(fmt::errorf("failed to execute template %s for %s: %w", data.tpl_name, data.go_op + data.go_type, err))
            }
        }
    }
    let mutable seen = ({string: boolean})::new()
    for data in opt_data {
        if data.tpl_name == "maskIn" {
            let rule = data.mask_optimization(asm_check)
            if seen[rule] {
                continue
            }
            seen[rule] = true
            buffer.write_string(rule)
        }
    }
    let mutable masked_merge_opts_rules = ([string])::with_length(0)
    for (asm, rule) in masked_merge_opts {
        if not asm_check[asm] {
            continue
        }
        masked_merge_opts_rules = masked_merge_opts_rules.appending(rule)
    }
    slices::sort(masked_merge_opts_rules)
    for rule in masked_merge_opts_rules {
        buffer.write_string(rule)
    }
    for data in mem_opt_data {
        let mutable tpl = rule_templates.insert_map.get(data.tpl_name)
        if tpl == nil {
            panic(fmt::errorf("template %s not found", data.tpl_name))
        }
        {
            let err = tpl.execute(buffer, data)
            if err != nil {
                panic(fmt::errorf("failed to execute template %s for %s: %w", data.tpl_name, data.asm, err))
            }
        }
    }
    return buffer
}

// Note: SetHi was removed (temporarily?) from 1.27, but may return in some form
// and these optimizations may apply to the equivalent idioms.
// generateHiHalfFoldingRules generates folding rules that combine SetHi/HiToLo patterns
// with narrow/long base operations into the hi-half "2" variant instruction.
// x.HiToLo() is lowered as (VDUPDextr[1] x)
// x.SetHi(lo) is lowered as (VMOVDins0 [1] x (VDUPDextr [0] lo))
// Narrow (e.g., SHRN): SetHi wraps the narrow result.
// (VMOVDins0 [1] dst y:(VSHRN4S [a] x)) => (VSHRN2_4S dst [a] x)
// Unary Long (e.g., USHLL) getting high half (HiToLo) as input:
// (VUSHLL4H [a] (VDUPDextr [1] x)) => (VUSHLL2_4H [a] x)
// Binary Long (e.g., UMULL, SMULL), both inputs from HiToLo:
// (VUMULL4H (VDUPDextr [1] x) (VDUPDextr [1] y)) => (VUMULL2_4H x y)
function generate_hi_half_folding_rules(ops: [Operation]) -> [string] {
    let mutable seen = ({string: boolean})::new()
    let mutable rules: [string] = nil
    for opr in ops {
        if opr.raw_operation.hi_half_asm == nil {
            continue
        }
        let kind = opr.hi_half_kind()
        if kind == "" {
            continue
        }
        let (_, _, mask_type, imm_type, g_op, _) = opr.shape()
        let asm = machine_op_name(mask_type, g_op)
        let asm2 = hi_half_op_name(*g_op.raw_operation.hi_half_asm, g_op)
        if seen[asm] {
            continue
        }
        seen[asm] = true
        let mutable vreg_in_cnt = 0
        for in in g_op.in {
            if in.class == "vreg" {
                vreg_in_cnt += 1
            }
        }
        let has_imm = imm_type == VAR_IMM or imm_type == VAR_IMM_LIM or imm_type == CONST_VAR_IMM
        when kind is {
            "narrow" => {
                when vreg_in_cnt is {
                    1 => {
                        if has_imm {
                            rules = rules.appending(fmt::sprintf("(VMOVDins0 [1] dst (VDUPDextr [0] (%s [c] y))) => (%s dst [c] y)\n", asm, asm2))
                        } else {
                            rules = rules.appending(fmt::sprintf("(VMOVDins0 [1] dst (VDUPDextr [0] (%s y))) => (%s dst y)\n", asm, asm2))
                        }
                    }
                    _ => {
                        panic("unsupported yet folding narrow ops cases")
                    }
                }
            }
            "long" => {
                when vreg_in_cnt is {
                    1 => {
                        if has_imm {
                            rules = rules.appending(fmt::sprintf("(%s [a] (VDUPDextr [1] x)) => (%s [a] x)\n", asm, asm2))
                        } else {
                            rules = rules.appending(fmt::sprintf("(%s (VDUPDextr [1] x)) => (%s x)\n", asm, asm2))
                        }
                    }
                    2 => {
                        rules = rules.appending(fmt::sprintf("(%s (VDUPDextr [1] x) (VDUPDextr [1] y)) => (%s x y)\n", asm, asm2))
                    }
                    _ => {
                        panic("unsupported yet folding long ops cases")
                    }
                }
            }
        }
    }
    slices::sort(rules)
    return rules
}
