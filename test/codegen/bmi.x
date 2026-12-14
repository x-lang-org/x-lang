// asmcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/bmi.x
module codegen

function andn64(x: int64, y: int64) -> int64 {
    return x & ~y
}

function andn32(x: int32, y: int32) -> int32 {
    return x & ~y
}

function blsi64(x: int64) -> int64 {
    return x & -x
}

function blsi32(x: int32) -> int32 {
    return x & -x
}

function blsmsk64(x: int64) -> int64 {
    return x ^ (x - 1)
}

function blsmsk32(x: int32) -> int32 {
    return x ^ (x - 1)
}

function blsr64(x: int64) -> int64 {
    return x & (x - 1)
}

function blsr32(x: int32) -> int32 {
    return x & (x - 1)
}

function is_power_of_two64(x: int64) -> boolean {
    return blsr64(x) == 0
}

function is_power_of_two32(x: int32) -> boolean {
    return blsr32(x) == 0
}

function is_power_of_two_select64(x: int64, a: int64, b: int64) -> int64 {
    let mutable r: int64 = 0
    if is_power_of_two64(x) {
        r = a
    } else {
        r = b
    }
    return r * 2
}

function is_power_of_two_select32(x: int32, a: int32, b: int32) -> int32 {
    let mutable r: int32 = 0
    if is_power_of_two32(x) {
        r = a
    } else {
        r = b
    }
    return r * 2
}

function is_power_of_two_branch64(x: int64, a: (boolean) -> unit, b: (string) -> unit) {
    if is_power_of_two64(x) {
        a(true)
    } else {
        b("false")
    }
}

function is_power_of_two_branch32(x: int32, a: (boolean) -> unit, b: (string) -> unit) {
    if is_power_of_two32(x) {
        a(true)
    } else {
        b("false")
    }
}

function is_not_power_of_two64(x: int64) -> boolean {
    return blsr64(x) != 0
}

function is_not_power_of_two32(x: int32) -> boolean {
    return blsr32(x) != 0
}

function is_not_power_of_two_select64(x: int64, a: int64, b: int64) -> int64 {
    let mutable r: int64 = 0
    if is_not_power_of_two64(x) {
        r = a
    } else {
        r = b
    }
    return r * 2
}

function is_not_power_of_two_select32(x: int32, a: int32, b: int32) -> int32 {
    let mutable r: int32 = 0
    if is_not_power_of_two32(x) {
        r = a
    } else {
        r = b
    }
    return r * 2
}

function is_not_power_of_two_branch64(x: int64, a: (boolean) -> unit, b: (string) -> unit) {
    if is_not_power_of_two64(x) {
        a(true)
    } else {
        b("false")
    }
}

function is_not_power_of_two_branch32(x: int32, a: (boolean) -> unit, b: (string) -> unit) {
    if is_not_power_of_two32(x) {
        a(true)
    } else {
        b("false")
    }
}

function sarx64(x: int64, y: int64) -> int64 {
    return x >> y
}

function sarx32(x: int32, y: int32) -> int32 {
    return x >> y
}

function sarx64_load(x: [int64], i: integer) -> int64 {
    let mutable s = x[i] >> (i & 63)
    s = x[i + 1] >> (s & 63)
    return s
}

function sarx32_load(x: [int32], i: integer) -> int32 {
    let mutable s = x[i] >> (i & 63)
    s = x[i + 1] >> (s & 63)
    return s
}

function shlrx64(x: uint64, y: uint64) -> uint64 {
    let mutable s = x >> y
    s = s << y
    return s
}

function shlrx32(x: uint32, y: uint32) -> uint32 {
    let mutable s = x >> y
    s = s << y
    return s
}

function shlrx64_load(x: [uint64], i: integer, mutable s: uint64) -> uint64 {
    s = x[i] >> i
    s = x[i + 1] << s
    return s
}

function shlrx32_load(x: [uint32], i: integer, mutable s: uint32) -> uint32 {
    s = x[i] >> i
    s = x[i + 1] << s
    return s
}
