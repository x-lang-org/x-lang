// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file holds test cases for individual issues
// for which there is (currently) no better location.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/issues_test.go
module syntax

import strings
import testing

export function test_issue67866(mutable t: &testing::T) {
    let tests = [
        "package p; var _ = T{@0: 0}", "package p; var _ = T{@1 + 2: 0}",
        "package p; var _ = T{@x[i]: 0}", "package p; var _ = T{@f(1, 2, 3): 0}",
        "package p; var _ = T{@a + f(b) + <-ch: 0}"
    ]
    for src in tests {
        let i = strings::index(src, "@")
        if i < 0 {
            t.common.errorf("%s: invalid test case (missing @)", src)
            continue
        }
        src = src[..<i] + src[i + 1..]
        let want = COLBASE + (i as uint)
        let (f, err) = parse(nil, strings::new_reader(src), nil, nil, 0)
        if err != nil {
            t.common.errorf("%s: %v", src, err)
            continue
        }
        inspect(f, function(n: Node) -> boolean {
            let (_, ok) = try_as<&KeyValueExpr>(n)
            if ok {
                {
                    let got = start_pos(n).col()
                    if got != want {
                        t.common.errorf("%s: got col = %d, want %d", src, got, want)
                    }
                }
            }
            return not ok
        })
    }
}
