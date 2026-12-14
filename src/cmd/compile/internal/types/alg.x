// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/alg.go
module types

import cmd.compile.internal.base

// AlgKind describes the kind of algorithms used for comparing and
// hashing a Type.
export type AlgKind = int8

export const AUNK: AlgKind = 0

export const ANOEQ: AlgKind = 1

export const ANOALG: AlgKind = 2

export const AMEM: AlgKind = 3

export const AMEM0: AlgKind = 4

export const AMEM8: AlgKind = 5

export const AMEM16: AlgKind = 6

export const AMEM32: AlgKind = 7

export const AMEM64: AlgKind = 8

export const AMEM128: AlgKind = 9

export const ASTRING: AlgKind = 10

export const AINTER: AlgKind = 11

export const ANILINTER: AlgKind = 12

export const AFLOAT32: AlgKind = 13

export const AFLOAT64: AlgKind = 14

export const ACPLX64: AlgKind = 15

export const ACPLX128: AlgKind = 16

export const ASPECIAL: AlgKind = 17

// Most kinds are priority 0. Higher numbers are higher priority, in that
// the higher priority kinds override lower priority kinds.
let alg_priority = ([int8; ASPECIAL + 1]) { 0, 2, 3, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 }

// Type.set_alg sets the algorithm type of t to a, if it is of higher
// priority to the current algorithm type.
function (mutable t: &Type).set_alg(a: AlgKind) {
    if t.alg == AUNK {
        base::fatalf("setAlg(%v,%s) starting with unknown priority", t, a)
    }
    if alg_priority[a] > alg_priority[t.alg] {
        t.alg = a
    } else if a != t.alg and alg_priority[a] == alg_priority[t.alg] {
        base::fatalf("ambiguous priority %s and %s", a, t.alg)
    }
}

// alg_type returns the AlgKind used for comparing and hashing Type t.
export function alg_type(t: &Type) -> AlgKind {
    calc_size(t)
    return t.alg
}

// type_has_no_alg reports whether t does not have any associated hash/eq
// algorithms because t, or some component of t, is marked Noalg.
export function type_has_no_alg(t: &Type) -> boolean {
    return alg_type(t) == ANOALG
}

// is_comparable reports whether t is a comparable type.
export function is_comparable(t: &Type) -> boolean {
    let a = alg_type(t)
    return a != ANOEQ and a != ANOALG
}

// incomparable_field returns an incomparable Field of struct Type t, if any.
export function incomparable_field(mutable t: &Type) -> &Field {
    for f in t.fields() {
        if not is_comparable(f.type) {
            return f
        }
    }
    return nil
}

// is_padded_field reports whether the i'th field of struct type t is followed
// by padding.
export function is_padded_field(mutable t: &Type, i: integer) -> boolean {
    if not t.is_struct() {
        base::fatalf("IsPaddedField called non-struct %v", t)
    }
    let mutable end = t.width
    if i + 1 < t.num_fields() {
        end = t.field(i + 1).offset
    }
    return t.field(i).end() != end
}
