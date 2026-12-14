// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/fips140.go
module cryptotest

import crypto.internal.fips140
import internal.testenv
import regexp
import strconv
import strings
import testing

export function must_support_fips140(tb: testing::TB) {
    tb.helper()
    {
        let err = fips140::supported()
        if err != nil {
            tb.skipf("test requires FIPS 140 mode: %v", err)
        }
    }
}

// must_minimum_fips140_module_version skips the test if compiled against a lower
// minor version of the FIPS 140-3 module than min (such as "v1.26.0").
export function must_minimum_fips140_module_version(tb: testing::TB, min: string) {
    tb.helper()
    if fips140::version() == "latest" {
        return
    }
    if parse_fips140_minor_version(tb, fips140::version()) < parse_fips140_minor_version(tb, min) {
        tb.skipf("test requires FIPS 140-3 module %s or later", min)
    }
}

function parse_fips140_minor_version(tb: testing::TB, version: string) -> integer {
    tb.helper()
    let (mutable v, mutable ok) = strings::cut_prefix(version, "v1.")
    if not ok {
        tb.fatalf("unexpected FIPS 140 version format: %q", version)
    }
    (v, _, ok) = strings::cut(v, ".")
    if not ok {
        tb.fatalf("unexpected FIPS 140 version format: %q", version)
    }
    let (i, err) = strconv::atoi(v)
    if err != nil {
        tb.fatalf("unexpected FIPS 140 version format %q: %v", version, err)
    }
    return i
}

export function rerun_with_fips140_enabled(mutable t: &testing::T) {
    t.common.helper()
    must_support_fips140(t)
    let name_regex = "^" + regexp::quote_meta(t.common.name()) + "$"
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=" + name_regex, "-test.v")
    cmd.env = cmd.environ().appending("GODEBUG=fips140=on")
    let (out, err) = cmd.combined_output()
    t.common.logf("running with GODEBUG=fips140=on:\n%s", out)
    if err != nil {
        t.common.errorf("fips140=on subprocess failed: %v", err)
    }
}

export function rerun_with_fips140_enforced(mutable t: &testing::T) {
    t.common.helper()
    must_support_fips140(t)
    let name_regex = "^" + regexp::quote_meta(t.common.name()) + "$"
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=" + name_regex, "-test.v")
    cmd.env = cmd.environ().appending("GODEBUG=fips140=only")
    let (out, err) = cmd.combined_output()
    t.common.logf("running with GODEBUG=fips140=only:\n%s", out)
    if err != nil {
        t.common.errorf("fips140=only subprocess failed: %v", err)
    }
}
