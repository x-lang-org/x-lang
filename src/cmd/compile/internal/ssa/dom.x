// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/dom.go
module ssa

import unsafe as _

// postorder computes a postorder traversal ordering for the
// basic blocks in f. Unreachable blocks will not appear.
function postorder(f: &Func) -> [&Block] {
    return postorder_with_numbering(f, nil)
}

struct BlockAndIndex {
    b: &Block,
    index: integer,
}

//go:linkname postorder_with_numbering cmd/compile/internal/ssa.postorderWithNumbering
// postorder_with_numbering provides a DFS postordering.
// This seems to make loop-finding more robust.
function postorder_with_numbering(mutable f: &Func, mutable ponums: [int32]) -> [&Block] {
    let mutable seen = f.cache.alloc_bool_slice(f.num_blocks())
    defer f.cache.free_bool_slice(seen)
    let mutable order = ([&Block])::with_capacity(f.blocks.length())
    let mutable s = ([BlockAndIndex])::with_capacity(32)
    s = s.appending(BlockAndIndex { b: f.entry })
    seen[f.entry.id] = true
    while s.length() > 0 {
        let tos = s.length() - 1
        let x = s[tos]
        let b = x.b
        {
            let i = x.index
            if i < b.succs.length() {
                s[tos].index += 1
                let bb = b.succs[i].block()
                if not seen[bb.id] {
                    seen[bb.id] = true
                    s = s.appending(BlockAndIndex { b: bb })
                }
                continue
            }
        }
        s = s[..<tos]
        if ponums != nil {
            ponums[b.id] = order.length() as int32
        }
        order = order.appending(b)
    }
    return order
}

function dominators(mutable f: &Func) -> [&Block] {
    return f.dominators_lt_orig(f.entry)
}

// Func.dominators_lt_orig runs Lengauer-Tarjan to compute a dominator tree starting at entry.
function (mutable f: &Func).dominators_lt_orig(mutable entry: &Block) -> [&Block] {
    let max_block_id = entry.func.num_blocks()
    let scratch = f.cache.alloc_id_slice(7 * max_block_id)
    defer f.cache.free_id_slice(scratch)
    let mutable semi = scratch[0 * max_block_id..<1 * max_block_id]
    let vertex = scratch[1 * max_block_id..<2 * max_block_id]
    let label = scratch[2 * max_block_id..<3 * max_block_id]
    let parent = scratch[3 * max_block_id..<4 * max_block_id]
    let ancestor = scratch[4 * max_block_id..<5 * max_block_id]
    let mutable bucket_head = scratch[5 * max_block_id..<6 * max_block_id]
    let mutable bucket_link = scratch[6 * max_block_id..<7 * max_block_id]
    let mutable from_id = f.cache.alloc_block_slice(max_block_id)
    defer f.cache.free_block_slice(from_id)
    for v in f.blocks {
        from_id[v.id] = v
    }
    let mutable idom = ([&Block])::with_length(max_block_id)
    let n = f.dfs_orig(entry, semi, vertex, label, parent)
    {
        let mutable i = n
        while i >= 2 {
            let w = vertex[i]
            for e in from_id[w].preds {
                let v = e.b
                if semi[v.id] == 0 {
                    continue
                }
                let u = eval_orig(v.id, ancestor, semi, label)
                if semi[u] < semi[w] {
                    semi[w] = semi[u]
                }
            }
            let vsw = vertex[semi[w]]
            bucket_link[w] = bucket_head[vsw]
            bucket_head[vsw] = w
            link_orig(parent[w], w, ancestor)
            {
                let mutable v = bucket_head[parent[w]]
                while v != 0 {
                    let u = eval_orig(v, ancestor, semi, label)
                    if semi[u] < semi[v] {
                        idom[v] = from_id[u]
                    } else {
                        idom[v] = from_id[parent[w]]
                    }
                    v = bucket_link[v]
                }
            }
            i -= 1
        }
    }
    {
        let mutable i = 2 as ID
        while i <= n {
            let w = vertex[i]
            if idom[w].id != vertex[semi[w]] {
                idom[w] = idom[idom[w].id]
            }
            i += 1
        }
    }
    return idom
}

// Func.dfs_orig performs a depth first search over the blocks starting at entry block
// (in arbitrary order).  This is a de-recursed version of dfs from the
// original Tarjan-Lengauer TOPLAS article.  It's important to return the
// same values for parent as the original algorithm.
function (f: &Func).dfs_orig(entry: &Block, mutable semi: [ID], mutable vertex: [ID], mutable label: [ID], mutable parent: [ID]) -> ID {
    let mutable n = 0 as ID
    let mutable s = ([&Block])::with_capacity(256)
    s = s.appending(entry)
    while s.length() > 0 {
        let v = s[s.length() - 1]
        s = s[..<s.length() - 1]
        if semi[v.id] != 0 {
            continue
        }
        n += 1
        semi[v.id] = n
        vertex[n] = v.id
        label[v.id] = v.id
        for e in v.succs {
            let w = e.b
            if semi[w.id] == 0 {
                s = s.appending(w)
                parent[w.id] = v.id
            }
        }
    }
    return n
}

//go:linkname compress_orig cmd/compile/internal/ssa.compressOrig
// compress_orig is the "simple" compress function from LT paper.
function compress_orig(v: ID, mutable ancestor: [ID], semi: [ID], mutable label: [ID]) {
    if ancestor[ancestor[v]] != 0 {
        compress_orig(ancestor[v], ancestor, semi, label)
        if semi[label[ancestor[v]]] < semi[label[v]] {
            label[v] = label[ancestor[v]]
        }
        ancestor[v] = ancestor[ancestor[v]]
    }
}

//go:linkname eval_orig cmd/compile/internal/ssa.evalOrig
// eval_orig is the "simple" eval function from LT paper.
function eval_orig(v: ID, ancestor: [ID], semi: [ID], label: [ID]) -> ID {
    if ancestor[v] == 0 {
        return v
    }
    compress_orig(v, ancestor, semi, label)
    return label[v]
}

//go:linkname link_orig cmd/compile/internal/ssa.linkOrig
function link_orig(v: ID, w: ID, mutable ancestor: [ID]) {
    ancestor[w] = v
}

//go:linkname dominators_simple cmd/compile/internal/ssa.dominatorsSimple
// dominators_simple computes the dominator tree for f. It returns a slice
// which maps block ID to the immediate dominator of that block.
// Unreachable blocks map to nil. The entry block maps to nil.
function dominators_simple(mutable f: &Func) -> [&Block] {
    let mutable idom = ([&Block])::with_length(f.num_blocks())
    let post = f.postorder_inner()
    let mutable postnum = f.cache.alloc_int_slice(f.num_blocks())
    defer f.cache.free_int_slice(postnum)
    for (i, b) in post {
        postnum[b.id] = i
    }
    idom[f.entry.id] = f.entry
    if postnum[f.entry.id] != post.length() - 1 {
        f.fatalf("entry block %v not last in postorder", f.entry)
    }
    loop {
        let mutable changed = false
        {
            let mutable i = post.length() - 2
            while i >= 0 {
                let b = post[i]
                let mutable d: &Block = nil
                for e in b.preds {
                    let p = e.b
                    if idom[p.id] == nil {
                        continue
                    }
                    if d == nil {
                        d = p
                        continue
                    }
                    d = intersect(d, p, postnum, idom)
                }
                if d != idom[b.id] {
                    idom[b.id] = d
                    changed = true
                }
                i -= 1
            }
        }
        if not changed {
            break
        }
    }
    idom[f.entry.id] = nil
    return idom
}

// intersect finds the closest dominator of both b and c.
// It requires a postorder numbering of all the blocks.
function intersect(mutable b: &Block, mutable c: &Block, postnum: [integer], idom: [&Block]) -> &Block {
    while b != c {
        if postnum[b.id] < postnum[c.id] {
            b = idom[b.id]
        } else {
            c = idom[c.id]
        }
    }
    return b
}
