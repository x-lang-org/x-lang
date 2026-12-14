// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/serialize.go
module inlheur

import strings

export function (func_props: &FuncProps).serialize_to_string() -> string {
    if func_props == nil {
        return ""
    }
    let mutable sb = strings::Builder {}
    write_uleb128(&sb, func_props.flags as uint64)
    write_uleb128(&sb, func_props.param_flags.length() as uint64)
    for pf in func_props.param_flags {
        write_uleb128(&sb, pf as uint64)
    }
    write_uleb128(&sb, func_props.result_flags.length() as uint64)
    for rf in func_props.result_flags {
        write_uleb128(&sb, rf as uint64)
    }
    return sb.string()
}

export function deserialize_from_string(s: string) -> &FuncProps {
    if s.length() == 0 {
        return nil
    }
    let mutable func_props = FuncProps {}
    let mutable v: uint64 = 0
    let mutable sl = s as [byte]
    (v, sl) = read_uleb128(sl)
    func_props.flags = v as FuncPropBits
    (v, sl) = read_uleb128(sl)
    func_props.param_flags = ([ParamPropBits])::with_length(v)
    for i in 0..<func_props.param_flags.length() {
        (v, sl) = read_uleb128(sl)
        func_props.param_flags[i] = v as ParamPropBits
    }
    (v, sl) = read_uleb128(sl)
    func_props.result_flags = ([ResultPropBits])::with_length(v)
    for i in 0..<func_props.result_flags.length() {
        (v, sl) = read_uleb128(sl)
        func_props.result_flags[i] = v as ResultPropBits
    }
    return &func_props
}

function read_uleb128(mutable sl: [byte]) -> (uint64, [byte]) {
    let mutable value: uint64 = 0
    let mutable shift: uint = 0
    loop {
        let b = sl[0]
        sl = sl[1..]
        value |= ((b & 0x7F) as uint64) << shift
        if b & 0x80 == 0 {
            break
        }
        shift += 7
    }
    return (value, sl)
}

function write_uleb128(mutable sb: &strings::Builder, mutable v: uint64) {
    if v < 128 {
        sb.write_byte(v as uint8)
        return
    }
    let mutable more = true
    while more {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        more = v != 0
        if more {
            c |= 0x80
        }
        sb.write_byte(c)
    }
}
