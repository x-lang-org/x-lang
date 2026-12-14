// Code generated from _gen/divmod.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritedivmod.go
module ssa

import unsafe as _

//go:linkname rewrite_valuedivmod cmd/compile/internal/ssa.rewriteValuedivmod
function rewrite_valuedivmod(v: &Value) -> boolean {
    when v.op is {
        OP_DIV16 => {
            return rewrite_valuedivmod_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_valuedivmod_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_valuedivmod_op_div32(v)
        }
        OP_DIV32U => {
            return rewrite_valuedivmod_op_div32u(v)
        }
        OP_DIV64 => {
            return rewrite_valuedivmod_op_div64(v)
        }
        OP_DIV64U => {
            return rewrite_valuedivmod_op_div64u(v)
        }
        OP_DIV8 => {
            return rewrite_valuedivmod_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_valuedivmod_op_div8u(v)
        }
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div16 cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv16
function rewrite_valuedivmod_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let n = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_RSH16X64)
        let mutable v0 = b.new_value0(v.pos, OP_ADD16, t)
        let mutable v1 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16X64, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(15)
        v2.add_arg2(n, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int((16 - log16(c)) as int64)
        v1.add_arg2(v2, v4)
        v0.add_arg2(n, v1)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(log16(c) as int64)
        v.add_arg2(v0, v5)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not smagic_ok16(c) {
            break
        }
        v.reset(OP_SUB16)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(smagic16(c).m as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(16 + smagic16(c).s)
        v0.add_arg2(v1, v4)
        let mutable v5 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(31)
        v5.add_arg2(v2, v6)
        v.add_arg2(v0, v5)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div16u cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv16u
function rewrite_valuedivmod_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (t.is_signed() and smagic_ok16(c)) {
            break
        }
        v.reset(OP_RSH32_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v2.aux_int = int32_to_aux_int(smagic16(c).m as int32)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(16 + smagic16(c).s)
        v.add_arg2(v0, v3)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (umagic_ok16(c) and config.reg_size == 8) {
            break
        }
        v.reset(OP_TRUNC64TO16)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(((1 << 16) + umagic16(c).m) as int64)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(16 + umagic16(c).s)
        v0.add_arg2(v1, v4)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (umagic_ok16(c) and umagic16(c).m & 1 == 0) {
            break
        }
        v.reset(OP_TRUNC32TO16)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(((1 << 15) + umagic16(c).m / 2) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(16 + umagic16(c).s - 1)
        v0.add_arg2(v1, v4)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (umagic_ok16(c) and config.reg_size == 4 and c & 1 == 0) {
            break
        }
        v.reset(OP_TRUNC32TO16)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(1)
        v2.add_arg2(v3, v4)
        let mutable v5 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v5.aux_int = int32_to_aux_int(((1 << 15) + (umagic16(c).m + 1) / 2) as int32)
        v1.add_arg2(v2, v5)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(16 + umagic16(c).s - 2)
        v0.add_arg2(v1, v6)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (umagic_ok16(c) and config.reg_size == 4) {
            break
        }
        v.reset(OP_TRUNC32TO16)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_AVG32U, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_LSH32X64, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(16)
        v2.add_arg2(v3, v4)
        let mutable v5 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int(umagic16(c).m as int32)
        v5.add_arg2(v3, v6)
        v1.add_arg2(v2, v5)
        let mutable v7 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v7.aux_int = int64_to_aux_int(16 + umagic16(c).s - 1)
        v0.add_arg2(v1, v7)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div32 cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv32
function rewrite_valuedivmod_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let n = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_RSH32X64)
        let mutable v0 = b.new_value0(v.pos, OP_ADD32, t)
        let mutable v1 = b.new_value0(v.pos, OP_RSH32_UX64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(31)
        v2.add_arg2(n, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int((32 - log32(c)) as int64)
        v1.add_arg2(v2, v4)
        v0.add_arg2(n, v1)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(log32(c) as int64)
        v.add_arg2(v0, v5)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (smagic_ok32(c) and config.reg_size == 8) {
            break
        }
        v.reset(OP_SUB32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(smagic32(c).m as int64)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(32 + smagic32(c).s)
        v0.add_arg2(v1, v4)
        let mutable v5 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(63)
        v5.add_arg2(v2, v6)
        v.add_arg2(v0, v5)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (smagic_ok32(c) and config.reg_size == 4 and smagic32(c).m & 1 == 0) {
            break
        }
        v.reset(OP_SUB32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_HMUL32, t)
        let mutable v2 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v2.aux_int = int32_to_aux_int((smagic32(c).m / 2) as int32)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(smagic32(c).s - 1)
        v0.add_arg2(v1, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(31)
        v4.add_arg2(x, v5)
        v.add_arg2(v0, v4)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (smagic_ok32(c) and config.reg_size == 4 and smagic32(c).m & 1 != 0) {
            break
        }
        v.reset(OP_SUB32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_ADD32, t)
        let mutable v2 = b.new_value0(v.pos, OP_HMUL32, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(smagic32(c).m as int32)
        v2.add_arg2(x, v3)
        v1.add_arg2(x, v2)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(smagic32(c).s)
        v0.add_arg2(v1, v4)
        let mutable v5 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(31)
        v5.add_arg2(x, v6)
        v.add_arg2(v0, v5)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div32u cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv32u
function rewrite_valuedivmod_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (t.is_signed() and smagic_ok32(c) and config.reg_size == 8) {
            break
        }
        v.reset(OP_RSH64_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(smagic32(c).m as int64)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32 + smagic32(c).s)
        v.add_arg2(v0, v3)
        return true
    }
    loop {
        let mutable t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (t.is_signed() and smagic_ok32(c) and config.reg_size == 4) {
            break
        }
        v.reset(OP_RSH32_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL32U, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v1.aux_int = int32_to_aux_int(smagic32(c).m as int32)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(smagic32(c).s)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and umagic32(c).m & 1 == 0 and config.reg_size == 8) {
            break
        }
        v.reset(OP_TRUNC64TO32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(((1 << 31) + umagic32(c).m / 2) as int64)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(32 + umagic32(c).s - 1)
        v0.add_arg2(v1, v4)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and umagic32(c).m & 1 == 0 and config.reg_size == 4) {
            break
        }
        v.reset(OP_RSH32_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL32U, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v1.aux_int = int32_to_aux_int(((1 << 31) + umagic32(c).m / 2) as int32)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(umagic32(c).s - 1)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and config.reg_size == 8 and c & 1 == 0) {
            break
        }
        v.reset(OP_TRUNC64TO32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(1)
        v2.add_arg2(v3, v4)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(((1 << 31) + (umagic32(c).m + 1) / 2) as int64)
        v1.add_arg2(v2, v5)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(32 + umagic32(c).s - 2)
        v0.add_arg2(v1, v6)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and config.reg_size == 4 and c & 1 == 0) {
            break
        }
        v.reset(OP_RSH32_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL32U, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(1)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(((1 << 31) + (umagic32(c).m + 1) / 2) as int32)
        v0.add_arg2(v1, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(umagic32(c).s - 2)
        v.add_arg2(v0, v4)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and config.reg_size == 8) {
            break
        }
        v.reset(OP_TRUNC64TO32)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_AVG64U, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_LSH64X64, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v4)
        let mutable v5 = b.new_value0(v.pos, OP_MUL64, typ.u_int64)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(umagic32(c).m as int64)
        v5.add_arg2(v3, v6)
        v1.add_arg2(v2, v5)
        let mutable v7 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v7.aux_int = int64_to_aux_int(32 + umagic32(c).s - 1)
        v0.add_arg2(v1, v7)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (umagic_ok32(c) and config.reg_size == 4) {
            break
        }
        v.reset(OP_RSH32_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_AVG32U, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_HMUL32U, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v2.aux_int = int32_to_aux_int(umagic32(c).m as int32)
        v1.add_arg2(x, v2)
        v0.add_arg2(x, v1)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(umagic32(c).s - 1)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div64 cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv64
function rewrite_valuedivmod_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let n = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_RSH64X64)
        let mutable v0 = b.new_value0(v.pos, OP_ADD64, t)
        let mutable v1 = b.new_value0(v.pos, OP_RSH64_UX64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(63)
        v2.add_arg2(n, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int((64 - log64(c)) as int64)
        v1.add_arg2(v2, v4)
        v0.add_arg2(n, v1)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(log64(c) as int64)
        v.add_arg2(v0, v5)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (smagic_ok64(c) and smagic64(c).m & 1 == 0) {
            break
        }
        v.reset(OP_SUB64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_HMUL64, t)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int((smagic64(c).m / 2) as int64)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(smagic64(c).s - 1)
        v0.add_arg2(v1, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v4.add_arg2(x, v5)
        v.add_arg2(v0, v4)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (smagic_ok64(c) and smagic64(c).m & 1 != 0) {
            break
        }
        v.reset(OP_SUB64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_ADD64, t)
        let mutable v2 = b.new_value0(v.pos, OP_HMUL64, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(smagic64(c).m as int64)
        v2.add_arg2(x, v3)
        v1.add_arg2(x, v2)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(smagic64(c).s)
        v0.add_arg2(v1, v4)
        let mutable v5 = b.new_value0(v.pos, OP_RSH64X64, t)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(63)
        v5.add_arg2(x, v6)
        v.add_arg2(v0, v5)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div64u cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv64u
function rewrite_valuedivmod_op_div64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (t.is_signed() and smagic_ok64(c)) {
            break
        }
        v.reset(OP_RSH64_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL64U, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v1.aux_int = int64_to_aux_int(smagic64(c).m as int64)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(smagic64(c).s)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (umagic_ok64(c) and umagic64(c).m & 1 == 0) {
            break
        }
        v.reset(OP_RSH64_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL64U, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v1.aux_int = int64_to_aux_int(((1 << 63) + umagic64(c).m / 2) as int64)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(umagic64(c).s - 1)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (umagic_ok64(c) and c & 1 == 0) {
            break
        }
        v.reset(OP_RSH64_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_HMUL64U, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_RSH64_UX64, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(1)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(((1 << 63) + (umagic64(c).m + 1) / 2) as int64)
        v0.add_arg2(v1, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(umagic64(c).s - 2)
        v.add_arg2(v0, v4)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not umagic_ok64(c) {
            break
        }
        v.reset(OP_RSH64_UX64)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_AVG64U, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_HMUL64U, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v2.aux_int = int64_to_aux_int(umagic64(c).m as int64)
        v1.add_arg2(x, v2)
        v0.add_arg2(x, v1)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(umagic64(c).s - 1)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div8 cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv8
function rewrite_valuedivmod_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let n = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_RSH8X64)
        let mutable v0 = b.new_value0(v.pos, OP_ADD8, t)
        let mutable v1 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8X64, t)
        let mutable v3 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v3.aux_int = int64_to_aux_int(7)
        v2.add_arg2(n, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int((8 - log8(c)) as int64)
        v1.add_arg2(v2, v4)
        v0.add_arg2(n, v1)
        let mutable v5 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v5.aux_int = int64_to_aux_int(log8(c) as int64)
        v.add_arg2(v0, v5)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not smagic_ok8(c) {
            break
        }
        v.reset(OP_SUB8)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(smagic8(c).m as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(8 + smagic8(c).s)
        v0.add_arg2(v1, v4)
        let mutable v5 = b.new_value0(v.pos, OP_RSH32X64, t)
        let mutable v6 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v6.aux_int = int64_to_aux_int(31)
        v5.add_arg2(v2, v6)
        v.add_arg2(v0, v5)
        return true
    }
    return false
}

//go:linkname rewrite_valuedivmod_op_div8u cmd/compile/internal/ssa.rewriteValuedivmod_OpDiv8u
function rewrite_valuedivmod_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not umagic_ok8(c) {
            break
        }
        v.reset(OP_TRUNC32TO8)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX64, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int(((1 << 8) + umagic8(c).m) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_CONST64, typ.u_int64)
        v4.aux_int = int64_to_aux_int(8 + umagic8(c).s)
        v0.add_arg2(v1, v4)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_blockdivmod cmd/compile/internal/ssa.rewriteBlockdivmod
function rewrite_blockdivmod(b: &Block) -> boolean {
    return false
}
