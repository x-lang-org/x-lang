// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/trim.go
module ssa

import cmd.internal.src
import unsafe as _

// trim removes blocks with no code in them.
// These blocks were inserted to remove critical edges.
function trim(mutable f: &Func) {
    let mutable n = 0
    for b in f.blocks {
        if not trimmable_block(b) {
            f.blocks[n] = b
            n += 1
            continue
        }
        let b_pos = b.pos
        let b_is_stmt = b_pos.is_stmt() == src::POS_IS_STMT
        let mutable p = b.preds[0].b
        let i = b.preds[0].i
        let mutable s = b.succs[0].b
        let j = b.succs[0].i
        let ns = s.preds.length()
        p.succs[i] = Edge { b: s, i: j }
        s.preds[j] = Edge { b: p, i: i }
        for e in b.preds[1..] {
            let mutable p = e.b
            let i = e.i
            p.succs[i] = Edge { b: s, i: s.preds.length() }
            s.preds = s.preds.appending(Edge { b: p, i: i })
        }
        if b_is_stmt {
            let mutable saw_stmt = false
            for v in s.values {
                if is_poor_statement_op(v.op) {
                    continue
                }
                if v.pos.same_file_and_line(b_pos) {
                    v.pos = v.pos.with_is_stmt()
                }
                saw_stmt = true
                break
            }
            if not saw_stmt and s.pos.same_file_and_line(b_pos) {
                s.pos = s.pos.with_is_stmt()
            }
        }
        if ns > 1 {
            for v in s.values {
                if v.op == OP_PHI {
                    merge_phi(v, j, b)
                }
            }
            let mutable k = 0
            for v in b.values {
                if v.op == OP_PHI {
                    if v.uses == 0 {
                        v.reset_args()
                        continue
                    }
                    let args = ([&Value])::with_length(v.args.length())
                    args.copy_from(v.args)
                    v.reset_args()
                    {
                        let mutable x = 0
                        while x < j {
                            v.add_arg(v)
                            x += 1
                        }
                    }
                    v.add_arg(args[0])
                    {
                        let mutable x = j + 1
                        while x < ns {
                            v.add_arg(v)
                            x += 1
                        }
                    }
                    for a in args[1..] {
                        v.add_arg(a)
                    }
                }
                b.values[k] = v
                k += 1
            }
            b.values = b.values[..<k]
        }
        for v in b.values {
            v.block = s
        }
        let k = b.values.length()
        let m = s.values.length()
        {
            let mutable i = 0
            while i < k {
                s.values = s.values.appending(nil)
                i += 1
            }
        }
        s.values[k..].copy_from(s.values[..<m])
        s.values.copy_from(b.values)
    }
    if n < f.blocks.length() {
        f.invalidate_cfg()
        f.blocks[n..].clear()
        f.blocks = f.blocks[..<n]
    }
}

//go:linkname empty_block cmd/compile/internal/ssa.emptyBlock
// empty_block reports whether the block does not contain actual
// instructions.
function empty_block(b: &Block) -> boolean {
    for v in b.values {
        if v.op != OP_PHI {
            return false
        }
    }
    return true
}

//go:linkname trimmable_block cmd/compile/internal/ssa.trimmableBlock
// trimmable_block reports whether the block can be trimmed from the CFG,
// subject to the following criteria:
// - it should not be the first block.
// - it should be BlockPlain.
// - it should not loop back to itself.
// - it either is the single predecessor of the successor block or
// contains no actual instructions.
function trimmable_block(b: &Block) -> boolean {
    if b.kind != BLOCK_PLAIN or b == b.func.entry {
        return false
    }
    let s = b.succs[0].b
    return s != b and (s.preds.length() == 1 or empty_block(b))
}

//go:linkname merge_phi cmd/compile/internal/ssa.mergePhi
// merge_phi adjusts the number of `v`s arguments to account for merge
// of `b`, which was `i`th predecessor of the `v`s block.
function merge_phi(mutable v: &Value, i: integer, mutable b: &Block) {
    let mutable u = v.args[i]
    if u.block == b {
        if u.op != OP_PHI {
            b.func.fatalf("value %s is not a phi operation", u.long_string())
        }
        v.set_arg(i, u.args[0])
        v.add_args(u.args[1..]...)
    } else {
        {
            let mutable j = 1
            while j < b.preds.length() {
                v.add_arg(v.args[i])
                j += 1
            }
        }
    }
}
