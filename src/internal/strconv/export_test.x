// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/export_test.go
module strconv

export let log10_pow2 = log10_pow2_inner

export let log2_pow10 = log2_pow10_inner

export let parse_float_prefix = parse_float_prefix_inner

export function new_decimal(i: uint64) -> &Decimal {
    let mutable d = &Decimal {}
    d.assign(i)
    return d
}

export function set_optimize(b: boolean) -> boolean {
    let old = optimize
    optimize = b
    return old
}
