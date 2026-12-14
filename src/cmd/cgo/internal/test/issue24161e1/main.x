// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue24161e1/main.go
module issue24161e1

import "C" as c
import fmt
import testing

function f1() {
    c::sec_key_create_signature(0, c::k_sec_key_algorithm_ecdsa_signature_digest_x962_sha1, 0, nil)
}

function f2(e: c::CFErrorRef) {
    {
        let desc = c::cf_error_copy_description(e)
        if desc != 0 {
            fmt::println(desc)
        }
    }
}

export function test(t: &testing::T) {
}
