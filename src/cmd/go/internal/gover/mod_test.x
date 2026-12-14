// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/mod_test.go
module gover

import slices
import strings
import testing
import "golang.org/x/mod/module" as module_val

export function test_is_toolchain(t: &testing::T) {
    test1(t, is_toolchain_tests, "IsToolchain", is_toolchain)
}

let is_toolchain_tests: [TestCase1<string, boolean>] = [TestCase1<string, boolean> { in: "go", out: true }, TestCase1<string, boolean> { in: "toolchain", out: true }, TestCase1<string, boolean> { in: "anything", out: false }, TestCase1<string, boolean> { in: "golang.org/toolchain", out: false }]

export function test_mod_compare(t: &testing::T) {
    test3(t, mod_compare_tests, "ModCompare", mod_compare)
}

let mod_compare_tests: [TestCase3<string, string, string, integer>] = [
    TestCase3<string, string, string, integer> { in1: "go", in2: "1.2", in3: "1.3", out: -1 },
    TestCase3<string, string, string, integer> { in1: "go", in2: "v1.2", in3: "v1.3", out: 0 },
    TestCase3<string, string, string, integer> { in1: "go", in2: "1.2", in3: "1.2", out: 0 },
    TestCase3<string, string, string, integer> { in1: "toolchain", in2: "go1.2", in3: "go1.3", out: -1 },
    TestCase3<string, string, string, integer> { in1: "toolchain", in2: "go1.2", in3: "go1.2", out: 0 },
    TestCase3<string, string, string, integer> { in1: "toolchain", in2: "1.2", in3: "1.3", out: -1 },
    TestCase3<string, string, string, integer> { in1: "toolchain", in2: "v1.2", in3: "v1.3", out: 0 },
    TestCase3<string, string, string, integer> { in1: "rsc.io/quote", in2: "v1.2", in3: "v1.3", out: -1 },
    TestCase3<string, string, string, integer> { in1: "rsc.io/quote", in2: "1.2", in3: "1.3", out: 0 }
]

export function test_mod_is_valid(t: &testing::T) {
    test2(t, mod_is_valid_tests, "ModIsValid", mod_is_valid)
}

let mod_is_valid_tests: [TestCase2<string, string, boolean>] = [
    TestCase2<string, string, boolean> { in1: "go", in2: "1.2", out: true },
    TestCase2<string, string, boolean> { in1: "go", in2: "v1.2", out: false },
    TestCase2<string, string, boolean> { in1: "toolchain", in2: "go1.2", out: true },
    TestCase2<string, string, boolean> { in1: "toolchain", in2: "v1.2", out: false },
    TestCase2<string, string, boolean> { in1: "rsc.io/quote", in2: "v1.2", out: true },
    TestCase2<string, string, boolean> { in1: "rsc.io/quote", in2: "1.2", out: false }
]

export function test_mod_sort(t: &testing::T) {
    test1(t, mod_sort_tests, "ModSort", function(list: [module_val::Version]) -> [module_val::Version] {
        let out = slices::clone(list)
        mod_sort(out)
        return out
    })
}

let mod_sort_tests: [TestCase1<[module_val::Version], [module_val::Version]>] = [TestCase1<[module_val::Version], [module_val::Version]> { in: mvl("z v1.1; a v1.2; a v1.1; go 1.3; toolchain 1.3; toolchain 1.2; go 1.2"), out: mvl("a v1.1; a v1.2; go 1.2; go 1.3; toolchain 1.2; toolchain 1.3; z v1.1") }]

function mvl(s: string) -> [module_val::Version] {
    let mutable list: [module_val::Version] = nil
    for f in strings::split(s, ";") {
        f = strings::trim_space(f)
        let (path, vers, _) = strings::cut(f, " ")
        list = list.appending(module_val::Version { path: path, version: vers })
    }
    return list
}
