// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/dag/alg_test.go
module dag

import slices
import strings
import testing

export function test_transpose(t: &testing::T) {
    let mutable g = must_parse(t, DIAMOND)
    g.transpose()
    want_edges(t, g, "a->b a->c a->d b->d c->d")
}

export function test_topo(mutable t: &testing::T) {
    let mutable g = must_parse(t, DIAMOND)
    let got = g.topo()
    let want_nodes = strings::fields("d c b a")
    if not slices::equal(want_nodes, got) {
        t.common.fatalf("want topo sort %v, got %v", want_nodes, got)
    }
}

export function test_transitive_reduction(mutable t: &testing::T) {
    t.run("diamond", function(t: &testing::T) {
        let mutable g = must_parse(t, DIAMOND)
        g.transitive_reduction()
        want_edges(t, g, "b->a c->a d->b d->c")
    })
    t.run("chain", function(t: &testing::T) {
        const CHAIN = "NONE < a < b < c < d; a, d < e;"
        let mutable g = must_parse(t, CHAIN)
        g.transitive_reduction()
        want_edges(t, g, "e->d d->c c->b b->a")
    })
}
