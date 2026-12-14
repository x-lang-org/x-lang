// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/number_test.go
module json

import regexp
import testing

export function test_number_is_valid(mutable t: &testing::T) {
    let mutable json_number_regexp = regexp::must_compile("^-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?$")
    let valid_tests = [
        "0", "-0", "1", "-1", "0.1", "-0.1", "1234", "-1234", "12.34", "-12.34", "12E0", "12E1",
        "12e34", "12E-0", "12e+1", "12e-34", "-12E0", "-12E1", "-12e34", "-12E-0", "-12e+1",
        "-12e-34", "1.2E0", "1.2E1", "1.2e34", "1.2E-0", "1.2e+1", "1.2e-34", "-1.2E0", "-1.2E1",
        "-1.2e34", "-1.2E-0", "-1.2e+1", "-1.2e-34", "0E0", "0E1", "0e34", "0E-0", "0e+1", "0e-34",
        "-0E0", "-0E1", "-0e34", "-0E-0", "-0e+1", "-0e-34"
    ]
    for test in valid_tests {
        if not is_valid_number(test) {
            t.common.errorf("%s should be valid", test)
        }
        let mutable f: float = 0.0
        {
            let err = unmarshal(test as [byte], &f)
            if err != nil {
                t.common.errorf("%s should be valid but Unmarshal failed: %v", test, err)
            }
        }
        if not json_number_regexp.match_string(test) {
            t.common.errorf("%s should be valid but regexp does not match", test)
        }
    }
    let invalid_tests = [
        "", "invalid", "1.0.1", "1..1", "-1-2", "012a42", "01.2", "012", "12E12.12", "1e2e3",
        "1e+-2", "1e--23", "1e", "e1", "1e+", "1ea", "1a", "1.a", "1.", "01", "1.e1"
    ]
    for test in invalid_tests {
        if is_valid_number(test) {
            t.common.errorf("%s should be invalid", test)
        }
        let mutable f: float = 0.0
        {
            let err = unmarshal(test as [byte], &f)
            if err == nil {
                t.common.errorf("%s should be invalid but unmarshal wrote %v", test, f)
            }
        }
        if json_number_regexp.match_string(test) {
            t.common.errorf("%s should be invalid but matches regexp", test)
        }
    }
}
