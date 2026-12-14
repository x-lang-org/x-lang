// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/lcs/labels.go
module lcs

import fmt

// For each D, vec[D] has length D+1,
// and the label for (D, k) is stored in vec[D][(D+k)/2].
struct Label {
    vec: [[integer]],
}

// Temporary checking DO NOT COMMIT true TO PRODUCTION CODE
const DEBUG = false

// debugging. check that the (d,k) pair is valid
// (that is, -d<=k<=d and d+k even)
function check_dk(d: integer, k: integer) {
    if k >= -d and k <= d and (d + k) % 2 == 0 {
        return
    }
    panic(fmt::sprintf("out of range, d=%d,k=%d", d, k))
}

function (mutable t: &Label).set(d: integer, k: integer, x: integer) {
    if DEBUG {
        check_dk(d, k)
    }
    while t.vec.length() <= d {
        t.vec = t.vec.appending(nil)
    }
    if t.vec[d] == nil {
        t.vec[d] = ([integer])::with_length(d + 1)
    }
    t.vec[d][(d + k) / 2] = x
}

function (t: &Label).get(d: integer, k: integer) -> integer {
    if DEBUG {
        check_dk(d, k)
    }
    return t.vec[d][(d + k) / 2] as integer
}

function newtriang(limit: integer) -> Label {
    if limit < 100 {
        return Label { vec: ([[integer]])::with_length(limit) }
    }
    return Label {}
}
