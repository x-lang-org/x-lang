// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/shortcircuit.go
module ssa

import unsafe as _

// shortcircuit finds situations where branch directions
// are always correlated and rewrites the CFG to take
// advantage of that fact.
// This optimization is useful for compiling && and || expressions.
function shortcircuit(mutable f: &Func) {
    let mutable ct: &Value = nil
    let mutable cf: &Value = nil
    for b in f.blocks {
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            if not v.type.is_boolean() {
                continue
            }
            for (i, a) in v.args {
                let e = b.preds[i]
                let p = e.b
                if p.kind != BLOCK_IF {
                    continue
                }
                if p.controls[0] != a {
                    continue
                }
                if e.i == 0 {
                    if ct == nil {
                        ct = f.const_bool(f.config.types.bool, true)
                    }
                    v.set_arg(i, ct)
                } else {
                    if cf == nil {
                        cf = f.const_bool(f.config.types.bool, false)
                    }
                    v.set_arg(i, cf)
                }
            }
        }
    }
    fuse(f, FUSE_TYPE_PLAIN | FUSE_TYPE_SHORT_CIRCUIT)
}

//go:linkname shortcircuit_block cmd/compile/internal/ssa.shortcircuitBlock
// shortcircuit_block checks for a CFG in which an If block
// has as its control value a Phi that has a ConstBool arg.
// In some such cases, we can rewrite the CFG into a flatter form.
// (1) Look for a CFG of the form
// p   other pred(s)
// \ /
// b
// / \
// t   other succ
// in which b is an If block containing a single phi value with a single use (b's Control),
// which has a ConstBool arg.
// p is the predecessor corresponding to the argument slot in which the ConstBool is found.
// t is the successor corresponding to the value of the ConstBool arg.
// Rewrite this into
// p   other pred(s)
// |  /
// | b
// |/ \
// t   u
// and remove the appropriate phi arg(s).
// (2) Look for a CFG of the form
// p   q
// \ /
// b
// / \
// t   u
// in which b is as described in (1).
// However, b may also contain other phi values.
// The CFG will be modified as described in (1).
// However, in order to handle those other phi values,
// for each other phi value w, we must be able to eliminate w from b.
// We can do that though a combination of moving w to a different block
// and rewriting uses of w to use a different value instead.
// See shortcircuitPhiPlan for details.
function shortcircuit_block(mutable b: &Block) -> boolean {
    if b.kind != BLOCK_IF {
        return false
    }
    let mutable ctl = b.controls[0]
    let mutable nval = 1
    let mutable swap: int64 = 0
    while ctl.uses == 1 and ctl.block == b and (ctl.op == OP_COPY or ctl.op == OP_NOT) {
        if ctl.op == OP_NOT {
            swap = 1 ^ swap
        }
        ctl = ctl.args[0]
        nval += 1
    }
    if ctl.op != OP_PHI or ctl.block != b or ctl.uses != 1 {
        return false
    }
    let mutable n_other_phi = 0
    for w in b.values {
        if w.op == OP_PHI and w != ctl {
            n_other_phi += 1
        }
    }
    if n_other_phi > 0 and b.preds.length() != 2 {
        return false
    }
    if b.values.length() != nval + n_other_phi {
        return false
    }
    if n_other_phi > 0 {
        let mutable m = ({&Value: boolean})::with_capacity(1 + n_other_phi)
        for v in b.values {
            if v.op == OP_PHI {
                m[v] = true
            }
        }
        for v in m.keys() {
            for a in v.args {
                if a != v and m[a] {
                    return false
                }
            }
        }
    }
    let mutable cidx = -1
    for (i, a) in ctl.args {
        if a.op == OP_CONST_BOOL {
            cidx = i
            break
        }
    }
    if cidx == -1 {
        return false
    }
    let pe = b.preds[cidx]
    let mutable p = pe.b
    let pi = pe.i
    let ti = 1 ^ ctl.args[cidx].aux_int ^ swap
    let te = b.succs[ti]
    let mutable t = te.b
    if p == b or t == b {
        return false
    }
    let mutable fix_phi: (&Value, integer) -> unit = nil
    if n_other_phi > 0 {
        fix_phi = shortcircuit_phi_plan(b, ctl, cidx, ti)
        if fix_phi == nil {
            return false
        }
    }
    b.remove_pred(cidx)
    b.remove_phi_arg(ctl, cidx)
    p.succs[pi] = Edge { b: t, i: t.preds.length() }
    t.preds = t.preds.appending(Edge { b: p, i: pi })
    for v in t.values {
        if v.op != OP_PHI {
            continue
        }
        v.add_arg(v.args[te.i])
    }
    if n_other_phi != 0 {
        {
            let mutable i = 0
            while i < b.values.length() {
                let mutable phi = b.values[i]
                if phi.uses == 0 or phi == ctl or phi.op != OP_PHI {
                    i += 1
                    continue
                }
                fix_phi(phi, i)
                if phi.block == b {
                    i += 1
                    continue
                }
                for v in phi.block.values {
                    if v.op != OP_PHI or v == phi {
                        continue
                    }
                    for (j, a) in v.args {
                        if a == phi {
                            v.set_arg(j, phi.args[j])
                        }
                    }
                }
                if phi.uses != 0 {
                    phielim_value(phi)
                } else {
                    phi.reset(OP_INVALID)
                }
                i -= 1
                i += 1
            }
        }
        for v in b.values {
            if v.uses == 0 {
                v.reset(OP_INVALID)
            }
        }
    }
    if b.preds.length() == 0 {
        b.kind = BLOCK_INVALID
    }
    phielim_value(ctl)
    return true
}

//go:linkname shortcircuit_phi_plan cmd/compile/internal/ssa.shortcircuitPhiPlan
// shortcircuit_phi_plan returns a function to handle non-ctl phi values in b,
// where b is as described in shortcircuitBlock.
// The returned function accepts a value v
// and the index i of v in v.Block: v.Block.Values[i] == v.
// If the returned function moves v to a different block, it will use v.moveTo.
// cidx is the index in ctl of the ConstBool arg.
// ti is the index in b.Succs of the always taken branch when arriving from p.
// If shortcircuitPhiPlan returns nil, there is no plan available,
// and the CFG modifications must not proceed.
// The returned function assumes that shortcircuitBlock has completed its CFG modifications.
function shortcircuit_phi_plan(b: &Block, ctl: &Value, cidx: integer, ti: int64) -> (&Value, integer) -> unit {
    let mutable t = b.succs[ti].b
    let mutable u = b.succs[1 ^ ti].b
    {
        let p0 = b.preds[0].b
        let p1 = b.preds[1].b
        if p0 == t or p1 == t or p0 == u or p1 == u {
            return nil
        }
    }
    if t.preds.length() == 1 and t.succs.length() == 1 and u.preds.length() == 1 and t.succs[0].b.preds.length() == 2 {
        let m = t.succs[0].b
        {
            let visited = u.flows_to(m, 5)
            if visited != nil {
                return function(mutable v: &Value, i: integer) {
                    let arg_p = v.args[cidx]
                    let arg_q = v.args[1 ^ cidx]
                    let mutable phi = t.func.new_value(OP_PHI, v.type, t, v.pos)
                    phi.add_arg2(arg_q, arg_p)
                    t.replace_uses(v, phi)
                    for bb in visited.keys() {
                        bb.replace_uses(v, arg_q)
                    }
                    if v.uses == 0 {
                        return
                    }
                    v.move_to(m, i)
                    if m.preds[0].b == t {
                        v.set_args2(phi, arg_q)
                    } else {
                        v.set_args2(arg_q, phi)
                    }
                }
            }
        }
    }
    if t.preds.length() == 2 and u.preds.length() == 1 {
        {
            let visited = u.flows_to(t, 5)
            if visited != nil {
                return function(mutable v: &Value, i: integer) {
                    let arg_p = v.args[cidx]
                    let arg_q = v.args[1 ^ cidx]
                    for bb in visited.keys() {
                        bb.replace_uses(v, arg_q)
                    }
                    v.move_to(t, i)
                    v.set_args3(arg_q, arg_q, arg_p)
                }
            }
        }
    }
    if u.preds.length() == 2 and t.preds.length() == 1 and t.succs.length() == 1 and t.succs[0].b == u {
        return function(mutable v: &Value, i: integer) {
            let arg_p = v.args[cidx]
            let arg_q = v.args[1 ^ cidx]
            let mutable phi = t.func.new_value(OP_PHI, v.type, t, v.pos)
            phi.add_arg2(arg_q, arg_p)
            t.replace_uses(v, phi)
            if v.uses == 0 {
                return
            }
            v.move_to(u, i)
            v.set_args2(arg_q, phi)
        }
    }
    if t.preds.length() == 1 and u.preds.length() == 1 and t.succs.length() == 0 {
        return function(mutable v: &Value, i: integer) {
            let arg_p = v.args[cidx]
            let arg_q = v.args[1 ^ cidx]
            let mutable phi = t.func.new_value(OP_PHI, v.type, t, v.pos)
            phi.add_arg2(arg_q, arg_p)
            t.replace_uses(v, phi)
            if v.uses == 0 {
                return
            }
            v.move_to(u, i)
            v.set_args1(arg_q)
        }
    }
    if u.preds.length() == 1 and t.preds.length() == 1 and u.succs.length() == 0 {
        return function(mutable v: &Value, i: integer) {
            let arg_p = v.args[cidx]
            let arg_q = v.args[1 ^ cidx]
            u.replace_uses(v, arg_q)
            v.move_to(t, i)
            v.set_args2(arg_q, arg_p)
        }
    }
    return nil
}

// Block.replace_uses replaces all uses of old in b with new.
function (mutable b: &Block).replace_uses(old: &Value, new: &Value) {
    for v in b.values {
        for (i, a) in v.args {
            if a == old {
                v.set_arg(i, new)
            }
        }
    }
    for (i, v) in b.control_values() {
        if v == old {
            b.replace_control(i, new)
        }
    }
}

// Value.move_to moves v to dst, adjusting the appropriate Block.Values slices.
// The caller is responsible for ensuring that this is safe.
// i is the index of v in v.Block.Values.
function (mutable v: &Value).move_to(mutable dst: &Block, i: integer) {
    if dst.func.scheduled {
        v.fatalf("moveTo after scheduling")
    }
    let mutable src = v.block
    if src.values[i] != v {
        v.fatalf("moveTo bad index %d", v, i)
    }
    if src == dst {
        return
    }
    v.block = dst
    dst.values = dst.values.appending(v)
    let last = src.values.length() - 1
    src.values[i] = src.values[last]
    src.values[last] = nil
    src.values = src.values[..<last]
}

// Block.flows_to checks that the subgraph starting from v and ends at t is a DAG, with
// the following constraints:
// (1) v can reach t.
// (2) v's connected component removing the paths containing t is a DAG.
// (3) The blocks in the subgraph G defined in (2) has all their preds also in G,
// except v.
// (4) The subgraph defined in (2) has a size smaller than cap.
// We know that the subgraph G defined in constraint (2)(3) has the property that v
// dominates all the blocks in G:
// If there exist a block x in G that is not dominated by v, then there exist a
// path P from entry to x that does not contain v. Denote x's predecessor in P
// as x', then x' must also be in G given constraint (3), same to its pred x''
// in P. Given constraint (2), by going back in P we will in the end reach v,
// which conflicts with the definition of P.
// Constraint (2)'s DAG requirement could be further relaxed to contain "internal"
// loops that doesn't change the dominance relation of v. But that is more subtle
// and requires another constraint on the source block v, and a more complex proof.
// Furthermore optimizing the branch guarding a loop might bring less gains as the
// loop itself might be the bottleneck.
function (v: &Block).flows_to(t: &Block, cap: integer) -> {&Block: struct {}} {
    let mutable seen = ({&Block: struct {}})::new()
    let mutable bounded_dfs: (&Block) -> unit = nil
    let mutable has_path_to_t = false
    let mutable fully_explored = true
    let mutable is_dag = true
    let mutable visited = ({&Block: struct {}})::new()
    bounded_dfs = function(b: &Block) {
        {
            let (_, ok) = seen[b]
            if ok {
                return
            }
        }
        {
            let (_, ok) = visited[b]
            if ok {
                is_dag = false
                return
            }
        }
        if b == t {
            has_path_to_t = true
            return
        }
        if seen.length() > cap {
            fully_explored = false
            return
        }
        seen[b] = struct {}
        visited[b] = struct {}
        for se in b.succs {
            bounded_dfs(se.b)
            if not (is_dag and fully_explored) {
                return
            }
        }
        visited.remove(b)
    }
    bounded_dfs(v)
    if has_path_to_t and fully_explored and is_dag {
        for b in seen.keys() {
            if b != v {
                for se in b.preds {
                    {
                        let (_, ok) = seen[se.b]
                        if not ok {
                            return nil
                        }
                    }
                }
            }
        }
        return seen
    }
    return nil
}
