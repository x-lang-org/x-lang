// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/dag/alg.go
module dag

// Graph.transpose reverses all edges in g.
export function (mutable g: &Graph).transpose() {
    let old = g.edges_field
    g.edges_field = ({string: {string: boolean}})::new()
    for n in g.nodes {
        g.edges_field[n] = ({string: boolean})::new()
    }
    for (from, tos) in old {
        for to in tos.keys() {
            g.edges_field[to][from] = true
        }
    }
}

// Graph.topo returns a topological sort of g. This function is deterministic.
export function (mutable g: &Graph).topo() -> [string] {
    let mutable topo = ([string])::with_capacity(g.nodes.length())
    let mutable marks = ({string: boolean})::new()
    let mutable visit: (string) -> unit = nil
    visit = function(n: string) {
        if marks[n] {
            return
        }
        for to in g.edges(n) {
            visit(to)
        }
        marks[n] = true
        topo = topo.appending(n)
    }
    for root in g.nodes {
        visit(root)
    }
    {
        let mutable i = 0
        let mutable j = topo.length() - 1
        while i < j {
            (topo[i], topo[j]) = (topo[j], topo[i])
            (i, j) = (i + 1, j - 1)
        }
    }
    return topo
}

// Graph.transitive_reduction removes edges from g that are transitively
// reachable. g must be transitively closed.
export function (mutable g: &Graph).transitive_reduction() {
    for i in g.nodes {
        for j in g.nodes {
            if g.has_edge(i, j) {
                for k in g.nodes {
                    if g.has_edge(j, k) {
                        g.del_edge(i, k)
                    }
                }
            }
        }
    }
}
