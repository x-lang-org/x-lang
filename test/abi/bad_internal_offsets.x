// compile
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/bad_internal_offsets.x
module genChecker0

export let mutable fail_count: integer

//x:noinline
export function note_failure(fidx: integer, pkg: string, pref: string, parm_no: integer, _: uint64) {
    fail_count += 1
    if fail_count > 10 {
        panic("bad")
    }
}

//x:noinline
export function note_failure_elem(fidx: integer, pkg: string, pref: string, parm_no: integer, elem: integer, _: uint64) {
    fail_count += 1
    if fail_count > 10 {
        panic("bad")
    }
}

export struct StructF0S0 {
    export f0: int16,
    export f1: string,
    export f2: StructF0S1,
}

export struct StructF0S1 {
    _uint16: uint16,
}

// 0 returns 3 params
//x:registerparams
//x:noinline
export function test0(p0: uint32, p1: StructF0S0, p2: int32) {
    let mutable pad: [uint64; 256] = ([uint64; 256])::zero()
    pad[fail_count] += 1
    if p0 == 0 {
        return
    }
    let p1f0c = (-3096) as int16
    if p1.f0 != p1f0c {
        note_failure_elem(0, "genChecker0", "parm", 1, 0, pad[0])
        return
    }
    let p1f1c = "f6ꂅ8ˋ<"
    if p1.f1 != p1f1c {
        note_failure_elem(0, "genChecker0", "parm", 1, 1, pad[0])
        return
    }
    let p1f2c = StructF0S1 {}
    if p1.f2 != p1f2c {
        note_failure_elem(0, "genChecker0", "parm", 1, 2, pad[0])
        return
    }
    let p2f0c = 496713155 as int32
    if p2 != p2f0c {
        note_failure_elem(0, "genChecker0", "parm", 2, 0, pad[0])
        return
    }
    test0(p0 - 1, p1, p2)
    return
}
