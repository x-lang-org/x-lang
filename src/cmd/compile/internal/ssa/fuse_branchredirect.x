// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/fuse_branchredirect.go
module ssa

import unsafe as _

//go:linkname fuse_branch_redirect cmd/compile/internal/ssa.fuseBranchRedirect
// fuse_branch_redirect checks for a CFG in which the outbound branch
// of an If block can be derived from its predecessor If block, in
// some such cases, we can redirect the predecessor If block to the
// corresponding successor block directly. For example:
// p:
// v11 = Less64 <bool> v10 v8
// If v11 goto b else u
// b: <- p ...
// v17 = Leq64 <bool> v10 v8
// If v17 goto s else o
// We can redirect p to s directly.
// The implementation here borrows the framework of the prove pass.
// 1, Traverse all blocks of function f to find If blocks.
// 2,   For any If block b, traverse all its predecessors to find If blocks.
// 3,     For any If block predecessor p, update relationship p->b.
// 4,     Traverse all successors of b.
// 5,       For any successor s of b, try to update relationship b->s, if a
// contradiction is found then redirect p to another successor of b.
function fuse_branch_redirect(f: &Func) -> boolean {
    let mutable ft = new_facts_table(f)
    ft.checkpoint()
    let mutable changed = false
    {
        let mutable i = f.blocks.length() - 1
        while i >= 0 {
            let mutable b = f.blocks[i]
            if b.kind != BLOCK_IF {
                i -= 1
                continue
            }
            let b_ctl = b.controls[0]
            if (b_ctl.block != b and b.values.length() != 0) or ((b.values.length() != 1 or b_ctl.uses != 1) and b_ctl.block == b) {
                i -= 1
                continue
            }
            {
                let mutable k = 0
                while k < b.preds.length() {
                    let pk = b.preds[k]
                    let mutable p = pk.b
                    if p.kind != BLOCK_IF or p == b {
                        k += 1
                        continue
                    }
                    let mutable pbranch = POSITIVE
                    if pk.i == 1 {
                        pbranch = NEGATIVE
                    }
                    ft.checkpoint()
                    add_branch_restrictions(ft, p, pbranch)
                    let parent = b
                    for (j, bbranch) in ([Branch; 2]) { POSITIVE, NEGATIVE } {
                        ft.checkpoint()
                        add_branch_restrictions(ft, parent, bbranch)
                        let unsat = ft.unsat
                        ft.restore()
                        if not unsat {
                            continue
                        }
                        let out = 1 ^ j
                        let mutable child = parent.succs[out].b
                        if child == b {
                            continue
                        }
                        b.remove_pred(k)
                        p.succs[pk.i] = Edge { b: child, i: child.preds.length() }
                        for v in b.values {
                            if v.op != OP_PHI {
                                continue
                            }
                            b.remove_phi_arg(v, k)
                        }
                        child.preds = child.preds.appending(Edge { b: p, i: pk.i })
                        let ai = b.succs[out].i
                        for v in child.values {
                            if v.op != OP_PHI {
                                continue
                            }
                            v.add_arg(v.args[ai])
                        }
                        if b.func.pass.debug > 0 {
                            b.func.warnl(b.controls[0].pos, "Redirect %s based on %s", b.controls[0].op, p.controls[0].op)
                        }
                        changed = true
                        k -= 1
                        break
                    }
                    ft.restore()
                    k += 1
                }
            }
            if b.preds.length() == 0 and b != f.entry {
                b.kind = BLOCK_INVALID
            }
            i -= 1
        }
    }
    ft.restore()
    ft.cleanup(f)
    return changed
}
