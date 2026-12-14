// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/block.go
module ssa

import cmd.internal.src
import fmt

// Block represents a basic block in the control flow graph of a function.
export struct Block {
    export id: ID,
    export pos: src::XPos,
    export cp_ufeatures: CPUfeatures,
    export kind: BlockKind,
    export likely: BranchPrediction,
    export flags_live_at_end: boolean,
    export hotness: Hotness,
    export succs: [Edge],
    export preds: [Edge],
    export controls: [&Value; 2],
    export aux: Aux,
    export aux_int: int64,
    export values: [&Value],
    export func: &Func,
    succstorage: [Edge; 2],
    predstorage: [Edge; 4],
    valstorage: [&Value; 9],
}

// Edge represents a CFG edge.
// Example edges for b branching to either c or d.
// (c and d have other predecessors.)
// b.Succs = [{c,3}, {d,1}]
// c.Preds = [?, ?, ?, {b,0}]
// d.Preds = [?, {b,1}, ?]
// These indexes allow us to edit the CFG in constant time.
// In addition, it informs phi ops in degenerate cases like:
// b:
// if k then c else c
// c:
// v = Phi(x, y)
// Then the indexes tell you whether x is chosen from
// the if or else branch from b.
// b.Succs = [{c,0},{c,1}]
// c.Preds = [{b,0},{b,1}]
// means x is chosen if k is true.
export struct Edge {
    b: &Block,
    i: integer,
}

export function (e: Edge).block() -> &Block {
    return e.b
}

export function (e: Edge).index() -> integer {
    return e.i
}

export function (e: Edge).string() -> string {
    return fmt::sprintf("{%v,%d}", e.b, e.i)
}

// BlockKind is the kind of SSA block.
export type BlockKind = uint8

// short form print
export function (b: &Block).string() -> string {
    return fmt::sprintf("b%d", b.id)
}

// long form print
export function (mutable b: &Block).long_string() -> string {
    let mutable s = b.kind.string()
    if b.aux != nil {
        s += fmt::sprintf(" {%s}", b.aux)
    }
    {
        let t = b.aux_int_string()
        if t != "" {
            s += fmt::sprintf(" [%s]", t)
        }
    }
    for c in b.control_values() {
        s += fmt::sprintf(" %s", c)
    }
    if b.succs.length() > 0 {
        s += " ->"
        for c in b.succs {
            s += " " + c.b.string()
        }
    }
    when b.likely is {
        BRANCH_UNLIKELY => {
            s += " (unlikely)"
        }
        BRANCH_LIKELY => {
            s += " (likely)"
        }
    }
    return s
}

// Block.num_controls returns the number of non-nil control values the
// block has.
export function (b: &Block).num_controls() -> integer {
    if b.controls[0] == nil {
        return 0
    }
    if b.controls[1] == nil {
        return 1
    }
    return 2
}

// Block.control_values returns a slice containing the non-nil control
// values of the block. The index of each control value will be
// the same as it is in the Controls property and can be used
// in ReplaceControl calls.
export function (b: &Block).control_values() -> [&Value] {
    if b.controls[0] == nil {
        return b.controls[..<0]
    }
    if b.controls[1] == nil {
        return b.controls[..<1]
    }
    return b.controls[..<2]
}

// Block.set_control removes all existing control values and then adds
// the control value provided. The number of control values after
// a call to SetControl will always be 1.
export function (mutable b: &Block).set_control(mutable v: &Value) {
    b.reset_controls()
    b.controls[0] = v
    v.uses += 1
}

// Block.reset_controls sets the number of controls for the block to 0.
export function (mutable b: &Block).reset_controls() {
    if b.controls[0] != nil {
        b.controls[0].uses -= 1
    }
    if b.controls[1] != nil {
        b.controls[1].uses -= 1
    }
    b.controls = ([&Value; 2])::zero()
}

// Block.add_control appends a control value to the existing list of control values.
export function (mutable b: &Block).add_control(mutable v: &Value) {
    let i = b.num_controls()
    b.controls[i] = v
    v.uses += 1
}

// Block.replace_control exchanges the existing control value at the index provided
// for the new value. The index must refer to a valid control value.
export function (mutable b: &Block).replace_control(i: integer, mutable v: &Value) {
    b.controls[i].uses -= 1
    b.controls[i] = v
    v.uses += 1
}

// Block.copy_controls replaces the controls for this block with those from the
// provided block. The provided block is not modified.
export function (mutable b: &Block).copy_controls(mutable from: &Block) {
    if b == from {
        return
    }
    b.reset_controls()
    for c in from.control_values() {
        b.add_control(c)
    }
}

// Block.reset sets the block to the provided kind and clears all the blocks control
// and auxiliary values. Other properties of the block, such as its successors,
// predecessors and values are left unmodified.
export function (mutable b: &Block).reset(kind: BlockKind) {
    b.kind = kind
    b.reset_controls()
    b.aux = nil
    b.aux_int = 0
}

// Block.reset_with_control resets b and adds control v.
// It is equivalent to b.Reset(kind); b.AddControl(v),
// except that it is one call instead of two and avoids a bounds check.
// It is intended for use by rewrite rules, where this matters.
function (mutable b: &Block).reset_with_control(kind: BlockKind, mutable v: &Value) {
    b.kind = kind
    b.reset_controls()
    b.aux = nil
    b.aux_int = 0
    b.controls[0] = v
    v.uses += 1
}

// Block.reset_with_control2 resets b and adds controls v and w.
// It is equivalent to b.Reset(kind); b.AddControl(v); b.AddControl(w),
// except that it is one call instead of three and avoids two bounds checks.
// It is intended for use by rewrite rules, where this matters.
function (mutable b: &Block).reset_with_control2(kind: BlockKind, mutable v: &Value, mutable w: &Value) {
    b.kind = kind
    b.reset_controls()
    b.aux = nil
    b.aux_int = 0
    b.controls[0] = v
    b.controls[1] = w
    v.uses += 1
    w.uses += 1
}

// Block.truncate_values truncates b.Values at the ith element, zeroing subsequent elements.
// The values in b.Values after i must already have had their args reset,
// to maintain correct value uses counts.
function (mutable b: &Block).truncate_values(i: integer) {
    b.values[i..].clear()
    b.values = b.values[..<i]
}

// Block.add_edge_to adds an edge from block b to block c.
export function (mutable b: &Block).add_edge_to(mutable c: &Block) {
    let i = b.succs.length()
    let j = c.preds.length()
    b.succs = b.succs.appending(Edge { b: c, i: j })
    c.preds = c.preds.appending(Edge { b: b, i: i })
    b.func.invalidate_cfg()
}

// Block.remove_pred removes the ith input edge from b.
// It is the responsibility of the caller to remove
// the corresponding successor edge, and adjust any
// phi values by calling b.removePhiArg(v, i).
function (mutable b: &Block).remove_pred(i: integer) {
    let n = b.preds.length() - 1
    if i != n {
        let mutable e = b.preds[n]
        b.preds[i] = e
        e.b.succs[e.i].i = i
    }
    b.preds[n] = Edge {}
    b.preds = b.preds[..<n]
    b.func.invalidate_cfg()
}

// Block.remove_succ removes the ith output edge from b.
// It is the responsibility of the caller to remove
// the corresponding predecessor edge.
// Note that this potentially reorders successors of b, so it
// must be used very carefully.
function (mutable b: &Block).remove_succ(i: integer) {
    let n = b.succs.length() - 1
    if i != n {
        let mutable e = b.succs[n]
        b.succs[i] = e
        e.b.preds[e.i].i = i
    }
    b.succs[n] = Edge {}
    b.succs = b.succs[..<n]
    b.func.invalidate_cfg()
}

function (mutable b: &Block).swap_successors() {
    if b.succs.length() != 2 {
        b.fatalf("swapSuccessors with len(Succs)=%d", b.succs.length())
    }
    let mutable e0 = b.succs[0]
    let mutable e1 = b.succs[1]
    b.succs[0] = e1
    b.succs[1] = e0
    e0.b.preds[e0.i].i = 1
    e1.b.preds[e1.i].i = 0
    b.likely *= -1
}

// Swaps b.Succs[x] and b.Succs[y].
function (mutable b: &Block).swap_successors_by_idx(x: integer, y: integer) {
    if x == y {
        return
    }
    let mutable ex = b.succs[x]
    let mutable ey = b.succs[y]
    b.succs[x] = ey
    b.succs[y] = ex
    ex.b.preds[ex.i].i = y
    ey.b.preds[ey.i].i = x
}

// Block.remove_phi_arg removes the ith arg from phi.
// It must be called after calling b.removePred(i) to
// adjust the corresponding phi value of the block:
// b.removePred(i)
// for _, v := range b.Values {
// if v.Op != OpPhi {
// continue
// }
// b.removePhiArg(v, i)
// }
function (mutable b: &Block).remove_phi_arg(mutable phi: &Value, i: integer) {
    let n = b.preds.length()
    {
        let num_phi_args = phi.args.length()
        if num_phi_args - 1 != n {
            b.fatalf("inconsistent state for %v, num predecessors: %d, num phi args: %d", phi, n, num_phi_args)
        }
    }
    phi.args[i].uses -= 1
    phi.args[i] = phi.args[n]
    phi.args[n] = nil
    phi.args = phi.args[..<n]
    phielim_value(phi)
}

// Block.unique_pred returns the predecessor of b, if there is exactly one.
// Returns nil otherwise.
function (b: &Block).unique_pred() -> &Block {
    if b.preds.length() != 1 {
        return nil
    }
    return b.preds[0].b
}

// Block.lacking_pos indicates whether b is a block whose position should be inherited
// from its successors.  This is true if all the values within it have unreliable positions
// and if it is "plain", meaning that there is no control flow that is also very likely
// to correspond to a well-understood source position.
export function (b: &Block).lacking_pos() -> boolean {
    if b.kind != BLOCK_PLAIN {
        return false
    }
    if b.pos != src::no_x_pos {
        return false
    }
    for v in b.values {
        if v.lacking_pos() {
            continue
        }
        return false
    }
    return true
}

export function (b: &Block).aux_int_string() -> string {
    when b.kind.aux_int_type() is {
        "int8" => {
            return fmt::sprintf("%v", b.aux_int as int8)
        }
        "uint8" => {
            return fmt::sprintf("%v", b.aux_int as uint8)
        }
        "" => {
            return ""
        }
        _ => {
            return fmt::sprintf("%v", b.aux_int)
        }
    }
}

// Block.likely_branch reports whether block b is the likely branch of all of its predecessors.
function (b: &Block).likely_branch() -> boolean {
    if b.preds.length() == 0 {
        return false
    }
    for e in b.preds {
        let p = e.b
        if p.succs.length() == 1 or (p.succs.length() == 2 and ((p.likely == BRANCH_LIKELY and p.succs[0].b == b) or (p.likely == BRANCH_UNLIKELY and p.succs[1].b == b))) {
            continue
        }
        return false
    }
    return true
}

export function (mutable b: &Block).logf(msg: string, args: [any]...) {
    b.func.logf(msg, args...)
}

export function (mutable b: &Block).log() -> boolean {
    return b.func.log()
}

export function (mutable b: &Block).fatalf(msg: string, args: [any]...) {
    b.func.fatalf(msg, args...)
}

export type BranchPrediction = int8

export const BRANCH_UNLIKELY = (-1) as BranchPrediction

export const BRANCH_UNKNOWN = 0 as BranchPrediction

export const BRANCH_LIKELY = (+1) as BranchPrediction

export type Hotness = int8

// These values are arranged in what seems to be order of increasing alignment importance.
// Currently only a few are relevant.  Implicitly, they are all in a loop.
export const HOT_NOT_FLOW_IN: Hotness = 1

export const HOT_INITIAL: Hotness = 2

export const HOT_PGO: Hotness = 4

export const HOT_NOT = 0

export const HOT_INITIAL_NOT_FLOW_IN = HOT_INITIAL | HOT_NOT_FLOW_IN

export const HOT_PGO_INITIAL = HOT_PGO | HOT_INITIAL

export const HOT_PGO_INITIAL_NOT_F_LOW_IN = HOT_PGO | HOT_INITIAL | HOT_NOT_FLOW_IN

export type CPUfeatures = uint32

export const CPU_NONE: CPUfeatures = 0

export const CPU_ALL: CPUfeatures = ~(0 as CPUfeatures)

export const CP_UAVX: CPUfeatures = 4

export const CP_UAVX2: CPUfeatures = 8

export const CP_UAVXVNNI: CPUfeatures = 16

export const CP_UAVX512: CPUfeatures = 32

export const CP_UBITALG: CPUfeatures = 64

export const CP_UGFNI: CPUfeatures = 128

export const CP_UVBMI: CPUfeatures = 256

export const CP_UVBMI2: CPUfeatures = 512

export const CP_UVPOPCNTDQ: CPUfeatures = 1024

export const CP_UAVX512VNNI: CPUfeatures = 2048

export const CP_UNEON: CPUfeatures = 4096

export const CP_USVE2: CPUfeatures = 8192

function (f: CPUfeatures).has_feature(x: CPUfeatures) -> boolean {
    return f & x == x
}

export function (f: CPUfeatures).string() -> string {
    if f == CPU_NONE {
        return "none"
    }
    if f == CPU_ALL {
        return "all"
    }
    let mutable s = ""
    let foo = function(what: string, feat: CPUfeatures) {
        if feat & f != 0 {
            if s != "" {
                s += "+"
            }
            s += what
        }
    }
    foo("avx", CP_UAVX)
    foo("avx2", CP_UAVX2)
    foo("avx512", CP_UAVX512)
    foo("avxvnni", CP_UAVXVNNI)
    foo("bitalg", CP_UBITALG)
    foo("gfni", CP_UGFNI)
    foo("vbmi", CP_UVBMI)
    foo("vbmi2", CP_UVBMI2)
    foo("popcntdq", CP_UVPOPCNTDQ)
    foo("avx512vnni", CP_UAVX512VNNI)
    return s
}
