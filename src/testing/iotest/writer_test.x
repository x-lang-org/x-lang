// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/iotest/writer_test.go
module iotest

import strings
import testing

let truncate_writer_tests: [struct { in: string, want: string, trunc: int64, n: integer }] = [struct { in: string, want: string, trunc: int64, n: integer } { in: "hello", want: "", trunc: -1, n: 5 }, struct { in: string, want: string, trunc: int64, n: integer } { in: "world", want: "", trunc: 0, n: 5 }, struct { in: string, want: string, trunc: int64, n: integer } { in: "abcde", want: "abc", trunc: 3, n: 5 }, struct { in: string, want: string, trunc: int64, n: integer } { in: "edcba", want: "edcba", trunc: 7, n: 5 }]

export function test_truncate_writer(mutable t: &testing::T) {
    for tt in truncate_writer_tests {
        let mutable buf = &strings::Builder {}
        let tw = truncate_writer(buf, tt.trunc)
        let (n, err) = tw.write(tt.in as [byte])
        if err != nil {
            t.common.errorf("Unexpected error %v for\n\t%+v", err, tt)
        }
        {
            let g = buf.string()
            let w = tt.want
            if g != w {
                t.common.errorf("got %q, expected %q", g, w)
            }
        }
        {
            let g = n
            let w = tt.n
            if g != w {
                t.common.errorf("read %d bytes, but expected to have read %d bytes for\n\t%+v", g, w, tt)
            }
        }
    }
}
