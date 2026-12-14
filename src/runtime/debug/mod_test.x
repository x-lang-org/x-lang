// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/mod_test.go
module debug_test

import reflect
import runtime.debug
import strings
import testing
import unsafe as _

// strip removes two leading tabs after each newline of s.
function strip(s: string) -> string {
    let mutable replaced = strings::replace_all(s, "\n\t\t", "\n")
    if replaced.length() > 0 and replaced[0] == '\n' {
        replaced = replaced[1..]
    }
    return replaced
}

//go:linkname fuzz_parse_build_info_round_trip runtime/debug.FuzzParseBuildInfoRoundTrip
export function fuzz_parse_build_info_round_trip(mutable f: &testing::F) {
    f.add(strip("\n\t\tpath\trsc.io/fortune\n\t\tmod\trsc.io/fortune\tv1.0.0\n\t\t"))
    f.add("path\tcmd/test2json")
    f.add(strip("\n\t\tgo\t1.18\n\t\tpath\texample.com/m\n\t\tmod\texample.com/m\t(devel)\t\n\t\tbuild\t-compiler=gc\n\t\t"))
    f.add(strip("\n\t\tgo\t1.18\n\t\tpath\texample.com/m\n\t\tbuild\t-compiler=gc\n\t\t"))
    f.add(strip("\n\t\tgo 1.18\n\t\tpath example.com/m\n\t\tbuild CRAZY_ENV=\"requires\\nescaping\"\n\t\t"))
    f.fuzz(function(mutable t: &testing::T, s: string) {
        let (mutable bi, mutable err) = debug::parse_build_info(s)
        if err != nil {
            t.log(err)
            return
        }
        let s2 = bi.string()
        let mutable bi2: &debug::BuildInfo = nil
        (bi2, err) = debug::parse_build_info(s2)
        if err != nil {
            t.fatalf("%v:\n%s", err, s2)
        }
        if not reflect::deep_equal(bi2, bi) {
            t.fatalf("Parsed representation differs.\ninput:\n%s\noutput:\n%s", s, s2)
        }
    })
}
