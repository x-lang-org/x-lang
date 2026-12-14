// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/encoding.go
module fuzz

import bytes
import fmt
import go.ast
import go.parser
import go.token
import math
import strconv
import strings
import unicode.utf8

// enc_version1 will be the first line of a file with version 1 encoding.
let enc_version1 = "go test fuzz v1"

// marshal_corpus_file encodes an arbitrary number of arguments into the file format for the
// corpus.
function marshal_corpus_file(vals: [any]...) -> [byte] {
    if vals.length() == 0 {
        panic("must have at least one value to marshal")
    }
    let mutable b = bytes::new_buffer((enc_version1 + "\n") as [byte])
    for val in vals {
        {
            let t = val
            when t is {
                integer | int8 | int16 | int64 | uint | uint16 | uint32 | uint64 | boolean as t => {
                    fmt::fprintf(b, "%T(%v)\n", t, t)
                }
                float32 as t => {
                    if math::is_nan(t as float) and math::float32bits(t) != math::float32bits(math::nan() as float32) {
                        fmt::fprintf(b, "math.Float32frombits(0x%x)\n", math::float32bits(t))
                    } else {
                        fmt::fprintf(b, "%T(%v)\n", t, t)
                    }
                }
                float as t => {
                    if math::is_nan(t) and math::float64bits(t) != math::float64bits(math::nan()) {
                        fmt::fprintf(b, "math.Float64frombits(0x%x)\n", math::float64bits(t))
                    } else {
                        fmt::fprintf(b, "%T(%v)\n", t, t)
                    }
                }
                string as t => {
                    fmt::fprintf(b, "string(%q)\n", t)
                }
                character as t => {
                    if utf8::valid_rune(t) {
                        fmt::fprintf(b, "rune(%q)\n", t)
                    } else {
                        fmt::fprintf(b, "int32(%v)\n", t)
                    }
                }
                byte as t => {
                    fmt::fprintf(b, "byte(%q)\n", t)
                }
                [byte] as t => {
                    fmt::fprintf(b, "[]byte(%q)\n", t)
                }
                _ => {
                    panic(fmt::sprintf("unsupported type: %T", t))
                }
            }
        }
    }
    return b.bytes()
}

// unmarshal_corpus_file decodes corpus bytes into their respective values.
function unmarshal_corpus_file(b: [byte]) -> ([any], Error) {
    if b.length() == 0 {
        return (nil, fmt::errorf("cannot unmarshal empty string"))
    }
    let lines = bytes::split(b, "\n" as [byte])
    if lines.length() < 2 {
        return (nil, fmt::errorf("must include version and at least one value"))
    }
    let version = strings::trim_suffix(lines[0] as string, "\r")
    if version != enc_version1 {
        return (nil, fmt::errorf("unknown encoding version: %s", version))
    }
    let mutable vals: [any] = nil
    for line in lines[1..] {
        line = bytes::trim_space(line)
        if line.length() == 0 {
            continue
        }
        let (v, err) = parse_corpus_value(line)
        if err != nil {
            return (nil, fmt::errorf("malformed line %q: %v", line, err))
        }
        vals = vals.appending(v)
    }
    return (vals, nil)
}

function parse_corpus_value(line: [byte]) -> (any, Error) {
    let fs = token::new_file_set()
    let (expr, err) = parser::parse_expr_from(fs, "(test)", line, 0)
    if err != nil {
        return (nil, err)
    }
    let (call, ok) = try_as<&ast::CallExpr>(expr)
    if not ok {
        return (nil, fmt::errorf("expected call expression"))
    }
    if call.args.length() != 1 {
        return (nil, fmt::errorf("expected call expression with 1 argument; got %d", call.args.length()))
    }
    let arg = call.args[0]
    {
        let (array_type, ok) = try_as<&ast::ArrayType>(call.fun)
        if ok {
            if array_type.len != nil {
                return (nil, fmt::errorf("expected []byte or primitive type"))
            }
            let (elt, mutable ok) = try_as<&ast::Ident>(array_type.elt)
            if not ok or elt.name != "byte" {
                return (nil, fmt::errorf("expected []byte"))
            }
            let mutable lit: &ast::BasicLit = nil
            (lit, ok) = try_as<&ast::BasicLit>(arg)
            if not ok or lit.kind != token::STRING {
                return (nil, fmt::errorf("string literal required for type []byte"))
            }
            let (s, err) = strconv::unquote(lit.value)
            if err != nil {
                return (nil, err)
            }
            return (s as [byte], nil)
        }
    }
    let mutable id_type: &ast::Ident = nil
    {
        let (selector, mutable ok) = try_as<&ast::SelectorExpr>(call.fun)
        if ok {
            let (x_ident, ok) = try_as<&ast::Ident>(selector.x)
            if not ok or x_ident.name != "math" {
                return (nil, fmt::errorf("invalid selector type"))
            }
            when selector.sel.name is {
                "Float64frombits" => {
                    id_type = &ast::Ident { name: "float64-bits" }
                }
                "Float32frombits" => {
                    id_type = &ast::Ident { name: "float32-bits" }
                }
                _ => {
                    return (nil, fmt::errorf("invalid selector type"))
                }
            }
        } else {
            (id_type, ok) = try_as<&ast::Ident>(call.fun)
            if not ok {
                return (nil, fmt::errorf("expected []byte or primitive type"))
            }
            if id_type.name == "bool" {
                let (id, ok) = try_as<&ast::Ident>(arg)
                if not ok {
                    return (nil, fmt::errorf("malformed bool"))
                }
                if id.name == "true" {
                    return (true, nil)
                } else if id.name == "false" {
                    return (false, nil)
                } else {
                    return (nil, fmt::errorf("true or false required for type bool"))
                }
            }
        }
    }
    let mutable val: string = ""
    let mutable kind: token::Token = 0
    {
        let (op, ok) = try_as<&ast::UnaryExpr>(arg)
        if ok {
            when op.x is {
                &ast::BasicLit as lit => {
                    if op.op != token::SUB {
                        return (nil, fmt::errorf("unsupported operation on int/float: %v", op.op))
                    }
                    val = op.op.string() + lit.value
                    kind = lit.kind
                }
                &ast::Ident as lit => {
                    if lit.name != "Inf" {
                        return (nil, fmt::errorf("expected operation on int or float type"))
                    }
                    if op.op == token::SUB {
                        val = "-Inf"
                    } else {
                        val = "+Inf"
                    }
                    kind = token::FLOAT
                }
                _ => {
                    return (nil, fmt::errorf("expected operation on int or float type"))
                }
            }
        } else {
            when arg is {
                &ast::BasicLit as lit => {
                    (val, kind) = (lit.value, lit.kind)
                }
                &ast::Ident as lit => {
                    if lit.name != "NaN" {
                        return (nil, fmt::errorf("literal value required for primitive type"))
                    }
                    (val, kind) = ("NaN", token::FLOAT)
                }
                _ => {
                    return (nil, fmt::errorf("literal value required for primitive type"))
                }
            }
        }
    }
    {
        let typ = id_type.name
        when typ is {
            "string" => {
                if kind != token::STRING {
                    return (nil, fmt::errorf("string literal value required for type string"))
                }
                return strconv::unquote(val)
            }
            "byte" | "rune" => {
                if kind == token::INT {
                    when typ is {
                        "rune" => {
                            return parse_int(val, typ)
                        }
                        "byte" => {
                            return parse_uint(val, typ)
                        }
                    }
                }
                if kind != token::CHAR {
                    return (nil, fmt::errorf("character literal required for byte/rune types"))
                }
                let n = val.length()
                if n < 2 {
                    return (nil, fmt::errorf("malformed character literal, missing single quotes"))
                }
                let (code, _, _, err) = strconv::unquote_char(val[1..<n - 1], '\'')
                if err != nil {
                    return (nil, err)
                }
                if typ == "rune" {
                    return (code, nil)
                }
                if code >= 256 {
                    return (nil, fmt::errorf("can only encode single byte to a byte type"))
                }
                return (code as byte, nil)
            }
            "int" | "int8" | "int16" | "int32" | "int64" => {
                if kind != token::INT {
                    return (nil, fmt::errorf("integer literal required for int types"))
                }
                return parse_int(val, typ)
            }
            "uint" | "uint8" | "uint16" | "uint32" | "uint64" => {
                if kind != token::INT {
                    return (nil, fmt::errorf("integer literal required for uint types"))
                }
                return parse_uint(val, typ)
            }
            "float32" => {
                if kind != token::FLOAT and kind != token::INT {
                    return (nil, fmt::errorf("float or integer literal required for float32 type"))
                }
                let (v, err) = strconv::parse_float(val, 32)
                return (v as float32, err)
            }
            "float64" => {
                if kind != token::FLOAT and kind != token::INT {
                    return (nil, fmt::errorf("float or integer literal required for float64 type"))
                }
                return strconv::parse_float(val, 64)
            }
            "float32-bits" => {
                if kind != token::INT {
                    return (nil, fmt::errorf("integer literal required for math.Float32frombits type"))
                }
                let (bits, err) = parse_uint(val, "uint32")
                if err != nil {
                    return (nil, err)
                }
                return (math::float32frombits(assert_as<uint32>(bits)), nil)
            }
            "float64-bits" => {
                if kind != token::FLOAT and kind != token::INT {
                    return (nil, fmt::errorf("integer literal required for math.Float64frombits type"))
                }
                let (bits, err) = parse_uint(val, "uint64")
                if err != nil {
                    return (nil, err)
                }
                return (math::float64frombits(assert_as<uint64>(bits)), nil)
            }
            _ => {
                return (nil, fmt::errorf("expected []byte or primitive type"))
            }
        }
    }
}

// parse_int returns an integer of value val and type typ.
function parse_int(val: string, typ: string) -> (any, Error) {
    when typ is {
        "int" => {
            let (i, err) = strconv::parse_int(val, 0, 64)
            return (i as integer, err)
        }
        "int8" => {
            let (i, err) = strconv::parse_int(val, 0, 8)
            return (i as int8, err)
        }
        "int16" => {
            let (i, err) = strconv::parse_int(val, 0, 16)
            return (i as int16, err)
        }
        "int32" | "rune" => {
            let (i, err) = strconv::parse_int(val, 0, 32)
            return (i as int32, err)
        }
        "int64" => {
            return strconv::parse_int(val, 0, 64)
        }
        _ => {
            panic("unreachable")
        }
    }
}

// parse_uint returns an unsigned integer of value val and type typ.
function parse_uint(val: string, typ: string) -> (any, Error) {
    when typ is {
        "uint" => {
            let (i, err) = strconv::parse_uint(val, 0, 64)
            return (i as uint, err)
        }
        "uint8" | "byte" => {
            let (i, err) = strconv::parse_uint(val, 0, 8)
            return (i as uint8, err)
        }
        "uint16" => {
            let (i, err) = strconv::parse_uint(val, 0, 16)
            return (i as uint16, err)
        }
        "uint32" => {
            let (i, err) = strconv::parse_uint(val, 0, 32)
            return (i as uint32, err)
        }
        "uint64" => {
            return strconv::parse_uint(val, 0, 64)
        }
        _ => {
            panic("unreachable")
        }
    }
}
