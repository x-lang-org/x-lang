// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/cache.go
module ssa

import cmd.internal.obj
import sort

// A Cache holds reusable compiler state.
// It is intended to be re-used for multiple Func compilations.
export struct Cache {
    values: [Value; 2000],
    blocks: [Block; 200],
    locs: [Location; 2000],
    stack_alloc_state: &StackAllocState,
    scr_poset: [&Poset],
    regalloc_values: [ValState],
    export value_to_prog_after: [&obj::Prog],
    debug_state: DebugState,
    export liveness: any,
    hdr_value_slice: [&[&Value]],
    hdr_limit_slice: [&[Limit]],
}

export function (c: &Cache).reset() {
    let nv = sort::search(c.values.length(), function(i: integer) -> boolean {
        return c.values[i].id == 0
    })
    c.values[..<nv].clear()
    let nb = sort::search(c.blocks.length(), function(i: integer) -> boolean {
        return c.blocks[i].id == 0
    })
    c.blocks[..<nb].clear()
    let nl = sort::search(c.locs.length(), function(i: integer) -> boolean {
        return c.locs[i] == nil
    })
    c.locs[..<nl].clear()
    c.regalloc_values.clear()
}
