// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/lca.go
module ssa

import math.bits
import unsafe as _

// LcaRange is a data structure that can compute lowest common ancestor queries
// in O(n lg n) precomputed space and O(1) time per query.
struct LcaRange {
    blocks: [LcaRangeBlock],
    range_min: [[ID]],
}

struct LcaRangeBlock {
    b: &Block,
    parent: ID,
    first_child: ID,
    sibling: ID,
    pos: int32,
    depth: int32,
}

//go:linkname make_lc_arange cmd/compile/internal/ssa.makeLCArange
function make_lc_arange(mutable f: &Func) -> &LcaRange {
    let dom = f.idom()
    let mutable blocks = ([LcaRangeBlock])::with_length(f.num_blocks())
    for b in f.blocks {
        blocks[b.id].b = b
        if dom[b.id] == nil {
            continue
        }
        let parent = dom[b.id].id
        blocks[b.id].parent = parent
        blocks[b.id].sibling = blocks[parent].first_child
        blocks[parent].first_child = b.id
    }
    let mutable tour = ([ID])::with_capacity(f.num_blocks() * 2 - 1)
    struct QueueEntry {
        bid: ID,
        cid: ID,
    }
    let mutable q: [QueueEntry] = [QueueEntry { bid: f.entry.id, cid: 0 }]
    while q.length() > 0 {
        let n = q.length() - 1
        let bid = q[n].bid
        let mutable cid = q[n].cid
        q = q[..<n]
        blocks[bid].pos = tour.length() as int32
        tour = tour.appending(bid)
        if cid == 0 {
            blocks[bid].depth = blocks[blocks[bid].parent].depth + 1
            cid = blocks[bid].first_child
        } else {
            cid = blocks[cid].sibling
        }
        if cid != 0 {
            q = q.appending_all([QueueEntry { bid: bid, cid: cid }, QueueEntry { bid: cid, cid: 0 }])
        }
    }
    let mutable range_min = ([[ID]])::with_capacity(bits::len64(tour.length() as uint64))
    range_min = range_min.appending(tour)
    {
        let mutable log_s = 1
        let mutable s = 2
        while s < tour.length() {
            let mutable r = ([ID])::with_length(tour.length() - s + 1)
            {
                let mutable i = 0
                while i < tour.length() - s + 1 {
                    let mutable bid = range_min[log_s - 1][i]
                    let bid2 = range_min[log_s - 1][i + s / 2]
                    if blocks[bid2].depth < blocks[bid].depth {
                        bid = bid2
                    }
                    r[i] = bid
                    i += 1
                }
            }
            range_min = range_min.appending(r)
            (log_s, s) = (log_s + 1, s * 2)
        }
    }
    return &LcaRange { blocks: blocks, range_min: range_min }
}

// LcaRange.find returns the lowest common ancestor of a and b.
function (lca: &LcaRange).find(a: &Block, b: &Block) -> &Block {
    if a == b {
        return a
    }
    let mutable p1 = lca.blocks[a.id].pos
    let mutable p2 = lca.blocks[b.id].pos
    if p1 > p2 {
        (p1, p2) = (p2, p1)
    }
    let log_s = log64((p2 - p1) as int64) as uint
    let bid1 = lca.range_min[log_s][p1]
    let bid2 = lca.range_min[log_s][p2 - (1 << log_s) + 1]
    if lca.blocks[bid1].depth < lca.blocks[bid2].depth {
        return lca.blocks[bid1].b
    }
    return lca.blocks[bid2].b
}
