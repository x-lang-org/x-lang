// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/benchmark_test.go
module testing_test

import bytes
import cmp
import context
import errors
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import runtime
import slices
import strings
import sync.atomic
import testing
import text.template
import time

let pretty_print_tests: [struct { v: float, expected: string }] = [
    struct { v: float, expected: string } { v: 0, expected: "         0 x" },
    struct { v: float, expected: string } { v: 1234.1, expected: "      1234 x" },
    struct { v: float, expected: string } { v: -1234.1, expected: "     -1234 x" },
    struct { v: float, expected: string } { v: 999.950001, expected: "      1000 x" },
    struct { v: float, expected: string } { v: 999.949999, expected: "       999.9 x" },
    struct { v: float, expected: string } { v: 99.9950001, expected: "       100.0 x" },
    struct { v: float, expected: string } { v: 99.9949999, expected: "        99.99 x" },
    struct { v: float, expected: string } { v: -99.9949999, expected: "       -99.99 x" },
    struct { v: float, expected: string } { v: 0.000999950001, expected: "         0.001000 x" },
    struct { v: float, expected: string } { v: 0.000999949999, expected: "         0.0009999 x" },
    struct { v: float, expected: string } { v: 0.0000999949999, expected: "         0.0001000 x" }
]

export function test_pretty_print(mutable t: &testing::T) {
    for tt in pretty_print_tests {
        let mutable buf = &strings::Builder {}
        testing::pretty_print(buf, tt.v, "x")
        if tt.expected != buf.string() {
            t.common.errorf("prettyPrint(%v): expected %q, actual %q", tt.v, tt.expected, buf.string())
        }
    }
}

export function test_result_string(mutable t: &testing::T) {
    let mutable r = testing::BenchmarkResult { n: 100, t: 240 * time::NANOSECOND }
    if r.ns_per_op() != 2 {
        t.common.errorf("NsPerOp: expected 2, actual %v", r.ns_per_op())
    }
    {
        let want = "     100\t         2.400 ns/op"
        let got = r.string()
        if want != got {
            t.common.errorf("String: expected %q, actual %q", want, got)
        }
    }
    r.t = 40 * time::NANOSECOND
    {
        let want = "     100\t         0.4000 ns/op"
        let got = r.string()
        if want != got {
            t.common.errorf("String: expected %q, actual %q", want, got)
        }
    }
    r.t = 0
    {
        let want = "     100"
        let got = r.string()
        if want != got {
            t.common.errorf("String: expected %q, actual %q", want, got)
        }
    }
}

export function test_run_parallel(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    testing::benchmark(function(mutable b: &testing::B) {
        let mutable procs = 0 as uint32
        let mutable iters = 0 as uint64
        b.set_parallelism(3)
        b.run_parallel(function(mutable pb: &testing::PB) {
            atomic::add_uint32(&procs, 1)
            while pb.next() {
                atomic::add_uint64(&iters, 1)
            }
        })
        {
            let want = (3 * runtime::gomaxprocs(0)) as uint32
            if procs != want {
                t.common.errorf("got %v procs, want %v", procs, want)
            }
        }
        if iters != b.n as uint64 {
            t.common.errorf("got %v iters, want %v", iters, b.n)
        }
    })
}

export function test_run_parallel_fail(t: &testing::T) {
    testing::benchmark(function(mutable b: &testing::B) {
        b.run_parallel(function(pb: &testing::PB) {
            b.common.log("log")
            b.common.error("error")
        })
    })
}

export function test_run_parallel_fatal(t: &testing::T) {
    testing::benchmark(function(mutable b: &testing::B) {
        b.run_parallel(function(mutable pb: &testing::PB) {
            while pb.next() {
                if b.n > 1 {
                    b.common.fatal("error")
                }
            }
        })
    })
}

export function test_run_parallel_skip_now(t: &testing::T) {
    testing::benchmark(function(mutable b: &testing::B) {
        b.run_parallel(function(mutable pb: &testing::PB) {
            while pb.next() {
                if b.n > 1 {
                    b.common.skip_now()
                }
            }
        })
    })
}

export function test_benchmark_context(mutable t: &testing::T) {
    testing::benchmark(function(mutable b: &testing::B) {
        let ctx = b.common.context()
        {
            let err = ctx.err()
            if err != nil {
                b.common.fatalf("expected non-canceled context, got %v", err)
            }
        }
        let mutable inner_ctx: context::Context = nil
        b.run("inner", function(mutable b: &testing::B) {
            inner_ctx = b.common.context()
            {
                let err = inner_ctx.err()
                if err != nil {
                    b.common.fatalf("expected inner benchmark to not inherit canceled context, got %v", err)
                }
            }
        })
        b.run("inner2", function(b: &testing::B) {
            if not errors::is(inner_ctx.err(), context::canceled) {
                t.common.fatal("expected context of sibling benchmark to be canceled after its test function finished")
            }
        })
        t.common.cleanup(function() {
            if not errors::is(ctx.err(), context::canceled) {
                t.common.fatal("expected context canceled before cleanup")
            }
        })
    })
}

function new_x() -> [byte] {
    let out = ([byte])::with_length(8)
    return use1(out)
}

//go:noinline
function use1(out: [byte]) -> [byte] {
    return out
}

//go:noinline
function use2(x: any) {
}

export function test_benchmark_b_loop_allocs(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED or asan::ENABLED or msan::ENABLED {
        t.common.skip("skipping in case sanitizers alter allocation behavior")
    }
    t.run("call-result", function(mutable t: &testing::T) {
        let b_ret = testing::benchmark(function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                new_x()
            }
        })
        if b_ret.n == 0 {
            t.common.fatalf("benchmark reported 0 iterations")
        }
        if b_ret.allocs_per_op() != 0 {
            t.common.errorf("want 0 allocs, got %d", b_ret.allocs_per_op())
        }
    })
    t.run("call-arg", function(mutable t: &testing::T) {
        let b_ret = testing::benchmark(function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                use2(([byte])::with_length(1000))
            }
        })
        if b_ret.n == 0 {
            t.common.fatalf("benchmark reported 0 iterations")
        }
        if b_ret.allocs_per_op() != 0 {
            t.common.errorf("want 0 allocs, got %d", b_ret.allocs_per_op())
        }
    })
}

export function example_b_run_parallel() {
    testing::benchmark(function(mutable b: &testing::B) {
        let mutable templ = template::must(template::new("test").parse("Hello, {{.}}!"))
        b.run_parallel(function(mutable pb: &testing::PB) {
            let mutable buf = bytes::Buffer {}
            while pb.next() {
                buf.reset()
                templ.execute(&buf, "World")
            }
        })
    })
}

export function test_report_metric(mutable t: &testing::T) {
    let mutable res = testing::benchmark(function(mutable b: &testing::B) {
        b.report_metric(12345, "ns/op")
        b.report_metric(0.2, "frobs/op")
    })
    if res.ns_per_op() != 12345 {
        t.common.errorf("NsPerOp: expected %v, actual %v", 12345, res.ns_per_op())
    }
    res.n = 1
    let want = "       1\t     12345 ns/op\t         0.2000 frobs/op"
    if want != res.string() {
        t.common.errorf("expected %q, actual %q", want, res.string())
    }
}

export function example_b_report_metric() {
    testing::benchmark(function(mutable b: &testing::B) {
        let mutable compares: int64 = 0
        while b.loop() {
            let s = [5, 4, 3, 2, 1]
            slices::sort_func(s, function(a: integer, b: integer) -> integer {
                compares += 1
                return cmp::compare(a, b)
            })
        }
        b.report_metric((compares as float) / (b.n as float), "compares/op")
        b.report_metric((compares as float) / (b.elapsed().nanoseconds() as float), "compares/ns")
    })
}

export function example_b_report_metric_parallel() {
    testing::benchmark(function(mutable b: &testing::B) {
        let mutable compares = atomic::Int64 {}
        b.run_parallel(function(mutable pb: &testing::PB) {
            while pb.next() {
                let s = [5, 4, 3, 2, 1]
                slices::sort_func(s, function(a: integer, b: integer) -> integer {
                    compares.add(1)
                    return cmp::compare(a, b)
                })
            }
        })
        b.report_metric((compares.load() as float) / (b.n as float), "compares/op")
        b.report_metric((compares.load() as float) / (b.elapsed().nanoseconds() as float), "compares/ns")
    })
}
