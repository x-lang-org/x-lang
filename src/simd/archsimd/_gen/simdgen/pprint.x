// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/pprint.go
module main

import fmt
import reflect
import strconv

function pprints(v: any) -> string {
    let mutable pp = Pprinter {}
    pp.val(reflect::value_of(v), 0)
    return pp.buf as string
}

struct Pprinter {
    buf: [byte],
}

function (mutable p: &Pprinter).indent(by: integer) {
    for _ in 0..<by {
        p.buf = p.buf.appending('\t')
    }
}

function (mutable p: &Pprinter).val(v: reflect::Value, indent: integer) {
    when v.kind() is {
        reflect::BOOL => {
            p.buf = strconv::append_bool(p.buf, v.bool())
        }
        reflect::INT | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            p.buf = strconv::append_int(p.buf, v.int(), 10)
        }
        reflect::STRING => {
            p.buf = strconv::append_quote(p.buf, v.string())
        }
        reflect::POINTER => {
            if v.is_nil() {
                p.buf = p.buf.extend("nil")
            } else {
                p.buf = p.buf.extend("&")
                p.val(v.elem(), indent)
            }
        }
        reflect::SLICE | reflect::ARRAY => {
            p.buf = p.buf.extend("[\n")
            for i in 0..<v.len() {
                p.indent(indent + 1)
                p.val(v.index(i), indent + 1)
                p.buf = p.buf.extend(",\n")
            }
            p.indent(indent)
            p.buf = p.buf.appending(']')
        }
        reflect::STRUCT => {
            let vt = v.type()
            p.buf = p.buf.extend(vt.string()).extend("{\n")
            for f in 0..<v.num_field() {
                p.indent(indent + 1)
                p.buf = p.buf.extend(vt.field(f).name).extend(": ")
                p.val(v.field(f), indent + 1)
                p.buf = p.buf.extend(",\n")
            }
            p.indent(indent)
            p.buf = p.buf.appending('}')
        }
        _ => {
            p.buf = fmt::appendf(p.buf, "unsupported kind %v", v.kind())
        }
    }
}
