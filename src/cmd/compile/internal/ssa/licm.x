// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/licm.go
module ssa

function licm(mutable f: &Func) {
    let nest = loopnestfor(f)
    if nest.loops.length() == 0 or nest.has_irreducible {
        return
    }
    let uses_1 = uses(f)
    defer uses_1.free(f)
    let mutable loop_dependent = f.cache.alloc_bool_slice(f.num_values())
    defer f.cache.free_bool_slice(loop_dependent)
    let mutable queue = f.cache.alloc_value_slice(f.num_values())
    defer f.cache.free_value_slice(queue)
    queue = queue[..<0]
    for b in f.blocks {
        {
            let loop_count = nest.b2l[b.id]
            if loop_count == nil or not loop_count.is_inner {
                continue
            }
        }
        for v in b.values {
            if opcode_table[v.op].early_ok {
                if v.type.is_memory() or opcode_table[v.op].nil_check or opcode_table[v.op].has_side_effects or v.memory_arg() != nil {
                    v.fatalf("op %s has bad earlyOk mark", v.op)
                }
                if not v.type.is_ptr_shaped() {
                    continue
                }
            }
            if v.op == OP_SELECT0 or v.op == OP_SELECT1 {
                continue
            }
            loop_dependent[v.id] = true
            queue = queue.appending(v)
        }
    }
    while queue.length() > 0 {
        let v = queue[queue.length() - 1]
        queue = queue[..<queue.length() - 1]
        for u in uses_1.get(v) {
            {
                let loop_count = nest.b2l[u.block.id]
                if loop_count == nil or not loop_count.is_inner {
                    continue
                }
            }
            if loop_dependent[u.id] {
                continue
            }
            loop_dependent[u.id] = true
            queue = queue.appending(u)
        }
    }
    for b in f.blocks {
        let loop_count = nest.b2l[b.id]
        if loop_count == nil or not loop_count.is_inner {
            continue
        }
        if loop_count.header.preds.length() != 2 {
            continue
        }
        let mutable any_moved = false
        for (i, v) in b.values {
            if loop_dependent[v.id] {
                continue
            }
            let mutable h = loop_count.header
            let mutable in_idx: integer = 0
            if h.preds[0].b.id as integer >= nest.b2l.length() or nest.b2l[h.preds[0].b.id] != loop_count {
                in_idx = 0
            } else {
                in_idx = 1
            }
            let mutable dest = h.preds[in_idx].b
            if dest.kind != BLOCK_PLAIN {
                let out_idx = h.preds[in_idx].i
                let mutable mid = f.new_block(BLOCK_PLAIN)
                mid.pos = dest.pos
                mid.preds = mid.preds.appending(Edge { b: dest, i: out_idx })
                mid.succs = mid.succs.appending(Edge { b: h, i: in_idx })
                h.preds[in_idx] = Edge { b: mid, i: 0 }
                dest.succs[out_idx] = Edge { b: mid, i: 0 }
                dest = mid
            }
            b.values[i] = nil
            v.block = dest
            dest.values = dest.values.appending(v)
            any_moved = true
        }
        if any_moved {
            let mutable i = 0
            for v in b.values {
                if v == nil {
                    continue
                }
                b.values[i] = v
                i += 1
            }
            b.values = b.values[..<i]
        }
    }
}
