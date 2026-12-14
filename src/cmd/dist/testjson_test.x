// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/dist/testjson_test.go
module main

import strings
import testing
import unsafe as _

//go:linkname test_json_filter_rewrite_package cmd/dist.TestJSONFilterRewritePackage
export function test_json_filter_rewrite_package(t: &testing::T) {
    const IN = "{\"Package\":\"abc\"}\n{\"Field1\":\"1\",\"Package\":\"abc\",\"Field3\":\"3\"}\n{\"Package\":123}\n{}\n{\"Package\":\"abc\",\"Unexpected\":[null,true,false,99999999999999999999]}\n"
    let want = strings::replace_all(IN, "\"Package\":\"abc\"", "\"Package\":\"abc:variant\"")
    check_json_filter(t, IN, want)
}

//go:linkname test_json_filter_malformed cmd/dist.TestJSONFilterMalformed
export function test_json_filter_malformed(t: &testing::T) {
    const IN = "unexpected text\n{\"Package\":\"abc\"}\nmore text\n{\"Package\":\"abc\"}trailing text\n{not json}\nno newline"
    const WANT = "unexpected text\n{\"Package\":\"abc:variant\"}\nmore text\n{\"Package\":\"abc:variant\"}trailing text\n{not json}\nno newline"
    check_json_filter(t, IN, WANT)
}

//go:linkname test_json_filter_boundaries cmd/dist.TestJSONFilterBoundaries
export function test_json_filter_boundaries(mutable t: &testing::T) {
    const IN = "{\"Package\":\"abc\"}\n{\"Package\":\"def\"}\n{\"Package\":\"ghi\"}\n"
    let want = strings::replace_all(IN, "\"}", ":variant\"}")
    t.run("bytes", function(t: &testing::T) {
        check_json_filter_with(t, want, function(mutable f: &TestJSONFilter) {
            {
                let mutable i = 0
                while i < IN.length() {
                    f.write([IN[i]])
                    i += 1
                }
            }
        })
    })
    t.run("bytes", function(t: &testing::T) {
        check_json_filter_with(t, want, function(mutable f: &TestJSONFilter) {
            const B1 = 5
            const B2 = IN.length() - 5
            f.write(IN[..<B1] as [byte])
            f.write(IN[B1..<B2] as [byte])
            f.write(IN[B2..] as [byte])
        })
    })
}

//go:linkname check_json_filter cmd/dist.checkJSONFilter
function check_json_filter(mutable t: &testing::T, in: string, want: string) {
    t.helper()
    check_json_filter_with(t, want, function(mutable f: &TestJSONFilter) {
        f.write(in as [byte])
    })
}

//go:linkname check_json_filter_with cmd/dist.checkJSONFilterWith
function check_json_filter_with(mutable t: &testing::T, want: string, write: (&TestJSONFilter) -> unit) {
    t.helper()
    let mutable out = &strings::Builder {}
    let mutable f = &TestJSONFilter { w: out, variant: "variant" }
    write(f)
    f.flush()
    let got = out.string()
    if want != got {
        t.errorf("want:\n%s\ngot:\n%s", want, got)
    }
}
