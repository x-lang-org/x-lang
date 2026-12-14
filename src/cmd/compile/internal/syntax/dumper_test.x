// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/dumper_test.go
module syntax

import testing

export function test_dump(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    let (ast, _) = parse_file(*src_, function(err: Error) {
        t.common.error(err)
    }, nil, CHECK_BRANCHES)
    if ast != nil {
        fdump(test_out(), ast)
    }
}
