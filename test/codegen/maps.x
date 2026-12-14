// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/maps.x
module codegen

export function access_int1(m: {integer: integer}) -> integer {
    return m[5]
}

export function access_int2(m: {integer: integer}) -> boolean {
    let (_, ok) = m[5]
    return ok
}

export function access_string1(m: {string: integer}) -> integer {
    return m["abc"]
}

export function access_string2(m: {string: integer}) -> boolean {
    let (_, ok) = m["abc"]
    return ok
}

export function access_string_int_array2(m: {string: [integer; 16]}, k: string) -> boolean {
    let (_, ok) = m[k]
    return ok
}

export struct Struct {
    export a: integer,
    export b: integer,
    export c: integer,
    export d: integer,
    export e: integer,
    export f: integer,
    export g: integer,
    export h: integer,
    export i: integer,
    export j: integer,
}

export function access_string_struct2(m: {string: Struct}, k: string) -> boolean {
    let (_, ok) = m[k]
    return ok
}

export function access_int_array_large2(m: {integer: [integer; 512]}, k: integer) -> boolean {
    let (_, ok) = m[k]
    return ok
}

export function lookup_string_conversion_simple(m: {string: integer}, bytes: [byte]) -> integer {
    return m[bytes as string]
}

export function lookup_string_conversion_struct_lit(m: {struct { string: string }: integer}, bytes: [byte]) -> integer {
    return m[struct { string: string } { string: bytes as string }]
}

export function lookup_string_conversion_array_lit(m: {[string; 2]: integer}, bytes: [byte]) -> integer {
    return m[([string; 2]) { bytes as string, bytes as string }]
}

export function lookup_string_conversion_nested_lit(m: {[struct { s: [string; 1] }; 1]: integer}, bytes: [byte]) -> integer {
    return m[([struct { s: [string; 1] }; 1]) { struct { s: [string; 1] } { s: ([string; 1]) { bytes as string } } }]
}

export function lookup_string_conversion_keyed_array_lit(m: {[string; 2]: integer}, bytes: [byte]) -> integer {
    return m[([string; 2]) { bytes as string, "" }]
}

export function lookup_string_conversion1(m: {string: integer}, bytes: [byte]) -> integer {
    let s = bytes as string
    return m[s]
}

export function lookup_string_conversion2(m: &{string: integer}, bytes: [byte]) -> integer {
    let s = bytes as string
    return (*m)[s]
}

export function lookup_string_conversion3(m: {string: integer}, bytes: [byte]) -> (integer, boolean) {
    let s = bytes as string
    let (r, ok) = m[s]
    return (r, ok)
}

export function delete_string_conversion(m: {string: integer}, bytes: [byte]) {
    let s = bytes as string
    m.remove(s)
}

export function map_clear_reflexive(m: {integer: integer}) {
    for k in m.keys() {
        m.remove(k)
    }
}

export function map_clear_indirect(m: {integer: integer}) {
    let s = struct { m: {integer: integer} } { m: m }
    for k in s.m.keys() {
        s.m.remove(k)
    }
}

export function map_clear_pointer(m: {&byte: integer}) {
    for k in m.keys() {
        m.remove(k)
    }
}

export function map_clear_not_reflexive(m: {float: integer}) {
    for k in m.keys() {
        m.remove(k)
    }
}

export function map_clear_interface(m: {any: integer}) {
    for k in m.keys() {
        m.remove(k)
    }
}

export function map_clear_side_effect(m: {integer: integer}) -> integer {
    let mutable k = 0
    for _range_k in m.keys() {
        k = _range_k
        m.remove(k)
    }
    return k
}

export function map_literal_sizing(x: integer) -> ({integer: integer}, {integer: integer}) {
    let m = {
        0: 0,
        1: 1,
        2: 2,
        3: 3,
        4: 4,
        5: 5,
        6: 6,
        7: 7,
        8: 8,
        9: 9,
        10: 10,
        11: 11,
        12: 12,
        13: 13,
        14: 14,
        15: 15,
        16: 16,
        17: 17,
        18: 18,
        19: 19,
        20: 20,
        21: 21,
        22: 22,
        23: 23,
        24: 24,
        25: 25,
        26: 26,
        27: 27,
        28: 28,
        29: 29,
        30: 30,
        31: 32,
        32: 32,
    }
    let n = {
        0: 0,
        1: 1,
        2: 2,
        3: 3,
        4: 4,
        5: 5,
        6: 6,
        7: 7,
        8: 8,
        9: 9,
        10: 10,
        11: 11,
        12: 12,
        13: 13,
        14: 14,
        15: 15,
        16: 16,
        17: 17,
        18: 18,
        19: 19,
        20: 20,
        21: 21,
        22: 22,
        23: 23,
        24: 24,
        25: 25,
        26: 26,
        27: 27,
        28: 28,
        29: 29,
        30: 30,
        31: 32,
        32: 32,
    }
    return (m, n)
}
