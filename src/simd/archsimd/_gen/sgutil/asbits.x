// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/sgutil/asbits.go
module sgutil

import bytes
import io
import text.template

export interface TforAsBits {
    function elem_bits() -> integer
    function name_() -> string
}

export const TO_BITS_NAME = "ToBits"

export const TO_INTS_NAME = "BitsToInt{{.To.ElemBits}}"

export const CONVERT_TO_INT_NAME = "ConvertToInt{{.To.ElemBits}}"

export const CONVERT_TO_UINT_NAME = "ConvertToUint{{.From.ElemBits}}"

export const TO_FLOATS_NAME = "BitsToFloat{{.To.ElemBits}}"

export const RESHAPE_NAME = "ReshapeToUint{{.To.ElemBits}}s"

function template_of(name: string, text: string) -> &template::Template {
    return template::must(template::new(name).parse(text))
}

export let mutable to_bits_call = template_of("toBitsCall", "." + TO_BITS_NAME + "()")

export let mutable to_ints_call = template_of("toBitsCall", "." + TO_INTS_NAME + "()")

export let mutable to_floats_call = template_of("toBitsCall", "." + TO_FLOATS_NAME + "()")

export let mutable reshape_call = template_of("toBitsCall", "." + RESHAPE_NAME + "()")

export let to_bits_dcl = template_of("toBitsDcl", "\n\t// " + TO_BITS_NAME + " reinterprets the bits of a {{.From.Name_}} vector as a {{.To.Name_}} vector\n\tfunc (x {{.From.Name_}}) " + TO_BITS_NAME + "() {{.To.Name_}}\n")

// to_bits_intrinsic is used in a uint -> T context, but reverse, so T is method receiver.
export let to_bits_intrinsic = template_of("toBitsIntrin", "{{.To.Name_}}." + TO_BITS_NAME)

export let to_ints_dcl = template_of("toIntsDcl", "\n\t// " + TO_INTS_NAME + " reinterprets the bits of a {{.From.Name_}} vector as a {{.To.Name_}} vector\n\tfunc (x {{.From.Name_}}) " + TO_INTS_NAME + "() {{.To.Name_}}\n\n\t// " + CONVERT_TO_INT_NAME + " converts a {{.From.Name_}} vector to a {{.To.Name_}} vector\n\tfunc (x {{.From.Name_}}) " + CONVERT_TO_INT_NAME + "() {{.To.Name_}}\n\n\t// " + CONVERT_TO_UINT_NAME + " converts a {{.To.Name_}} vector to a {{.From.Name_}} vector\n\tfunc (x {{.To.Name_}}) " + CONVERT_TO_UINT_NAME + "() {{.From.Name_}}\n")

export let to_ints_intrinsic = template_of("toIntsIntrin", "{{.From.Name_}}." + TO_INTS_NAME)

export let cvt_to_ints_intrinsic = template_of("cvtToIntIntrin", "{{.From.Name_}}." + CONVERT_TO_INT_NAME)

// Also used in a to-from-reversed context.
export let cvt_to_uints_intrinsic = template_of("cvtToUintIntrin", "{{.To.Name_}}." + CONVERT_TO_UINT_NAME)

export let to_floats_dcl = template_of("toFloatsDcl", "\n\t// " + TO_FLOATS_NAME + " reinterprets the bits of a {{.From.Name_}} vector as a {{.To.Name_}} vector\n\tfunc (x {{.From.Name_}}) " + TO_FLOATS_NAME + "() {{.To.Name_}}\n")

export let to_floats_intrinsic = template_of("toFloatsIntrin", "{{.From.Name_}}." + TO_FLOATS_NAME)

export let reshape_dcl = template_of("reshapeDcl", "\n\t// " + RESHAPE_NAME + " reinterprets the bits of a {{.From.Name_}} vector as a {{.To.Name_}} vector\n\tfunc (x {{.From.Name_}}) " + RESHAPE_NAME + "() {{.To.Name_}}\n")

export let reshape_intrinsic = template_of("reshapeIntrinsic", "{{.From.Name_}}." + RESHAPE_NAME)

export let as_op = template_of("asConversion", "\n\t// As{{.To.Name}} reinterprets the bits of a {{.From.Name}} vector as a {{.To.Name}} vector\n\t//\n\t// Deprecated: use combinations of ToBits, BitsTo{Int<N>,Float<N>}, ReshapeToUint<N>\n\t//\n\t//go:fix inline\n\tfunc (x {{.From.Name}}) As{{.To.Name}}() {{.To.Name}} {\n\t\treturn x{{.AsTranslation}}\n\t}\n")

export struct AsConversion {
    export from: TforAsBits,
    export to: TforAsBits,
}

export function conversion(from: TforAsBits, to: TforAsBits) -> &AsConversion {
    return &AsConversion { from: from, to: to }
}

export struct TypeDotMethod {
    export type_dot_method: string,
}

export function (c: &AsConversion).type_dot_method(mutable t: &template::Template) -> &TypeDotMethod {
    let mutable b = bytes::Buffer {}
    t.execute(&b, c)
    return &TypeDotMethod { type_dot_method: b.string() }
}

// AsConversion.execute_intrinsic_template_of_type_dot_method executes the template t on a
// variety of TypeDotMethod inputs with template parameter TypeDotMethod
export function (mutable c: &AsConversion).execute_intrinsic_template_of_type_dot_method(w: io::Writer, mutable t: &template::Template) {
    let from = c.from
    let to = c.to
    when to.name_()[0] is {
        'F' => {
            t.execute(w, c.type_dot_method(to_floats_intrinsic))
            t.execute(w, c.type_dot_method(to_bits_intrinsic))
        }
        'I' => {
            t.execute(w, c.type_dot_method(to_ints_intrinsic))
            t.execute(w, c.type_dot_method(cvt_to_ints_intrinsic))
            t.execute(w, c.type_dot_method(cvt_to_uints_intrinsic))
            t.execute(w, c.type_dot_method(to_bits_intrinsic))
        }
        'U' => {
            if from.name_()[0] == 'U' {
                t.execute(w, c.type_dot_method(reshape_intrinsic))
            }
        }
    }
}

export function (a: &AsConversion).as_translation() -> string {
    let mutable b = bytes::Buffer {}
    if a.from.name_()[0] != 'U' {
        to_bits_call.execute(&b, a)
    }
    if a.from.elem_bits() != a.to.elem_bits() {
        reshape_call.execute(&b, a)
    }
    if a.to.name_()[0] == 'F' {
        to_floats_call.execute(&b, a)
    }
    if a.to.name_()[0] == 'I' {
        to_ints_call.execute(&b, a)
    }
    return b.string()
}
