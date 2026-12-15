// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/simd/archsimd/_gen/simdgen/gen_simdTypes.x
module main

import bytes
import cmp
import fmt
import maps
import slices
import sort
import strings
import text.template
import unicode
import simd.archsimd._gen.sgutil
import iter

struct SimdType {
    export name: string,
    export lanes: integer,
    export base: string,
    export fields: string,
    export type: string,
    export vector_counterpart: string,
    export reshaped_vector_with_and_or: string,
    export size: integer,
    export has_not: boolean,
}

export function (x: SimdType).elem_bits() -> integer {
    return x.size / x.lanes
}

export function (x: &SimdType).name_() -> string {
    return x.name
}

export function (x: SimdType).article() -> string {
    if strings::has_prefix(x.name, "Int") {
        return "an"
    }
    return "a"
}

// SimdType.lanes_container returns the smallest int/uint bit size that is
// large enough to hold one bit for each lane.  E.g., Mask32x4
// is 4 lanes, and a uint8 is the smallest uint that has 4 bits.
export function (x: SimdType).lanes_container() -> integer {
    if x.lanes > 64 {
        panic("too many lanes")
    }
    if x.lanes > 32 {
        return 64
    }
    if x.lanes > 16 {
        return 32
    }
    if x.lanes > 8 {
        return 16
    }
    return 8
}

// SimdType.masked_load_store_filter encodes which simd type type currently
// get masked loads/stores generated, it is used in two places,
// this forces coordination.
export function (x: SimdType).masked_load_store_filter() -> boolean {
    return x.size == 512 or (x.elem_bits() >= 32 and x.type != "mask")
}

export function (x: SimdType).intel_size_suffix() -> string {
    when x.elem_bits() is {
        8 => {
            return "B"
        }
        16 => {
            return "W"
        }
        32 => {
            return "D"
        }
        64 => {
            return "Q"
        }
    }
    panic("oops")
}

export function (x: SimdType).masked_load_doc() -> string {
    if x.size == 512 or x.elem_bits() < 32 {
        return fmt::sprintf("// Asm: VMOVDQU%d.Z, CPU Feature: AVX512", x.elem_bits())
    } else {
        return fmt::sprintf("// Asm: VMASKMOV%s, CPU Feature: AVX2", x.intel_size_suffix())
    }
}

export function (x: SimdType).masked_store_doc() -> string {
    if x.size == 512 or x.elem_bits() < 32 {
        return fmt::sprintf("// Asm: VMOVDQU%d, CPU Feature: AVX512", x.elem_bits())
    } else {
        return fmt::sprintf("// Asm: VMASKMOV%s, CPU Feature: AVX2", x.intel_size_suffix())
    }
}

export function (x: SimdType).to_bits_doc() -> string {
    if x.size == 512 or x.elem_bits() == 16 {
        return fmt::sprintf("// Asm: KMOV%s, CPU Features: AVX512", x.intel_size_suffix())
    }
    let mutable asm: string = ""
    let mutable feat: string = ""
    when x.elem_bits() is {
        8 => {
            asm = "VPMOVMSKB"
            if x.size == 256 {
                feat = "AVX2"
            } else {
                feat = "AVX"
            }
        }
        32 => {
            asm = "VMOVMSKPS"
            feat = "AVX"
        }
        64 => {
            asm = "VMOVMSKPD"
            feat = "AVX"
        }
        _ => {
            panic("unexpected ElemBits")
        }
    }
    return fmt::sprintf("// Asm: %s, CPU Features: %s", asm, feat)
}

function compare_simd_types(x: SimdType, y: SimdType) -> integer {
    {
        let c = -compare_natural(x.type, y.type)
        if c != 0 {
            return c
        }
    }
    {
        let c = compare_natural(x.base[..<3], y.base[..<3])
        if c != 0 {
            return c
        }
    }
    {
        let c = x.elem_bits() - y.elem_bits()
        if c != 0 {
            return c
        }
    }
    return x.size - y.size
}

type SimdTypeMap = {integer: [SimdType]}

struct SimdTypePair {
    export tsrc: SimdType,
    export tdst: SimdType,
}

function compare_simd_type_pairs(x: SimdTypePair, y: SimdTypePair) -> integer {
    let c = compare_simd_types(x.tsrc, y.tsrc)
    if c != 0 {
        return c
    }
    return compare_simd_types(x.tdst, y.tdst)
}

function simd_package_header() -> string {
    return generated_header() + "\n//go:build goexperiment.simd\n\npackage archsimd\n"
}

const SIMD_TYPES_TEMPLATES = "\n{{define \"sizeTmpl\"}}\n// v{{.}} is a tag type that tells the compiler that this is really {{.}}-bit SIMD\ntype v{{.}} struct {\n\t_{{.}} [0]func() // uncomparable\n}\n{{end}}\n\n{{define \"typeTmpl\"}}\n{{- if eq .Type \"mask\"}}\n// {{.Name}} is a mask for a SIMD vector of {{.Lanes}} {{.ElemBits}}-bit elements.\n{{- else}}\n// {{.Name}} is a {{.Size}}-bit SIMD vector of {{.Lanes}} {{.Base}}s.\n{{- end}}\ntype {{.Name}} struct {\n{{.Fields}}\n}\n\n{{end}}\n"

const SIMD_FEATURES_TEMPLATE = "\nimport \"internal/cpu\"\n\ntype X86Features struct {}\n\nvar X86 X86Features\n\n{{range .}}\n{{$f := .}}\n{{- if eq .Feature \"AVX512\"}}\n// {{.Feature}} returns whether the CPU supports the AVX512F+CD+BW+DQ+VL features.\n//\n// These five CPU features are bundled together, and no use of AVX-512\n// is allowed unless all of these features are supported together.\n// Nearly every CPU that has shipped with any support for AVX-512 has\n// supported all five of these features.\n{{- else -}}\n// {{.Feature}} returns whether the CPU supports the {{.Feature}} feature.\n{{- end}}\n{{- if ne .ImpliesAll \"\"}}\n//\n// If it returns true, then the CPU also supports {{.ImpliesAll}}.\n{{- end}}\n//\n// {{.Feature}} is defined on all GOARCHes, but will only return true on\n// GOARCH {{.GoArch}}.\nfunc ({{.FeatureVar}}Features) {{.Feature}}() bool {\n{{- if .Virtual}}\n\treturn {{range $i, $dep := .Implies}}{{if $i}} && {{end}}cpu.{{$f.FeatureVar}}.Has{{$dep}}{{end}}\n{{- else}}\n\treturn cpu.{{.FeatureVar}}.Has{{.Feature}}\n{{- end}}\n}\n{{end}}\n"

const SIMD_LOAD_STORE_TEMPLATE = "\n// Len returns the number of elements in {{.Article}} {{.Name}}.\nfunc (x {{.Name}}) Len() int { return {{.Lanes}} }\n\n// Load{{.Name}}Array loads {{.Article}} {{.Name}} from an array.\n//\n//go:noescape\nfunc Load{{.Name}}Array(y *[{{.Lanes}}]{{.Base}}) {{.Name}}\n\n// StoreArray stores {{.Article}} {{.Name}} to an array.\n//\n//go:noescape\nfunc (x {{.Name}}) StoreArray(y *[{{.Lanes}}]{{.Base}})\n"

const SIMD_MASK_FROM_VAL_TEMPLATE = "\n// {{.Name}}FromBits constructs a {{.Name}} from a bitmap value, where 1 means set for the indexed element, 0 means unset.\n{{- if ne .Lanes .LanesContainer}}\n// Only the lower {{.Lanes}} bits of y are used.\n{{- end}}\n//\n// Asm: KMOV{{.IntelSizeSuffix}}, CPU Feature: AVX512\nfunc {{.Name}}FromBits(y uint{{.LanesContainer}}) {{.Name}}\n\n// ToBits constructs a bitmap from a {{.Name}}, where 1 means set for the indexed element, 0 means unset.\n{{- if ne .Lanes .LanesContainer}}\n// Only the lower {{.Lanes}} bits of y are used.\n{{- end}}\n//\n{{.ToBitsDoc}}\nfunc (x {{.Name}}) ToBits() uint{{.LanesContainer}}\n"

const SIMD_MASKED_LOAD_STORE_TEMPLATE = "\n// StoreArrayMasked stores {{.Article}} {{.Name}} to an array,\n// at those elements enabled by mask.\n//\n{{.MaskedStoreDoc}}\n//\n//go:noescape\nfunc (x {{.Name}}) StoreArrayMasked(y *[{{.Lanes}}]{{.Base}}, mask Mask{{.ElemBits}}x{{.Lanes}})\n"

// Helper type to make template map initialization less repetitive
// (and also remove a chance for errors.)
struct StubTemplateMap {
    export insert_map: sgutil::InsertMap<string, &template::Template>,
}

export function (self_recv: &StubTemplateMap).all() -> iter::Seq2<string, &template::Template> {
    return self_recv.insert_map.all()
}

export function (self_recv: &StubTemplateMap).compare(a: string, b: string) -> integer {
    return self_recv.insert_map.compare(a, b)
}

export function (self_recv: &StubTemplateMap).contains(key: string) -> boolean {
    return self_recv.insert_map.contains(key)
}

export function (self_recv: &StubTemplateMap).get(key: string) -> &template::Template {
    return self_recv.insert_map.get(key)
}

export function (self_recv: &StubTemplateMap).get_ok(key: string) -> (&template::Template, boolean) {
    return self_recv.insert_map.get_ok(key)
}

export function (self_recv: &StubTemplateMap).keys() -> iter::Seq<string> {
    return self_recv.insert_map.keys()
}

export function (self_recv: &StubTemplateMap).put(key: string, val: &template::Template) -> (&template::Template, boolean) {
    return self_recv.insert_map.put(key, val)
}

export function (self_recv: &StubTemplateMap).values() -> iter::Seq<&template::Template> {
    return self_recv.insert_map.values()
}

// StubTemplateMap.add creates a template named "name" after appending "\n" to the
// template, and returns the input so that additions may be chained.
// This helps make template initialization easy to order and easy to read.
export function (mutable rtm: &StubTemplateMap).add(name: string, mutable templ: string) -> &StubTemplateMap {
    templ = "\n" + templ + "\n"
    let ct = sgutil::template_named(name, templ)
    rtm.insert_map.put(name, ct)
    return rtm
}

let mutable stub_templates = &StubTemplateMap {}

function init() {
    let mutable st = stub_templates
    st.add("op1", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}() {{.GoType}}")
    st.add("op2", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}({{.Op1NameAndType \"y\"}}) {{.GoType}}")
    st.add("op2_21", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op0NameAndType \"y\"}}) {{.GoType}}")
    st.add("op2_21Type1", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op0NameAndType \"y\"}}) {{.GoType}}")
    st.add("op3", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}({{.Op1NameAndType \"y\"}}, {{.Op2NameAndType \"z\"}}) {{.GoType}}")
    st.add("op3_31Zero3", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op2NameAndType \"x\"}}) {{.Go}}({{.Op1NameAndType \"y\"}}) {{.GoType}}")
    st.add("op3_21", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op0NameAndType \"y\"}}, {{.Op2NameAndType \"z\"}}) {{.GoType}}")
    st.add("op3_21Type1", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op0NameAndType \"y\"}}, {{.Op2NameAndType \"z\"}}) {{.GoType}}")
    st.add("op3_231Type1", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op2NameAndType \"y\"}}, {{.Op0NameAndType \"z\"}}) {{.GoType}}")
    st.add("op2VecAsScalar", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}({{.Op1Name \"y\"}} uint{{(index .In 1).TreatLikeAScalarOfSize}}) {{(index .Out 0).Go}}")
    st.add("op2ImmVecAsScalar", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// {{.ImmName}} results in better performance when it's a constant, a non-constant value will be translated into a jump table.\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op2NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, v float{{(index .In 3).ElemBits}}) {{(index .Out 0).Go}}")
    st.add("op3VecAsScalar", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}({{.Op1Name \"y\"}} uint{{(index .In 1).TreatLikeAScalarOfSize}}, {{.Op2NameAndType \"z\"}}) {{(index .Out 0).Go}}")
    st.add("op4", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op0NameAndType \"x\"}}) {{.Go}}({{.Op1NameAndType \"y\"}}, {{.Op2NameAndType \"z\"}}, {{.Op3NameAndType \"u\"}}) {{.GoType}}")
    st.add("op4_231Type1", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op2NameAndType \"y\"}}, {{.Op0NameAndType \"z\"}}, {{.Op3NameAndType \"u\"}}) {{.GoType}}")
    st.add("op4_31", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op2NameAndType \"x\"}}) {{.Go}}({{.Op1NameAndType \"y\"}}, {{.Op0NameAndType \"z\"}}, {{.Op3NameAndType \"u\"}}) {{.GoType}}")
    st.add("op1Imm", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}) {{.GoType}}")
    st.add("op1Imm8", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}) {{.GoType}}")
    st.add("op2Imm", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}) {{.GoType}}")
    st.add("op2Imm8", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}) {{.GoType}}")
    st.add("op1Imm8_rotate", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// Emulated\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}(dist uint64) {{.GoType}}")
    st.add("op2Imm8_2I", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op2NameAndType \"y\"}}, {{.ImmName}} {{.ImmType}}) {{.GoType}}")
    st.add("op2Imm_2I", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op2NameAndType \"y\"}}, {{.ImmName}} {{.ImmType}}) {{.GoType}}")
    st.add("op2Imm8_II", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// {{.ImmName}} should be between 0 and 3, inclusive; other values may result in a runtime panic.\n//\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}) {{.GoType}}")
    st.add("op2Imm8_SHA1RNDS4", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}) {{.GoType}}")
    st.add("op3Imm8", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}, {{.Op3NameAndType \"z\"}}) {{.GoType}}")
    st.add("op3Imm8_2I", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.Op2NameAndType \"y\"}}, {{.ImmName}} {{.ImmType}}, {{.Op3NameAndType \"z\"}}) {{.GoType}}")
    st.add("op4Imm8", "{{if .Documentation}}{{.Documentation}}\n//{{end}}\n// A non-constant value of {{.ImmName}} may result in significantly worse performance for this operation.\n//\n// Asm: {{.Asm}}, CPU Feature: {{.CPUFeature}}\nfunc ({{.Op1NameAndType \"x\"}}) {{.Go}}({{.ImmName}} {{.ImmType}}, {{.Op2NameAndType \"y\"}}, {{.Op3NameAndType \"z\"}}, {{.Op4NameAndType \"u\"}}) {{.GoType}}")
    st.add("mask", "// To{{.VectorCounterpart}} converts from {{.Name}} to {{.VectorCounterpart}}.\n// If element i in the mask is \"true\", all bits in element i of the resulting\n// vector will be set.\nfunc (from {{.Name}}) To{{.VectorCounterpart}}() (to {{.VectorCounterpart}})\n\n// asMask converts from {{.VectorCounterpart}} to {{.Name}}.\nfunc (from {{.VectorCounterpart}}) asMask() (to {{.Name}})\n\nfunc (x {{.Name}}) And(y {{.Name}}) {{.Name}}\n\nfunc (x {{.Name}}) Or(y {{.Name}}) {{.Name}}\n{{if .HasNot}}\nfunc (x {{.Name}}) Not() {{.Name}}\n{{end}}")
}

// parse_simd_types groups go simd types by their vector sizes, and
// returns a map whose key is the vector size, value is the simd type.
function parse_simd_types(ops: [Operation]) -> SimdTypeMap {
    let mutable ret = ({integer: [SimdType]})::new()
    let mutable seen = ({string: struct {}})::new()
    let process_arg = function(arg: Operand) {
        if arg.class == "immediate" or arg.class == "greg" {
            return
        }
        {
            let (_, ok) = seen[*arg.go]
            if ok {
                return
            }
        }
        seen[*arg.go] = struct {}
        let lanes = *arg.lanes
        let base = fmt::sprintf("%s%d", *arg.base, *arg.elem_bits)
        let tag_field_name_s = fmt::sprintf("%sx%d", base, lanes)
        let tag_field_s = fmt::sprintf("%s v%d", tag_field_name_s, *arg.bits)
        let val_field_s = fmt::sprintf("vals%s[%d]%s", strings::repeat(" ", tag_field_name_s.length() - 3), lanes, base)
        let fields = fmt::sprintf("\t%s\n\t%s", tag_field_s, val_field_s)
        let has_not = current_arch().arch == "arm64"
        if arg.class == "mask" {
            let vector_counterpart = strings::replace_all(*arg.go, "Mask", "Int")
            let reshaped_vector_with_and_or = fmt::sprintf("Int32x%d", *arg.bits / 32)
            ret[*arg.bits] = ret[*arg.bits].appending(SimdType {
                name: *arg.go,
                lanes: lanes,
                base: base,
                fields: fields,
                type: arg.class,
                vector_counterpart: vector_counterpart,
                reshaped_vector_with_and_or: reshaped_vector_with_and_or,
                size: *arg.bits,
                has_not: has_not,
            })
            {
                let (_, ok) = seen[vector_counterpart]
                if not ok {
                    seen[vector_counterpart] = struct {}
                    ret[*arg.bits] = ret[*arg.bits].appending(SimdType {
                        name: vector_counterpart,
                        lanes: lanes,
                        base: base,
                        fields: fields,
                        type: "vreg",
                        vector_counterpart: "",
                        reshaped_vector_with_and_or: "",
                        size: *arg.bits,
                        has_not: has_not,
                    })
                }
            }
        } else {
            ret[*arg.bits] = ret[*arg.bits].appending(SimdType {
                name: *arg.go,
                lanes: lanes,
                base: base,
                fields: fields,
                type: arg.class,
                vector_counterpart: "",
                reshaped_vector_with_and_or: "",
                size: *arg.bits,
                has_not: has_not,
            })
        }
    }
    for op in ops {
        for arg in op.in {
            process_arg(arg)
        }
        for arg in op.raw_operation.out {
            process_arg(arg)
        }
    }
    for v in ret.values() {
        slices::sort_func(v, compare_simd_types)
    }
    return ret
}

function v_convert_from_type_map(type_map: SimdTypeMap) -> [SimdTypePair] {
    let mutable v = ([SimdTypePair])::with_length(0)
    for (_, ts) in type_map {
        for (i, tsrc) in ts {
            for (j, tdst) in ts {
                if i != j and tsrc.type == tdst.type and tsrc.type == "vreg" and tsrc.lanes > 1 and tdst.lanes > 1 {
                    v = v.appending(SimdTypePair { tsrc: tsrc, tdst: tdst })
                }
            }
        }
    }
    slices::sort_func(v, compare_simd_type_pairs)
    return v
}

function masks_from_type_map(type_map: SimdTypeMap) -> [SimdType] {
    let mutable m = ([SimdType])::with_length(0)
    for (_, ts) in type_map {
        for tsrc in ts {
            if tsrc.type == "mask" {
                m = m.appending(tsrc)
            }
        }
    }
    slices::sort_func(m, compare_simd_types)
    return m
}

function types_from_type_map(type_map: SimdTypeMap) -> [SimdType] {
    let mutable m = ([SimdType])::with_length(0)
    for (_, ts) in type_map {
        for tsrc in ts {
            if tsrc.lanes > 1 {
                m = m.appending(tsrc)
            }
        }
    }
    slices::sort_func(m, compare_simd_types)
    return m
}

// write_simd_types generates the simd vector types into a bytes.Buffer
function write_simd_types(type_map: SimdTypeMap) -> &bytes::Buffer {
    let mutable t = template_of(SIMD_TYPES_TEMPLATES, "types_amd64")
    let mutable load_store = template_of(SIMD_LOAD_STORE_TEMPLATE, "loadstore_amd64")
    let mutable masked_load_store = template_of(SIMD_MASKED_LOAD_STORE_TEMPLATE, "maskedloadstore_amd64")
    let mutable mask_from_val = template_of(SIMD_MASK_FROM_VAL_TEMPLATE, "maskFromVal_amd64")
    let mutable buffer = &bytes::Buffer {}
    buffer.write_string(simd_package_header())
    let mutable sizes = ([integer])::with_capacity(type_map.length())
    for (size, types) in type_map {
        slices::sort_func(types, compare_simd_types)
        sizes = sizes.appending(size)
    }
    sort::ints(sizes)
    for size in sizes {
        if size <= 64 {
            continue
        }
        {
            let err = t.execute_template(buffer, "sizeTmpl", size)
            if err != nil {
                panic(fmt::errorf("failed to execute size template for size %d: %w", size, err))
            }
        }
        for type_def in type_map[size] {
            if type_def.lanes == 1 {
                continue
            }
            {
                let err = t.execute_template(buffer, "typeTmpl", type_def)
                if err != nil {
                    panic(fmt::errorf("failed to execute type template for type %s: %w", type_def.name, err))
                }
            }
            if type_def.type != "mask" {
                {
                    let err = load_store.execute_template(buffer, "loadstore_amd64", type_def)
                    if err != nil {
                        panic(fmt::errorf("failed to execute loadstore template for type %s: %w", type_def.name, err))
                    }
                }
                if current_arch().arch == "amd64" and type_def.masked_load_store_filter() {
                    {
                        let err = masked_load_store.execute_template(buffer, "maskedloadstore_amd64", type_def)
                        if err != nil {
                            panic(fmt::errorf("failed to execute maskedloadstore template for type %s: %w", type_def.name, err))
                        }
                    }
                }
            } else {
                if current_arch().arch != "arm64" {
                    {
                        let err = mask_from_val.execute_template(buffer, "maskFromVal_amd64", type_def)
                        if err != nil {
                            panic(fmt::errorf("failed to execute maskFromVal template for type %s: %w", type_def.name, err))
                        }
                    }
                }
            }
        }
    }
    return buffer
}

struct GoarchFeatures {
    feature_var: string,
    features: {string: FeatureInfo},
}

struct FeatureInfo {
    export implies: [string],
    export virtual: boolean,
}

// goarch_feature_info maps from GOARCH to CPU feature to additional information
// about that feature. Not all features need to be in this map.
let mutable goarch_feature_info = ({string: GoarchFeatures})::new()

function register_feature_info(go_arch: string, features: GoarchFeatures) {
    goarch_feature_info[go_arch] = features
}

function feature_implies(goarch: string, base: string) -> string {
    let mutable list: [string] = nil
    let mutable visit: (string) -> unit = nil
    visit = function(f: string) {
        list = list.appending(f)
        for dep in goarch_feature_info[goarch].features[f].implies {
            visit(dep)
        }
    }
    visit(base)
    list = list[1..]
    slices::reverse(list)
    when list.length() is {
        0 => {
            return ""
        }
        1 => {
            return list[0]
        }
        2 => {
            return list[0] + " and " + list[1]
        }
        _ => {
            list[list.length() - 1] = "and " + list[list.length() - 1]
            return strings::join(list, ", ")
        }
    }
}

function write_simd_features(ops: [Operation]) -> &bytes::Buffer {
    // Gather all features
    struct FeatureKey {
        export go_arch: string,
        export feature: string,
    }
    let mutable feature_set = ({FeatureKey: struct {}})::new()
    for op in ops {
        for feature in strings::split_seq(op.raw_operation.cpu_feature, ",") {
            feature = strings::trim_space(feature)
            feature_set[FeatureKey { go_arch: op.raw_operation.go_arch, feature: feature }] = struct {}
        }
    }
    let feature_keys = slices::sorted_func(maps::keys(feature_set), function(a: FeatureKey, b: FeatureKey) -> integer {
        {
            let c = cmp::compare(a.go_arch, b.go_arch)
            if c != 0 {
                return c
            }
        }
        return compare_natural(a.feature, b.feature)
    })
    // TODO: internal/cpu doesn't enforce these at all. You can even do
    // GODEBUG=cpu.avx=off and it will happily turn off AVX without turning off
    // AVX2. We need to push these dependencies into it somehow.
    struct Feature {
        export feature_key: FeatureKey,
        export feature_var: string,
        export virtual: boolean,
        export implies: [string],
        export implies_all: string,
    }
    let mutable features: [Feature] = nil
    for k in feature_keys {
        let feature_var = goarch_feature_info[k.go_arch].feature_var
        let fi = goarch_feature_info[k.go_arch].features[k.feature]
        features = features.appending(Feature {
            feature_key: k,
            feature_var: feature_var,
            virtual: fi.virtual,
            implies: fi.implies,
            implies_all: feature_implies(k.go_arch, k.feature),
        })
    }
    let mutable t = template_of(SIMD_FEATURES_TEMPLATE, "features")
    let mutable buffer = &bytes::Buffer {}
    buffer.write_string(simd_package_header())
    {
        let err = t.execute(buffer, features)
        if err != nil {
            panic(fmt::errorf("failed to execute features template: %w", err))
        }
    }
    return buffer
}

// write_simd_stubs returns two bytes.Buffers containing the declarations for the public
// and internal-use vector intrinsics.
function write_simd_stubs(ops: [Operation], type_map: SimdTypeMap, do_deprecated_puns: boolean) -> (&bytes::Buffer, &bytes::Buffer) {
    let mutable f: &bytes::Buffer = nil
    let mutable f_i: &bytes::Buffer = nil
    f = &bytes::Buffer {}
    f_i = &bytes::Buffer {}
    f.write_string(simd_package_header())
    f_i.write_string(simd_package_header())
    slices::sort_func(ops, compare_operations)
    for (i, op) in ops {
        if op.raw_operation.no_types != nil and *op.raw_operation.no_types == "true" {
            continue
        }
        if op.skip_masked_method() {
            continue
        }
        let (idx_vec_as_scalar, err) = check_vec_as_scalar(op)
        if err != nil {
            panic(err)
        }
        {
            let (mutable s, op, err) = classify_op(op)
            if err == nil {
                if op.raw_operation.no_generic_ops != nil and *op.raw_operation.no_generic_ops == "true" {
                    continue
                }
                if idx_vec_as_scalar != -1 {
                    if s == "op2" or s == "op3" or s == "op2Imm" {
                        s += "VecAsScalar"
                    } else {
                        panic(fmt::errorf("simdgen only supports op2, op2Imm or op3, not %s with TreatLikeAScalarOfSize", s))
                    }
                }
                if i == 0 or op.go != ops[i - 1].go {
                    if unicode::is_upper((op.go as [character])[0]) {
                        fmt::fprintf(f, "\n/* %s */\n", op.go)
                    } else {
                        fmt::fprintf(f_i, "\n/* %s */\n", op.go)
                    }
                }
                let mutable tpl = stub_templates.insert_map.get(s)
                if tpl == nil {
                    panic(fmt::errorf("template %s not found", s))
                }
                if unicode::is_upper((op.go as [character])[0]) {
                    {
                        let err = tpl.execute(f, op)
                        if err != nil {
                            panic(fmt::errorf("failed to execute template %s for op %v: %w", s, op, err))
                        }
                    }
                } else {
                    {
                        let err = tpl.execute(f_i, op)
                        if err != nil {
                            panic(fmt::errorf("failed to execute template %s for op %v: %w", s, op, err))
                        }
                    }
                }
            } else {
                panic(fmt::errorf("failed to classify op %v: %w", op.go, err))
            }
        }
    }
    let vector_conversions = v_convert_from_type_map(type_map)
    for conv in vector_conversions {
        let from = &conv.tsrc
        let to = &conv.tdst
        if do_deprecated_puns {
            {
                let err = sgutil::as_op.execute(f, sgutil::conversion(from, to))
                if err != nil {
                    panic(fmt::errorf("failed to execute vectorConversion template: %w", err))
                }
            }
        }
        if from.name[0] != 'U' and to.name[0] != 'U' {
            continue
        }
        if from.lanes != to.lanes and (from.name[0] != 'U' or to.name[0] != 'U') {
            continue
        }
        when to.name[0] is {
            'F' => {
                sgutil::to_floats_dcl.execute(f, sgutil::conversion(from, to))
                sgutil::to_bits_dcl.execute(f, sgutil::conversion(to, from))
            }
            'I' => {
                sgutil::to_ints_dcl.execute(f, sgutil::conversion(from, to))
                sgutil::to_bits_dcl.execute(f, sgutil::conversion(to, from))
            }
            'U' => {
                if from.name[0] != 'U' {
                    continue
                }
                sgutil::reshape_dcl.execute(f, sgutil::conversion(from, to))
            }
            _ => {
                panic("unexpected type in reinterpret-declaration")
            }
        }
    }
    let masks = masks_from_type_map(type_map)
    for mask in masks {
        let mutable tpl = stub_templates.insert_map.get("mask")
        if tpl == nil {
            panic(fmt::errorf("template mask not found"))
        }
        {
            let err = tpl.execute(f, mask)
            if err != nil {
                panic(fmt::errorf("failed to execute mask template for mask %s: %w", mask.name, err))
            }
        }
    }
    return (f, f_i)
}
