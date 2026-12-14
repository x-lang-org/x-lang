// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/mono_test.go
module types2_test

import cmd.compile.internal.types2
import errors
import fmt
import strings
import testing

function check_mono(t: &testing::T, body: string) -> Error {
    let src = "package x; import `unsafe`; var _ unsafe.Pointer;\n" + body
    let mutable buf = strings::Builder {}
    let mutable conf = types2::Config { error: function(err: Error) {
        fmt::fprintln(&buf, err)
    }, importer: default_importer() }
    typecheck(src, &conf, nil)
    if buf.len() == 0 {
        return nil
    }
    return errors::new(strings::trim_right(buf.string(), "\n"))
}

export function test_mono_good(mutable t: &testing::T) {
    for (i, good) in goods {
        {
            let err = check_mono(t, good)
            if err != nil {
                t.common.errorf("%d: unexpected failure: %v", i, err)
            }
        }
    }
}

export function test_mono_bad(mutable t: &testing::T) {
    for (i, bad) in bads {
        {
            let err = check_mono(t, bad)
            if err == nil {
                t.common.errorf("%d: unexpected success", i)
            } else {
                t.common.log(err)
            }
        }
    }
}

let goods = [
    "func F[T any](x T) { F(x) }", "func F[T, U, V any]() { F[U, V, T](); F[V, T, U]() }",
    "type Ring[A, B, C any] struct { L *Ring[B, C, A]; R *Ring[C, A, B] }",
    "func F[T any]() { type U[T any] [unsafe.Sizeof(F[*T])]byte }",
    "func F[T any]() { type U[T any] [unsafe.Sizeof(F[*T])]byte; var _ U[int] }",
    "type U[T any] [unsafe.Sizeof(F[*T])]byte; func F[T any]() { var _ U[U[int]] }",
    "func F[T any]() { type A = int; F[A]() }"
]

let bads = [
    "func F[T any](x T) { F(&x) }", "func F[T any]() { F[*T]() }",
    "func F[T any]() { F[[]T]() }", "func F[T any]() { F[[1]T]() }",
    "func F[T any]() { F[chan T]() }", "func F[T any]() { F[map[*T]int]() }",
    "func F[T any]() { F[map[error]T]() }", "func F[T any]() { F[func(T)]() }",
    "func F[T any]() { F[func() T]() }", "func F[T any]() { F[struct{ t T }]() }",
    "func F[T any]() { F[interface{ t() T }]() }",
    "type U[_ any] int; func F[T any]() { F[U[T]]() }",
    "func F[T any]() { type U int; F[U]() }", "func F[T any]() { type U int; F[*U]() }",
    "type U[T any] int; func (U[T]) m() { var _ U[*T] }",
    "type U[T any] int; func (*U[T]) m() { var _ U[*T] }",
    "type U[T1 any] [unsafe.Sizeof(F[*T1])]byte; func F[T2 any]() { var _ U[T2] }",
    "func F[A, B, C, D, E any]() { F[B, C, D, E, *A]() }",
    "type U[_ any] int; const X = unsafe.Sizeof(func() { type A[T any] U[A[*T]] })",
    "func F[T any]() { type A = *T; F[A]() }", "type A[T any] struct { _ A[*T] }",
    "type T struct{}; func (t T) M[P any]() { t.M[*P]() }",
    "type T struct{}; func (t T) A[P any]() { t.B[*P]() }; func (t T) B[Q any]() { t.A[*Q]() }",
    "type G[T any] int; func (g G[T]) M[P any]() { g.M[*P]() }",
    "type G[T any] int; func (g G[T]) A[P any]() { g.B[*P]() }; func (g G[T]) B[Q any]() { g.A[*Q]() }"
]
