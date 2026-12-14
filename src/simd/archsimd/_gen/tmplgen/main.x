// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/tmplgen/main.go
module main

import bufio
import bytes
import flag
import fmt
import go.format
import io
import os
import simd.archsimd._gen.sgutil
import strings
import text.template

type ResultTypeFunc = (string, integer, integer) -> (string, integer, integer)

// Shapes describes a combination of vector widths and various element types
struct Shapes {
    vecs: [integer],
    ints: [integer],
    uints: [integer],
    floats: [integer],
    output: ResultTypeFunc,
}

// ShapeAndTemplate is a template and the set of shapes on which it will be expanded
struct ShapeAndTemplate {
    s: &Shapes,
    t: &template::Template,
}

export function map<T, U>(f: (T) -> U, in: [T]) -> [U] {
    let mutable x = ([U])::with_length(in.length())
    for (i, v) in in {
        x[i] = f(v)
    }
    return x
}

// ShapeFilter specifies how helper templates are filtered based on their size.
// It applies to both input and output vector shapes.
type ShapeFilter = integer

const FILTER_ALL: ShapeFilter = 0

const FILTER_SMALL_ONLY: ShapeFilter = 1

const FILTER_LARGE: ShapeFilter = 2

function (sat: ShapeAndTemplate).target(out_type: string, width: integer) -> ShapeAndTemplate {
    let mutable new_sat = sat
    let mutable new_shape = *sat.s
    new_shape.output = function(t: string, w: integer, c: integer) -> (string, integer, integer) {
        let mutable oc: integer = 0
        oc = c
        if width * c > 512 {
            oc = 512 / width
        } else if width * c < 128 {
            oc = 128 / width
        }
        return (out_type, width, oc)
    }
    new_sat.s = &new_shape
    return new_sat
}

// ShapeAndTemplate.arm64_target is like target but caps output at 128 bits (ARM64 NEON has no wider vectors).
function (sat: ShapeAndTemplate).arm64_target(out_type: string, width: integer) -> ShapeAndTemplate {
    let mutable new_sat = sat
    let mutable new_shape = *sat.s
    new_shape.output = function(t: string, w: integer, c: integer) -> (string, integer, integer) {
        let mutable oc: integer = 0
        oc = c
        if width * c > 128 {
            oc = 128 / width
        } else if width * c < 128 {
            oc = 128 / width
        }
        return (out_type, width, oc)
    }
    new_sat.s = &new_shape
    return new_sat
}

function (sat: ShapeAndTemplate).target_fixed(out_type: string, width: integer, count: integer) -> ShapeAndTemplate {
    let mutable new_sat = sat
    let mutable new_shape = *sat.s
    new_shape.output = function(t: string, w: integer, c: integer) -> (string, integer, integer) {
        return (out_type, width, count)
    }
    new_sat.s = &new_shape
    return new_sat
}

function (s: &Shapes).for_all_shapes(f: (integer, string, string, integer, integer, io::Writer) -> unit, out: io::Writer) {
    let vecs = s.vecs
    let ints = s.ints
    let uints = s.uints
    let floats = s.floats
    let mutable seq = 0
    for v in vecs {
        for w in ints {
            let c = v / w
            f(seq, "int", "Int", w, c, out)
            seq += 1
        }
        for w in uints {
            let c = v / w
            f(seq, "uint", "Uint", w, c, out)
            seq += 1
        }
        for w in floats {
            let c = v / w
            f(seq, "float", "Float", w, c, out)
            seq += 1
        }
    }
}

let all_shapes = &Shapes { vecs: [128, 256, 512], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64], floats: [32, 64] }

let mutable int_shapes = &Shapes { vecs: [128, 256, 512], ints: [8, 16, 32, 64] }

let uint_shapes = &Shapes { vecs: [128, 256, 512], uints: [8, 16, 32, 64] }

let float_shapes = &Shapes { vecs: [128, 256, 512], floats: [32, 64] }

let integer_shapes = &Shapes { vecs: [128, 256, 512], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64] }

let avx512_shapes = &Shapes { vecs: [512], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64], floats: [32, 64] }

let avx2_shapes = &Shapes { vecs: [128, 256], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64], floats: [32, 64] }

let avx2_masked_load_shapes = &Shapes { vecs: [128, 256], ints: [32, 64], uints: [32, 64], floats: [32, 64] }

// arm64_shapes defines the SIMD shapes for ARM64 NEON (128-bit only)
let arm64_shapes = &Shapes { vecs: [128], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64], floats: [32, 64] }

// arm64_integer_shapes defines ARM64 NEON integer shapes (128-bit only, no float)
let arm64_integer_shapes = &Shapes { vecs: [128], ints: [8, 16, 32, 64], uints: [8, 16, 32, 64] }

let arm64_int_shapes = &Shapes { vecs: [128], ints: [8, 16, 32, 64] }

// arm64_reduce_integer_shapes defines ARM64 NEON integer shapes that support horizontal reduce (no 64-bit).
let arm64_reduce_integer_shapes = &Shapes { vecs: [128], ints: [8, 16, 32], uints: [8, 16, 32] }

// arm64_reduce_all_shapes includes float32 in addition to integer reduce shapes.
let arm64_reduce_all_shapes = &Shapes { vecs: [128], ints: [8, 16, 32], uints: [8, 16, 32], floats: [32] }

// arm64_uint_to_int_shapes maps unsigned shapes to signed output type for mixed-type shift helpers.
// The output function maps uint→int so templates can use OVType/OEtype for the second operand type.
let arm64_uint_to_int_shapes = &Shapes { vecs: [128], uints: [8, 16, 32, 64], output: function(t: string, w: integer, c: integer) -> (string, integer, integer) {
    return ("int", w, c)
} }

let avx2_small_load_pun_shapes = &Shapes { vecs: [256], uints: [8, 16] }

let unary_flaky = &Shapes { vecs: [128, 256, 512], floats: [32, 64] }

let ternary_flaky = &Shapes { vecs: [128, 256, 512], floats: [32, 64] }

let avx2_signed_comparisons = &Shapes { vecs: [128, 256], ints: [8, 16, 32, 64] }

let avx2_unsigned_comparisons = &Shapes { vecs: [128, 256], uints: [8, 16, 32, 64] }

// The shift-all shapes are for rotate emulation
let amd_int_shift_all_shapes = &Shapes { vecs: [128, 256, 512], ints: [16, 32, 64] }

let amd_uint_shift_all_shapes = &Shapes { vecs: [128, 256, 512], uints: [16, 32, 64] }

let neon_int_shift_all_shapes = &Shapes { vecs: [128], ints: [8, 16, 32, 64] }

let neon_uint_shift_all_shapes = &Shapes { vecs: [128], uints: [8, 16, 32, 64] }

struct TemplateData {
    export v_type: string,
    export a_or_an: string,
    export e_width: integer,
    export vwidth: integer,
    export count: integer,
    export wx_c: string,
    export bx_c: string,
    export base: string,
    export etype: string,
    export ox_ff: string,
    export ov_type: string,
    export o_etype: string,
    export oe_type: string,
    export o_count: integer,
}

export function (t: TemplateData).as128_bit_vec() -> string {
    return fmt::sprintf("%s%dx%d", t.base, t.e_width, 128 / t.e_width)
}

function one_template(mutable t: &template::Template, base_type: string, width: integer, count: integer, out: io::Writer, rtf: ResultTypeFunc, filter: ShapeFilter) {
    let b = width * count
    if b < 128 or b > 512 {
        return
    }
    let mutable ot = base_type
    let mutable ow = width
    let mutable oc = count
    if rtf != nil {
        (ot, ow, oc) = rtf(ot, ow, oc)
        if ow * oc > 512 or ow * oc < 128 or ow < 8 or ow > 64 {
            return
        }
        if ot == "float" and ow < 32 {
            return
        }
        if ot == base_type and ow == width and oc == count and strings::contains(t.name(), "convert_helpers") {
            return
        }
    }
    let ob = ow * oc
    let is_small = b <= 128 and ob <= 128
    when filter is {
        FILTER_SMALL_ONLY => {
            if not is_small {
                return
            }
        }
        FILTER_LARGE => {
            if is_small {
                return
            }
        }
    }
    let ov_type = fmt::sprintf("%s%dx%d", strings::to_upper(ot[..<1]) + ot[1..], ow, oc)
    let oe_type = fmt::sprintf("%s%d", ot, ow)
    let o_e_type = fmt::sprintf("%s%d", strings::to_upper(ot[..<1]) + ot[1..], ow)
    let wxc = fmt::sprintf("%dx%d", width, count)
    let base_type_1 = strings::to_upper(base_type[..<1]) + base_type[1..]
    let v_type = fmt::sprintf("%s%s", base_type_1, wxc)
    let e_type = fmt::sprintf("%s%d", base_type, width)
    let bxc = fmt::sprintf("%dx%d", 8, count * width / 8)
    let mutable a_or_an = "a"
    if strings::contains("aeiou", base_type[..<1]) {
        a_or_an = "an"
    }
    let ox_ff = fmt::sprintf("0x%x", ((1 << count) - 1) as uint64)
    let err = t.execute(out, TemplateData {
        v_type: v_type,
        a_or_an: a_or_an,
        e_width: width,
        vwidth: b,
        count: count,
        wx_c: wxc,
        bx_c: bxc,
        base: base_type_1,
        etype: e_type,
        ox_ff: ox_ff,
        ov_type: ov_type,
        o_etype: oe_type,
        o_count: oc,
        oe_type: o_e_type,
    })
    if err != nil {
        panic(fmt::errorf("template execute failed, %v", err))
    }
}

// ShapeAndTemplate.for_templates expands the template sat.t for each shape
// in sat.s, writing to out.
function (sat: ShapeAndTemplate).for_templates(out: io::Writer, filter: ShapeFilter) {
    let t = sat.t
    let s = sat.s
    let vecs = s.vecs
    let ints = s.ints
    let uints = s.uints
    let floats = s.floats
    for v in vecs {
        for w in ints {
            let c = v / w
            one_template(t, "int", w, c, out, sat.s.output, filter)
        }
        for w in uints {
            let c = v / w
            one_template(t, "uint", w, c, out, sat.s.output, filter)
        }
        for w in floats {
            let c = v / w
            one_template(t, "float", w, c, out, sat.s.output, filter)
        }
    }
}

function prologue(s: string, ba: string, out: io::Writer) {
    fmt::fprintf(out, "// Code generated by '%s'; DO NOT EDIT.\n\n//go:build goexperiment.simd\n\npackage archsimd\n\n", s)
}

function ssa_prologue(s: string, out: io::Writer) {
    fmt::fprintf(out, "// Code generated by '%s'; DO NOT EDIT.\n\npackage ssa\n\n", s)
}

function unsafe_prologue(s: string, ba: string, out: io::Writer) {
    fmt::fprintf(out, "// Code generated by '%s'; DO NOT EDIT.\n\n//go:build goexperiment.simd\n\npackage archsimd\n\nimport \"unsafe\"\n\n", s)
}

function test_prologue(t: string, s: string, ba: string, out: io::Writer) {
    fmt::fprintf(out, "// Code generated by '%s'; DO NOT EDIT.\n\n//go:build goexperiment.simd && %s\n\n// This file contains functions testing %s.\n// Each function in this file is specialized for a\n// particular simd type <BaseType><Width>x<Count>.\n\npackage simd_test\n\nimport (\n\t\"simd/archsimd\"\n\t\"testing\"\n)\n\n", s, ba, t)
}

function curry_test_prologue(t: string) -> (string, string, io::Writer) -> unit {
    return function(s: string, ba: string, out: io::Writer) {
        test_prologue(t, s, ba, out)
    }
}

function template_of(name: string, temp: string) -> ShapeAndTemplate {
    return ShapeAndTemplate { s: all_shapes, t: template::must(template::new(name).parse(temp)) }
}

function shaped_template_of(s: &Shapes, name: string, temp: string) -> ShapeAndTemplate {
    return ShapeAndTemplate { s: s, t: template::must(template::new(name).parse(temp)) }
}

const SLICE_TEMPLATE_TEXT = "\n// Load{{.VType}} loads {{.AOrAn}} {{.VType}} from a slice of elements.\n// If s does not have at least {{.Count}} elements, it panics.\nfunc Load{{.VType}}(s []{{.Etype}}) {{.VType}} {\n\treturn Load{{.VType}}Array((*[{{.Count}}]{{.Etype}})(s))\n}\n\n// Store stores the elements of x into a slice.\n// If s does not have at least {{.Count}} elements, it panics.\nfunc (x {{.VType}}) Store(s []{{.Etype}}) {\n\tx.StoreArray((*[{{.Count}}]{{.Etype}})(s))\n}\n"

let slice_template = template_of("slice", SLICE_TEMPLATE_TEXT)

let slice_template_arm64 = shaped_template_of(arm64_shapes, "arm64_slice", SLICE_TEMPLATE_TEXT)

const UNARY_TEST_TEMPLATE = "\n// test{{.VType}}Unary tests the simd unary method f against the expected behavior generated by want\nfunc test{{.VType}}Unary(t *testing.T, f func(_ archsimd.{{.VType}}) archsimd.{{.VType}}, want func(_ []{{.Etype}}) []{{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a).Store(g)\n\t\tw := want(x)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x)})\n\t})\n}\n"

let unary_template = template_of("unary_helpers", UNARY_TEST_TEMPLATE)

let unary_template_arm64 = shaped_template_of(arm64_shapes, "arm64_unary_helpers", UNARY_TEST_TEMPLATE)

let unary_flaky_template = shaped_template_of(unary_flaky, "unary_flaky_helpers", "\n// test{{.VType}}UnaryFlaky tests the simd unary method f against the expected behavior generated by want,\n// but using a flakiness parameter because we haven't exactly figured out how simd floating point works\nfunc test{{.VType}}UnaryFlaky(t *testing.T, f func(x archsimd.{{.VType}}) archsimd.{{.VType}}, want func(x []{{.Etype}}) []{{.Etype}}, flakiness float64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a).Store(g)\n\t\tw := want(x)\n\t\treturn checkSlicesLogInput(t, g, w, flakiness, func() {t.Helper(); t.Logf(\"x=%v\", x)})\n\t})\n}\n")

let convert_template = template_of("convert_helpers", "\n// test{{.VType}}ConvertTo{{.OEType}} tests the simd conversion method f against the expected behavior generated by want.\n// This is for count-preserving conversions, so if there is a change in size, then there is a change in vector width,\n// (extended to at least 128 bits, or truncated to at most 512 bits).\nfunc test{{.VType}}ConvertTo{{.OEType}}(t *testing.T, f func(x archsimd.{{.VType}}) archsimd.{{.OVType}}, want func(x []{{.Etype}}) []{{.OEtype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := make([]{{.OEtype}}, {{.OCount}})\n\t\tf(a).Store(g)\n\t\tw := want(x)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x)})\n\t})\n}\n")

// templates and shapes for conversion.
// TODO: this includes shapes where in and out have the same element type,
// which are not needed.
let unary_to_int8 = convert_template.target("int", 8)

let unary_to_uint8 = convert_template.target("uint", 8)

let unary_to_int16 = convert_template.target("int", 16)

let unary_to_uint16 = convert_template.target("uint", 16)

let unary_to_int32 = convert_template.target("int", 32)

let unary_to_uint32 = convert_template.target("uint", 32)

let unary_to_int64 = convert_template.target("int", 64)

let unary_to_uint64 = convert_template.target("uint", 64)

let unary_to_float32 = convert_template.target("float", 32)

let unary_to_float64 = convert_template.target("float", 64)

let convert_lo_template = shaped_template_of(all_shapes, "convert_lo_helpers", "\n// test{{.VType}}ConvertLoTo{{.OVType}} tests the simd conversion method f against the expected behavior generated by want.\n// This converts only the low {{.OCount}} elements.\nfunc test{{.VType}}ConvertLoTo{{.OVType}}(t *testing.T, f func(x archsimd.{{.VType}}) archsimd.{{.OVType}}, want func(x []{{.Etype}}) []{{.OEtype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := make([]{{.OEtype}}, {{.OCount}})\n\t\tf(a).Store(g)\n\t\tw := want(x)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x)})\n\t})\n}\n")

// templates and shapes for conversion of low elements.
// The output is fixed to 128- or 256-bits (no 512-bit, as the
// regular convertTemplate covers that).
// TODO: this includes shapes where in and out have the same element
// type or length, which are not needed.
let unary_to_int64x2 = convert_lo_template.target_fixed("int", 64, 2)

let unary_to_int64x4 = convert_lo_template.target_fixed("int", 64, 4)

let unary_to_uint64x2 = convert_lo_template.target_fixed("uint", 64, 2)

let unary_to_uint64x4 = convert_lo_template.target_fixed("uint", 64, 4)

let unary_to_int32x4 = convert_lo_template.target_fixed("int", 32, 4)

let unary_to_int32x8 = convert_lo_template.target_fixed("int", 32, 8)

let unary_to_uint32x4 = convert_lo_template.target_fixed("uint", 32, 4)

let unary_to_uint32x8 = convert_lo_template.target_fixed("uint", 32, 8)

let unary_to_int16x8 = convert_lo_template.target_fixed("int", 16, 8)

let unary_to_uint16x8 = convert_lo_template.target_fixed("uint", 16, 8)

let unary_to_float64x2 = convert_lo_template.target_fixed("float", 64, 2)

let unary_to_float64x4 = convert_lo_template.target_fixed("float", 64, 4)

const BINARY_TEST_TEMPLATE = "\n// test{{.VType}}Binary tests the simd binary method f against the expected behavior generated by want\nfunc test{{.VType}}Binary(t *testing.T, f func(_, _ archsimd.{{.VType}}) archsimd.{{.VType}}, want func(_, _ []{{.Etype}}) []{{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlicePair(t, {{.Etype}}s, n, func(x, y []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a, b).Store(g)\n\t\tw := want(x, y)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); })\n\t})\n}\n"

let binary_template = template_of("binary_helpers", BINARY_TEST_TEMPLATE)

let binary_template_arm64 = shaped_template_of(arm64_shapes, "arm64_binary_helpers", BINARY_TEST_TEMPLATE)

let shift_all_test_template = shaped_template_of(integer_shapes, "shift_all_helpers", "\n// test{{.VType}}ShiftAll tests a shift-all method (unary + scalar uint64).\nfunc test{{.VType}}ShiftAll(t *testing.T, f func(_ archsimd.{{.VType}}, _ uint64) archsimd.{{.VType}}, want func(_ []{{.Etype}}, _ uint64) []{{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t\tt.Helper()\n\t\tfor _, amt := range testShiftAllAmts {\n\t\t\ta := archsimd.Load{{.VType}}(x)\n\t\t\tg := make([]{{.Etype}}, n)\n\t\t\tf(a, amt).Store(g)\n\t\t\tw := want(x, amt)\n\t\t\tif !checkSlicesLogInput(t, g, w, 0.0, func() { t.Helper(); t.Logf(\"x=%v, amt=%d\", x, amt) }) {\n\t\t\t\treturn false\n\t\t\t}\n\t\t}\n\t\treturn true\n\t})\n}\n")

let shift_mixed_test_template_arm64 = shaped_template_of(arm64_uint_to_int_shapes, "arm64_shift_mixed_helpers", "\n// test{{.VType}}Shift tests a shift-like method where the first operand is {{.VType}}\n// and the second operand is {{.OVType}} (mixed-type shift).\nfunc test{{.VType}}Shift(t *testing.T, f func(_ archsimd.{{.VType}}, _ archsimd.{{.OVType}}) archsimd.{{.VType}}, want func(_ []{{.Etype}}, _ []{{.OEtype}}) []{{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSliceMixed(t, {{.Etype}}s, {{.OEtype}}s, n, func(x []{{.Etype}}, y []{{.OEtype}}) bool {\n\t\tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.OVType}}(y)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a, b).Store(g)\n\t\tw := want(x, y)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() { t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y) })\n\t})\n}\n")

const TERNARY_TEST_TEMPLATE_TEXT = "\n// test{{.VType}}Ternary tests the simd ternary method f against the expected behavior generated by want\nfunc test{{.VType}}Ternary(t *testing.T, f func(_, _, _ archsimd.{{.VType}}) archsimd.{{.VType}}, want func(_, _, _ []{{.Etype}}) []{{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSliceTriple(t, {{.Etype}}s, n, func(x, y, z []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tc := archsimd.Load{{.VType}}(z)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a, b, c).Store(g)\n\t\tw := want(x, y, z)\n\t\treturn checkSlicesLogInput(t, g, w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); t.Logf(\"z=%v\", z); })\n\t})\n}\n"

const TERNARY_FLAKY_TEST_TEMPLATE_TEXT = "\n// test{{.VType}}TernaryFlaky tests the simd ternary method f against the expected behavior generated by want,\n// but using a flakiness parameter because we haven't exactly figured out how simd floating point works\nfunc test{{.VType}}TernaryFlaky(t *testing.T, f func(x, y, z archsimd.{{.VType}}) archsimd.{{.VType}}, want func(x, y, z []{{.Etype}}) []{{.Etype}}, flakiness float64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSliceTriple(t, {{.Etype}}s, n, func(x, y, z []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tc := archsimd.Load{{.VType}}(z)\n\t\tg := make([]{{.Etype}}, n)\n\t\tf(a, b, c).Store(g)\n\t\tw := want(x, y, z)\n\t\treturn checkSlicesLogInput(t, g, w, flakiness, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); t.Logf(\"z=%v\", z); })\n\t})\n}\n"

let ternary_template = template_of("ternary_helpers", TERNARY_TEST_TEMPLATE_TEXT)

let ternary_flaky_template = shaped_template_of(ternary_flaky, "ternary_helpers", TERNARY_FLAKY_TEST_TEMPLATE_TEXT)

const REDUCE_TEST_TEMPLATE_TEXT = "\nfunc test{{.VType}}Reduce(t *testing.T, f func(_ archsimd.{{.VType}}) {{.Etype}}, want func(_ []{{.Etype}}) {{.Etype}}) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := f(a)\n\t\tw := want(x)\n{{- if eq .Base \"Float\" }}\n\t\tif g != w && !(math.IsNaN(float64(g)) && math.IsNaN(float64(w))) {\n{{- else}}\n\t\tif g != w {\n{{- end}}\n\t\t\tt.Errorf(\"got %v, want %v, input %v\", g, w, x)\n\t\t\treturn false\n\t\t}\n\t\treturn true\n\t})\n}\n"

let reduce_test_template_arm64 = shaped_template_of(arm64_reduce_all_shapes, "reduce_arm64_helpers", REDUCE_TEST_TEMPLATE_TEXT)

function reduce_test_prologue(s: string, ba: string, out: io::Writer) {
    fmt::fprintf(out, "// Code generated by '%s'; DO NOT EDIT.\n\n//go:build goexperiment.simd && %s\n\n// This file contains functions testing %s.\n// Each function in this file is specialized for a\n// particular simd type <BaseType><Width>x<Count>.\n\npackage simd_test\n\nimport (\n\t\"math\"\n\t\"simd/archsimd\"\n\t\"testing\"\n)\n", "tmplgen", ba, "simd reduce methods")
}

let compare_template = template_of("compare_helpers", "\n// test{{.VType}}Compare tests the simd comparison method f against the expected behavior generated by want\nfunc test{{.VType}}Compare(t *testing.T, f func(_, _ archsimd.{{.VType}}) archsimd.Mask{{.WxC}}, want func(_, _ []{{.Etype}}) []int64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlicePair(t, {{.Etype}}s, n, func(x, y []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tg := make([]int{{.EWidth}}, n)\n\t\tf(a, b).ToInt{{.WxC}}().Store(g)\n\t\tw := want(x, y)\n\t\treturn checkSlicesLogInput(t, s64(g), w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); })\n\t})\n}\n")

let compare_unary_template = shaped_template_of(float_shapes, "compare_unary_helpers", "\n// test{{.VType}}UnaryCompare tests the simd unary comparison method f against the expected behavior generated by want\nfunc test{{.VType}}UnaryCompare(t *testing.T, f func(x archsimd.{{.VType}}) archsimd.Mask{{.WxC}}, want func(x []{{.Etype}}) []int64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlice(t, {{.Etype}}s, n, func(x []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tg := make([]int{{.EWidth}}, n)\n\t\tf(a).ToInt{{.WxC}}().Store(g)\n\t\tw := want(x)\n\t\treturn checkSlicesLogInput(t, s64(g), w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x)})\n\t})\n}\n")

// TODO this has not been tested yet.
let compare_masked_template = template_of("comparemasked_helpers", "\n// test{{.VType}}CompareMasked tests the simd masked comparison method f against the expected behavior generated by want\n// The mask is applied to the output of want; anything not in the mask, is zeroed.\nfunc test{{.VType}}CompareMasked(t *testing.T,\n\tf func(_, _ archsimd.{{.VType}}, m archsimd.Mask{{.WxC}}) archsimd.Mask{{.WxC}},\n\twant func(_, _ []{{.Etype}}) []int64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlicePairMasked(t, {{.Etype}}s, n, func(x, y []{{.Etype}}, m []bool) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tk := archsimd.LoadInt{{.WxC}}(toVect[int{{.EWidth}}](m)).ToMask()\n\t\tg := make([]int{{.EWidth}}, n)\n\t\tf(a, b, k).ToInt{{.WxC}}().Store(g)\n\t\tw := want(x, y)\n\t\tfor i := range m {\n\t\t\tif !m[i] {\n\t\t\t\tw[i] = 0\n\t\t\t}\n\t\t}\n\t\treturn checkSlicesLogInput(t, s64(g), w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); t.Logf(\"m=%v\", m); })\n\t})\n}\n")

let avx512_masked_load_slice_template = shaped_template_of(avx512_shapes, "avx 512 load slice part", "\n// Load{{.VType}}Part loads a {{.VType}} from the slice s, it returns the loaded vector and the\n// number of elements loaded.\n// If s has fewer than {{.Count}} elements, the remaining elements of the vector are filled with zeroes.\n// If s has {{.Count}} or more elements, the function is equivalent to Load{{.VType}}.\nfunc Load{{.VType}}Part(s []{{.Etype}}) ({{.VType}}, int) {\n\tl := len(s)\n\tif l >= {{.Count}} {\n\t\treturn Load{{.VType}}(s), {{.Count}}\n\t}\n\tif l == 0 {\n\t\tvar x {{.VType}}\n\t\treturn x, 0\n\t}\n\tmask := Mask{{.WxC}}FromBits({{.OxFF}} >> ({{.Count}} - l))\n\treturn Load{{.VType}}Array(pa{{.VType}}(s)).Masked(mask), l\n}\n\n// StorePart stores the {{.Count}} elements of x into the slice s.\n// It stores as many elements as will fit in s.\n// If s has {{.Count}} or more elements, the method is equivalent to x.Store.\nfunc (x {{.VType}}) StorePart(s []{{.Etype}}) int {\n\tl := len(s)\n\tif l >= {{.Count}} {\n\t\tx.Store(s)\n\t\treturn {{.Count}}\n\t}\n\tif l == 0 {\n\t\treturn 0\n\t}\n\tmask := Mask{{.WxC}}FromBits({{.OxFF}} >> ({{.Count}} - l))\n\tx.StoreArrayMasked(pa{{.VType}}(s), mask)\n\treturn l\n}\n")

let avx2_masked_load_slice_template = shaped_template_of(avx2_masked_load_shapes, "avx 2 load slice part", "\n// Load{{.VType}}Part loads a {{.VType}} from the slice s, it returns the loaded vector and the\n// number of elements loaded.\n// If s has fewer than {{.Count}} elements, the remaining elements of the vector are filled with zeroes.\n// If s has {{.Count}} or more elements, the function is equivalent to Load{{.VType}}.\nfunc Load{{.VType}}Part(s []{{.Etype}}) ({{.VType}}, int) {\n\tl := len(s)\n\tif l >= {{.Count}} {\n\t\treturn Load{{.VType}}(s), {{.Count}}\n\t}\n\tif l == 0 {\n\t\tvar x {{.VType}}\n\t\treturn x, 0\n\t}\n\tmask := vecMask{{.EWidth}}[len(vecMask{{.EWidth}})/2-l:]\n\treturn Load{{.VType}}Array(pa{{.VType}}(s)).Masked(LoadInt{{.WxC}}(mask).asMask()), l\n}\n\n// StorePart stores the {{.Count}} elements of x into the slice s.\n// It stores as many elements as will fit in s.\n// If s has {{.Count}} or more elements, the method is equivalent to x.Store.\nfunc (x {{.VType}}) StorePart(s []{{.Etype}}) int {\n\tl := len(s)\n\tif l >= {{.Count}} {\n\t\tx.Store(s)\n\t\treturn {{.Count}}\n\t}\n\tif l == 0 {\n\t\treturn 0\n\t}\n\tmask := vecMask{{.EWidth}}[len(vecMask{{.EWidth}})/2-l:]\n\tx.StoreArrayMasked(pa{{.VType}}(s), LoadInt{{.WxC}}(mask).asMask())\n\treturn l\n}\n")

let avx2_small_load_slice_template = shaped_template_of(avx2_small_load_pun_shapes, "avx 2 small load slice part", "\n// Load{{.VType}}Part loads a {{.VType}} from the slice s, it returns the loaded vector and the\n// number of elements loaded.\n// If s has fewer than {{.Count}} elements, the remaining elements of the vector are filled with zeroes.\n// If s has {{.Count}} or more elements, the function is equivalent to Load{{.VType}}.\nfunc Load{{.VType}}Part(s []{{.Etype}}) ({{.VType}}, int) {\n\tif len(s) == 0 {\n\t\tvar zero {{.VType}}\n\t\treturn zero, 0\n\t}\n\tt := unsafe.Slice((*int{{.EWidth}})(unsafe.Pointer(&s[0])), len(s))\n\tv, l := LoadInt{{.WxC}}Part(t)\n\treturn v.As{{.VType}}(), l\n}\n\n// StorePart stores the {{.Count}} elements of x into the slice s.\n// It stores as many elements as will fit in s.\n// If s has {{.Count}} or more elements, the method is equivalent to x.Store.\nfunc (x {{.VType}}) StorePart(s []{{.Etype}}) int {\n\tif len(s) == 0 {\n\t\treturn 0\n\t}\n\tt := unsafe.Slice((*int{{.EWidth}})(unsafe.Pointer(&s[0])), len(s))\n\treturn x.AsInt{{.WxC}}().StorePart(t)\n}\n")

export function (t: TemplateData).cp_ufeature() -> string {
    when t.vwidth is {
        128 => {
            return "AVX"
        }
        256 => {
            return "AVX2"
        }
        512 => {
            return "AVX512"
        }
    }
    panic(fmt::errorf("unexpected vector width %d", t.vwidth))
}

let avx2_signed_comparisons_template = shaped_template_of(avx2_signed_comparisons, "avx2 signed comparisons", "\n// Less returns a mask whose elements indicate whether x < y.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) Less(y {{.VType}}) Mask{{.WxC}} {\n\treturn y.Greater(x)\n}\n\n// GreaterEqual returns a mask whose elements indicate whether x >= y.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) GreaterEqual(y {{.VType}}) Mask{{.WxC}} {\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\treturn y.Greater(x).ToInt{{.WxC}}().Xor(ones).asMask()\n}\n\n// LessEqual returns a mask whose elements indicate whether x <= y.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) LessEqual(y {{.VType}}) Mask{{.WxC}} {\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\treturn x.Greater(y).ToInt{{.WxC}}().Xor(ones).asMask()\n}\n\n// NotEqual returns a mask whose elements indicate whether x != y.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) NotEqual(y {{.VType}}) Mask{{.WxC}} {\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\treturn x.Equal(y).ToInt{{.WxC}}().Xor(ones).asMask()\t\n}\n")

let int_rotate_all_template = sgutil::template_named("intRotateAll", "\n// RotateAllLeft rotates all elements left by the specified amount\n//\n// Emulated\nfunc (x {{.VType}}) RotateAllLeft(dist uint64) {{.VType}} {\n\tdist = dist & ({{.EWidth}}-1)\n\tndist := {{.EWidth}} - dist\n\treturn x.ToBits().ShiftAllLeft(dist).Or(x.ToBits().ShiftAllRight(ndist)).BitsToInt{{.EWidth}}()\n}\n\n// RotateAllRight rotates all elements right by the specified amount\n//\n// Emulated\nfunc (x {{.VType}}) RotateAllRight(dist uint64) {{.VType}} {\n\tdist = dist & ({{.EWidth}}-1)\n\tndist := {{.EWidth}} - dist\n\treturn x.ToBits().ShiftAllLeft(ndist).Or(x.ToBits().ShiftAllRight(dist)).BitsToInt{{.EWidth}}()\n}\n")

let uint_rotate_all_template = sgutil::template_named("intRotateAll", "\n// RotateAllLeft rotates all elements left by the specified amount\n//\n// Emulated\nfunc (x {{.VType}}) RotateAllLeft(dist uint64) {{.VType}} {\n\tdist = dist & ({{.EWidth}}-1)\n\tndist := {{.EWidth}} - dist\n\treturn x.ShiftAllLeft(dist).Or(x.ShiftAllRight(ndist))\n}\n\n// RotateAllRight rotates all elements right by the specified amount\n//\n// Emulated\nfunc (x {{.VType}}) RotateAllRight(dist uint64) {{.VType}} {\n\tdist = dist & ({{.EWidth}}-1)\n\tndist := {{.EWidth}} - dist\n\treturn x.ShiftAllLeft(ndist).Or(x.ShiftAllRight(dist))\n}\n")

let bit_wise_int_template = shaped_template_of(int_shapes, "bitwise int complement", "\n// Not returns the bitwise complement of x.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) Not() {{.VType}} {\n\treturn x.Xor(x.Equal(x).ToInt{{.WxC}}())\n}\n\n// Neg returns the element-wise negation of x.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) Neg() {{.VType}} {\n\tvar zero {{.VType}}\n\treturn zero.Sub(x)\n}\n\n")

let bit_wise_uint_template = shaped_template_of(uint_shapes, "bitwise uint complement", "\n// Not returns the bitwise complement of x.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) Not() {{.VType}} {\n\treturn x.Xor(x.Equal(x).ToInt{{.WxC}}().As{{.VType}}())\n}\n")

// TemplateData.cp_ufeature_avx2if8 return AVX2 if the element width is 8,
// otherwise, it returns CPUfeature.  This is for the cpufeature
// of unsigned comparison emulation, which uses shifts for all
// the sizes > 8 (shifts are AVX) but must use broadcast (AVX2)
// for bytes.
export function (t: TemplateData).cp_ufeature_avx2if8() -> string {
    if t.e_width == 8 {
        return "AVX2"
    }
    return t.cp_ufeature()
}

let avx2_unsigned_comparisons_template = shaped_template_of(avx2_unsigned_comparisons, "avx2 unsigned comparisons", "\n// Greater returns a mask whose elements indicate whether x > y.\n//\n// Emulated, CPU Feature: {{.CPUfeatureAVX2if8}}\nfunc (x {{.VType}}) Greater(y {{.VType}}) Mask{{.WxC}} {\n\ta, b := x.AsInt{{.WxC}}(), y.AsInt{{.WxC}}()\n{{- if eq .EWidth 8}}\n\tsigns := BroadcastInt{{.WxC}}(-1 << ({{.EWidth}}-1))\n{{- else}}\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\tsigns := ones.ShiftAllLeft({{.EWidth}}-1)\n{{- end }}\n\treturn a.Xor(signs).Greater(b.Xor(signs))\n}\n\n// Less returns a mask whose elements indicate whether x < y.\n//\n// Emulated, CPU Feature: {{.CPUfeatureAVX2if8}}\nfunc (x {{.VType}}) Less(y {{.VType}}) Mask{{.WxC}} {\n\ta, b := x.AsInt{{.WxC}}(), y.AsInt{{.WxC}}()\n{{- if eq .EWidth 8}}\n\tsigns := BroadcastInt{{.WxC}}(-1 << ({{.EWidth}}-1))\n{{- else}}\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\tsigns := ones.ShiftAllLeft({{.EWidth}}-1)\n{{- end }}\n\treturn b.Xor(signs).Greater(a.Xor(signs))\n}\n\n// GreaterEqual returns a mask whose elements indicate whether x >= y.\n//\n// Emulated, CPU Feature: {{.CPUfeatureAVX2if8}}\nfunc (x {{.VType}}) GreaterEqual(y {{.VType}}) Mask{{.WxC}} {\n\ta, b := x.AsInt{{.WxC}}(), y.AsInt{{.WxC}}()\n\tones := x.Equal(x).ToInt{{.WxC}}()\n{{- if eq .EWidth 8}}\n\tsigns := BroadcastInt{{.WxC}}(-1 << ({{.EWidth}}-1))\n{{- else}}\n\tsigns := ones.ShiftAllLeft({{.EWidth}}-1)\n{{- end }}\n\treturn b.Xor(signs).Greater(a.Xor(signs)).ToInt{{.WxC}}().Xor(ones).asMask()\n}\n\n// LessEqual returns a mask whose elements indicate whether x <= y.\n//\n// Emulated, CPU Feature: {{.CPUfeatureAVX2if8}}\nfunc (x {{.VType}}) LessEqual(y {{.VType}}) Mask{{.WxC}} {\n\ta, b := x.AsInt{{.WxC}}(), y.AsInt{{.WxC}}()\n\tones := x.Equal(x).ToInt{{.WxC}}()\n{{- if eq .EWidth 8}}\n\tsigns := BroadcastInt{{.WxC}}(-1 << ({{.EWidth}}-1))\n{{- else}}\n\tsigns := ones.ShiftAllLeft({{.EWidth}}-1)\n{{- end }}\n\treturn a.Xor(signs).Greater(b.Xor(signs)).ToInt{{.WxC}}().Xor(ones).asMask()\n}\n\n// NotEqual returns a mask whose elements indicate whether x != y.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) NotEqual(y {{.VType}}) Mask{{.WxC}} {\n\ta, b := x.AsInt{{.WxC}}(), y.AsInt{{.WxC}}()\n\tones := x.Equal(x).ToInt{{.WxC}}()\n\treturn a.Equal(b).ToInt{{.WxC}}().Xor(ones).asMask()\n}\n")

let unsafe_pa_template = template_of("unsafe PA helper", "\n// pa{{.VType}} returns a type-unsafe pointer to array that can\n// only be used with partial load/store operations that only\n// access the known-safe portions of the array.\n//\n//go:nocheckptr\nfunc pa{{.VType}}(s []{{.Etype}}) *[{{.Count}}]{{.Etype}} {\n\treturn (*[{{.Count}}]{{.Etype}})(unsafe.Pointer(&s[0]))\n}\n")

let avx2_masked_template = shaped_template_of(avx2_shapes, "avx2 .Masked methods", "\n// Masked returns x but with elements zeroed where mask is false.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) Masked(mask Mask{{.WxC}}) {{.VType}} {\n\tim := mask.ToInt{{.WxC}}()\n{{- if eq .Base \"Int\" }}\n\treturn im.And(x)\n{{- else}}\n    return x.AsInt{{.WxC}}().And(im).As{{.VType}}()\n{{- end -}}\n}\n\n// Merge returns x but with elements set to y where mask is false.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\n//\n// Deprecated: use x.IfElse(mask, y)\n//\n//go:fix inline\nfunc (x {{.VType}}) Merge(y {{.VType}}, mask Mask{{.WxC}}) {{.VType}} {\n   return x.IfElse(mask, y)\n}\n\n// IfElse returns x but with elements set to y where mask is false.\n//\n// Emulated, CPU Feature: {{.CPUfeature}}\nfunc (x {{.VType}}) IfElse(mask Mask{{.WxC}}, y {{.VType}}) {{.VType}} {\n{{- if eq .BxC .WxC -}}\n\tim := mask.ToInt{{.BxC}}()\n{{- else}}\n    im := mask.ToInt{{.WxC}}().AsInt{{.BxC}}()\n{{- end -}}\n{{- if and (eq .Base \"Int\") (eq .BxC .WxC) }}\n\treturn y.blend(x, im)\n{{- else}}\n\tix := x.AsInt{{.BxC}}()\n\tiy := y.AsInt{{.BxC}}()\n\treturn iy.blend(ix, im).As{{.VType}}()\n{{- end -}}\n}\n")

// TODO perhaps write these in ways that work better on AVX512
let avx512_masked_template = shaped_template_of(avx512_shapes, "avx512 .Masked methods", "\n// Masked returns x but with elements zeroed where mask is false.\n//\n// Emulated, CPU Feature: AVX512\nfunc (x {{.VType}}) Masked(mask Mask{{.WxC}}) {{.VType}} {\n\tim := mask.ToInt{{.WxC}}()\n{{- if eq .Base \"Int\" }}\n\treturn im.And(x)\n{{- else}}\n    return x.AsInt{{.WxC}}().And(im).As{{.VType}}()\n{{- end -}}\n}\n\n// Merge returns x but with elements set to y where mask is false.\n//\n// Emulated, CPU Feature: AVX512\n//\n// Deprecated: use x.IfElse(mask, y)\n//\n//go:fix inline\nfunc (x {{.VType}}) Merge(y {{.VType}}, mask Mask{{.WxC}}) {{.VType}} {\n   return x.IfElse(mask, y)\n}\n\n// IfElse returns x but with elements set to y where mask is false.\n//\n// Emulated, CPU Feature: AVX512\nfunc (x {{.VType}}) IfElse(mask Mask{{.WxC}}, y {{.VType}}) {{.VType}} {\n{{- if eq .Base \"Int\" }}\n\treturn y.blendMasked(x, mask)\n{{- else}}\n\tix := x.AsInt{{.WxC}}()\n\tiy := y.AsInt{{.WxC}}()\n\treturn iy.blendMasked(ix, mask).As{{.VType}}()\n{{- end -}}\n}\n")

export function (t: TemplateData).cp_ufeature_bc() -> string {
    when t.vwidth is {
        128 => {
            return "AVX2"
        }
        256 => {
            return "AVX2"
        }
        512 => {
            if t.e_width <= 16 {
                return "AVX512BW"
            }
            return "AVX512F"
        }
    }
    panic(fmt::errorf("unexpected vector width %d", t.vwidth))
}

let broadcast_template = template_of("Broadcast functions", "\n// Broadcast{{.VType}} returns a vector with the input\n// x assigned to all elements of the output.\n//\n// Emulated, CPU Feature: {{.CPUfeatureBC}}\nfunc Broadcast{{.VType}}(x {{.Etype}}) {{.VType}} {\n\tvar z {{.As128BitVec }}\n\treturn z.SetElem(0, x).broadcast1To{{.Count}}()\n}\n")

let broadcast_template_arm64 = shaped_template_of(arm64_shapes, "arm64_broadcast", "\n// Broadcast{{.VType}} returns a vector with the input\n// x assigned to all elements of the output.\nfunc Broadcast{{.VType}}(x {{.Etype}}) {{.VType}} {\n\tvar z {{.VType}}\n\treturn z.SetElem(0, x).broadcast1To{{.Count}}()\n}\n")

let string_template_arm64 = shaped_template_of(arm64_shapes, "arm64_String methods", "\n// String returns a string representation of SIMD vector x.\nfunc (x {{.VType}}) String() string {\n\tvar s [{{.Count}}]{{.Etype}}\n\tx.StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

let get_hi_template_arm64 = shaped_template_of(arm64_shapes, "arm64_HiToLo methods", "\n// HiToLo returns a vector with the upper 64 bits zeroed and the lower\n// 64 bits replaced with the upper 64 bits of x.\nfunc (x {{.VType}}) HiToLo() {{.VType}} {\n\tvar z {{.VType}}\n{{- if and (eq .Base \"Float\") (eq .EWidth 64)}}\n\treturn z.SetElem(0, x.GetElem(1))\n{{- else if (eq .EWidth 64)}}\n{{-  if (eq .Base \"Uint\")}}\n\treturn z.BitsToFloat64().SetElem(0, x.BitsToFloat64().GetElem(1)).ToBits()\n{{-  else}}\n\treturn z.ToBits().BitsToFloat64().SetElem(0, x.ToBits().BitsToFloat64().GetElem(1)).ToBits().BitsTo{{.Base}}{{.EWidth}}()\n{{-  end}}\n{{- else}}\n{{-  if (eq .Base \"Uint\")}}\n\treturn z.ReshapeToUint64s().BitsToFloat64().SetElem(0, x.ReshapeToUint64s().BitsToFloat64().GetElem(1)).ToBits().ReshapeToUint{{.EWidth}}s()\n{{-  else}}\n\treturn z.ToBits().ReshapeToUint64s().BitsToFloat64().SetElem(0, x.ToBits().ReshapeToUint64s().BitsToFloat64().GetElem(1)).ToBits().ReshapeToUint{{.EWidth}}s().BitsTo{{.Base}}{{.EWidth}}()\n{{-  end}}\n{{- end}}\n}\n")

let reduce_sum_template_arm64 = shaped_template_of(arm64_reduce_integer_shapes, "arm64_ReduceSum methods", "\n// ReduceSum reduces x by summing all elements.\n//\n// Emulated, CPU Feature: NEON\nfunc (x {{.VType}}) ReduceSum() {{.Etype}} {\n\treturn x.reduceSum().GetElem(0)\n}\n")

let reduce_min_max_template_arm64 = shaped_template_of(arm64_reduce_all_shapes, "arm64_ReduceMax/Min methods", "\n// ReduceMax reduces x by taking the maximum of all elements.\n//\n// Emulated, CPU Feature: NEON\nfunc (x {{.VType}}) ReduceMax() {{.Etype}} {\n\treturn x.reduceMax().GetElem(0)\n}\n\n// ReduceMin reduces x by taking the minimum of all elements.\n//\n// Emulated, CPU Feature: NEON\nfunc (x {{.VType}}) ReduceMin() {{.Etype}} {\n\treturn x.reduceMin().GetElem(0)\n}\n")

let mask_cvt_template = shaped_template_of(int_shapes, "Mask conversions", "\n// ToMask returns a mask whose i'th element is set if x[i] is non-zero.\nfunc (from {{.Base}}{{.WxC}}) ToMask() (to Mask{{.WxC}}) {\n\treturn from.NotEqual({{.Base}}{{.WxC}}{})\n}\n")

let arm64_mask_cvt_template = shaped_template_of(arm64_int_shapes, "Mask conversions", "\n// ToMask returns a mask whose i'th element is set if x[i] is non-zero.\nfunc (from {{.Base}}{{.WxC}}) ToMask() (to Mask{{.WxC}}) {\n\treturn from.NotEqual({{.Base}}{{.WxC}}{})\n}\n")

let arm64_less_template = shaped_template_of(arm64_shapes, "arm64_less", "\n// Less returns a mask whose elements indicate whether x < y.\nfunc (x {{.VType}}) Less(y {{.VType}}) Mask{{.WxC}} {\n\treturn y.Greater(x)\n}\n")

let arm64_less_equal_template = shaped_template_of(arm64_shapes, "arm64_less_equal", "\n// LessEqual returns a mask whose elements indicate whether x <= y.\nfunc (x {{.VType}}) LessEqual(y {{.VType}}) Mask{{.WxC}} {\n\treturn y.GreaterEqual(x)\n}\n")

let arm64_not_equal_template = shaped_template_of(arm64_shapes, "arm64_not_equal", "\n// NotEqual returns a mask whose elements indicate whether x != y.\nfunc (x {{.VType}}) NotEqual(y {{.VType}}) Mask{{.WxC}} {\n\treturn x.Equal(y).Not()\n}\n")

let arm64_masked_merge_template = shaped_template_of(arm64_shapes, "arm64_masked_merge", "\n// Masked returns x but with elements zeroed where mask is false.\nfunc (x {{.VType}}) Masked(mask Mask{{.WxC}}) {{.VType}} {\n\tim := mask.ToInt{{.WxC}}()\n{{- if eq .Base \"Int\" }}\n\treturn im.And(x)\n{{- else if eq .Base \"Uint\" }}\n\treturn im.And(x.BitsToInt{{.EWidth}}()).ToBits()\n{{- else }}\n\treturn im.And(x.ToBits().BitsToInt{{.EWidth}}()).ToBits().BitsTo{{.Base}}{{.EWidth}}()\n{{- end }}\n}\n\n// IfElse returns x but with elements set to y where mask is false.\nfunc (x {{.VType}}) IfElse(mask Mask{{.WxC}}, y {{.VType}}) {{.VType}} {\n{{- if eq .WxC \"8x16\" }}\n{{-   if eq .Base \"Int\" }}\n\treturn x.bitSelect(y, mask.ToInt8x16())\n{{- else if eq .Base \"Uint\" }}\n\treturn x.BitsToInt8().bitSelect(y.BitsToInt8(), mask.ToInt8x16()).ToBits()\n{{-   else }}\n\treturn x.ToBits().BitsToInt8().bitSelect(y.ToBits().BitsToInt8(), mask.ToInt8x16()).ToBits().BitsTo{{.Base}}{{.EWidth}}()\n{{-   end }}\n{{- else if eq .Base \"Uint\" }}\n\tim := mask.ToInt{{.WxC}}().ToBits().ReshapeToUint8s().BitsToInt8()\n\tix := x.ReshapeToUint8s().BitsToInt8()\n\tiy := y.ReshapeToUint8s().BitsToInt8()\n\treturn ix.bitSelect(iy, im).ToBits().ReshapeToUint{{.EWidth}}s()\n{{- else }}\n\tim := mask.ToInt{{.WxC}}().ToBits().ReshapeToUint8s().BitsToInt8()\n\tix := x.ToBits().ReshapeToUint8s().BitsToInt8()\n\tiy := y.ToBits().ReshapeToUint8s().BitsToInt8()\n\treturn ix.bitSelect(iy, im).ToBits().ReshapeToUint{{.EWidth}}s().BitsTo{{.Base}}{{.EWidth}}()\n{{- end }}\n}\n")

let compare_template_arm64 = shaped_template_of(arm64_shapes, "arm64_compare_helpers", "\n// test{{.VType}}Compare tests the simd comparison method f against the expected behavior generated by want\nfunc test{{.VType}}Compare(t *testing.T, f func(_, _ archsimd.{{.VType}}) archsimd.Mask{{.WxC}}, want func(_, _ []{{.Etype}}) []int64) {\n\tn := {{.Count}}\n\tt.Helper()\n\tforSlicePair(t, {{.Etype}}s, n, func(x, y []{{.Etype}}) bool {\n\t \tt.Helper()\n\t\ta := archsimd.Load{{.VType}}(x)\n\t\tb := archsimd.Load{{.VType}}(y)\n\t\tg := make([]int{{.EWidth}}, n)\n\t\tf(a, b).ToInt{{.WxC}}().Store(g)\n\t\tw := want(x, y)\n\t\treturn checkSlicesLogInput(t, s64(g), w, 0.0, func() {t.Helper(); t.Logf(\"x=%v\", x); t.Logf(\"y=%v\", y); })\n\t})\n}\n")

let arm64_mask_to_string = shaped_template_of(arm64_int_shapes, "arm64_maskToString", "\n// String returns a string representation of SIMD mask x.\nfunc (x Mask{{.WxC}}) String() string {\n\tvar s [{{.Count}}]{{.Etype}}\n\tx.ToInt{{.WxC}}().Neg().StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

let string_template = shaped_template_of(all_shapes, "String methods", "\n// String returns a string representation of SIMD vector x.\nfunc (x {{.VType}}) String() string {\n\tvar s [{{.Count}}]{{.Etype}}\n\tx.StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

let mask_to_string = shaped_template_of(int_shapes, "maskToString", "\n// String returns a string representation of SIMD mask x.\nfunc (x Mask{{.WxC}}) String() string {\n\tvar s [{{.Count}}]{{.Etype}}\n\tx.ToInt{{.WxC}}().Neg().StoreArray(&s)\n\treturn sliceToString(s[:])\n}\n")

export const SIMD = "../../"

export const TD = "../../internal/simd_test/"

export const SSA = "../../../../cmd/compile/internal/ssa/"

function main() {
    let sl = flag::string_val("sl", SIMD + "slice_gen_amd64.go", "file name for slice operations")
    let cm = flag::string_val("cm", SIMD + "compare_gen_amd64.go", "file name for comparison operations")
    let mm = flag::string_val("mm", SIMD + "maskmerge_gen_amd64.go", "file name for mask/merge operations")
    let op = flag::string_val("op", SIMD + "other_gen_amd64.go", "file name for other operations")
    let ush = flag::string_val("ush", SIMD + "unsafe_helpers.go", "file name for unsafe helpers")
    let bh = flag::string_val("bh", TD + "binary_helpers_%W_test.go", "file name for binary test helpers")
    let uh = flag::string_val("uh", TD + "unary_helpers_%W_test.go", "file name for unary test helpers")
    let cvh = flag::string_val("cvh", TD + "convert_helpers_%W_test.go", "file name for conversion test helpers")
    let th = flag::string_val("th", TD + "ternary_helpers_%W_test.go", "file name for ternary test helpers")
    let ch = flag::string_val("ch", TD + "compare_helpers_%W_test.go", "file name for compare test helpers")
    let cmh = flag::string_val("cmh", TD + "comparemasked_helpers_test.go", "file name for compare-masked test helpers")
    let sh = flag::string_val("sh", TD + "shift_helpers_%W_test.go", "file name for shift test helpers")
    let sl_arm64 = flag::string_val("slArm64", SIMD + "slice_gen_arm64.go", "file name for ARM64 slice operations")
    let op_arm64 = flag::string_val("opArm64", SIMD + "other_gen_arm64.go", "file name for ARM64 other operations")
    let sh_arm64 = flag::string_val("shArm64", TD + "shift_helpers_arm64_test.go", "file name for ARM64 shift test helpers")
    let cm_arm64 = flag::string_val("cmArm64", SIMD + "compare_gen_arm64.go", "file name for ARM64 comparison operations")
    let mm_arm64 = flag::string_val("mmArm64", SIMD + "maskmerge_gen_arm64.go", "file name for ARM64 mask/merge operations")
    let rh_arm64 = flag::string_val("rhArm64", TD + "reduce_helpers_arm64_test.go", "file name for ARM64 reduce test helpers")
    flag::parse()
    if *sl != "" {
        one(*sl, unsafe_prologue, slice_template, avx512_masked_load_slice_template, avx2_masked_load_slice_template, avx2_small_load_slice_template)
    }
    if *cm != "" {
        one(*cm, prologue, avx2_signed_comparisons_template, avx2_unsigned_comparisons_template)
    }
    if *mm != "" {
        one(*mm, prologue, avx2_masked_template, avx512_masked_template)
    }
    if *op != "" {
        one(*op, prologue, broadcast_template, mask_cvt_template, bit_wise_int_template, bit_wise_uint_template, string_template, mask_to_string, ShapeAndTemplate { s: amd_int_shift_all_shapes, t: int_rotate_all_template }, ShapeAndTemplate { s: amd_uint_shift_all_shapes, t: uint_rotate_all_template })
    }
    if *ush != "" {
        one(*ush, unsafe_prologue, unsafe_pa_template)
    }
    if *uh != "" {
        one(*uh, curry_test_prologue("unary simd methods"), unary_template)
    }
    if *cvh != "" {
        one(*cvh, curry_test_prologue("conversion simd methods"), unary_to_int8, unary_to_uint8, unary_to_int16, unary_to_uint16, unary_to_int32, unary_to_uint32, unary_to_int64, unary_to_uint64, unary_to_float32, unary_to_float64, unary_to_int64x2, unary_to_int64x4, unary_to_uint64x2, unary_to_uint64x4, unary_to_int32x4, unary_to_int32x8, unary_to_uint32x4, unary_to_uint32x8, unary_to_int16x8, unary_to_uint16x8, unary_to_float64x2, unary_to_float64x4, unary_flaky_template)
    }
    if *bh != "" {
        one(*bh, curry_test_prologue("binary simd methods"), binary_template)
    }
    if *th != "" {
        one(*th, curry_test_prologue("ternary simd methods"), ternary_template, ternary_flaky_template)
    }
    if *ch != "" {
        one(*ch, curry_test_prologue("simd methods that compare two operands"), compare_template, compare_unary_template)
    }
    if *cmh != "" {
        one(*cmh, curry_test_prologue("simd methods that compare two operands under a mask"), compare_masked_template)
    }
    if *sh != "" {
        one(*sh, curry_test_prologue("shift simd methods"), shift_all_test_template)
    }
    if *sl_arm64 != "" {
        one(*sl_arm64, prologue, slice_template_arm64)
    }
    if *op_arm64 != "" {
        one(*op_arm64, prologue, broadcast_template_arm64, string_template_arm64, get_hi_template_arm64, arm64_mask_cvt_template, ShapeAndTemplate { s: neon_int_shift_all_shapes, t: int_rotate_all_template }, ShapeAndTemplate { s: neon_uint_shift_all_shapes, t: uint_rotate_all_template }, reduce_sum_template_arm64, reduce_min_max_template_arm64)
    }
    if *sh_arm64 != "" {
        one_arch(*sh_arm64, "arm64", curry_test_prologue("shift simd methods"), FILTER_ALL, shift_mixed_test_template_arm64)
    }
    if *cm_arm64 != "" {
        one(*cm_arm64, prologue, arm64_less_template, arm64_less_equal_template, arm64_not_equal_template)
    }
    if *mm_arm64 != "" {
        one(*mm_arm64, prologue, arm64_masked_merge_template, arm64_mask_to_string)
    }
    if *rh_arm64 != "" {
        one_arch(*rh_arm64, "arm64", reduce_test_prologue, FILTER_ALL, reduce_test_template_arm64)
    }
    non_template_rewrites(SSA + "tern_helpers.go", ssa_prologue, classify_boolean_simd, tern_op_for_logical)
}

function tern_op_for_logical(out: io::Writer) {
    fmt::fprintf(out, "\nfunc ternOpForLogical(op Op) Op {\n\tswitch op {\n")
    int_shapes.for_all_shapes(function(seq: integer, t: string, upper_t: string, w: integer, c: integer, out: io::Writer) {
        let mutable wt = w
        let mutable ct = c
        if wt < 32 {
            wt = 32
            ct = w * c / wt
        }
        fmt::fprintf(out, "case OpAndInt%[1]dx%[2]d, OpOrInt%[1]dx%[2]d, OpXorInt%[1]dx%[2]d,OpAndNotInt%[1]dx%[2]d: return OpternInt%dx%d\n", w, c, wt, ct)
        fmt::fprintf(out, "case OpAndUint%[1]dx%[2]d, OpOrUint%[1]dx%[2]d, OpXorUint%[1]dx%[2]d,OpAndNotUint%[1]dx%[2]d: return OpternUint%dx%d\n", w, c, wt, ct)
    }, out)
    fmt::fprintf(out, "\n\t}\n\treturn op\n}\n")
}

function classify_boolean_simd(out: io::Writer) {
    fmt::fprintf(out, "\ntype SIMDLogicalOP uint8\nconst (\n\t// boolean simd operations, for reducing expression to VPTERNLOG* instructions\n\t// sloInterior is set for non-root nodes in logical-op expression trees.\n\t// the operations are even-numbered.\n\tsloInterior SIMDLogicalOP = 1\n\tsloNone SIMDLogicalOP = 2 * iota\n\tsloAnd\n\tsloOr\n\tsloAndNot\n\tsloXor\n\tsloNot\n)\nfunc classifyBooleanSIMD(v *Value) SIMDLogicalOP {\n\tswitch v.Op {\n\t\tcase ")
    int_shapes.for_all_shapes(function(mutable seq: integer, t: string, upper_t: string, w: integer, c: integer, out: io::Writer) {
        let op = "And"
        if seq > 0 {
            fmt::fprintf(out, ",Op%s%s%dx%d", op, upper_t, w, c)
        } else {
            fmt::fprintf(out, "Op%s%s%dx%d", op, upper_t, w, c)
        }
        seq += 1
    }, out)
    fmt::fprintf(out, ":\n\t\treturn sloAnd\n\n\t\tcase ")
    int_shapes.for_all_shapes(function(mutable seq: integer, t: string, upper_t: string, w: integer, c: integer, out: io::Writer) {
        let op = "Or"
        if seq > 0 {
            fmt::fprintf(out, ",Op%s%s%dx%d", op, upper_t, w, c)
        } else {
            fmt::fprintf(out, "Op%s%s%dx%d", op, upper_t, w, c)
        }
        seq += 1
    }, out)
    fmt::fprintf(out, ":\n\t\treturn sloOr\n\n\t\tcase ")
    int_shapes.for_all_shapes(function(mutable seq: integer, t: string, upper_t: string, w: integer, c: integer, out: io::Writer) {
        let op = "AndNot"
        if seq > 0 {
            fmt::fprintf(out, ",Op%s%s%dx%d", op, upper_t, w, c)
        } else {
            fmt::fprintf(out, "Op%s%s%dx%d", op, upper_t, w, c)
        }
        seq += 1
    }, out)
    fmt::fprintf(out, ":\n\t\treturn sloAndNot\n")
    int_shapes.for_all_shapes(function(seq: integer, t: string, upper_t: string, w: integer, c: integer, out: io::Writer) {
        fmt::fprintf(out, "case OpXor%s%dx%d: ", upper_t, w, c)
        fmt::fprintf(out, "\n\t\t\t\tif y := v.Args[1]; y.Op == OpEqual%s%dx%d &&\n\t\t\t\t   y.Args[0] == y.Args[1] {\n\t\t\t\t   \t\treturn sloNot\n\t\t\t\t}\n\t\t\t\t", upper_t, w, c)
        fmt::fprintf(out, "return sloXor\n")
    }, out)
    fmt::fprintf(out, "\n\t}\n\treturn sloNone\n}\n")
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

function non_template_rewrites(filename: string, prologue: (string, io::Writer) -> unit, rewrites: [(io::Writer) -> unit]...) {
    if filename == "" {
        return
    }
    let mutable ofile = os::stdout
    if filename != "-" {
        let mutable err: Error = nil
        (ofile, err) = os::create(filename)
        if err != nil {
            fmt::fprintf(os::stderr, "Could not create the output file %s for the generated code, %v", filename, err)
            os::exit(1)
        }
    }
    let mutable out = &bytes::Buffer {}
    prologue("tmplgen", out)
    for rewrite in rewrites {
        rewrite(out)
    }
    let (b, err) = format::source(out.bytes())
    if err != nil {
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        fmt::fprintf(os::stderr, "%s\n", number_lines(out.bytes()))
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        os::exit(1)
    } else {
        ofile.write(b)
        ofile.close()
    }
}

function one(filename: string, prologue: (string, string, io::Writer) -> unit, sats: [ShapeAndTemplate]...) {
    if filename == "" {
        return
    }
    if strings::contains(filename, "%W") {
        let small_file = strings::replace_all(filename, "%W", "128")
        let large_file = strings::replace_all(filename, "%W", "wider")
        one_arch(small_file, "(amd64 || wasm || arm64)", prologue, FILTER_SMALL_ONLY, sats...)
        one_arch(large_file, "amd64", prologue, FILTER_LARGE, sats...)
        return
    }
    one_arch(filename, "amd64", prologue, FILTER_ALL, sats...)
}

function one_arch(filename: string, build_arch: string, prologue: (string, string, io::Writer) -> unit, filter: ShapeFilter, sats: [ShapeAndTemplate]...) {
    let mutable ofile = os::stdout
    if filename != "-" {
        let mutable err: Error = nil
        (ofile, err) = os::create(filename)
        if err != nil {
            fmt::fprintf(os::stderr, "Could not create the output file %s for the generated code, %v", filename, err)
            os::exit(1)
        }
    }
    let mutable out = &bytes::Buffer {}
    prologue("tmplgen", build_arch, out)
    for sat in sats {
        sat.for_templates(out, filter)
    }
    let (b, err) = format::source(out.bytes())
    if err != nil {
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        fmt::fprintf(os::stderr, "%s\n", number_lines(out.bytes()))
        fmt::fprintf(os::stderr, "There was a problem formatting the generated code for %s, %v\n", filename, err)
        os::exit(1)
    } else {
        ofile.write(b)
        ofile.close()
    }
}
