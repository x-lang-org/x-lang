// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/layout.go
module ssa

import unsafe as _

// layout orders basic blocks in f with the goal of minimizing control flow instructions.
// After this phase returns, the order of f.Blocks matters and is the order
// in which those blocks will appear in the assembly output.
function layout(mutable f: &Func) {
    f.blocks = layout_order(f)
}

//go:linkname layout_regalloc_order cmd/compile/internal/ssa.layoutRegallocOrder
// Register allocation may use a different order which has constraints
// imposed by the linear-scan algorithm.
function layout_regalloc_order(f: &Func) -> [&Block] {
    return f.blocks
}

//go:linkname layout_order cmd/compile/internal/ssa.layoutOrder
function layout_order(mutable f: &Func) -> [&Block] {
    let mutable order = ([&Block])::with_capacity(f.num_blocks())
    let mutable scheduled = f.cache.alloc_bool_slice(f.num_blocks())
    defer f.cache.free_bool_slice(scheduled)
    let mutable id_to_block = f.cache.alloc_block_slice(f.num_blocks())
    defer f.cache.free_block_slice(id_to_block)
    let mutable indegree = f.cache.alloc_int_slice(f.num_blocks())
    defer f.cache.free_int_slice(indegree)
    let mutable posdegree = f.new_sparse_set(f.num_blocks())
    defer f.ret_sparse_set(posdegree)
    let mutable zerodegree: [ID] = nil
    let mutable succs: [ID] = nil
    let mutable exit = f.new_sparse_set(f.num_blocks())
    defer f.ret_sparse_set(exit)
    for b in f.blocks {
        id_to_block[b.id] = b
        if b.kind == BLOCK_EXIT {
            exit.add(b.id)
        }
    }
    loop {
        let mutable changed = false
        for id in exit.contents() {
            let b = id_to_block[id]
            label 'next_pred:
            for pe in b.preds {
                let p = pe.b
                if exit.contains(p.id) {
                    continue
                }
                for s in p.succs {
                    if not exit.contains(s.b.id) {
                        continue 'next_pred
                    }
                }
                exit.add(p.id)
                changed = true
            }
        }
        if not changed {
            break
        }
    }
    for b in f.blocks {
        if exit.contains(b.id) {
            continue
        }
        indegree[b.id] = b.preds.length()
        if b.preds.length() == 0 {
            zerodegree = zerodegree.appending(b.id)
        } else {
            posdegree.add(b.id)
        }
    }
    let mutable bid = f.entry.id
    label 'blockloop:
    loop {
        let b = id_to_block[bid]
        order = order.appending(b)
        scheduled[bid] = true
        if order.length() == f.blocks.length() {
            break
        }
        {
            let mutable i = b.succs.length() - 1
            while i >= 0 {
                let c = b.succs[i].b
                indegree[c.id] -= 1
                if indegree[c.id] == 0 {
                    posdegree.remove(c.id)
                    zerodegree = zerodegree.appending(c.id)
                } else {
                    succs = succs.appending(c.id)
                }
                i -= 1
            }
        }
        let mutable likely: &Block = nil
        when b.likely is {
            BRANCH_LIKELY => {
                likely = b.succs[0].b
            }
            BRANCH_UNLIKELY => {
                likely = b.succs[1].b
            }
        }
        if likely != nil and not scheduled[likely.id] {
            bid = likely.id
            continue
        }
        bid = 0
        while zerodegree.length() > 0 {
            let cid = zerodegree[zerodegree.length() - 1]
            zerodegree = zerodegree[..<zerodegree.length() - 1]
            if not scheduled[cid] {
                bid = cid
                continue 'blockloop
            }
        }
        while succs.length() > 0 {
            let cid = succs[succs.length() - 1]
            succs = succs[..<succs.length() - 1]
            if not scheduled[cid] {
                bid = cid
                continue 'blockloop
            }
        }
        while posdegree.size() > 0 {
            let cid = posdegree.pop()
            if not scheduled[cid] {
                bid = cid
                continue 'blockloop
            }
        }
        loop {
            let cid = exit.pop()
            if not scheduled[cid] {
                bid = cid
                continue 'blockloop
            }
        }
    }
    f.laidout = true
    return order
}
