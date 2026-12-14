// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Formatting of reflection types and values for debugging.
// Not defined as methods so they do not need to be linked into most binaries;
// the functions are not used by the library itself, only in tests.

// Translated from go1.27.5 src/reflect/tostring_test.go
module reflect_test

import reflect as .
import strconv
import unsafe as _

//go:linkname value_to_string reflect.valueToString
// value_to_string returns a textual representation of the reflection value val.
// For debugging only.
function value_to_string(val: Value) -> string {
    let mutable str: string = ""
    if not val.is_valid() {
        return "<zero Value>"
    }
    let typ = val.type()
    when val.kind() is {
        INT | INT8 | INT16 | INT32 | INT64 => {
            return strconv::format_int(val.int(), 10)
        }
        UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR => {
            return strconv::format_uint(val.uint(), 10)
        }
        FLOAT32 | FLOAT64 => {
            return strconv::format_float(val.float(), 'g', -1, 64)
        }
        COMPLEX64 | COMPLEX128 => {
            let c = val.complex()
            return strconv::format_float(c.real(), 'g', -1, 64) + "+" + strconv::format_float(c.imag(), 'g', -1, 64) + "i"
        }
        STRING => {
            return val.string()
        }
        BOOL => {
            if val.bool() {
                return "true"
            } else {
                return "false"
            }
        }
        POINTER => {
            let v = val
            str = typ.string() + "("
            if v.is_nil() {
                str += "0"
            } else {
                str += "&" + value_to_string(v.elem())
            }
            str += ")"
            return str
        }
        ARRAY | SLICE => {
            let v = val
            str += typ.string()
            str += "{"
            {
                let mutable i = 0
                while i < v.len() {
                    if i > 0 {
                        str += ", "
                    }
                    str += value_to_string(v.index(i))
                    i += 1
                }
            }
            str += "}"
            return str
        }
        MAP => {
            let t = typ
            str = t.string()
            str += "{"
            str += "<can't iterate on maps>"
            str += "}"
            return str
        }
        CHAN => {
            str = typ.string()
            return str
        }
        STRUCT => {
            let t = typ
            let v = val
            str += t.string()
            str += "{"
            {
                let mutable i = 0
                let n = v.num_field()
                while i < n {
                    if i > 0 {
                        str += ", "
                    }
                    str += value_to_string(v.field(i))
                    i += 1
                }
            }
            str += "}"
            return str
        }
        INTERFACE => {
            return typ.string() + "(" + value_to_string(val.elem()) + ")"
        }
        FUNC => {
            let v = val
            return typ.string() + "(" + strconv::format_uint(v.pointer() as uint64, 10) + ")"
        }
        _ => {
            panic("valueToString: can't print type " + typ.string())
        }
    }
}
