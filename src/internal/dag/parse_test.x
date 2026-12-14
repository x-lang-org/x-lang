// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/dag/parse_test.go
module dag

import slices
import strings
import testing

const DIAMOND = "\nNONE < a < b, c < d;\n"

function must_parse(mutable t: &testing::T, dag: string) -> &Graph {
    t.common.helper()
    let (g, err) = parse(dag)
    if err != nil {
        t.common.fatal(err)
    }
    return g
}

function want_edges(mutable t: &testing::T, mutable g: &Graph, edges: string) {
    t.common.helper()
    let want_edges = strings::fields(edges)
    let mutable want_edge_map = ({string: boolean})::new()
    for e in want_edges {
        want_edge_map[e] = true
    }
    for n1 in g.nodes {
        for n2 in g.nodes {
            let got = g.has_edge(n1, n2)
            let want = want_edge_map[n1 + "->" + n2]
            if got and want {
                t.common.logf("%s->%s", n1, n2)
            } else if got and not want {
                t.common.errorf("%s->%s present but not expected", n1, n2)
            } else if want and not got {
                t.common.errorf("%s->%s missing but expected", n1, n2)
            }
        }
    }
}

export function test_parse(mutable t: &testing::T) {
    let g = must_parse(t, DIAMOND)
    let want_nodes = strings::fields("a b c d")
    if not slices::equal(want_nodes, g.nodes) {
        t.common.fatalf("want nodes %v, got %v", want_nodes, g.nodes)
    }
    want_edges(t, g, "b->a c->a d->a d->b d->c")
}
