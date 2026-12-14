// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/cmd/internal/osinfo/version_unix_test.go
module osinfo

import strings
import testing

export function test_version(mutable t: &testing::T) {
    let (v, err) = version()
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("%q", v)
    let fields = strings::fields(v)
    if fields.length() < 4 {
        t.common.errorf("wanted at least 4 fields in %q, got %d", v, fields.length())
    }
}
