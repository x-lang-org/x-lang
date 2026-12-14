// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/gover/gover_test.go
module gover

import reflect
import testing

export function test_compare(t: &testing::T) {
    test2(t, compare_tests, "Compare", compare)
}

let compare_tests: [TestCase2<string, string, integer>] = [
    TestCase2<string, string, integer> { in1: "", in2: "", out: 0 },
    TestCase2<string, string, integer> { in1: "x", in2: "x", out: 0 },
    TestCase2<string, string, integer> { in1: "", in2: "x", out: 0 },
    TestCase2<string, string, integer> { in1: "1", in2: "1.1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.5", in2: "1.6", out: -1 },
    TestCase2<string, string, integer> { in1: "1.5", in2: "1.10", out: -1 },
    TestCase2<string, string, integer> { in1: "1.6", in2: "1.6.1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19", in2: "1.19.0", out: 0 },
    TestCase2<string, string, integer> { in1: "1.19rc1", in2: "1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "1.20", in2: "1.20.0", out: 0 },
    TestCase2<string, string, integer> { in1: "1.20rc1", in2: "1.20", out: -1 },
    TestCase2<string, string, integer> { in1: "1.21", in2: "1.21.0", out: -1 },
    TestCase2<string, string, integer> { in1: "1.21", in2: "1.21rc1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.21rc1", in2: "1.21.0", out: -1 },
    TestCase2<string, string, integer> { in1: "1.6", in2: "1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19", in2: "1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19rc1", in2: "1.19", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19rc1", in2: "1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19rc1", in2: "1.19rc2", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19.0", in2: "1.19.1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19rc1", in2: "1.19.0", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19alpha3", in2: "1.19beta2", out: -1 },
    TestCase2<string, string, integer> { in1: "1.19beta2", in2: "1.19rc1", out: -1 },
    TestCase2<string, string, integer> { in1: "1.1", in2: "1.99999999999999998", out: -1 },
    TestCase2<string, string, integer> { in1: "1.99999999999999998", in2: "1.99999999999999999", out: -1 }
]

export function test_parse(t: &testing::T) {
    test1(t, parse_tests, "Parse", parse)
}

let parse_tests: [TestCase1<string, Version>] = [
    TestCase1<string, Version> { in: "1", out: Version { major: "1", minor: "0", patch: "0", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.2", out: Version { major: "1", minor: "2", patch: "0", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.2.3", out: Version { major: "1", minor: "2", patch: "3", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.2rc3", out: Version { major: "1", minor: "2", patch: "", kind: "rc", pre: "3" } },
    TestCase1<string, Version> { in: "1.20", out: Version { major: "1", minor: "20", patch: "0", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.21", out: Version { major: "1", minor: "21", patch: "", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.21rc3", out: Version { major: "1", minor: "21", patch: "", kind: "rc", pre: "3" } },
    TestCase1<string, Version> { in: "1.21.0", out: Version { major: "1", minor: "21", patch: "0", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.24", out: Version { major: "1", minor: "24", patch: "", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.24rc3", out: Version { major: "1", minor: "24", patch: "", kind: "rc", pre: "3" } },
    TestCase1<string, Version> { in: "1.24.0", out: Version { major: "1", minor: "24", patch: "0", kind: "", pre: "" } },
    TestCase1<string, Version> { in: "1.999testmod", out: Version { major: "1", minor: "999", patch: "", kind: "testmod", pre: "" } },
    TestCase1<string, Version> { in: "1.99999999999999999", out: Version { major: "1", minor: "99999999999999999", patch: "", kind: "", pre: "" } }
]

export function test_lang(t: &testing::T) {
    test1(t, lang_tests, "Lang", lang)
}

let lang_tests: [TestCase1<string, string>] = [
    TestCase1<string, string> { in: "1.2rc3", out: "1.2" },
    TestCase1<string, string> { in: "1.2.3", out: "1.2" },
    TestCase1<string, string> { in: "1.2", out: "1.2" },
    TestCase1<string, string> { in: "1", out: "1" },
    TestCase1<string, string> { in: "1.999testmod", out: "1.999" }
]

export function test_is_lang(t: &testing::T) {
    test1(t, is_lang_tests, "IsLang", is_lang)
}

let is_lang_tests: [TestCase1<string, boolean>] = [
    TestCase1<string, boolean> { in: "1.2rc3", out: false },
    TestCase1<string, boolean> { in: "1.2.3", out: false },
    TestCase1<string, boolean> { in: "1.999testmod", out: false },
    TestCase1<string, boolean> { in: "1.22", out: true },
    TestCase1<string, boolean> { in: "1.21", out: true },
    TestCase1<string, boolean> { in: "1.20", out: false },
    TestCase1<string, boolean> { in: "1.19", out: false },
    TestCase1<string, boolean> { in: "1.3", out: false },
    TestCase1<string, boolean> { in: "1.2", out: false },
    TestCase1<string, boolean> { in: "1", out: false }
]

export function test_is_valid(t: &testing::T) {
    test1(t, is_valid_tests, "IsValid", is_valid)
}

let is_valid_tests: [TestCase1<string, boolean>] = [
    TestCase1<string, boolean> { in: "1.2rc3", out: true },
    TestCase1<string, boolean> { in: "1.2.3", out: true },
    TestCase1<string, boolean> { in: "1.999testmod", out: true },
    TestCase1<string, boolean> { in: "1.600+auto", out: false },
    TestCase1<string, boolean> { in: "1.22", out: true },
    TestCase1<string, boolean> { in: "1.21.0", out: true },
    TestCase1<string, boolean> { in: "1.21rc2", out: true },
    TestCase1<string, boolean> { in: "1.21", out: true },
    TestCase1<string, boolean> { in: "1.20.0", out: true },
    TestCase1<string, boolean> { in: "1.20", out: true },
    TestCase1<string, boolean> { in: "1.19", out: true },
    TestCase1<string, boolean> { in: "1.3", out: true },
    TestCase1<string, boolean> { in: "1.2", out: true },
    TestCase1<string, boolean> { in: "1", out: true }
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

struct TestCase3<In1, In2, In3, Out> {
    in1: In1,
    in2: In2,
    in3: In3,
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
