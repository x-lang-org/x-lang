// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/tserial_test.go
module inlheur

import testing

function fpeq(fp1: FuncProps, fp2: FuncProps) -> boolean {
    if fp1.flags != fp2.flags {
        return false
    }
    if fp1.param_flags.length() != fp2.param_flags.length() {
        return false
    }
    for i in 0..<fp1.param_flags.length() {
        if fp1.param_flags[i] != fp2.param_flags[i] {
            return false
        }
    }
    if fp1.result_flags.length() != fp2.result_flags.length() {
        return false
    }
    for i in 0..<fp1.result_flags.length() {
        if fp1.result_flags[i] != fp2.result_flags[i] {
            return false
        }
    }
    return true
}

export function test_ser_deser(mutable t: &testing::T) {
    let testcases: [FuncProps] = [FuncProps {}, FuncProps { flags: 0xfffff }, FuncProps { flags: 1, result_flags: [RESULT_ALWAYS_SAME_CONSTANT] }, FuncProps { flags: 1, param_flags: [0x99, 0xaa, 0xfffff], result_flags: [0xfeedface] }]
    for (k, tc) in testcases {
        let s = tc.serialize_to_string()
        let mutable fp = deserialize_from_string(s)
        let got = fp.string()
        let want = tc.string()
        if not fpeq(*fp, tc) {
            t.common.errorf("eq check failed for test %d: got:\n%s\nwant:\n%s\n", k, got, want)
        }
    }
    let mutable nilt: &FuncProps = nil
    let ns = nilt.serialize_to_string()
    let nfp = deserialize_from_string(ns)
    if ns.length() != 0 or nfp != nil {
        t.common.errorf("nil serialize/deserialize failed")
    }
}
