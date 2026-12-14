// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/loopbce.go
module ssa

import cmd.compile.internal.base
import cmd.compile.internal.types
import fmt
import unsafe as _

type IndVarFlags = uint8

const IND_VAR_MIN_EXC: IndVarFlags = 1

const IND_VAR_MAX_INC: IndVarFlags = 2

struct IndVar {
    ind: &Value,
    nxt: &Value,
    min: &Value,
    max: &Value,
    entry: &Block,
    step: int64,
    flags: IndVarFlags,
}

//go:linkname parse_ind_var cmd/compile/internal/ssa.parseIndVar
// parse_ind_var checks whether the SSA value passed as argument is a valid induction
// variable, and, if so, extracts:
// - the minimum bound
// - the increment value
// - the "next" value (SSA value that is Phi'd into the induction variable every loop)
// - the header's edge returning from the body
// Currently, we detect induction variables that match (Phi min nxt),
// with nxt being (Add inc ind).
// If it can't parse the induction variable correctly, it returns (nil, nil, nil).
function parse_ind_var(ind: &Value) -> (&Value, &Value, &Value, Edge) {
    let mutable min: &Value = nil
    let mutable inc: &Value = nil
    let mutable nxt: &Value = nil
    let mutable loop_return = Edge {}
    if ind.op != OP_PHI {
        return (min, inc, nxt, loop_return)
    }
    {
        let n = ind.args[0]
        if (n.op == OP_ADD64 or n.op == OP_ADD32 or n.op == OP_ADD16 or n.op == OP_ADD8) and (n.args[0] == ind or n.args[1] == ind) {
            (min, nxt, loop_return) = (ind.args[1], n, ind.block.preds[0])
        } else {
            {
                let n = ind.args[1]
                if (n.op == OP_ADD64 or n.op == OP_ADD32 or n.op == OP_ADD16 or n.op == OP_ADD8) and (n.args[0] == ind or n.args[1] == ind) {
                    (min, nxt, loop_return) = (ind.args[0], n, ind.block.preds[1])
                } else {
                    return (min, inc, nxt, loop_return)
                }
            }
        }
    }
    if nxt.args[0] == ind {
        inc = nxt.args[1]
    } else if nxt.args[1] == ind {
        inc = nxt.args[0]
    } else {
        panic("unreachable")
    }
    return (min, inc, nxt, loop_return)
}

//go:linkname find_ind_var cmd/compile/internal/ssa.findIndVar
// find_ind_var finds induction variables in a function.
// Look for variables and blocks that satisfy the following
// loop:
// ind = (Phi min nxt),
// if ind < max
// then goto enter_loop
// else goto exit_loop
// enter_loop:
// do something
// nxt = inc + ind
// goto loop
// exit_loop:
// We may have more than one induction variables, the loop in the go
// source code may looks like this:
// for i >= 0 && j >= 0 {
// // use i and j
// i--
// j--
// }
// So, also look for variables and blocks that satisfy the following
// loop:
// i = (Phi maxi nxti)
// j = (Phi maxj nxtj)
// if i >= mini
// then goto check_j
// else goto exit_loop
// check_j:
// if j >= minj
// then goto enter_loop
// else goto exit_loop
// enter_loop:
// do something
// nxti = i - di
// nxtj = j - dj
// goto loop
// exit_loop:
function find_ind_var(mutable f: &Func) -> [IndVar] {
    let mutable iv: [IndVar] = nil
    let sdom = f.sdom()
    label 'nextblock:
    for b in f.blocks {
        if b.kind != BLOCK_IF {
            continue
        }
        let c = b.controls[0]
        for idx in 0..<2 {
            let mutable inclusive = false
            when c.op is {
                OP_LEQ64 | OP_LEQ32 | OP_LEQ16 | OP_LEQ8 => {
                    inclusive = true
                }
                OP_LESS64 | OP_LESS32 | OP_LESS16 | OP_LESS8 => {
                }
                _ => {
                    continue 'nextblock
                }
            }
            let mutable less = idx == 0
            let ind = c.args[idx]
            let mutable limit = c.args[1 - idx]
            let (mutable init, mutable inc, nxt, loop_return) = parse_ind_var(ind)
            if init == nil {
                continue
            }
            if ind.block.preds.length() != 2 {
                continue
            }
            if not inc.is_generic_int_const() {
                continue
            }
            let mutable step = inc.aux_int
            if step == 0 {
                continue
            }
            if step == min_signed_value(ind.type) {
                continue
            }
            let mutable start_body = Edge {}
            when {
                sdom.is_ancestor_eq(b.succs[0].b, loop_return.b) => {
                    start_body = b.succs[0]
                }
                sdom.is_ancestor_eq(b.succs[1].b, loop_return.b) => {
                    start_body = b.succs[1]
                    less = not less
                    inclusive = not inclusive
                }
                _ => {
                    continue
                }
            }
            if step > 0 and not less {
                continue
            }
            if step < 0 and less {
                continue
            }
            if start_body.b.preds.length() != 1 {
                continue
            }
            if not sdom.is_ancestor_eq(start_body.b, nxt.block) {
                continue
            }
            let ok = function() -> boolean {
                if step > 0 {
                    if limit.is_generic_int_const() {
                        let mutable v = limit.aux_int
                        if not inclusive {
                            if v == min_signed_value(limit.type) {
                                return false
                            }
                            v -= 1
                        }
                        if init.is_generic_int_const() {
                            if init.aux_int > v {
                                return false
                            }
                            v = add_u(init.aux_int, diff(v, init.aux_int) / (step as uint64) * (step as uint64))
                        }
                        if add_will_overflow(v, step, max_signed_value(ind.type)) {
                            return false
                        }
                        if (inclusive and v != limit.aux_int) or (not inclusive and v + 1 != limit.aux_int) {
                            limit = f.const_val(limit.op, limit.type, v, true)
                            inclusive = true
                        }
                        return true
                    }
                    if step == 1 and not inclusive {
                        return true
                    }
                    let (knn, k) = find_knn(limit)
                    if knn == nil or k < 0 {
                        return false
                    }
                    if inclusive {
                        return step <= k
                    }
                    return step <= k + 1 and k != max_signed_value(limit.type)
                } else {
                    if limit.is_generic_int_const() {
                        let mutable v = limit.aux_int
                        if not inclusive {
                            if v == max_signed_value(limit.type) {
                                return false
                            }
                            v += 1
                        }
                        if init.is_generic_int_const() {
                            if init.aux_int < v {
                                return false
                            }
                            v = sub_u(init.aux_int, diff(init.aux_int, v) / ((-step) as uint64) * ((-step) as uint64))
                        }
                        if sub_will_underflow(v, -step, min_signed_value(ind.type)) {
                            return false
                        }
                        if (inclusive and v != limit.aux_int) or (not inclusive and v - 1 != limit.aux_int) {
                            limit = f.const_val(limit.op, limit.type, v, true)
                            inclusive = true
                        }
                        return true
                    }
                    if step == -1 and not inclusive {
                        return true
                    }
                }
                return false
            }
            if ok() {
                let mutable flags = 0 as IndVarFlags
                let mutable min: &Value = nil
                let mutable max: &Value = nil
                if step > 0 {
                    min = init
                    max = limit
                    if inclusive {
                        flags |= IND_VAR_MAX_INC
                    }
                } else {
                    min = limit
                    max = init
                    flags |= IND_VAR_MAX_INC
                    if not inclusive {
                        flags |= IND_VAR_MIN_EXC
                    }
                    step = -step
                }
                if f.pass.debug >= 1 {
                    print_ind_var(b, ind, min, max, step, flags)
                }
                iv = iv.appending(IndVar { ind: ind, nxt: nxt, min: min, max: max, entry: start_body.b, step: step, flags: flags })
                b.logf("found induction variable %v (inc = %v, min = %v, max = %v)\n", ind, inc, min, max)
            }
        }
    }
    return iv
}

//go:linkname sub_will_underflow cmd/compile/internal/ssa.subWillUnderflow
// sub_will_underflow checks if x - y underflows the min value.
// y must be positive.
function sub_will_underflow(x: int64, y: int64, min: int64) -> boolean {
    if y < 0 {
        base::fatalf("expecting positive value")
    }
    return x < min + y
}

//go:linkname add_will_overflow cmd/compile/internal/ssa.addWillOverflow
// add_will_overflow checks if x + y overflows the max value.
// y must be positive.
function add_will_overflow(x: int64, y: int64, max: int64) -> boolean {
    if y < 0 {
        base::fatalf("expecting positive value")
    }
    return x > max - y
}

// diff returns x-y as a uint64. Requires x>=y.
function diff(x: int64, y: int64) -> uint64 {
    if x < y {
        base::fatalf("diff %d - %d underflowed", x, y)
    }
    return (x - y) as uint64
}

//go:linkname add_u cmd/compile/internal/ssa.addU
// add_u returns x+y. Requires that x+y does not overflow an int64.
function add_u(mutable x: int64, mutable y: uint64) -> int64 {
    if y >= 1 << 63 {
        if x >= 0 {
            base::fatalf("addU overflowed %d + %d", x, y)
        }
        x += (1 << 63) - 1
        x += 1
        y -= 1 << 63
    }
    if add_will_overflow(x, y as int64, max_signed_value(types::types[types::TINT64])) {
        base::fatalf("addU overflowed %d + %d", x, y)
    }
    return x + (y as int64)
}

//go:linkname sub_u cmd/compile/internal/ssa.subU
// sub_u returns x-y. Requires that x-y does not underflow an int64.
function sub_u(mutable x: int64, mutable y: uint64) -> int64 {
    if y >= 1 << 63 {
        if x < 0 {
            base::fatalf("subU underflowed %d - %d", x, y)
        }
        x -= (1 << 63) - 1
        x -= 1
        y -= 1 << 63
    }
    if sub_will_underflow(x, y as int64, min_signed_value(types::types[types::TINT64])) {
        base::fatalf("subU underflowed %d - %d", x, y)
    }
    return x - (y as int64)
}

//go:linkname find_knn cmd/compile/internal/ssa.findKNN
// if v is known to be x - c, where x is known to be nonnegative and c is a
// constant, return x, c. Otherwise return nil, 0.
function find_knn(v: &Value) -> (&Value, int64) {
    let mutable x: &Value = nil
    let mutable y: &Value = nil
    x = v
    when v.op is {
        OP_SUB64 | OP_SUB32 | OP_SUB16 | OP_SUB8 => {
            x = v.args[0]
            y = v.args[1]
        }
        OP_ADD64 | OP_ADD32 | OP_ADD16 | OP_ADD8 => {
            x = v.args[0]
            y = v.args[1]
            if x.is_generic_int_const() {
                (x, y) = (y, x)
            }
        }
    }
    when x.op is {
        OP_SLICE_LEN | OP_STRING_LEN | OP_SLICE_CAP => {
        }
        _ => {
            return (nil, 0)
        }
    }
    if y == nil {
        return (x, 0)
    }
    if not y.is_generic_int_const() {
        return (nil, 0)
    }
    if v.op == OP_ADD64 or v.op == OP_ADD32 or v.op == OP_ADD16 or v.op == OP_ADD8 {
        return (x, -y.aux_int)
    }
    return (x, y.aux_int)
}

//go:linkname print_ind_var cmd/compile/internal/ssa.printIndVar
function print_ind_var(mutable b: &Block, i: &Value, mutable min: &Value, mutable max: &Value, inc: int64, flags: IndVarFlags) {
    let mutable mb1 = "["
    let mutable mb2 = "]"
    if flags & IND_VAR_MIN_EXC != 0 {
        mb1 = "("
    }
    if flags & IND_VAR_MAX_INC == 0 {
        mb2 = ")"
    }
    let mutable mlim1 = fmt::sprint(min.aux_int)
    let mutable mlim2 = fmt::sprint(max.aux_int)
    if not min.is_generic_int_const() {
        if b.func.pass.debug >= 2 {
            mlim1 = fmt::sprint(min)
        } else {
            mlim1 = "?"
        }
    }
    if not max.is_generic_int_const() {
        if b.func.pass.debug >= 2 {
            mlim2 = fmt::sprint(max)
        } else {
            mlim2 = "?"
        }
    }
    let mutable extra = ""
    if b.func.pass.debug >= 2 {
        extra = fmt::sprintf(" (%s)", i)
    }
    b.func.warnl(b.pos, "Induction variable: limits %v%v,%v%v, increment %d%s", mb1, mlim1, mlim2, mb2, inc, extra)
}

//go:linkname min_signed_value cmd/compile/internal/ssa.minSignedValue
function min_signed_value(mutable t: &types::Type) -> int64 {
    return -1 << (t.size() * 8 - 1)
}

//go:linkname max_signed_value cmd/compile/internal/ssa.maxSignedValue
function max_signed_value(mutable t: &types::Type) -> int64 {
    return (1 << (t.size() * 8 - 1)) - 1
}
