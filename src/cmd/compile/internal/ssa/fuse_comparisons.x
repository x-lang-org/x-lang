// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/fuse_comparisons.go
module ssa

import unsafe as _

//go:linkname fuse_int_in_range cmd/compile/internal/ssa.fuseIntInRange
// fuse_int_in_range transforms integer range checks to remove the short-circuit operator. For example,
// it would convert `if 1 <= x && x < 5 { ... }` into `if (1 <= x) & (x < 5) { ... }`. Rewrite rules
// can then optimize these into unsigned range checks, `if unsigned(x-1) < 4 { ... }` in this case.
function fuse_int_in_range(b: &Block) -> boolean {
    return fuse_comparisons(b, can_opt_int_in_range)
}

//go:linkname fuse_nan_check cmd/compile/internal/ssa.fuseNanCheck
// fuse_nan_check replaces the short-circuit operators between NaN checks and comparisons with
// constants. For example, it would transform `if x != x || x > 1.0 { ... }` into
// `if (x != x) | (x > 1.0) { ... }`. Rewrite rules can then merge the NaN check with the comparison,
// in this case generating `if !(x <= 1.0) { ... }`.
function fuse_nan_check(b: &Block) -> boolean {
    return fuse_comparisons(b, can_opt_nan_check)
}

//go:linkname fuse_single_bit_difference cmd/compile/internal/ssa.fuseSingleBitDifference
// fuse_single_bit_difference replaces the short-circuit operators between equality checks with
// constants that only differ by a single bit. For example, it would convert
// `if x == 4 || x == 6 { ... }` into `if (x == 4) | (x == 6) { ... }`. Rewrite rules can
// then optimize these using a bitwise operation, in this case generating `if x|2 == 6 { ... }`.
function fuse_single_bit_difference(b: &Block) -> boolean {
    return fuse_comparisons(b, can_opt_single_bit_difference)
}

//go:linkname fuse_comparisons cmd/compile/internal/ssa.fuseComparisons
// fuse_comparisons looks for control graphs that match this pattern:
// p - predecessor
// |\
// | b - block
// |/ \
// s0 s1 - successors
// This pattern is typical for if statements such as `if x || y { ... }` and `if x && y { ... }`.
// If canOptControls returns true when passed the control values for p and b then fuseComparisons
// will try to convert p into a plain block with only one successor (b) and modify b's control
// value to include p's control value (effectively causing b to be speculatively executed).
// This transformation results in a control graph that will now look like this:
// p
// \
// b
// / \
// s0 s1
// Later passes will then fuse p and b.
// In other words `if x || y { ... }` will become `if x | y { ... }` and `if x && y { ... }` will
// become `if x & y { ... }`. This is a useful transformation because we can then use rewrite
// rules to optimize `x | y` and `x & y`.
function fuse_comparisons(mutable b: &Block, can_opt_controls: (&Value, &Value, Op) -> boolean) -> boolean {
    if b.preds.length() != 1 {
        return false
    }
    let mutable p = b.preds[0].block()
    if b.kind != BLOCK_IF or p.kind != BLOCK_IF {
        return false
    }
    if p.likely == BRANCH_LIKELY and p.succs[0].block() != b {
        return false
    }
    if p.likely == BRANCH_UNLIKELY and p.succs[1].block() != b {
        return false
    }
    for (i, op) in ([Op; 2]) { OP_OR_B, OP_AND_B } {
        if p.succs[i].block() != b.succs[i].block() {
            continue
        }
        let bc = b.controls[0]
        let pc = p.controls[0]
        if not can_opt_controls(bc, pc, op) {
            return false
        }
        if not can_speculatively_execute(b) {
            return false
        }
        let mutable v = b.new_value0(bc.pos, op, bc.type)
        v.add_arg(pc)
        v.add_arg(bc)
        b.set_control(v)
        p.remove_edge(i)
        p.kind = BLOCK_PLAIN
        p.likely = BRANCH_UNKNOWN
        p.reset_controls()
        return true
    }
    return false
}

//go:linkname get_const_int_arg_index cmd/compile/internal/ssa.getConstIntArgIndex
// get_const_int_arg_index returns the index of the first argument that is a
// constant integer or -1 if no such argument exists.
function get_const_int_arg_index(v: &Value) -> integer {
    for (i, a) in v.args {
        when a.op is {
            OP_CONST8 | OP_CONST16 | OP_CONST32 | OP_CONST64 => {
                return i
            }
        }
    }
    return -1
}

//go:linkname is_signed_inequality cmd/compile/internal/ssa.isSignedInequality
// is_signed_inequality reports whether op represents the inequality < or ≤
// in the signed domain.
function is_signed_inequality(v: &Value) -> boolean {
    when v.op is {
        OP_LESS64 | OP_LESS32 | OP_LESS16 | OP_LESS8 | OP_LEQ64 | OP_LEQ32 | OP_LEQ16 | OP_LEQ8 => {
            return true
        }
    }
    return false
}

//go:linkname is_unsigned_inequality cmd/compile/internal/ssa.isUnsignedInequality
// is_unsigned_inequality reports whether op represents the inequality < or ≤
// in the unsigned domain.
function is_unsigned_inequality(v: &Value) -> boolean {
    when v.op is {
        OP_LESS64_U | OP_LESS32_U | OP_LESS16_U | OP_LESS8_U | OP_LEQ64_U | OP_LEQ32_U | OP_LEQ16_U | OP_LEQ8_U => {
            return true
        }
    }
    return false
}

//go:linkname can_opt_int_in_range cmd/compile/internal/ssa.canOptIntInRange
function can_opt_int_in_range(x: &Value, y: &Value, op: Op) -> boolean {
    let inequality_checks = ([(&Value) -> boolean; 2]) { is_signed_inequality, is_unsigned_inequality }
    for f in inequality_checks {
        if not f(x) or not f(y) {
            continue
        }
        let xi = get_const_int_arg_index(x)
        if xi < 0 {
            return false
        }
        let yi = get_const_int_arg_index(y)
        if yi < 0 {
            return false
        }
        return x.args[xi ^ 1] == y.args[yi ^ 1]
    }
    return false
}

//go:linkname can_opt_nan_check cmd/compile/internal/ssa.canOptNanCheck
// can_opt_nan_check reports whether one of arguments is a NaN check and the other
// is a comparison with a constant that can be combined together.
// Examples (c must be a constant):
// v != v || v <  c => !(c <= v)
// v != v || v <= c => !(c <  v)
// v != v || c <  v => !(v <= c)
// v != v || c <= v => !(v <  c)
function can_opt_nan_check(mutable x: &Value, mutable y: &Value, op: Op) -> boolean {
    if op != OP_OR_B {
        return false
    }
    {
        let mutable i = 0
        while i <= 1 {
            if x.args.length() != 2 or x.args[0] != x.args[1] {
                (i, x, y) = (i + 1, y, x)
                continue
            }
            let v = x.args[0]
            when x.op is {
                OP_NEQ64_F => {
                    if y.op != OP_LESS64_F and y.op != OP_LEQ64_F {
                        return false
                    }
                    {
                        let mutable j = 0
                        while j <= 1 {
                            let a = y.args[j]
                            let b = y.args[j ^ 1]
                            if a.op != OP_CONST64_F {
                                j += 1
                                continue
                            }
                            if (b.op == OP_ABS or b.op == OP_NEG64_F) and b.args[0] == v {
                                return true
                            }
                            return b == v
                            j += 1
                        }
                    }
                }
                OP_NEQ32_F => {
                    if y.op != OP_LESS32_F and y.op != OP_LEQ32_F {
                        return false
                    }
                    {
                        let mutable j = 0
                        while j <= 1 {
                            let a = y.args[j]
                            let b = y.args[j ^ 1]
                            if a.op != OP_CONST32_F {
                                j += 1
                                continue
                            }
                            if b.op == OP_NEG32_F and b.args[0] == v {
                                return true
                            }
                            return b == v
                            j += 1
                        }
                    }
                }
            }
            (i, x, y) = (i + 1, y, x)
        }
    }
    return false
}

//go:linkname can_opt_single_bit_difference cmd/compile/internal/ssa.canOptSingleBitDifference
// can_opt_single_bit_difference returns true if x op y matches either:
// v == c || v == d
// v != c && v != d
// Where c and d are constant values that differ by a single bit.
function can_opt_single_bit_difference(x: &Value, y: &Value, op: Op) -> boolean {
    if x.op != y.op {
        return false
    }
    when x.op is {
        OP_EQ64 | OP_EQ32 | OP_EQ16 | OP_EQ8 => {
            if op != OP_OR_B {
                return false
            }
        }
        OP_NEQ64 | OP_NEQ32 | OP_NEQ16 | OP_NEQ8 => {
            if op != OP_AND_B {
                return false
            }
        }
        _ => {
            return false
        }
    }
    let xi = get_const_int_arg_index(x)
    if xi < 0 {
        return false
    }
    let yi = get_const_int_arg_index(y)
    if yi < 0 {
        return false
    }
    if x.args[xi ^ 1] != y.args[yi ^ 1] {
        return false
    }
    return one_bit(x.args[xi].aux_int ^ y.args[yi].aux_int)
}
