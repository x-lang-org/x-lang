// Code generated from _gen/divisible.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritedivisible.go
module ssa

import unsafe as _

//go:linkname rewrite_valuedivisible cmd/compile/internal/ssa.rewriteValuedivisible
function rewrite_valuedivisible(v: &Value) -> boolean {
    when v.op is {
        OP_EQ16 => {
            return rewrite_valuedivisible_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_valuedivisible_op_eq32(v)
        }
        OP_EQ64 => {
            return rewrite_valuedivisible_op_eq64(v)
        }
        OP_EQ8 => {
            return rewrite_valuedivisible_op_eq8(v)
        }
        OP_NEQ16 => {
            return rewrite_valuedivisible_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_valuedivisible_op_neq32(v)
        }
        OP_NEQ64 => {
            return rewrite_valuedivisible_op_neq64(v)
        }
        OP_NEQ8 => {
            return rewrite_valuedivisible_op_neq8(v)
        }
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_eq16 cmd/compile/internal/ssa.rewriteValuedivisible_OpEq16
function rewrite_valuedivisible_op_eq16(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV16U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ16)
                        let mutable v0 = b.new_value0(v.pos, OP_AND16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST16, t)
                        v1.aux_int = int16_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST16, t)
                        v2.aux_int = int16_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ16)
                        let mutable v0 = b.new_value0(v.pos, OP_AND16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST16, t)
                        v1.aux_int = int16_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST16, t)
                        v2.aux_int = int16_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV16U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(div_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST16 and udivisible_ok16(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ16_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_MUL16, t)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST16, t)
                        v2.aux_int = int16_to_aux_int(udivisible16(c).m as int16)
                        v1.add_arg2(x, v2)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST16, t)
                        v3.aux_int = int16_to_aux_int((16 - udivisible16(c).k) as int16)
                        v0.add_arg2(v1, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST16, t)
                        v4.aux_int = int16_to_aux_int(udivisible16(c).max as int16)
                        v.add_arg2(v0, v4)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(div_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST16 and sdivisible_ok16(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ16_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_ADD16, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL16, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST16, t)
                        v3.aux_int = int16_to_aux_int(sdivisible16(c).m as int16)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST16, t)
                        v4.aux_int = int16_to_aux_int(sdivisible16(c).a as int16)
                        v1.add_arg2(v2, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST16, t)
                        v5.aux_int = int16_to_aux_int((16 - sdivisible16(c).k) as int16)
                        v0.add_arg2(v1, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST16, t)
                        v6.aux_int = int16_to_aux_int(sdivisible16(c).max as int16)
                        v.add_arg2(v0, v6)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_eq32 cmd/compile/internal/ssa.rewriteValuedivisible_OpEq32
function rewrite_valuedivisible_op_eq32(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV32U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ32)
                        let mutable v0 = b.new_value0(v.pos, OP_AND32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST32, t)
                        v1.aux_int = int32_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST32, t)
                        v2.aux_int = int32_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ32)
                        let mutable v0 = b.new_value0(v.pos, OP_AND32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST32, t)
                        v1.aux_int = int32_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST32, t)
                        v2.aux_int = int32_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV32U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(div_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST32 and udivisible_ok32(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ32_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_MUL32, t)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST32, t)
                        v2.aux_int = int32_to_aux_int(udivisible32(c).m as int32)
                        v1.add_arg2(x, v2)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST32, t)
                        v3.aux_int = int32_to_aux_int((32 - udivisible32(c).k) as int32)
                        v0.add_arg2(v1, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST32, t)
                        v4.aux_int = int32_to_aux_int(udivisible32(c).max as int32)
                        v.add_arg2(v0, v4)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(div_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST32 and sdivisible_ok32(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ32_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_ADD32, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL32, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST32, t)
                        v3.aux_int = int32_to_aux_int(sdivisible32(c).m as int32)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST32, t)
                        v4.aux_int = int32_to_aux_int(sdivisible32(c).a as int32)
                        v1.add_arg2(v2, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST32, t)
                        v5.aux_int = int32_to_aux_int((32 - sdivisible32(c).k) as int32)
                        v0.add_arg2(v1, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST32, t)
                        v6.aux_int = int32_to_aux_int(sdivisible32(c).max as int32)
                        v.add_arg2(v0, v6)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_eq64 cmd/compile/internal/ssa.rewriteValuedivisible_OpEq64
function rewrite_valuedivisible_op_eq64(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV64U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ64)
                        let mutable v0 = b.new_value0(v.pos, OP_AND64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
                        v1.aux_int = int64_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST64, t)
                        v2.aux_int = int64_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ64)
                        let mutable v0 = b.new_value0(v.pos, OP_AND64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
                        v1.aux_int = int64_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST64, t)
                        v2.aux_int = int64_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV64U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(div_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST64 and udivisible_ok64(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ64_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_MUL64, t)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST64, t)
                        v2.aux_int = int64_to_aux_int(udivisible64(c).m as int64)
                        v1.add_arg2(x, v2)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST64, t)
                        v3.aux_int = int64_to_aux_int((64 - udivisible64(c).k) as int64)
                        v0.add_arg2(v1, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST64, t)
                        v4.aux_int = int64_to_aux_int(udivisible64(c).max as int64)
                        v.add_arg2(v0, v4)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(div_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST64 and sdivisible_ok64(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ64_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_ADD64, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL64, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST64, t)
                        v3.aux_int = int64_to_aux_int(sdivisible64(c).m as int64)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST64, t)
                        v4.aux_int = int64_to_aux_int(sdivisible64(c).a as int64)
                        v1.add_arg2(v2, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST64, t)
                        v5.aux_int = int64_to_aux_int((64 - sdivisible64(c).k) as int64)
                        v0.add_arg2(v1, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST64, t)
                        v6.aux_int = int64_to_aux_int(sdivisible64(c).max as int64)
                        v.add_arg2(v0, v6)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_eq8 cmd/compile/internal/ssa.rewriteValuedivisible_OpEq8
function rewrite_valuedivisible_op_eq8(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV8U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ8)
                        let mutable v0 = b.new_value0(v.pos, OP_AND8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST8, t)
                        v1.aux_int = int8_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST8, t)
                        v2.aux_int = int8_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_EQ8)
                        let mutable v0 = b.new_value0(v.pos, OP_AND8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST8, t)
                        v1.aux_int = int8_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST8, t)
                        v2.aux_int = int8_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV8U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(div_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST8 and udivisible_ok8(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ8_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_MUL8, t)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST8, t)
                        v2.aux_int = int8_to_aux_int(udivisible8(c).m as int8)
                        v1.add_arg2(x, v2)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST8, t)
                        v3.aux_int = int8_to_aux_int((8 - udivisible8(c).k) as int8)
                        v0.add_arg2(v1, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST8, t)
                        v4.aux_int = int8_to_aux_int(udivisible8(c).max as int8)
                        v.add_arg2(v0, v4)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(div_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST8 and sdivisible_ok8(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LEQ8_U)
                        let mutable v0 = b.new_value0(v.pos, OP_ROTATE_LEFT8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_ADD8, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL8, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST8, t)
                        v3.aux_int = int8_to_aux_int(sdivisible8(c).m as int8)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST8, t)
                        v4.aux_int = int8_to_aux_int(sdivisible8(c).a as int8)
                        v1.add_arg2(v2, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST8, t)
                        v5.aux_int = int8_to_aux_int((8 - sdivisible8(c).k) as int8)
                        v0.add_arg2(v1, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST8, t)
                        v6.aux_int = int8_to_aux_int(sdivisible8(c).max as int8)
                        v.add_arg2(v0, v6)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_neq16 cmd/compile/internal/ssa.rewriteValuedivisible_OpNeq16
function rewrite_valuedivisible_op_neq16(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV16U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ16)
                        let mutable v0 = b.new_value0(v.pos, OP_AND16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST16, t)
                        v1.aux_int = int16_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST16, t)
                        v2.aux_int = int16_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ16)
                        let mutable v0 = b.new_value0(v.pos, OP_AND16, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST16, t)
                        v1.aux_int = int16_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST16, t)
                        v2.aux_int = int16_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV16U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(div_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST16 and udivisible_ok16(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS16_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST16, t)
                        v0.aux_int = int16_to_aux_int(udivisible16(c).max as int16)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT16, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL16, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST16, t)
                        v3.aux_int = int16_to_aux_int(udivisible16(c).m as int16)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST16, t)
                        v4.aux_int = int16_to_aux_int((16 - udivisible16(c).k) as int16)
                        v1.add_arg2(v2, v4)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL16 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST16 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int16(div_1.aux_int)
                        if v_1_1.op != OP_CONST16 or aux_int_to_int16(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST16 and sdivisible_ok16(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS16_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST16, t)
                        v0.aux_int = int16_to_aux_int(sdivisible16(c).max as int16)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT16, t)
                        let mutable v2 = b.new_value0(v.pos, OP_ADD16, t)
                        let mutable v3 = b.new_value0(v.pos, OP_MUL16, t)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST16, t)
                        v4.aux_int = int16_to_aux_int(sdivisible16(c).m as int16)
                        v3.add_arg2(x, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST16, t)
                        v5.aux_int = int16_to_aux_int(sdivisible16(c).a as int16)
                        v2.add_arg2(v3, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST16, t)
                        v6.aux_int = int16_to_aux_int((16 - sdivisible16(c).k) as int16)
                        v1.add_arg2(v2, v6)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_neq32 cmd/compile/internal/ssa.rewriteValuedivisible_OpNeq32
function rewrite_valuedivisible_op_neq32(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV32U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ32)
                        let mutable v0 = b.new_value0(v.pos, OP_AND32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST32, t)
                        v1.aux_int = int32_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST32, t)
                        v2.aux_int = int32_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ32)
                        let mutable v0 = b.new_value0(v.pos, OP_AND32, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST32, t)
                        v1.aux_int = int32_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST32, t)
                        v2.aux_int = int32_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV32U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(div_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST32 and udivisible_ok32(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS32_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST32, t)
                        v0.aux_int = int32_to_aux_int(udivisible32(c).max as int32)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT32, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL32, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST32, t)
                        v3.aux_int = int32_to_aux_int(udivisible32(c).m as int32)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST32, t)
                        v4.aux_int = int32_to_aux_int((32 - udivisible32(c).k) as int32)
                        v1.add_arg2(v2, v4)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST32 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int32(div_1.aux_int)
                        if v_1_1.op != OP_CONST32 or aux_int_to_int32(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST32 and sdivisible_ok32(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS32_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST32, t)
                        v0.aux_int = int32_to_aux_int(sdivisible32(c).max as int32)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT32, t)
                        let mutable v2 = b.new_value0(v.pos, OP_ADD32, t)
                        let mutable v3 = b.new_value0(v.pos, OP_MUL32, t)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST32, t)
                        v4.aux_int = int32_to_aux_int(sdivisible32(c).m as int32)
                        v3.add_arg2(x, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST32, t)
                        v5.aux_int = int32_to_aux_int(sdivisible32(c).a as int32)
                        v2.add_arg2(v3, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST32, t)
                        v6.aux_int = int32_to_aux_int((32 - sdivisible32(c).k) as int32)
                        v1.add_arg2(v2, v6)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_neq64 cmd/compile/internal/ssa.rewriteValuedivisible_OpNeq64
function rewrite_valuedivisible_op_neq64(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV64U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ64)
                        let mutable v0 = b.new_value0(v.pos, OP_AND64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
                        v1.aux_int = int64_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST64, t)
                        v2.aux_int = int64_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ64)
                        let mutable v0 = b.new_value0(v.pos, OP_AND64, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST64, t)
                        v1.aux_int = int64_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST64, t)
                        v2.aux_int = int64_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV64U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(div_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST64 and udivisible_ok64(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS64_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST64, t)
                        v0.aux_int = int64_to_aux_int(udivisible64(c).max as int64)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT64, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL64, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST64, t)
                        v3.aux_int = int64_to_aux_int(udivisible64(c).m as int64)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST64, t)
                        v4.aux_int = int64_to_aux_int((64 - udivisible64(c).k) as int64)
                        v1.add_arg2(v2, v4)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL64 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST64 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int64(div_1.aux_int)
                        if v_1_1.op != OP_CONST64 or aux_int_to_int64(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST64 and sdivisible_ok64(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS64_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST64, t)
                        v0.aux_int = int64_to_aux_int(sdivisible64(c).max as int64)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT64, t)
                        let mutable v2 = b.new_value0(v.pos, OP_ADD64, t)
                        let mutable v3 = b.new_value0(v.pos, OP_MUL64, t)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST64, t)
                        v4.aux_int = int64_to_aux_int(sdivisible64(c).m as int64)
                        v3.add_arg2(x, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST64, t)
                        v5.aux_int = int64_to_aux_int(sdivisible64(c).a as int64)
                        v2.add_arg2(v3, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST64, t)
                        v6.aux_int = int64_to_aux_int((64 - sdivisible64(c).k) as int64)
                        v1.add_arg2(v2, v6)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedivisible_op_neq8 cmd/compile/internal/ssa.rewriteValuedivisible_OpNeq8
function rewrite_valuedivisible_op_neq8(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV8U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ8)
                        let mutable v0 = b.new_value0(v.pos, OP_AND8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST8, t)
                        v1.aux_int = int8_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST8, t)
                        v2.aux_int = int8_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_1_0.op != OP_DIV8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        if x != v_1_0.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let v_1_0_1 = v_1_0.args[1]
                        if v_1_0_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(v_1_0_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (x.op != OP_CONST64 and is_power_of_two(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_NEQ8)
                        let mutable v0 = b.new_value0(v.pos, OP_AND8, t)
                        let mutable v1 = b.new_value0(v.pos, OP_CONST8, t)
                        v1.aux_int = int8_to_aux_int(c - 1)
                        v0.add_arg2(x, v1)
                        let mutable v2 = b.new_value0(v.pos, OP_CONST8, t)
                        v2.aux_int = int8_to_aux_int(0)
                        v.add_arg2(v0, v2)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV8U {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(div_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST8 and udivisible_ok8(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS8_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST8, t)
                        v0.aux_int = int8_to_aux_int(udivisible8(c).max as int8)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT8, t)
                        let mutable v2 = b.new_value0(v.pos, OP_MUL8, t)
                        let mutable v3 = b.new_value0(v.pos, OP_CONST8, t)
                        v3.aux_int = int8_to_aux_int(udivisible8(c).m as int8)
                        v2.add_arg2(x, v3)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST8, t)
                        v4.aux_int = int8_to_aux_int((8 - udivisible8(c).k) as int8)
                        v1.add_arg2(v2, v4)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_MUL8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let div = v_1_0
                        if div.op != OP_DIV8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        _ = div.args[1]
                        if x != div.args[0] {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let div_1 = div.args[1]
                        if div_1.op != OP_CONST8 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let c = aux_int_to_int8(div_1.aux_int)
                        if v_1_1.op != OP_CONST8 or aux_int_to_int8(v_1_1.aux_int) != c or not (div.uses == 1 and x.op != OP_CONST8 and sdivisible_ok8(c)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP_LESS8_U)
                        let mutable v0 = b.new_value0(v.pos, OP_CONST8, t)
                        v0.aux_int = int8_to_aux_int(sdivisible8(c).max as int8)
                        let mutable v1 = b.new_value0(v.pos, OP_ROTATE_LEFT8, t)
                        let mutable v2 = b.new_value0(v.pos, OP_ADD8, t)
                        let mutable v3 = b.new_value0(v.pos, OP_MUL8, t)
                        let mutable v4 = b.new_value0(v.pos, OP_CONST8, t)
                        v4.aux_int = int8_to_aux_int(sdivisible8(c).m as int8)
                        v3.add_arg2(x, v4)
                        let mutable v5 = b.new_value0(v.pos, OP_CONST8, t)
                        v5.aux_int = int8_to_aux_int(sdivisible8(c).a as int8)
                        v2.add_arg2(v3, v5)
                        let mutable v6 = b.new_value0(v.pos, OP_CONST8, t)
                        v6.aux_int = int8_to_aux_int((8 - sdivisible8(c).k) as int8)
                        v1.add_arg2(v2, v6)
                        v.add_arg2(v0, v1)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_blockdivisible cmd/compile/internal/ssa.rewriteBlockdivisible
function rewrite_blockdivisible(b: &Block) -> boolean {
    return false
}
