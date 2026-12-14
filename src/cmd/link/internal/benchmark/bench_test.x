// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/benchmark/bench_test.go
module benchmark

import testing

export function test_make_bench_string(mutable t: &testing::T) {
    let tests: [struct { have: string, want: string }] = [struct { have: string, want: string } { have: "foo", want: "BenchmarkFoo" }, struct { have: string, want: string } { have: "  foo  ", want: "BenchmarkFoo" }, struct { have: string, want: string } { have: "foo bar", want: "BenchmarkFooBar" }]
    for (i, test) in tests {
        {
            let v = make_bench_string(test.have)
            if test.want != v {
                t.common.errorf("test[%d] makeBenchString(%q) == %q, want %q", i, test.have, v, test.want)
            }
        }
    }
}

export function test_p_prof_flag(mutable t: &testing::T) {
    let tests: [struct { name: string, want: boolean }] = [struct { name: string, want: boolean } { name: "", want: false }, struct { name: string, want: boolean } { name: "foo", want: true }]
    for (i, test) in tests {
        let mutable b = new(GC, test.name)
        {
            let v = b.should_p_prof()
            if test.want != v {
                t.common.errorf("test[%d] shouldPProf() == %v, want %v", i, v, test.want)
            }
        }
    }
}

export function test_p_prof_names(mutable t: &testing::T) {
    let want = "foo_BenchmarkTest.cpuprof"
    {
        let v = make_p_prof_filename("foo", "test", "cpuprof")
        if v != want {
            t.common.errorf("makePProfFilename() == %q, want %q", v, want)
        }
    }
}

// Ensure that public APIs work with a nil Metrics object.
export function test_nil_benchmark_object(t: &testing::T) {
    let mutable b: &Metrics = nil
    b.start("TEST")
    b.report(nil)
}
