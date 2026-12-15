// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/errors/join_test.x
module errors_test

import errors
import reflect
import testing

export function test_join_returns_nil(mutable t: &testing::T) {
    {
        let err = errors::join()
        if err != nil {
            t.errorf("errors.Join() = %v, want nil", err)
        }
    }
    {
        let err = errors::join(nil)
        if err != nil {
            t.errorf("errors.Join(nil) = %v, want nil", err)
        }
    }
    {
        let err = errors::join(nil, nil)
        if err != nil {
            t.errorf("errors.Join(nil, nil) = %v, want nil", err)
        }
    }
}

export function test_join(mutable t: &testing::T) {
    let err1 = errors::new("err1")
    let err2 = errors::new("err2")
    let merr = MultiErr { errors::new("err3") }
    for test in (([struct { errs: [Error], want: [Error] }]) { struct { errs: [Error], want: [Error] } { errs: [err1], want: [err1] }, struct { errs: [Error], want: [Error] } { errs: [err1, err2], want: [err1, err2] }, struct { errs: [Error], want: [Error] } { errs: [err1, nil, err2], want: [err1, err2] }, struct { errs: [Error], want: [Error] } { errs: [merr], want: [merr] } }) {
        let got = (assert_as<interface { function unwrap() -> [Error] }>(errors::join(test.errs...))).unwrap()
        if not reflect::deep_equal(got, test.want) {
            t.errorf("Join(%v) = %v; want %v", test.errs, got, test.want)
        }
        if got.length() != got.capacity() {
            t.errorf("Join(%v) returns errors with len=%v, cap=%v; want len==cap", test.errs, got.length(), got.capacity())
        }
    }
}

export function test_join_error_method(mutable t: &testing::T) {
    let err1 = errors::new("err1")
    let err2 = errors::new("err2")
    for test in (([struct { errs: [Error], want: string }]) { struct { errs: [Error], want: string } { errs: [err1], want: "err1" }, struct { errs: [Error], want: string } { errs: [err1, err2], want: "err1\nerr2" }, struct { errs: [Error], want: string } { errs: [err1, nil, err2], want: "err1\nerr2" } }) {
        let got = errors::join(test.errs...).error()
        if got != test.want {
            t.errorf("Join(%v).Error() = %q; want %q", test.errs, got, test.want)
        }
    }
}
