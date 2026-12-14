// build
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73200.x
module main

let mutable g: boolean

function main() {
    let l_4 = 0x6E54EE87 as uint32
    let v4 = (-int64_from_int64(1)) as int8
    g = v4 as int32 >= safe_mod_func_int32_t_s_s(bool_int32(l_4 >= 1), 7)
}

function safe_mod_func_int32_t_s_s(si1: int32, si2: int32) -> int32 {
    let mutable v1: int32 = 0
    if si2 == 0 {
        v1 = si1
    } else {
        v1 = si1 % si2
    }
    return v1
}

export function int64_from_int64(n: int64) -> int64 {
    return n
}

export function bool_int32(b: boolean) -> int32 {
    if b {
        return 1
    }
    return 0
}
