// build -goexperiment regabi,regabiargs
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/bad_select_crash.x
module main

import fmt
import os
import reflect

function main() {
    caller2()
    if fail_count != 0 {
        fmt::fprintf(os::stderr, "FAILURES: %d\n", fail_count)
        os::exit(2)
    }
}

export let mutable param_fail_count: integer

export let mutable return_fail_count: integer

export let mutable fail_count: integer

export let mutable mode: string

export type UtilsType = integer

//x:noinline
export function note_failure(cm: integer, pidx: integer, fidx: integer, pkg: string, pref: string, parm_no: integer, isret: boolean, _: uint64) {
    if isret {
        if param_fail_count != 0 {
            return
        }
        return_fail_count += 1
    } else {
        param_fail_count += 1
    }
    fmt::fprintf(os::stderr, "Error: fail %s |%d|%d|%d| =%s.Test%d= %s %d\n", mode, cm, pidx, fidx, pkg, fidx, pref, parm_no)
    if param_fail_count + fail_count + return_fail_count > 9999 {
        os::exit(1)
    }
}

//x:noinline
export function note_failure_elem(cm: integer, pidx: integer, fidx: integer, pkg: string, pref: string, parm_no: integer, elem: integer, isret: boolean, _: uint64) {
    if isret {
        if param_fail_count != 0 {
            return
        }
        return_fail_count += 1
    } else {
        param_fail_count += 1
    }
    fmt::fprintf(os::stderr, "Error: fail %s |%d|%d|%d| =%s.Test%d= %s %d elem %d\n", mode, cm, pidx, fidx, pkg, fidx, pref, parm_no, elem)
    if param_fail_count + fail_count + return_fail_count > 9999 {
        os::exit(1)
    }
}

export function begin_fcn() {
    param_fail_count = 0
    return_fail_count = 0
}

export function end_fcn() {
    fail_count += param_fail_count
    fail_count += return_fail_count
}

export function caller2() {
    begin_fcn()
    let c0 = StructF2S0 { f0: ArrayF2S1E1 { new_3((-0.4418990509835844) as float) } }
    let c1 = ArrayF2S2E1 { StructF2S1 { f1: "􂊇񊶿" } }
    let c2 = 4162 as int16
    let c3 = (-7.667096e+37) as float32
    let c4 = 3202175648847048679 as int64
    let mutable p0: ArrayF2S0E0 = ArrayF2S0E0::zero()
    p0 = ArrayF2S0E0::zero()
    let mutable p1: uint8 = 0
    p1 = 57 as uint8
    let mutable p2: uint16 = 0
    p2 = 10920 as uint16
    let mutable p3: float = 0.0
    p3 = (-1.597256501942112) as float
    mode = ""
    let (r0, r1, r2, r3, r4) = test2(p0, p1, p2, p3)
    if not equal_struct_f2_s0(r0, c0) {
        note_failure(9, 42, 2, "genChecker42", "return", 0, true, 0 as uint64)
    }
    if r1 != c1 {
        note_failure(9, 42, 2, "genChecker42", "return", 1, true, 0 as uint64)
    }
    if r2 != c2 {
        note_failure(9, 42, 2, "genChecker42", "return", 2, true, 0 as uint64)
    }
    if r3 != c3 {
        note_failure(9, 42, 2, "genChecker42", "return", 3, true, 0 as uint64)
    }
    if r4 != c4 {
        note_failure(9, 42, 2, "genChecker42", "return", 4, true, 0 as uint64)
    }
    mode = "reflect"
    let rc = reflect::value_of(test2)
    let rvslice = rc.call([reflect::value_of(p0), reflect::value_of(p1), reflect::value_of(p2), reflect::value_of(p3)])
    let rr0i = rvslice[0].interface()
    let rr0v = assert_as<StructF2S0>(rr0i)
    if not equal_struct_f2_s0(rr0v, c0) {
        note_failure(9, 42, 2, "genChecker42", "return", 0, true, 0 as uint64)
    }
    let rr1i = rvslice[1].interface()
    let rr1v = assert_as<ArrayF2S2E1>(rr1i)
    if rr1v != c1 {
        note_failure(9, 42, 2, "genChecker42", "return", 1, true, 0 as uint64)
    }
    let rr2i = rvslice[2].interface()
    let rr2v = assert_as<int16>(rr2i)
    if rr2v != c2 {
        note_failure(9, 42, 2, "genChecker42", "return", 2, true, 0 as uint64)
    }
    let rr3i = rvslice[3].interface()
    let rr3v = assert_as<float32>(rr3i)
    if rr3v != c3 {
        note_failure(9, 42, 2, "genChecker42", "return", 3, true, 0 as uint64)
    }
    let rr4i = rvslice[4].interface()
    let rr4v = assert_as<int64>(rr4i)
    if rr4v != c4 {
        note_failure(9, 42, 2, "genChecker42", "return", 4, true, 0 as uint64)
    }
    end_fcn()
}

export struct StructF0S0 {}

export type ArrayF0S0E2 = [int16; 2]

export type ArrayF0S1E1 = [StructF0S0; 1]

export struct StructF1S0 {
    export f0: StructF1S1,
    _array_f1_s0_e4: ArrayF1S0E4,
}

export struct StructF1S1 {}

export struct StructF1S2 {
    export f0: uint32,
    export f1: uint8,
    export f2: string,
    export f3: string,
    export f4: ArrayF1S1E1,
}

export struct StructF1S3 {
    export f0: float,
}

export struct StructF1S4 {
    _int32: int32,
    export f1: float32,
}

export struct StructF1S5 {
    export f0: uint16,
}

export struct StructF1S6 {
    export f0: uint8,
    export f1: uint32,
}

export type ArrayF1S0E4 = [float; 4]

export type ArrayF1S1E1 = [StructF1S3; 1]

export type ArrayF1S2E2 = [StructF1S4; 2]

export type ArrayF1S3E2 = [StructF1S5; 2]

export type ArrayF1S4E4 = [ArrayF1S5E3; 4]

export type ArrayF1S5E3 = [string; 3]

export type ArrayF1S6E1 = [float; 1]

export struct StructF2S0 {
    export f0: ArrayF2S1E1,
}

// equal func for StructF2S0
//x:noinline
export function equal_struct_f2_s0(left: StructF2S0, right: StructF2S0) -> boolean {
    return equal_array_f2_s1_e1(left.f0, right.f0)
}

export struct StructF2S1 {
    _string: string,
    export f1: string,
}

export type ArrayF2S0E0 = [int8; 0]

export type ArrayF2S1E1 = [&float; 1]

// equal func for ArrayF2S1E1
//x:noinline
export function equal_array_f2_s1_e1(left: ArrayF2S1E1, right: ArrayF2S1E1) -> boolean {
    return *left[0] == *right[0]
}

export type ArrayF2S2E1 = [StructF2S1; 1]

// 5 returns 4 params
//x:registerparams
//x:noinline
export function test2(p0: ArrayF2S0E0, p1: uint8, _: uint16, p3: float) -> (StructF2S0, ArrayF2S2E1, int16, float32, int64) {
    let r0 = StructF2S0 {}
    let r1: ArrayF2S2E1 = ArrayF2S2E1::zero()
    let r2: int16 = 0
    let r3: float32 = 0.0
    let r4: int64 = 0
    let mutable pad: [uint64; 16] = ([uint64; 16])::zero()
    pad[fail_count & 0x1] += 1
    let rc0 = StructF2S0 { f0: ArrayF2S1E1 { new_3((-0.4418990509835844) as float) } }
    let rc1 = ArrayF2S2E1 { StructF2S1 { f1: "􂊇񊶿" } }
    let rc2 = 4162 as int16
    let rc3 = (-7.667096e+37) as float32
    let rc4 = 3202175648847048679 as int64
    let p1f0c = 57 as uint8
    if p1 != p1f0c {
        note_failure_elem(9, 42, 2, "genChecker42", "parm", 1, 0, false, pad[0])
        return (r0, r1, r2, r3, r4)
    }
    _ = 10920 as uint16
    let p3f0c = (-1.597256501942112) as float
    if p3 != p3f0c {
        note_failure_elem(9, 42, 2, "genChecker42", "parm", 3, 0, false, pad[0])
        return (r0, r1, r2, r3, r4)
    }
    defer function(p0: ArrayF2S0E0, p1: uint8) {
        if p1 != p1f0c {
            note_failure_elem(9, 42, 2, "genChecker42", "parm", 1, 0, false, pad[0])
            return
        }
        if p3 != p3f0c {
            note_failure_elem(9, 42, 2, "genChecker42", "parm", 3, 0, false, pad[0])
            return
        }
    }(p0, p1)
    return (rc0, rc1, rc2, rc3, rc4)
}

//x:noinline
export function new_3(i: float) -> &float {
    let mutable x = &float::zero()
    *x = i
    return x
}
