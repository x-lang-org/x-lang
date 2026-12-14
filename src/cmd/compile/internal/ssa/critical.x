// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/critical.go
module ssa

// critical splits critical edges (those that go from a block with
// more than one outedge to a block with more than one inedge).
// Regalloc wants a critical-edge-free CFG so it can implement phi values.
function critical(mutable f: &Func) {
    let mutable blocks = f.cache.alloc_block_slice(f.num_values())
    defer f.cache.free_block_slice(blocks)
    {
        let mutable j = 0
        while j < f.blocks.length() {
            let mutable b = f.blocks[j]
            if b.preds.length() <= 1 {
                j += 1
                continue
            }
            let mutable phi: &Value = nil
            for v in b.values {
                if v.op == OP_PHI {
                    if phi != nil {
                        phi = nil
                        break
                    }
                    phi = v
                }
            }
            if phi != nil {
                for v in phi.args {
                    blocks[v.id] = nil
                }
            }
            {
                let mutable i = 0
                while i < b.preds.length() {
                    let e = b.preds[i]
                    let mutable p = e.b
                    let pi = e.i
                    if p.kind == BLOCK_PLAIN {
                        i += 1
                        continue
                    }
                    let mutable d: &Block = nil
                    let mutable reused_block = false
                    if phi != nil {
                        let arg_id = phi.args[i].id
                        {
                            d = blocks[arg_id]
                            if d == nil {
                                d = f.new_block(BLOCK_PLAIN)
                                d.pos = p.pos
                                blocks[arg_id] = d
                                if f.pass.debug > 0 {
                                    f.warnl(p.pos, "split critical edge")
                                }
                            } else {
                                reused_block = true
                            }
                        }
                    } else {
                        d = f.new_block(BLOCK_PLAIN)
                        d.pos = p.pos
                        if f.pass.debug > 0 {
                            f.warnl(p.pos, "split critical edge")
                        }
                    }
                    if reused_block {
                        p.succs[pi] = Edge { b: d, i: d.preds.length() }
                        d.preds = d.preds.appending(Edge { b: p, i: pi })
                        b.remove_pred(i)
                        b.remove_phi_arg(phi, i)
                    } else {
                        p.succs[pi] = Edge { b: d, i: 0 }
                        b.preds[i] = Edge { b: d, i: 0 }
                        d.preds = d.preds.appending(Edge { b: p, i: pi })
                        d.succs = d.succs.appending(Edge { b: b, i: i })
                        i += 1
                    }
                }
            }
            j += 1
        }
    }
}
