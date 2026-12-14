// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/errors/errors_test.go
module errors_test

import errors
import testing

export function test_new_equal(mutable t: &testing::T) {
    if errors::new("abc") == errors::new("abc") {
        t.common.errorf("New(\"abc\") == New(\"abc\")")
    }
    if errors::new("abc") == errors::new("xyz") {
        t.common.errorf("New(\"abc\") == New(\"xyz\")")
    }
    let err = errors::new("jkl")
    if err != err {
        t.common.errorf("err != err")
    }
}

export function test_error_method(mutable t: &testing::T) {
    let err = errors::new("abc")
    if err.error() != "abc" {
        t.common.errorf("New(\"abc\").Error() = %q, want %q", err.error(), "abc")
    }
}
