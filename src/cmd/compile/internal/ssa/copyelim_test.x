// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/copyelim_test.go
module ssa

import cmd.compile.internal.types
import fmt
import testing
import unsafe as _

//go:linkname benchmark_copy_elim1 cmd/compile/internal/ssa.BenchmarkCopyElim1
export function benchmark_copy_elim1(b: &testing::B) {
    benchmark_copy_elim(b, 1)
}

//go:linkname benchmark_copy_elim10 cmd/compile/internal/ssa.BenchmarkCopyElim10
export function benchmark_copy_elim10(b: &testing::B) {
    benchmark_copy_elim(b, 10)
}

//go:linkname benchmark_copy_elim100 cmd/compile/internal/ssa.BenchmarkCopyElim100
export function benchmark_copy_elim100(b: &testing::B) {
    benchmark_copy_elim(b, 100)
}

//go:linkname benchmark_copy_elim1000 cmd/compile/internal/ssa.BenchmarkCopyElim1000
export function benchmark_copy_elim1000(b: &testing::B) {
    benchmark_copy_elim(b, 1000)
}

//go:linkname benchmark_copy_elim10000 cmd/compile/internal/ssa.BenchmarkCopyElim10000
export function benchmark_copy_elim10000(b: &testing::B) {
    benchmark_copy_elim(b, 10000)
}

//go:linkname benchmark_copy_elim100000 cmd/compile/internal/ssa.BenchmarkCopyElim100000
export function benchmark_copy_elim100000(b: &testing::B) {
    benchmark_copy_elim(b, 100000)
}

//go:linkname benchmark_copy_elim cmd/compile/internal/ssa.benchmarkCopyElim
function benchmark_copy_elim(b: &testing::B, n: integer) {
    let mutable c = test_config(b)
    let mutable values = ([any])::with_capacity(n + 2)
    values = values.appending(valu("mem", OP_INIT_MEM, types::type_mem, 0, nil))
    let mutable last = "mem"
    {
        let mutable i = 0
        while i < n {
            let name = fmt::sprintf("copy%d", i)
            values = values.appending(valu(name, OP_COPY, types::type_mem, 0, nil, last))
            last = name
            i += 1
        }
    }
    values = values.appending(exit(last))
    {
        let mutable i = 0
        while i < values.length() / 2 {
            (values[i], values[values.length() - 1 - i]) = (values[values.length() - 1 - i], values[i])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            let fun = c.fun("entry", bloc("entry", values...))
            copyelim(fun.f)
            i += 1
        }
    }
}
