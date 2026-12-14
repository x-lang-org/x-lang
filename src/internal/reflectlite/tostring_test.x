// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Formatting of reflection types and values for debugging.
// Not defined as methods so they do not need to be linked into most binaries;
// the functions are not used by the library itself, only in tests.

// Translated from go1.27.5 src/internal/reflectlite/tostring_test.go
module reflectlite_test

import internal.reflectlite as .
import reflect
import strconv
import unsafe as _

//go:linkname value_to_string internal/reflectlite.valueToString
// value_to_string returns a textual representation of the reflection value val.
// For debugging only.
function value_to_string(v: Value) -> string {
    return value_to_string_impl(reflect::value_of(to_interface(v)))
}

//go:linkname value_to_string_impl internal/reflectlite.valueToStringImpl
function value_to_string_impl(val: reflect::Value) -> string {
    let mutable str: string = ""
    if not val.is_valid() {
        return "<zero Value>"
    }
    let typ = val.type()
    when val.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return strconv::format_int(val.int(), 10)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
            return strconv::format_uint(val.uint(), 10)
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            return strconv::format_float(val.float(), 'g', -1, 64)
        }
        reflect::COMPLEX64 | reflect::COMPLEX128 => {
            let c = val.complex()
            return strconv::format_float(c.real(), 'g', -1, 64) + "+" + strconv::format_float(c.imag(), 'g', -1, 64) + "i"
        }
        reflect::STRING => {
            return val.string()
        }
        reflect::BOOL => {
            if val.bool() {
                return "true"
            } else {
                return "false"
            }
        }
        reflect::POINTER => {
            let v = val
            str = typ.string() + "("
            if v.is_nil() {
                str += "0"
            } else {
                str += "&" + value_to_string_impl(v.elem())
            }
            str += ")"
            return str
        }
        reflect::ARRAY | reflect::SLICE => {
            let v = val
            str += typ.string()
            str += "{"
            {
                let mutable i = 0
                while i < v.len() {
                    if i > 0 {
                        str += ", "
                    }
                    str += value_to_string_impl(v.index(i))
                    i += 1
                }
            }
            str += "}"
            return str
        }
        reflect::MAP => {
            str += typ.string()
            str += "{"
            str += "<can't iterate on maps>"
            str += "}"
            return str
        }
        reflect::CHAN => {
            str = typ.string()
            return str
        }
        reflect::STRUCT => {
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
                    str += value_to_string_impl(v.field(i))
                    i += 1
                }
            }
            str += "}"
            return str
        }
        reflect::INTERFACE => {
            return typ.string() + "(" + value_to_string_impl(val.elem()) + ")"
        }
        reflect::FUNC => {
            return typ.string() + "(arg)"
        }
        _ => {
            panic("valueToString: can't print type " + typ.string())
        }
    }
}
