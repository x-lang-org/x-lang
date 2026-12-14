// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/gen_simdIntrinsics.go
module main

import bytes
import fmt
import simd.archsimd._gen.sgutil
import slices
import text.template
import iter

// Helper type to make template map initialization less repetitive
// (and also remove a chance for errors.)
struct IntrinsicTemplateMap {
    export insert_map: sgutil::InsertMap<string, &template::Template>,
}

export function (self_recv: &IntrinsicTemplateMap).all() -> iter::Seq2<string, &template::Template> {
    return self_recv.insert_map.all()
}

export function (self_recv: &IntrinsicTemplateMap).compare(a: string, b: string) -> integer {
    return self_recv.insert_map.compare(a, b)
}

export function (self_recv: &IntrinsicTemplateMap).contains(key: string) -> boolean {
    return self_recv.insert_map.contains(key)
}

export function (self_recv: &IntrinsicTemplateMap).get(key: string) -> &template::Template {
    return self_recv.insert_map.get(key)
}

export function (self_recv: &IntrinsicTemplateMap).get_ok(key: string) -> (&template::Template, boolean) {
    return self_recv.insert_map.get_ok(key)
}

export function (self_recv: &IntrinsicTemplateMap).keys() -> iter::Seq<string> {
    return self_recv.insert_map.keys()
}

export function (self_recv: &IntrinsicTemplateMap).put(key: string, val: &template::Template) -> (&template::Template, boolean) {
    return self_recv.insert_map.put(key, val)
}

export function (self_recv: &IntrinsicTemplateMap).values() -> iter::Seq<&template::Template> {
    return self_recv.insert_map.values()
}

function template_named(name: string, mutable templ: string) -> &template::Template {
    templ += "\n"
    let mutable t = template::new(name)
    let arch_info = current_arch()
    let sys_arch = "sys." + arch_info.arch_upper
    t.funcs({
        "GetSysArch": function() -> string {
            return sys_arch
        },
        "GetArchUpper": function() -> string {
            return arch_info.arch_upper
        },
        "Hasmask": function() -> boolean {
            return arch_info.arch == "amd64"
        },
    })
    return template::must(t.parse(templ))
}

// IntrinsicTemplateMap.add creates a template named "name" after appending "\n" to the
// template, and returns the input so that additions may be chained.
// This helps make template initialization easy to order and easy to read.
export function (mutable rtm: &IntrinsicTemplateMap).add(name: string, templ: string) -> &IntrinsicTemplateMap {
    rtm.insert_map.put(name, template_named(name, templ))
    return rtm
}

// write_simd_intrinsics generates the intrinsic mappings and writes it to simdintrinsics.go
// within the specified directory.
function write_simd_intrinsics(ops: [Operation], type_map: SimdTypeMap) -> &bytes::Buffer {
    let header = template_named("header", "package ssagen\n\nimport (\n\t\"cmd/compile/internal/ir\"\n\t\"cmd/compile/internal/ssa\"\n\t\"cmd/compile/internal/types\"\n\t\"cmd/internal/sys\"\n)\n\nfunc simd{{GetArchUpper}}Intrinsics(addF func(pkg, fn string, b intrinsicBuilder, archFamilies ...sys.ArchFamily)) {\n")
    let mutable intrinsic_templates = (&IntrinsicTemplateMap {}).add("op1", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen1(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op2", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen2(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op2_21", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen2_21(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op2_21Type1", "addF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2_21(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op3", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen3(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op3_21", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen3_21(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op3_21Type1", "addF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen3_21(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op3_231Type1", "addF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen3_231(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op3_31Zero3", "addF(simdPackage, \"{{(index .In 2).Go}}.{{.Go}}\", opLen3_31Zero3(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op4", "\t\taddF(simdPackage, \"{{(index .In 0).Go}}.{{.Go}}\", opLen4(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op4_231Type1", "addF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen4_231(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op4_31", "\t\taddF(simdPackage, \"{{(index .In 2).Go}}.{{.Go}}\", opLen4_31(ssa.Op{{.GenericName}}, {{.SSAType}}), {{GetSysArch}})").add("op1Imm", "\t\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen1Imm(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}, {{(index .In 0).ImmMax}}), {{GetSysArch}})").add("op1Imm8", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen1Imm8(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op2Imm", "\t\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}, {{(index .In 0).ImmMax}}), {{GetSysArch}})").add("op2Imm8", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm8(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op2Imm8_2I", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm8_2I(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op2Imm_2I", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm_2I(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}, {{(index .In 0).ImmMax}}), {{GetSysArch}})").add("op2Imm8_II", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm8_II(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op2Imm8_SHA1RNDS4", "addF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen2Imm8_SHA1RNDS4(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op2ImmVecAsScalar", "addF(simdPackage, \"{{(index .In 2).Go}}.{{.Go}}\", opLen2Imm(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}, {{(index .In 0).ImmMax}}), {{GetSysArch}})").add("op3Imm8", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen3Imm8(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op3Imm8_2I", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen3Imm8_2I(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})").add("op4Imm8", "\taddF(simdPackage, \"{{(index .In 1).Go}}.{{.Go}}\", opLen4Imm8(ssa.Op{{.GenericName}}, {{.SSAType}}, {{(index .In 0).ImmOffset}}), {{GetSysArch}})")
    let mutable load_store = template_named("loadStore", "\taddF(simdPackage, \"Load{{.Name}}Array\", simdLoad(), {{GetSysArch}})\n\taddF(simdPackage, \"{{.Name}}.StoreArray\", simdStore(), {{GetSysArch}})")
    let mask = template_named("mask", "\taddF(simdPackage, \"{{.Name}}.To{{.VectorCounterpart}}\", func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value { return args[0] }, {{GetSysArch}})\n\taddF(simdPackage, \"{{.VectorCounterpart}}.asMask\", func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value { return args[0] }, {{GetSysArch}})\n\taddF(simdPackage, \"{{.Name}}.And\", opLen2(ssa.OpAnd{{.ReshapedVectorWithAndOr}}, types.TypeVec{{.Size}}), {{GetSysArch}})\n\taddF(simdPackage, \"{{.Name}}.Or\", opLen2(ssa.OpOr{{.ReshapedVectorWithAndOr}}, types.TypeVec{{.Size}}), {{GetSysArch}})\n{{- if eq GetSysArch \"sys.ARM64\"}}\n\taddF(simdPackage, \"{{.Name}}.Not\", opLen1(ssa.OpNot{{.ReshapedVectorWithAndOr}}, types.TypeVec{{.Size}}), {{GetSysArch}})\n{{- else}}\n\taddF(simdPackage, \"{{.Name}}FromBits\", simdCvtVToMask({{.ElemBits}}, {{.Lanes}}), {{GetSysArch}})\n\taddF(simdPackage, \"{{.Name}}.ToBits\", simdCvtMaskToV({{.ElemBits}}, {{.Lanes}}), {{GetSysArch}})\n{{- end}}")
    let masked_load_store = template_named("maskedLoadStore", "\taddF(simdPackage, \"{{.Name}}.StoreArrayMasked\", simdMaskedStore(ssa.OpStoreMasked{{.ElemBits}}), sys.AMD64)")
    let vector_conversion = template_named("vectorConversion", "\taddF(simdPackage, \"{{.Tsrc.Name}}.As{{.Tdst.Name}}\", func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value { return args[0] }, {{GetSysArch}})")
    let footer = "}"
    slices::sort_func(ops, compare_operations)
    let mutable buffer = &bytes::Buffer {}
    buffer.write_string(generated_header())
    let do_template = function(mutable tpl: &template::Template, data: any) {
        {
            let err = tpl.execute(buffer, data)
            if err != nil {
                panic(fmt::errorf("failed to execute template %s: %w", tpl.name(), err))
            }
        }
    }
    do_template(header, nil)
    let do_intrinsic = function(name: string, data: any) {
        let tpl = intrinsic_templates.insert_map.get(name)
        if tpl == nil {
            panic(fmt::errorf("template %s not found", name))
        }
        do_template(tpl, data)
    }
    for op in ops {
        if op.raw_operation.no_types != nil and *op.raw_operation.no_types == "true" {
            continue
        }
        if op.skip_masked_method() {
            continue
        }
        if op.raw_operation.no_generic_ops != nil and *op.raw_operation.no_generic_ops == "true" {
            continue
        }
        {
            let (mutable s, op, err) = classify_op(op)
            if err == nil {
                if s == "op2Imm" {
                    let (idx_vec_as_scalar, err) = check_vec_as_scalar(op)
                    if err != nil {
                        panic(err)
                    }
                    if idx_vec_as_scalar >= 0 {
                        s += "VecAsScalar"
                    }
                }
                do_intrinsic(s, op)
            } else {
                panic(fmt::errorf("failed to classify op %v: %w", op.go, err))
            }
        }
    }
    let type_dot_method_intrinsic_amd64 = template_of("addF(simdPackage, \"{{.TypeDotMethod}}\", func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value { return args[0] }, sys.AMD64)\n\t", "amd64 type dot method intrinsics")
    let type_dot_method_intrinsic_arm64 = template_of("addF(simdPackage, \"{{.TypeDotMethod}}\", func(s *state, n *ir.CallExpr, args []*ssa.Value) *ssa.Value { return args[0] }, sys.ARM64)\n\t", "arm64 type dot method intrinsics")
    for conv in v_convert_from_type_map(type_map) {
        let from = &conv.tsrc
        let to = &conv.tdst
        do_template(vector_conversion, conv)
        if from.name[0] != 'U' and to.name[0] != 'U' {
            continue
        }
        if from.lanes != to.lanes and (from.name[0] != 'U' or to.name[0] != 'U') {
            continue
        }
        let mutable type_dot_method_intrinsic: &template::Template = nil
        when current_arch().arch is {
            "amd64" => {
                type_dot_method_intrinsic = type_dot_method_intrinsic_amd64
            }
            "arm64" => {
                type_dot_method_intrinsic = type_dot_method_intrinsic_arm64
            }
            _ => {
                panic(fmt::errorf("unsupported arch %q for type dot method intrinsics", current_arch().arch))
            }
        }
        sgutil::conversion(from, to).execute_intrinsic_template_of_type_dot_method(buffer, type_dot_method_intrinsic)
    }
    for typ in types_from_type_map(type_map) {
        if typ.type != "mask" {
            load_store.execute(buffer, typ)
        }
    }
    if current_arch().arch == "amd64" {
        for typ in types_from_type_map(type_map) {
            if typ.masked_load_store_filter() {
                do_template(masked_load_store, typ)
            }
        }
    }
    for m in masks_from_type_map(type_map) {
        do_template(mask, m)
    }
    buffer.write_string(footer)
    return buffer
}
