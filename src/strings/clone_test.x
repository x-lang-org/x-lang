// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/clone_test.go
module strings_test

import strings
import testing
import unsafe

let mutable empty_string: string = ""

export function test_clone(mutable t: &testing::T) {
    let clone_tests = ["", strings::clone(""), strings::repeat("a", 42)[..<0], "short", strings::repeat("a", 42)]
    for input in clone_tests {
        let clone = strings::clone(input)
        if clone != input {
            t.common.errorf("Clone(%q) = %q; want %q", input, clone, input)
        }
        if input.length() != 0 and unsafe::string_data(clone) == unsafe::string_data(input) {
            t.common.errorf("Clone(%q) return value should not reference inputs backing memory.", input)
        }
        if input.length() == 0 and unsafe::string_data(clone) != unsafe::string_data(empty_string) {
            t.common.errorf("Clone(%#v) return value should be equal to empty string.", unsafe::string_data(input))
        }
    }
}

export function benchmark_clone(mutable b: &testing::B) {
    let str = strings::repeat("a", 42)
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            string_sink = strings::clone(str)
            i += 1
        }
    }
}
