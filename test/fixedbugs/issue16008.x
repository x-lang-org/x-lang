// errorcheck -0 -race
//x:build (linux && amd64) || (linux && ppc64le) || (darwin && amd64) || (freebsd && amd64) || (netbsd && amd64) || (windows && amd64)
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16008.x
module foo

const BENCHMARK_NUM_NODES = 10000

export function benchmark_update_node_transaction(b: B) {
    let (mutable s, node_i_ds) = setup_nodes(BENCHMARK_NUM_NODES)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n() {
            _ = s.update(function(tx1: Tx) -> Error {
                _ = update_node(tx1, &Node { id: node_i_ds[i % BENCHMARK_NUM_NODES] })
                return nil
            })
            i += 1
        }
    }
}

export interface B {
    function reset_timer()
    function n() -> integer
}

export interface Tx {}

export struct Node {
    export id: string,
}

export struct MemoryStore {}

//x:noinline
function setup_nodes(n: integer) -> (&MemoryStore, [string]) {
    let s: &MemoryStore = nil
    let node_i_ds: [string] = nil
    return (s, node_i_ds)
}

//x:noinline
export function (s: &MemoryStore).update(cb: (Tx) -> Error) -> Error {
    return nil
}

let mutable sink: any

//x:noinline
export function update_node(tx: Tx, n: &Node) -> Error {
    sink = tx
    sink = n
    return nil
}
