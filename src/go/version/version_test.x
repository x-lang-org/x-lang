// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/version/version_test.go
module version

import reflect
import testing

export function test_compare(t: &testing::T) {
    test2(t, compare_tests, "Compare", compare)
}

let compare_tests: [TestCase2<string, string, integer>] = [
    TestCase2<string, string, integer> { in1: "", in2: "", out: 0 },
    TestCase2<string, string, integer> { in1: "x", in2: "x", out: 0 },
    TestCase2<string, string, integer> { in1: "", in2: "x", out: 0 },
    TestCase2<string, string, integer> { in1: "1", in2: "1.1", out: 0 },
    TestCase2<string, string, integer> { in1: "go1", in2: "go1.1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.5", in2: "go1.6", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.5", in2: "go1.10", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.6", in2: "go1.6.1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19", in2: "go1.19.0", out: 0 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.20", in2: "go1.20.0", out: 0 },
    TestCase2<string, string, integer> { in1: "go1.20", in2: "go1.20.0-bigcorp", out: 0 },
    TestCase2<string, string, integer> { in1: "go1.20rc1", in2: "go1.20", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.21", in2: "go1.21.0", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.21", in2: "go1.21.0-bigcorp", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.21", in2: "go1.21rc1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.21rc1", in2: "go1.21.0", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.6", in2: "go1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19", in2: "go1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19rc2", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19.0", in2: "go1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19rc1", in2: "go1.19.0", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19alpha3", in2: "go1.19beta2", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.19beta2", in2: "go1.19rc1", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.1", in2: "go1.99999999999999998", out: -1 },
    TestCase2<string, string, integer> { in1: "go1.99999999999999998", in2: "go1.99999999999999999", out: -1 }
]

export function test_lang(t: &testing::T) {
    test1(t, lang_tests, "Lang", lang)
}

let lang_tests: [TestCase1<string, string>] = [
    TestCase1<string, string> { in: "bad", out: "" },
    TestCase1<string, string> { in: "go1.2rc3", out: "go1.2" },
    TestCase1<string, string> { in: "go1.2.3", out: "go1.2" },
    TestCase1<string, string> { in: "go1.2", out: "go1.2" },
    TestCase1<string, string> { in: "go1", out: "go1" },
    TestCase1<string, string> { in: "go222", out: "go222.0" },
    TestCase1<string, string> { in: "go1.999testmod", out: "go1.999" }
]

export function test_is_valid(t: &testing::T) {
    test1(t, is_valid_tests, "IsValid", is_valid)
}

let is_valid_tests: [TestCase1<string, boolean>] = [
    TestCase1<string, boolean> { in: "", out: false },
    TestCase1<string, boolean> { in: "1.2.3", out: false },
    TestCase1<string, boolean> { in: "go1.2rc3", out: true },
    TestCase1<string, boolean> { in: "go1.2.3", out: true },
    TestCase1<string, boolean> { in: "go1.999testmod", out: true },
    TestCase1<string, boolean> { in: "go1.600+auto", out: false },
    TestCase1<string, boolean> { in: "go1.22", out: true },
    TestCase1<string, boolean> { in: "go1.21.0", out: true },
    TestCase1<string, boolean> { in: "go1.21rc2", out: true },
    TestCase1<string, boolean> { in: "go1.21", out: true },
    TestCase1<string, boolean> { in: "go1.20.0", out: true },
    TestCase1<string, boolean> { in: "go1.20", out: true },
    TestCase1<string, boolean> { in: "go1.19", out: true },
    TestCase1<string, boolean> { in: "go1.3", out: true },
    TestCase1<string, boolean> { in: "go1.2", out: true },
    TestCase1<string, boolean> { in: "go1", out: true }
]

struct TestCase1<In, Out> {
    in: In,
    out: Out,
}

struct TestCase2<In1, In2, Out> {
    in1: In1,
    in2: In2,
    out: Out,
}

function test1<In, Out>(mutable t: &testing::T, tests: [TestCase1<In, Out>], name: string, f: (In) -> Out) {
    t.common.helper()
    for tt in tests {
        {
            let out = f(tt.in)
            if not reflect::deep_equal(out, tt.out) {
                t.common.errorf("%s(%v) = %v, want %v", name, tt.in, out, tt.out)
            }
        }
    }
}

function test2<In1, In2, Out>(mutable t: &testing::T, tests: [TestCase2<In1, In2, Out>], name: string, f: (In1, In2) -> Out) {
    t.common.helper()
    for tt in tests {
        {
            let out = f(tt.in1, tt.in2)
            if not reflect::deep_equal(out, tt.out) {
                t.common.errorf("%s(%+v, %+v) = %+v, want %+v", name, tt.in1, tt.in2, out, tt.out)
            }
        }
    }
}
