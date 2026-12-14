// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/downward_counting_loop.go
module ssa

import fmt
import unsafe as _

//go:linkname maybe_rewrite_loop_to_downward_counting_loop cmd/compile/internal/ssa.maybeRewriteLoopToDownwardCountingLoop
// maybe_rewrite_loop_to_downward_counting_loop tries to rewrite the loop to a
// downward counting loop checking against start if the loop body does
// not depend on ind or nxt and end is known before the loop.
// That means this code:
// loop:
// ind = (Phi (Const [x]) nxt),
// if ind < end
// then goto enter_loop
// else goto exit_loop
// enter_loop:
// do something without using ind nor nxt
// nxt = inc + ind
// goto loop
// exit_loop:
// is rewritten to:
// loop:
// ind = (Phi end nxt)
// if (Const [x]) < ind
// then goto enter_loop
// else goto exit_loop
// enter_loop:
// do something without using ind nor nxt
// nxt = ind - inc
// goto loop
// exit_loop:
// This is better because it only requires to keep ind then nxt alive while looping,
// while the original form keeps ind then nxt and end alive.
// If the loop could not be rewritten, it is left unchanged.
function maybe_rewrite_loop_to_downward_counting_loop(mutable f: &Func, v: IndVar) {
    let mutable ind = v.ind
    let mutable nxt = v.nxt
    if not (ind.uses == 2 and nxt.uses == 1) {
        return
    }
    let mutable start = v.min
    let mutable end = v.max
    if not start.is_generic_int_const() {
        return
    }
    if end.is_generic_int_const() {
        return
    }
    if end.block == ind.block {
        return
    }
    let mutable check = v.entry.preds[0].b.controls[0]
    let mutable needed_room = -v.step
    if needed_room < 0 and v.flags & IND_VAR_MIN_EXC == 1 {
        needed_room += 1
    }
    if needed_room > 0 and v.flags & IND_VAR_MAX_INC == 0 {
        needed_room -= 1
    }
    when check.op is {
        OP_LESS8 | OP_LESS16 | OP_LESS32 | OP_LESS64 | OP_LEQ8 | OP_LEQ16 | OP_LEQ32 | OP_LEQ64 => {
            {
                let (_, ok) = safe_add(start.aux_int, needed_room, (start.type.size() as uint) * 8)
                if not ok {
                    return
                }
            }
        }
        OP_LESS8_U | OP_LESS16_U | OP_LESS32_U | OP_LESS64_U | OP_LEQ8_U | OP_LEQ16_U | OP_LEQ32_U | OP_LEQ64_U => {
            panic("parseIndVar didn't yet support unsigned induction variables, this code doesn't yet support them either.\nIf you are seeing this it is probably because you've fixed https://go.dev/issue/65918.\nYou need to update this code and add tests then.")
        }
        OP_EQ8 | OP_EQ16 | OP_EQ32 | OP_EQ64 | OP_NEQ8 | OP_NEQ16 | OP_NEQ32 | OP_NEQ64 => {
            panic("parseIndVar didn't yet support induction variables using == or !=.\nIf you are seeing this it is probably because you've added support for them.\nYou need to update this code and add tests then.")
        }
        _ => {
            panic(fmt::sprintf("unreachable; unexpected induction variable comparator %v %v", check, check.op))
        }
    }
    let mutable idx_end = -1
    let mutable idx_start = -1
    for (i, v) in check.args {
        if v == end {
            idx_end = i
            break
        }
    }
    for (i, v) in ind.args {
        if v == start {
            idx_start = i
            break
        }
    }
    if idx_end < 0 or idx_start < 0 {
        return
    }
    let sdom = f.sdom()
    if not sdom.is_ancestor_eq(end.block, ind.block) {
        return
    }
    check.set_arg(idx_end, start)
    ind.set_arg(idx_start, end)
    (check.args[0], check.args[1]) = (check.args[1], check.args[0])
    if nxt.args[0] != ind {
        (nxt.args[0], nxt.args[1]) = (nxt.args[1], nxt.args[0])
    }
    when nxt.op is {
        OP_ADD8 => {
            nxt.op = OP_SUB8
        }
        OP_ADD16 => {
            nxt.op = OP_SUB16
        }
        OP_ADD32 => {
            nxt.op = OP_SUB32
        }
        OP_ADD64 => {
            nxt.op = OP_SUB64
        }
        OP_SUB8 => {
            nxt.op = OP_ADD8
        }
        OP_SUB16 => {
            nxt.op = OP_ADD16
        }
        OP_SUB32 => {
            nxt.op = OP_ADD32
        }
        OP_SUB64 => {
            nxt.op = OP_ADD64
        }
        _ => {
            panic("unreachable")
        }
    }
    if f.pass.debug > 0 {
        f.warnl(ind.pos, "Inverted loop iteration")
    }
}
