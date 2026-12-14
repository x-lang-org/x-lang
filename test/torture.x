// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Various tests for expressions with high complexity.

// X 0.0.1 — test/torture.x
module main

// Concatenate 16 4-bit integers into a 64-bit number.
function concat(s: &[byte; 16]) -> uint64 {
    let r = ((((((((((((((((((((((((((((((s[0] as uint64) << 4) | (s[1] as uint64)) << 4) | (s[2] as uint64)) << 4) | (s[3] as uint64)) << 4) | (s[4] as uint64)) << 4) | (s[5] as uint64)) << 4) | (s[6] as uint64)) << 4) | (s[7] as uint64)) << 4) | (s[8] as uint64)) << 4) | (s[9] as uint64)) << 4) | (s[10] as uint64)) << 4) | (s[11] as uint64)) << 4) | (s[12] as uint64)) << 4) | (s[13] as uint64)) << 4) | (s[14] as uint64)) << 4) | (s[15] as uint64)
    return r
}

// Compute the determinant of a 4x4-matrix by the sum
// over all index permutations.
function determinant(m: [[float; 4]; 4]) -> float {
    return m[0][0] * m[1][1] * m[2][2] * m[3][3] - m[0][0] * m[1][1] * m[2][3] * m[3][2] - m[0][0] * m[1][2] * m[2][1] * m[3][3] + m[0][0] * m[1][2] * m[2][3] * m[3][1] + m[0][0] * m[1][3] * m[2][1] * m[3][2] - m[0][0] * m[1][3] * m[2][2] * m[3][1] - m[0][1] * m[1][0] * m[2][2] * m[3][3] + m[0][1] * m[1][0] * m[2][3] * m[3][2] + m[0][1] * m[1][2] * m[2][0] * m[3][3] - m[0][1] * m[1][2] * m[2][3] * m[3][0] - m[0][1] * m[1][3] * m[2][0] * m[3][2] + m[0][1] * m[1][3] * m[2][2] * m[3][0] + m[0][2] * m[1][0] * m[2][1] * m[3][3] - m[0][2] * m[1][0] * m[2][3] * m[3][1] - m[0][2] * m[1][1] * m[2][0] * m[3][3] + m[0][2] * m[1][1] * m[2][3] * m[3][0] + m[0][2] * m[1][3] * m[2][0] * m[3][1] - m[0][2] * m[1][3] * m[2][1] * m[3][0] - m[0][3] * m[1][0] * m[2][1] * m[3][2] + m[0][3] * m[1][0] * m[2][2] * m[3][1] + m[0][3] * m[1][1] * m[2][0] * m[3][2] - m[0][3] * m[1][1] * m[2][2] * m[3][0] - m[0][3] * m[1][2] * m[2][0] * m[3][1] + m[0][3] * m[1][2] * m[2][1] * m[3][0]
}

// Compute the determinant of a 4x4-matrix by the sum
// over all index permutations.
function determinant_int(m: [[integer; 4]; 4]) -> integer {
    return m[0][0] * m[1][1] * m[2][2] * m[3][3] - m[0][0] * m[1][1] * m[2][3] * m[3][2] - m[0][0] * m[1][2] * m[2][1] * m[3][3] + m[0][0] * m[1][2] * m[2][3] * m[3][1] + m[0][0] * m[1][3] * m[2][1] * m[3][2] - m[0][0] * m[1][3] * m[2][2] * m[3][1] - m[0][1] * m[1][0] * m[2][2] * m[3][3] + m[0][1] * m[1][0] * m[2][3] * m[3][2] + m[0][1] * m[1][2] * m[2][0] * m[3][3] - m[0][1] * m[1][2] * m[2][3] * m[3][0] - m[0][1] * m[1][3] * m[2][0] * m[3][2] + m[0][1] * m[1][3] * m[2][2] * m[3][0] + m[0][2] * m[1][0] * m[2][1] * m[3][3] - m[0][2] * m[1][0] * m[2][3] * m[3][1] - m[0][2] * m[1][1] * m[2][0] * m[3][3] + m[0][2] * m[1][1] * m[2][3] * m[3][0] + m[0][2] * m[1][3] * m[2][0] * m[3][1] - m[0][2] * m[1][3] * m[2][1] * m[3][0] - m[0][3] * m[1][0] * m[2][1] * m[3][2] + m[0][3] * m[1][0] * m[2][2] * m[3][1] + m[0][3] * m[1][1] * m[2][0] * m[3][2] - m[0][3] * m[1][1] * m[2][2] * m[3][0] - m[0][3] * m[1][2] * m[2][0] * m[3][1] + m[0][3] * m[1][2] * m[2][1] * m[3][0]
}

// Compute the determinant of a 4x4-matrix by the sum
// over all index permutations.
function determinant_byte(m: [[byte; 4]; 4]) -> byte {
    return m[0][0] * m[1][1] * m[2][2] * m[3][3] - m[0][0] * m[1][1] * m[2][3] * m[3][2] - m[0][0] * m[1][2] * m[2][1] * m[3][3] + m[0][0] * m[1][2] * m[2][3] * m[3][1] + m[0][0] * m[1][3] * m[2][1] * m[3][2] - m[0][0] * m[1][3] * m[2][2] * m[3][1] - m[0][1] * m[1][0] * m[2][2] * m[3][3] + m[0][1] * m[1][0] * m[2][3] * m[3][2] + m[0][1] * m[1][2] * m[2][0] * m[3][3] - m[0][1] * m[1][2] * m[2][3] * m[3][0] - m[0][1] * m[1][3] * m[2][0] * m[3][2] + m[0][1] * m[1][3] * m[2][2] * m[3][0] + m[0][2] * m[1][0] * m[2][1] * m[3][3] - m[0][2] * m[1][0] * m[2][3] * m[3][1] - m[0][2] * m[1][1] * m[2][0] * m[3][3] + m[0][2] * m[1][1] * m[2][3] * m[3][0] + m[0][2] * m[1][3] * m[2][0] * m[3][1] - m[0][2] * m[1][3] * m[2][1] * m[3][0] - m[0][3] * m[1][0] * m[2][1] * m[3][2] + m[0][3] * m[1][0] * m[2][2] * m[3][1] + m[0][3] * m[1][1] * m[2][0] * m[3][2] - m[0][3] * m[1][1] * m[2][2] * m[3][0] - m[0][3] * m[1][2] * m[2][0] * m[3][1] + m[0][3] * m[1][2] * m[2][1] * m[3][0]
}

export type A = [A]

// A sequence of constant indexings.
export function index_chain1(s: A) -> A {
    return s[0][0][0][0][0][0][0][0][0][0][0][0][0][0][0][0]
}

// A sequence of non-constant indexings.
export function index_chain2(s: A, i: integer) -> A {
    return s[i][i][i][i][i][i][i][i][i][i][i][i][i][i][i][i]
}

// Another sequence of indexings.
export function index_chain3(s: [integer]) -> integer {
    return s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[s[0]]]]]]]]]]]]]]]]]]]]]
}

// A right-leaning tree of byte multiplications.
function righttree(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d
}

// A left-leaning tree of byte multiplications.
function lefttree(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d
}

export struct T {
    export next: I,
}

export interface I {}

// A chains of type assertions.
export function chain_t(t: &T) -> &T {
    return assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>((assert_as<&T>(t.next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)).next)
}

export struct U {
    export children: [J],
}

export function (u: &U).child(n: integer) -> J {
    return u.children[n]
}

export interface J {
    function child(n: integer) -> J
}

export function chain_u_assert(mutable u: &U) -> &U {
    return assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>(u.child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))).child(0))
}

export function chain_u_no_assert(mutable u: &U) -> &U {
    return assert_as<&U>(u.child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0).child(0))
}

// Type assertions and slice indexing. See issue 4207.
export function chain_assert_index(u: &U) -> J {
    return (assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>((assert_as<&U>(u.children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0]
}

export struct UArr {
    export children: [J; 2],
}

export function (u: &UArr).child(n: integer) -> J {
    return u.children[n]
}

export function chain_assert_array_index(u: &UArr) -> J {
    return (assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>((assert_as<&UArr>(u.children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0]
}

export struct UArrPtr {
    export children: &[J; 2],
}

export function (u: &UArrPtr).child(n: integer) -> J {
    return u.children[n]
}

export function chain_assert_arrayptr_index(u: &UArrPtr) -> J {
    return (assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>((assert_as<&UArrPtr>(u.children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0])).children[0]
}

export function chain_div(a: integer, b: integer) -> integer {
    return a / b / a / b / a / b / a / b / a / b / a / b / a / b / a / b / a / b / a / b / a / b / a / b
}

export function chain_div_right(a: integer, b: integer) -> integer {
    return a / (b / (a / (b / (a / (b / (a / (b / (a / (b / (a / (b / (a / (b / (a / (b / (a / (b / (a / b))))))))))))))))))
}

export function chain_div_const(a: integer) -> integer {
    return a / 17 / 17 / 17 / 17 / 17 / 17 / 17 / 17 / 17 / 17 / 17
}

export function chain_mul_bytes(a: byte, b: byte, c: byte) -> byte {
    return a * (a * (a * (a * (a * (a * (a * (a * (a * b + c) + c) + c) + c) + c) + c) + c) + c) + c
}

export function chain_cap() {
    wait race {
        Channel<integer>::new(Channel<integer>::new(Channel<integer>::new(Channel<integer>::new(Channel<integer>::new().capacity()).capacity()).capacity()).capacity()).receive() => {
        }
        _ => {
        }
    }
}
