// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/errors_test.go
module http2

import testing

export function test_err_code_string(mutable t: &testing::T) {
    let tests: [struct { err: ErrCode, want: string }] = [struct { err: ErrCode, want: string } { err: ERR_CODE_PROTOCOL, want: "PROTOCOL_ERROR" }, struct { err: ErrCode, want: string } { err: 0xd, want: "HTTP_1_1_REQUIRED" }, struct { err: ErrCode, want: string } { err: 0xf, want: "unknown error code 0xf" }]
    for (i, tt) in tests {
        let got = tt.err.string()
        if got != tt.want {
            t.common.errorf("%d. Error = %q; want %q", i, got, tt.want)
        }
    }
}
