// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/dump_test.go
module ir

import testing

function test_match(mutable t: &testing::T, pkg_name: string, fn_name: string, to_match: string, match: boolean) {
    if match_pkg_fn(pkg_name, fn_name, to_match) != match {
        t.common.errorf("%v != matchPkgFn(%s, %s, %s)", match, pkg_name, fn_name, to_match)
    }
}

export function test_match_pkg_fn(mutable t: &testing::T) {
    let match = function(pkg_name: string, fn_name: string, to_match: string) {
        if not match_pkg_fn(pkg_name, fn_name, to_match) {
            t.common.errorf("matchPkgFn(%s, %s, %s) did not match", pkg_name, fn_name, to_match)
        }
    }
    match("aPkg", "AFunc", "AFunc")
    match("aPkg", "AFunc", "AFunc")
    match("aPkg", "AFunc", "aPkg.AFunc")
    match("aPkg/sPkg", "AFunc", "aPkg/sPkg.AFunc")
    match("aPkg/sPkg", "AFunc", "sPkg.AFunc")
    let notmatch = function(pkg_name: string, fn_name: string, to_match: string) {
        if match_pkg_fn(pkg_name, fn_name, to_match) {
            t.common.errorf("matchPkgFn(%s, %s, %s) should not match", pkg_name, fn_name, to_match)
        }
    }
    notmatch("aPkg", "AFunc", "BFunc")
    notmatch("aPkg", "AFunc", "aPkg.BFunc")
    notmatch("aPkg", "AFunc", "bPkg.AFunc")
    notmatch("aPkg", "AFunc", "aPkg_AFunc")
    notmatch("aPkg/sPkg", "AFunc", "aPkg/ssPkg.AFunc")
    notmatch("aPkg/sPkg", "AFunc", "XPkg.AFunc")
}
