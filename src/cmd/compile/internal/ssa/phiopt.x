// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/phiopt.go
module ssa

import unsafe as _

// phiopt eliminates boolean Phis based on the previous if.
// Main use case is to transform:
// x := false
// if b {
// x = true
// }
// into x = b.
// In SSA code this appears as
// b0
// If b -> b1 b2
// b1
// Plain -> b2
// b2
// x = (OpPhi (ConstBool [true]) (ConstBool [false]))
// In this case we can replace x with a copy of b.
function phiopt(mutable f: &Func) {
    let sdom = f.sdom()
    for b in f.blocks {
        if b.preds.length() != 2 or b.values.length() == 0 {
            continue
        }
        let mutable pb0 = b
        let mutable b0 = b.preds[0].b
        while b0.succs.length() == 1 and b0.preds.length() == 1 {
            (pb0, b0) = (b0, b0.preds[0].b)
        }
        if b0.kind != BLOCK_IF {
            continue
        }
        let mutable pb1 = b
        let mutable b1 = b.preds[1].b
        while b1.succs.length() == 1 and b1.preds.length() == 1 {
            (pb1, b1) = (b1, b1.preds[0].b)
        }
        if b1 != b0 {
            continue
        }
        let mutable reverse: integer = 0
        if b0.succs[0].b == pb0 and b0.succs[1].b == pb1 {
            reverse = 0
        } else if b0.succs[0].b == pb1 and b0.succs[1].b == pb0 {
            reverse = 1
        } else {
            b.fatalf("invalid predecessors\n")
        }
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            if v.type.is_integer() {
                phioptint(v, b0, reverse)
            }
            if not v.type.is_boolean() {
                continue
            }
            if v.args[0].op == OP_CONST_BOOL and v.args[1].op == OP_CONST_BOOL {
                if v.args[reverse].aux_int != v.args[1 - reverse].aux_int {
                    let ops = ([Op; 2]) { OP_NOT, OP_COPY }
                    v.reset(ops[v.args[reverse].aux_int])
                    v.add_arg(b0.controls[0])
                    if f.pass.debug > 0 {
                        f.warnl(b.pos, "converted OpPhi to %v", v.op)
                    }
                    continue
                }
            }
            if v.args[reverse].op == OP_CONST_BOOL and v.args[reverse].aux_int == 1 {
                {
                    let tmp = v.args[1 - reverse]
                    if sdom.is_ancestor_eq(tmp.block, b) {
                        v.reset(OP_OR_B)
                        v.set_args2(b0.controls[0], tmp)
                        if f.pass.debug > 0 {
                            f.warnl(b.pos, "converted OpPhi to %v", v.op)
                        }
                        continue
                    }
                }
            }
            if v.args[1 - reverse].op == OP_CONST_BOOL and v.args[1 - reverse].aux_int == 0 {
                {
                    let tmp = v.args[reverse]
                    if sdom.is_ancestor_eq(tmp.block, b) {
                        v.reset(OP_AND_B)
                        v.set_args2(b0.controls[0], tmp)
                        if f.pass.debug > 0 {
                            f.warnl(b.pos, "converted OpPhi to %v", v.op)
                        }
                        continue
                    }
                }
            }
            if v.args[1 - reverse] == b0.controls[0] {
                {
                    let tmp = v.args[reverse]
                    if sdom.is_ancestor_eq(tmp.block, b) {
                        v.reset(OP_AND_B)
                        v.set_args2(b0.controls[0], tmp)
                        if f.pass.debug > 0 {
                            f.warnl(b.pos, "converted OpPhi to %v", v.op)
                        }
                        continue
                    }
                }
            }
            if v.args[reverse] == b0.controls[0] {
                {
                    let tmp = v.args[1 - reverse]
                    if sdom.is_ancestor_eq(tmp.block, b) {
                        v.reset(OP_OR_B)
                        v.set_args2(b0.controls[0], tmp)
                        if f.pass.debug > 0 {
                            f.warnl(b.pos, "converted OpPhi to %v", v.op)
                        }
                        continue
                    }
                }
            }
        }
    }
    let mutable lca: &LcaRange = nil
    for b in f.blocks {
        if b.preds.length() != 2 or b.values.length() == 0 {
            continue
        }
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            if v.args[0].op != OP_CONST_BOOL or v.args[1].op != OP_CONST_BOOL {
                continue
            }
            if v.args[0].aux_int == v.args[1].aux_int {
                continue
            }
            let pb0 = b.preds[0].b
            let pb1 = b.preds[1].b
            if pb0.kind == BLOCK_IF and pb0 == sdom.parent(b) {
                let ei = b.preds[0].i
                let sb1 = pb0.succs[1 - ei].b
                if sb1.preds.length() == 1 and sdom.is_ancestor_eq(sb1, pb1) {
                    convert_phi(pb0, v, ei)
                    break
                }
            } else if pb1.kind == BLOCK_IF and pb1 == sdom.parent(b) {
                let ei = b.preds[1].i
                let sb0 = pb1.succs[1 - ei].b
                if sb0.preds.length() == 1 and sdom.is_ancestor_eq(sb0, pb0) {
                    convert_phi(pb1, v, 1 - ei)
                    break
                }
            } else {
                if lca == nil {
                    lca = make_lc_arange(f)
                }
                let b0 = lca.find(pb0, pb1)
                if b0.kind != BLOCK_IF {
                    break
                }
                let sb0 = b0.succs[0].b
                let sb1 = b0.succs[1].b
                let mutable reverse: integer = 0
                if sdom.is_ancestor_eq(sb0, pb0) and sdom.is_ancestor_eq(sb1, pb1) {
                    reverse = 0
                } else if sdom.is_ancestor_eq(sb1, pb0) and sdom.is_ancestor_eq(sb0, pb1) {
                    reverse = 1
                } else {
                    break
                }
                if sb0.preds.length() != 1 or sb1.preds.length() != 1 {
                    break
                }
                convert_phi(b0, v, reverse)
            }
        }
    }
}

function phioptint(mutable v: &Value, b0: &Block, reverse: integer) {
    let a0 = v.args[0]
    let a1 = v.args[1]
    if a0.op != a1.op {
        return
    }
    when a0.op is {
        OP_CONST8 | OP_CONST16 | OP_CONST32 | OP_CONST64 => {
        }
        _ => {
            return
        }
    }
    let mutable negate = false
    when {
        a0.aux_int == 0 and a1.aux_int == 1 => {
            negate = true
        }
        a0.aux_int == 1 and a1.aux_int == 0 => {
        }
        _ => {
            return
        }
    }
    if reverse == 1 {
        negate = not negate
    }
    let mutable a = b0.controls[0]
    if negate {
        a = v.block.new_value1(v.pos, OP_NOT, a.type, a)
    }
    v.add_arg(a)
    let cvt = v.block.new_value1(v.pos, OP_CVT_BOOL_TO_UINT8, v.block.func.config.types.u_int8, a)
    when v.type.size() is {
        1 => {
            v.reset(OP_COPY)
        }
        2 => {
            v.reset(OP_ZERO_EXT8TO16)
        }
        4 => {
            v.reset(OP_ZERO_EXT8TO32)
        }
        8 => {
            v.reset(OP_ZERO_EXT8TO64)
        }
        _ => {
            v.fatalf("bad int size %d", v.type.size())
        }
    }
    v.add_arg(cvt)
    let mutable f = b0.func
    if f.pass.debug > 0 {
        f.warnl(v.block.pos, "converted OpPhi bool -> int%d", v.type.size() * 8)
    }
}

//go:linkname convert_phi cmd/compile/internal/ssa.convertPhi
// b is the If block giving the boolean value.
// v is the phi value v = (OpPhi (ConstBool [true]) (ConstBool [false])).
// reverse is the predecessor from which the truth value comes.
function convert_phi(b: &Block, mutable v: &Value, reverse: integer) {
    let mutable f = b.func
    let ops = ([Op; 2]) { OP_NOT, OP_COPY }
    v.reset(ops[v.args[reverse].aux_int])
    v.add_arg(b.controls[0])
    if f.pass.debug > 0 {
        f.warnl(b.pos, "converted OpPhi to %v", v.op)
    }
}
