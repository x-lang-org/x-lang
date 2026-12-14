// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritetern.go
module ssa

import internal.goarch
import slices
import unsafe as _

//go:linkname truth_table_values cmd/compile/internal/ssa.truthTableValues
let truth_table_values: [uint8; 3] = ([uint8; 3]) { 0b1111_0000, 0b1100_1100, 0b1010_1010 }

export function (slop: SIMDLogicalOP).string() -> string {
    if slop == SLO_INTERIOR {
        return "leaf"
    }
    let mutable interior = ""
    if slop & SLO_INTERIOR != 0 {
        interior = "+interior"
    }
    when slop & ~(SLO_INTERIOR as SIMDLogicalOP) is {
        SLO_AND => {
            return "and" + interior
        }
        SLO_XOR => {
            return "xor" + interior
        }
        SLO_OR => {
            return "or" + interior
        }
        SLO_AND_NOT => {
            return "andNot" + interior
        }
        SLO_NOT => {
            return "not" + interior
        }
    }
    return "wrong"
}

//go:linkname rewrite_tern cmd/compile/internal/ssa.rewriteTern
function rewrite_tern(mutable f: &Func) {
    if f.max_cpu_features == CPU_NONE {
        return
    }
    let arch = f.config.ctxt().arch.arch.family
    if arch != goarch::AMD64 {
        return
    }
    let mutable bool_expr_trees = ({&Value: SIMDLogicalOP})::new()
    for b in f.blocks {
        for v in b.values {
            let slo = classify_boolean_simd(v)
            when slo is {
                SLO_OR | SLO_AND_NOT | SLO_XOR | SLO_AND => {
                    bool_expr_trees[v.args[1]] |= SLO_INTERIOR
                    {
                        bool_expr_trees[v.args[0]] |= SLO_INTERIOR
                        bool_expr_trees[v] |= slo
                    }
                }
                SLO_NOT => {
                    bool_expr_trees[v.args[0]] |= SLO_INTERIOR
                    bool_expr_trees[v] |= slo
                }
            }
        }
    }
    let mutable roots: [&Value] = nil
    for (v, slo) in bool_expr_trees {
        if f.pass.debug > 1 {
            f.warnl(v.pos, "%s has SLO %v", v.long_string(), slo)
        }
        if slo & SLO_INTERIOR == 0 and v.block.cp_ufeatures.has_feature(CP_UAVX512) {
            roots = roots.appending(v)
        }
    }
    slices::sort_func(roots, function(u: &Value, v: &Value) -> integer {
        return (u.id - v.id) as integer
    })
    let mutable rewrite: (&Value) -> [&Value; 3] = nil
    let mutable compute_tt: (&Value, [&Value; 3]) -> uint8 = nil
    let combine = function(a: [&Value; 3], b: [&Value; 3]) -> ([&Value; 3], boolean) {
        let mutable c: [&Value; 3] = ([&Value; 3])::zero()
        let mutable i = 0
        for v in a {
            if v == nil {
                break
            }
            c[i] = v
            i += 1
        }
        label 'bloop:
        for v in b {
            if v == nil {
                break
            }
            for u in a {
                if v == u {
                    continue 'bloop
                }
            }
            if i == 3 {
                return (([&Value; 3])::zero(), false)
            }
            c[i] = v
            i += 1
        }
        return (c, true)
    }
    compute_tt = function(v: &Value, vars: [&Value; 3]) -> uint8 {
        let mutable i = 0
        while i < vars.length() {
            if vars[i] == v {
                return truth_table_values[i]
            }
            i += 1
        }
        let slo = bool_expr_trees[v] & ~(SLO_INTERIOR as SIMDLogicalOP)
        let a = compute_tt(v.args[0], vars)
        when slo is {
            SLO_NOT => {
                return ~a
            }
            SLO_AND => {
                return a & compute_tt(v.args[1], vars)
            }
            SLO_XOR => {
                return a ^ compute_tt(v.args[1], vars)
            }
            SLO_OR => {
                return a | compute_tt(v.args[1], vars)
            }
            SLO_AND_NOT => {
                return a & ~compute_tt(v.args[1], vars)
            }
        }
        panic("switch should have covered all cases, or unknown var in logical expression")
    }
    let replace = function(mutable a0: &Value, vars0: [&Value; 3]) {
        let imm = compute_tt(a0, vars0)
        let op = tern_op_for_logical(a0.op)
        if op == a0.op {
            if f.pass.debug > 0 {
                f.warnl(a0.pos, "Skipping rewrite for %s, op=%v", a0.long_string(), op)
            }
            return
        }
        if f.pass.debug > 0 {
            f.warnl(a0.pos, "Rewriting %s into %v of 0b%b %v %v %v", a0.long_string(), op, imm, vars0[0], vars0[1], vars0[2])
        }
        a0.reset(op)
        a0.set_args3(vars0[0], vars0[1], vars0[2])
        a0.aux_int = imm as int8 as int64
    }
    let add_one = function(mutable vars: [&Value; 3], v: &Value) -> [&Value; 3] {
        if vars[2] != nil {
            panic("rewriteTern.addOne, vars[2] should be nil")
        }
        if v == vars[0] or v == vars[1] {
            return vars
        }
        if vars[1] == nil {
            vars[1] = v
        } else {
            vars[2] = v
        }
        return vars
    }
    rewrite = function(v: &Value) -> [&Value; 3] {
        let slo = bool_expr_trees[v]
        if slo == SLO_INTERIOR {
            return ([&Value; 3]) { v, nil, nil }
        }
        let mutable vars: [&Value; 3] = ([&Value; 3])::zero()
        let has_feature = v.block.cp_ufeatures.has_feature(CP_UAVX512)
        if slo & SLO_NOT == SLO_NOT {
            vars = rewrite(v.args[0])
            if not has_feature {
                if vars[2] != nil {
                    replace(v.args[0], vars)
                    return ([&Value; 3]) { v, nil, nil }
                }
                return vars
            }
        } else {
            let mutable ok: boolean = false
            let a0 = v.args[0]
            let a1 = v.args[1]
            let vars0 = rewrite(a0)
            let vars1 = rewrite(a1)
            (vars, ok) = combine(vars0, vars1)
            if f.pass.debug > 1 {
                f.warnl(a0.pos, "combine(%v, %v) -> %v, %v", vars0, vars1, vars, ok)
            }
            if not (ok and v.block.cp_ufeatures.has_feature(CP_UAVX512)) {
                if vars0[2] != nil and a0.block.cp_ufeatures.has_feature(CP_UAVX512) {
                    replace(a0, vars0)
                }
                if vars1[2] != nil and a1.block.cp_ufeatures.has_feature(CP_UAVX512) {
                    replace(a1, vars1)
                }
                if vars0[2] == nil {
                    if vars1[2] == nil {
                        return ([&Value; 3]) { a0, a1, nil }
                    } else {
                        vars = add_one(vars0, a1)
                    }
                } else if vars1[2] == nil {
                    vars = add_one(vars1, a0)
                } else if not ok {
                    return ([&Value; 3]) { a0, a1, nil }
                }
            }
        }
        if slo & SLO_INTERIOR == 0 and vars[2] != nil and has_feature {
            replace(v, vars)
            return ([&Value; 3]) { v, nil, nil }
        }
        return vars
    }
    for v in roots {
        if f.pass.debug > 1 {
            f.warnl(v.pos, "SLO root %s", v.long_string())
        }
        rewrite(v)
    }
}
