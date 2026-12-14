// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/moveload_test.go
module test

import testing

// From issue #77720.
struct MoveLoadBenchHandle<T> {
    value_field: &T,
}

export function (h: MoveLoadBenchHandle<T>).value() -> T {
    return *h.value
}

struct MoveLoadBenchBig {
    typ: int8,
    index: int64,
    str: string,
    pkg_id: string,
    dummy_field: [byte; 1024],
}

struct MoveLoadBenchS {
    h: MoveLoadBenchHandle<MoveLoadBenchBig>,
}

let mutable move_load_bench_sink: int8 = 0

function move_load_bench_typ_via_value(s: MoveLoadBenchS) -> int8 {
    return s.h.value().typ
}

function move_load_bench_typ_via_ptr(s: MoveLoadBenchS) -> int8 {
    return (*s.h.value).typ
}

function benchmark_move_load(mutable b: &testing::B, f: (MoveLoadBenchS) -> int8) {
    let mutable backing = ([MoveLoadBenchBig])::with_length(1 << 10)
    let mutable ss = ([MoveLoadBenchS])::with_length(backing.length())
    for i in 0..<backing.length() {
        backing[i].typ = i as int8
        ss[i] = MoveLoadBenchS { h: MoveLoadBenchHandle<MoveLoadBenchBig> { value: &backing[i] } }
    }
    b.reset_timer()
    let mutable x: int8 = 0
    {
        let mutable i = 0
        while i < b.n {
            x += f(ss[i & (ss.length() - 1)])
            i += 1
        }
    }
    move_load_bench_sink = x
}

export function benchmark_move_load_typ_via_value(b: &testing::B) {
    benchmark_move_load(b, move_load_bench_typ_via_value)
}

export function benchmark_move_load_typ_via_ptr(b: &testing::B) {
    benchmark_move_load(b, move_load_bench_typ_via_ptr)
}
