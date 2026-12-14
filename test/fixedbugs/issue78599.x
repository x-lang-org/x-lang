// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 78599: compiler ICE (DwarfFixupTable has orphaned fixup)
// when wrapping iter.Seq2[K, ZeroSize] into iter.Seq[K].

// X 0.0.1 — test/fixedbugs/issue78599.x
module p

import iter

function pairs() -> iter::Seq2<integer, struct {}> {
    return function(yield: (integer, struct {}) -> boolean) {
        yield(1, struct {})
    }
}

function keys() -> iter::Seq<integer> {
    return function(yield: (integer) -> boolean) {
        for k in pairs() {
            if not yield(k) {
                return
            }
        }
    }
}

function use() {
    for _ in keys() {
    }
}
