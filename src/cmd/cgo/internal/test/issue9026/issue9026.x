// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9026/issue9026.go
module issue9026

import "C" as c
import fmt
import testing

export function test(mutable t: &testing::T) {
    let mutable in: c::Git_merge_file_input = any::zero()
    let opts: &c::Git_merge_file_options = any::zero()
    c::git_merge_file(&in, opts)
    let got = fmt::sprintf("%T %T", in, opts)
    let want = "issue9026._Ctype_struct___0 *issue9026._Ctype_struct___1"
    if got != want {
        t.common.errorf("Non-deterministic type names: got %s, want %s", got, want)
    }
}
