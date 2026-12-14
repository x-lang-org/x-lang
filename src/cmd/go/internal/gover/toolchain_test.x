// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/gover/toolchain_test.go
module gover

import testing

export function test_from_toolchain(t: &testing::T) {
    test1(t, from_toolchain_tests, "FromToolchain", from_toolchain)
}

let from_toolchain_tests: [TestCase1<string, string>] = [
    TestCase1<string, string> { in: "go1.2.3", out: "1.2.3" },
    TestCase1<string, string> { in: "1.2.3", out: "" },
    TestCase1<string, string> { in: "go1.2.3+bigcorp", out: "" },
    TestCase1<string, string> { in: "go1.2.3-bigcorp", out: "1.2.3" },
    TestCase1<string, string> { in: "go1.2.3-bigcorp more text", out: "1.2.3" },
    TestCase1<string, string> { in: "gccgo-go1.23rc4", out: "" },
    TestCase1<string, string> { in: "gccgo-go1.23rc4-bigdwarf", out: "" }
]
