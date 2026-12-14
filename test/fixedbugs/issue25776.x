// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue25776.x
module main

export const UPPER = true

const BLAS_UPPER = 121

const BAD_TRIANGLE = "bad triangle"

// Triangular represents a triangular matrix. Triangular matrices are always square.
export interface Triangular {
    function tryangle() -> (integer, boolean)
    function triangle() -> (integer, boolean)
}

// Blas64_Triangular represents a triangular matrix using the conventional storage scheme.
struct Blas64_Triangular {
    export stride: integer,
    export uplo: integer,
}

// TriDense represents an upper or lower triangular matrix in dense storage
// format.
export struct TriDense {
    mat: Blas64_Triangular,
}

export function new_tri_dense() -> &TriDense {
    return &TriDense { mat: Blas64_Triangular { stride: 3, uplo: BLAS_UPPER } }
}

function (t: &TriDense).is_upper() -> boolean {
    return is_upper_uplo(t.mat.uplo)
}

function (t: &TriDense).tri_kind() -> boolean {
    return is_upper_uplo(t.mat.uplo)
}

function is_upper_uplo(u: integer) -> boolean {
    when u is {
        BLAS_UPPER => {
            return true
        }
        _ => {
            panic(BAD_TRIANGLE)
        }
    }
}

export function (t: &TriDense).is_zero() -> boolean {
    return t.mat.stride == 0
}

//x:noinline
export function (t: &TriDense).scale_tri(f: float, a: Triangular) {
    let (n, kind) = a.triangle()
    if kind == false {
        println("ScaleTri n, kind=", n, ", ", kind, " (FAIL, expected true)")
    }
}

//x:noinline
export function (t: &TriDense).scale_try(f: float, a: Triangular) {
    let (n, kind) = a.tryangle()
    if kind == false {
        println("ScaleTry n, kind=", n, ", ", kind, " (FAIL, expected true)")
    }
}

// TriDense.triangle failed (before fix)
export function (mutable t: &TriDense).triangle() -> (integer, boolean) {
    return (3, not t.is_zero() and t.tri_kind())
}

// TriDense.tryangle works -- difference is not-named output parameters.
export function (mutable t: &TriDense).tryangle() -> (integer, boolean) {
    return (3, not t.is_zero() and t.tri_kind())
}

function main() {
    let mutable ta = new_tri_dense()
    let (n, kind) = ta.triangle()
    if kind == false {
        println("    main n, kind=", n, ", ", kind, " (FAIL, expected true)")
    }
    ta.scale_tri(1, ta)
    ta.scale_try(1, ta)
}
