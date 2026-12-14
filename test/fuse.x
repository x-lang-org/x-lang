// errorcheck -0 -d=ssa/late_fuse/debug=1
//x:build (amd64 && !gcflags_noopt) || (arm64 && !gcflags_noopt)
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fuse.x
module main

import strings

export const CF2 = 2.0

function f_eq_eq(a: integer, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a == 0 and f < -CF2)
}

function f_eq_neq(a: int32, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a != 0 and f < -CF2)
}

function f_eq_less(a: int8, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_eq_leq(a: float, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_eq_less_u(a: uint, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_eq_leq_u(a: uint64, f: float) -> boolean {
    return (a == 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_neq_eq(a: integer, f: float) -> boolean {
    return (a != 0 and f > CF2) or (a == 0 and f < -CF2)
}

function f_neq_neq(a: int32, f: float) -> boolean {
    return (a != 0 and f > CF2) or (a != 0 and f < -CF2)
}

function f_neq_less(a: float32, f: float) -> boolean {
    return (a != 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_neq_leq(a: int16, f: float) -> boolean {
    return (a != 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_neq_less_u(a: uint, f: float) -> boolean {
    return (a != 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_neq_leq_u(a: uint32, f: float) -> boolean {
    return (a != 2 and f > CF2) or (a <= 2 and f < -CF2)
}

function f_less_eq(a: integer, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a == 0 and f < -CF2)
}

function f_less_neq(a: int32, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a != 0 and f < -CF2)
}

function f_less_less(a: float32, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_less_leq(a: float, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_leq_eq(a: float, f: float) -> boolean {
    return (a <= 0 and f > CF2) or (a == 0 and f < -CF2)
}

function f_leq_neq(a: int16, f: float) -> boolean {
    return (a <= 0 and f > CF2) or (a != 0 and f < -CF2)
}

function f_leq_less(a: float32, f: float) -> boolean {
    return (a <= 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_leq_leq(a: int8, f: float) -> boolean {
    return (a <= 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_less_u_eq(a: uint8, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a == 0 and f < -CF2)
}

function f_less_u_neq(a: uint16, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a != 0 and f < -CF2)
}

function f_less_u_less_u(a: uint32, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_less_u_leq_u(a: uint64, f: float) -> boolean {
    return (a < 0 and f > CF2) or (a <= 0 and f < -CF2)
}

function f_leq_u_eq(a: uint8, f: float) -> boolean {
    return (a <= 2 and f > CF2) or (a == 2 and f < -CF2)
}

function f_leq_u_neq(a: uint16, f: float) -> boolean {
    return (a <= 2 and f > CF2) or (a != 2 and f < -CF2)
}

function f_leq_less_u(a: uint32, f: float) -> boolean {
    return (a <= 0 and f > CF2) or (a < 0 and f < -CF2)
}

function f_leq_leq_u(a: uint64, f: float) -> boolean {
    return (a <= 2 and f > CF2) or (a <= 2 and f < -CF2)
}

function f_eq_ptr_eq_ptr(a: &integer, b: &integer, f: float) -> boolean {
    return (a == b and f > CF2) or (a == b and f < -CF2)
}

function f_eq_ptr_neq_ptr(a: &integer, b: &integer, f: float) -> boolean {
    return (a == b and f > CF2) or (a != b and f < -CF2)
}

function f_neq_ptr_eq_ptr(a: &integer, b: &integer, f: float) -> boolean {
    return (a != b and f > CF2) or (a == b and f < -CF2)
}

function f_neq_ptr_neq_ptr(a: &integer, b: &integer, f: float) -> boolean {
    return (a != b and f > CF2) or (a != b and f < -CF2)
}

function f_eq_inter_eq_inter(a: any, f: float) -> boolean {
    return (a == nil and f > CF2) or (a == nil and f < -CF2)
}

function f_eq_inter_neq_inter(a: any, f: float) -> boolean {
    return (a == nil and f > CF2) or (a != nil and f < -CF2)
}

function f_neq_inter_eq_inter(a: any, f: float) -> boolean {
    return (a != nil and f > CF2) or (a == nil and f < -CF2)
}

function f_neq_inter_neq_inter(a: any, f: float) -> boolean {
    return (a != nil and f > CF2) or (a != nil and f < -CF2)
}

function f_eq_slice_eq_slice(a: [integer], f: float) -> boolean {
    return (a == nil and f > CF2) or (a == nil and f < -CF2)
}

function f_eq_slice_neq_slice(a: [integer], f: float) -> boolean {
    return (a == nil and f > CF2) or (a != nil and f < -CF2)
}

function f_neq_slice_eq_slice(a: [integer], f: float) -> boolean {
    return (a != nil and f > CF2) or (a == nil and f < -CF2)
}

function f_neq_slice_neq_slice(a: [integer], f: float) -> boolean {
    return (a != nil and f > CF2) or (a != nil and f < -CF2)
}

function f_phi(a: string, b: string) -> string {
    let aslash = strings::has_suffix(a, "/")
    let bslash = strings::has_prefix(b, "/")
    when {
        aslash and bslash => {
            return a + b[1..]
        }
        not aslash and not bslash => {
            return a + "/" + b
        }
    }
    return a + b
}

function main() {
}
