// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/looprotate.go
module ssa

import slices
import unsafe as _

//go:linkname loop_rotate cmd/compile/internal/ssa.loopRotate
// loop_rotate converts loops with a check-loop-condition-at-beginning
// to loops with a check-loop-condition-at-end.
// This helps loops avoid extra unnecessary jumps.
// loop:
// CMPQ ...
// JGE exit
// ...
// JMP loop
// exit:
// JMP entry
// loop:
// ...
// entry:
// CMPQ ...
// JLT loop
function loop_rotate(mutable f: &Func) {
    let loopnest = f.loopnest()
    if loopnest.has_irreducible {
        return
    }
    if loopnest.loops.length() == 0 {
        return
    }
    let mutable id_to_idx = f.cache.alloc_int_slice(f.num_blocks())
    defer f.cache.free_int_slice(id_to_idx)
    for (i, b) in f.blocks {
        id_to_idx[b.id] = i
    }
    let mutable move = ({ID: struct {}})::new()
    let mutable after = ({ID: [&Block]})::new()
    let mutable tops = ({ID: &Block})::new()
    let mutable loop_order = f.cache.alloc_int_slice(loopnest.loops.length())
    for i in 0..<loop_order.length() {
        loop_order[i] = i
    }
    defer f.cache.free_int_slice(loop_order)
    slices::sort_func(loop_order, function(i: integer, j: integer) -> integer {
        let di = loopnest.loops[i].depth
        let dj = loopnest.loops[j].depth
        when {
            di > dj => {
                return -1
            }
            di < dj => {
                return 1
            }
            _ => {
                return 0
            }
        }
    })
    for loop_idx in loop_order {
        let loop_count = loopnest.loops[loop_idx]
        let mutable b = loop_count.header
        let mutable p: &Block = nil
        for e in b.preds {
            if e.b.kind != BLOCK_PLAIN {
                continue
            }
            if loopnest.b2l[e.b.id] != loop_count {
                continue
            }
            p = e.b
        }
        if p == nil {
            continue
        }
        tops[loop_count.header.id] = p
        p.hotness |= HOT_INITIAL
        if f.is_pgo_hot {
            p.hotness |= HOT_PGO
        }
        if p == b {
            continue
        }
        p.hotness |= HOT_NOT_FLOW_IN
        after[p.id] = [b]
        loop {
            let next_idx = id_to_idx[b.id] + 1
            if next_idx >= f.blocks.length() {
                break
            }
            let nextb = f.blocks[next_idx]
            if nextb == p {
                break
            }
            {
                let bloop = loopnest.b2l[nextb.id]
                if bloop != nil {
                    if bloop == loop_count or (bloop.outer == loop_count and tops[bloop.header.id] == nextb) {
                        after[p.id] = after[p.id].appending(nextb)
                    }
                }
            }
            b = nextb
        }
        f.blocks[id_to_idx[loop_count.header.id]] = p
        f.blocks[id_to_idx[p.id]] = loop_count.header
        (id_to_idx[loop_count.header.id], id_to_idx[p.id]) = (id_to_idx[p.id], id_to_idx[loop_count.header.id])
        for b in after[p.id] {
            move[b.id] = struct {}
        }
    }
    let mutable j = 0
    let old_order = f.cache.alloc_block_slice(f.blocks.length())
    defer f.cache.free_block_slice(old_order)
    old_order.copy_from(f.blocks)
    let mutable move_blocks: ([&Block]) -> unit = nil
    move_blocks = function(blocks: [&Block]) {
        for a in blocks {
            f.blocks[j] = a
            j += 1
            {
                let (next_blocks, ok) = after[a.id]
                if ok {
                    move_blocks(next_blocks)
                }
            }
        }
    }
    for b in old_order {
        {
            let (_, ok) = move[b.id]
            if ok {
                continue
            }
        }
        f.blocks[j] = b
        j += 1
        move_blocks(after[b.id])
    }
    if j != old_order.length() {
        f.fatalf("bad reordering in looprotate")
    }
}
