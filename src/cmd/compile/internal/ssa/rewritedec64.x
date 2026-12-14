// Code generated from _gen/dec64.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritedec64.go
module ssa

import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_valuedec64 cmd/compile/internal/ssa.rewriteValuedec64
function rewrite_valuedec64(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ADD64 => {
            return rewrite_valuedec64_op_add64(v)
        }
        OP_AND64 => {
            return rewrite_valuedec64_op_and64(v)
        }
        OP_ARG => {
            return rewrite_valuedec64_op_arg(v)
        }
        OP_AVG64U => {
            return rewrite_valuedec64_op_avg64u(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_valuedec64_op_bit_len64(v)
        }
        OP_BSWAP64 => {
            return rewrite_valuedec64_op_bswap64(v)
        }
        OP_COM64 => {
            return rewrite_valuedec64_op_com64(v)
        }
        OP_CONST64 => {
            return rewrite_valuedec64_op_const64(v)
        }
        OP_CTZ64 => {
            return rewrite_valuedec64_op_ctz64(v)
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_EQ64 => {
            return rewrite_valuedec64_op_eq64(v)
        }
        OP_HMUL64 => {
            return rewrite_valuedec64_op_hmul64(v)
        }
        OP_HMUL64U => {
            return rewrite_valuedec64_op_hmul64u(v)
        }
        OP_INT64_HI => {
            return rewrite_valuedec64_op_int64_hi(v)
        }
        OP_INT64_LO => {
            return rewrite_valuedec64_op_int64_lo(v)
        }
        OP_LAST => {
            return rewrite_valuedec64_op_last(v)
        }
        OP_LEQ64 => {
            return rewrite_valuedec64_op_leq64(v)
        }
        OP_LEQ64_U => {
            return rewrite_valuedec64_op_leq64_u(v)
        }
        OP_LESS64 => {
            return rewrite_valuedec64_op_less64(v)
        }
        OP_LESS64_U => {
            return rewrite_valuedec64_op_less64_u(v)
        }
        OP_LOAD => {
            return rewrite_valuedec64_op_load(v)
        }
        OP_LSH16X64 => {
            return rewrite_valuedec64_op_lsh16x64(v)
        }
        OP_LSH32X64 => {
            return rewrite_valuedec64_op_lsh32x64(v)
        }
        OP_LSH64X16 => {
            return rewrite_valuedec64_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_valuedec64_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_valuedec64_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_valuedec64_op_lsh64x8(v)
        }
        OP_LSH8X64 => {
            return rewrite_valuedec64_op_lsh8x64(v)
        }
        OP_MUL64 => {
            return rewrite_valuedec64_op_mul64(v)
        }
        OP_MUL64UHILO => {
            return rewrite_valuedec64_op_mul64uhilo(v)
        }
        OP_NEG64 => {
            return rewrite_valuedec64_op_neg64(v)
        }
        OP_NEQ64 => {
            return rewrite_valuedec64_op_neq64(v)
        }
        OP_OR32 => {
            return rewrite_valuedec64_op_or32(v)
        }
        OP_OR64 => {
            return rewrite_valuedec64_op_or64(v)
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_valuedec64_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            return rewrite_valuedec64_op_rotate_left32(v)
        }
        OP_ROTATE_LEFT64 => {
            return rewrite_valuedec64_op_rotate_left64(v)
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_valuedec64_op_rotate_left8(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_valuedec64_op_rsh16_ux64(v)
        }
        OP_RSH16X64 => {
            return rewrite_valuedec64_op_rsh16x64(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_valuedec64_op_rsh32_ux64(v)
        }
        OP_RSH32X64 => {
            return rewrite_valuedec64_op_rsh32x64(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_valuedec64_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_valuedec64_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_valuedec64_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_valuedec64_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_valuedec64_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_valuedec64_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_valuedec64_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_valuedec64_op_rsh64x8(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_valuedec64_op_rsh8_ux64(v)
        }
        OP_RSH8X64 => {
            return rewrite_valuedec64_op_rsh8x64(v)
        }
        OP_SELECT0 => {
            return rewrite_valuedec64_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_valuedec64_op_select1(v)
        }
        OP_SIGN_EXT16TO64 => {
            return rewrite_valuedec64_op_sign_ext16to64(v)
        }
        OP_SIGN_EXT32TO64 => {
            return rewrite_valuedec64_op_sign_ext32to64(v)
        }
        OP_SIGN_EXT8TO64 => {
            return rewrite_valuedec64_op_sign_ext8to64(v)
        }
        OP_STORE => {
            return rewrite_valuedec64_op_store(v)
        }
        OP_SUB64 => {
            return rewrite_valuedec64_op_sub64(v)
        }
        OP_TRUNC64TO16 => {
            return rewrite_valuedec64_op_trunc64to16(v)
        }
        OP_TRUNC64TO32 => {
            return rewrite_valuedec64_op_trunc64to32(v)
        }
        OP_TRUNC64TO8 => {
            return rewrite_valuedec64_op_trunc64to8(v)
        }
        OP_XOR64 => {
            return rewrite_valuedec64_op_xor64(v)
        }
        OP_ZERO_EXT16TO64 => {
            return rewrite_valuedec64_op_zero_ext16to64(v)
        }
        OP_ZERO_EXT32TO64 => {
            return rewrite_valuedec64_op_zero_ext32to64(v)
        }
        OP_ZERO_EXT8TO64 => {
            return rewrite_valuedec64_op_zero_ext8to64(v)
        }
    }
    return false
}

//go:linkname rewrite_valuedec64_op_add64 cmd/compile/internal/ssa.rewriteValuedec64_OpAdd64
function rewrite_valuedec64_op_add64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        x1.add_arg(x)
        let mutable y0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        y1.add_arg(y)
        let mutable add = b.new_value0(v.pos, OP_ADD32CARRY, types::new_tuple(typ.u_int32, types::type_flags))
        add.add_arg2(x0, y0)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable v6 = b.new_value0(v.pos, OP_ADD32WITHCARRY, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v7.add_arg(add)
        v6.add_arg3(x1, y1, v7)
        let mutable v8 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v8.add_arg(add)
        v5.add_arg2(v6, v8)
        v.add_arg6(x0, x1, y0, y1, add, v5)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_and64 cmd/compile/internal/ssa.rewriteValuedec64_OpAnd64
function rewrite_valuedec64_op_and64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(y)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_arg cmd/compile/internal/ssa.rewriteValuedec64_OpArg
function rewrite_valuedec64_op_arg(mutable v: &Value) -> boolean {
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let n = aux_to_sym(v.aux)
        if not (is64_bit_int(v.type) and not config.big_endian and v.type.is_signed() and not (b.func.pass.name == "decompose builtin")) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_ARG, typ.int32)
        v0.aux_int = int32_to_aux_int(off + 4)
        v0.aux = sym_to_aux(n)
        let mutable v1 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(n)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let n = aux_to_sym(v.aux)
        if not (is64_bit_int(v.type) and not config.big_endian and not v.type.is_signed() and not (b.func.pass.name == "decompose builtin")) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v0.aux_int = int32_to_aux_int(off + 4)
        v0.aux = sym_to_aux(n)
        let mutable v1 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(n)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let n = aux_to_sym(v.aux)
        if not (is64_bit_int(v.type) and config.big_endian and v.type.is_signed() and not (b.func.pass.name == "decompose builtin")) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_ARG, typ.int32)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(n)
        let mutable v1 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v1.aux_int = int32_to_aux_int(off + 4)
        v1.aux = sym_to_aux(n)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let n = aux_to_sym(v.aux)
        if not (is64_bit_int(v.type) and config.big_endian and not v.type.is_signed() and not (b.func.pass.name == "decompose builtin")) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(n)
        let mutable v1 = b.new_value0(v.pos, OP_ARG, typ.u_int32)
        v1.aux_int = int32_to_aux_int(off + 4)
        v1.aux = sym_to_aux(n)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_avg64u cmd/compile/internal/ssa.rewriteValuedec64_OpAvg64u
function rewrite_valuedec64_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_ADD64)
        let mutable v0 = b.new_value0(v.pos, OP_RSH64_UX32, t)
        let mutable v1 = b.new_value0(v.pos, OP_SUB64, t)
        v1.add_arg2(x, y)
        let mutable v2 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v2.aux_int = int32_to_aux_int(1)
        v0.add_arg2(v1, v2)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_bit_len64 cmd/compile/internal/ssa.rewriteValuedec64_OpBitLen64
function rewrite_valuedec64_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ADD32)
        v.type = typ.int
        let mutable v0 = b.new_value0(v.pos, OP_BIT_LEN32, typ.int)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_BIT_LEN32, typ.int)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v5.add_arg(v1)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_bswap64 cmd/compile/internal/ssa.rewriteValuedec64_OpBswap64
function rewrite_valuedec64_op_bswap64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_BSWAP32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_BSWAP32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v3.add_arg(x)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_com64 cmd/compile/internal/ssa.rewriteValuedec64_OpCom64
function rewrite_valuedec64_op_com64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_COM32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_COM32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(x)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_const64 cmd/compile/internal/ssa.rewriteValuedec64_OpConst64
function rewrite_valuedec64_op_const64(mutable v: &Value) -> boolean {
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if not t.is_signed() {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_CONST32, typ.int32)
        v0.aux_int = int32_to_aux_int((c >> 32) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if not (not t.is_signed()) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v0.aux_int = int32_to_aux_int((c >> 32) as int32)
        let mutable v1 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v1.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_ctz64 cmd/compile/internal/ssa.rewriteValuedec64_OpCtz64
function rewrite_valuedec64_op_ctz64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ADD32)
        v.type = typ.u_int32
        let mutable v0 = b.new_value0(v.pos, OP_CTZ32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        let mutable v2 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_COM32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v4.add_arg(v1)
        v3.add_arg(v4)
        let mutable v5 = b.new_value0(v.pos, OP_CTZ32, typ.u_int32)
        let mutable v6 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v6.add_arg(x)
        v5.add_arg(v6)
        v2.add_arg2(v3, v5)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_eq64 cmd/compile/internal/ssa.rewriteValuedec64_OpEq64
function rewrite_valuedec64_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_AND_B)
        let mutable v0 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(y)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_hmul64 cmd/compile/internal/ssa.rewriteValuedec64_OpHmul64
function rewrite_valuedec64_op_hmul64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        let mutable p = b.new_value0(v.pos, OP_HMUL64U, typ.u_int64)
        p.add_arg2(x, y)
        let mutable x_sign = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable xs = b.new_value0(v.pos, OP_RSH32X32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v4.aux_int = int32_to_aux_int(31)
        xs.add_arg2(v3, v4)
        x_sign.add_arg2(xs, xs)
        let mutable y_sign = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable ys = b.new_value0(v.pos, OP_RSH32X32, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v7.add_arg(y)
        ys.add_arg2(v7, v4)
        y_sign.add_arg2(ys, ys)
        let mutable v8 = b.new_value0(v.pos, OP_SUB64, typ.int64)
        let mutable v9 = b.new_value0(v.pos, OP_SUB64, typ.int64)
        let mutable v10 = b.new_value0(v.pos, OP_AND64, typ.int64)
        v10.add_arg2(x_sign, y)
        v9.add_arg2(p, v10)
        let mutable v11 = b.new_value0(v.pos, OP_AND64, typ.int64)
        v11.add_arg2(y_sign, x)
        v8.add_arg2(v9, v11)
        v.add_arg4(p, x_sign, y_sign, v8)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_hmul64u cmd/compile/internal/ssa.rewriteValuedec64_OpHmul64u
function rewrite_valuedec64_op_hmul64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_MUL64UHILO, types::new_tuple(typ.u_int64, typ.u_int64))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_int64_hi cmd/compile/internal/ssa.rewriteValuedec64_OpInt64Hi
function rewrite_valuedec64_op_int64_hi(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_INT64_MAKE {
            break
        }
        let hi = v_0.args[0]
        v.copy_of(hi)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_int64_lo cmd/compile/internal/ssa.rewriteValuedec64_OpInt64Lo
function rewrite_valuedec64_op_int64_lo(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_INT64_MAKE {
            break
        }
        let lo = v_0.args[1]
        v.copy_of(lo)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_last cmd/compile/internal/ssa.rewriteValuedec64_OpLast
function rewrite_valuedec64_op_last(mutable v: &Value) -> boolean {
    loop {
        v.copy_of(v.args[v.args.length() - 1])
        return true
    }
}

//go:linkname rewrite_valuedec64_op_leq64 cmd/compile/internal/ssa.rewriteValuedec64_OpLeq64
function rewrite_valuedec64_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_OR_B)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_AND_B, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        v4.add_arg2(v1, v2)
        let mutable v5 = b.new_value0(v.pos, OP_LEQ32_U, typ.bool)
        let mutable v6 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v6.add_arg(x)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v7.add_arg(y)
        v5.add_arg2(v6, v7)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_leq64_u cmd/compile/internal/ssa.rewriteValuedec64_OpLeq64U
function rewrite_valuedec64_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_OR_B)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32_U, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_AND_B, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        v4.add_arg2(v1, v2)
        let mutable v5 = b.new_value0(v.pos, OP_LEQ32_U, typ.bool)
        let mutable v6 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v6.add_arg(x)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v7.add_arg(y)
        v5.add_arg2(v6, v7)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_less64 cmd/compile/internal/ssa.rewriteValuedec64_OpLess64
function rewrite_valuedec64_op_less64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_OR_B)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_AND_B, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        v4.add_arg2(v1, v2)
        let mutable v5 = b.new_value0(v.pos, OP_LESS32_U, typ.bool)
        let mutable v6 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v6.add_arg(x)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v7.add_arg(y)
        v5.add_arg2(v6, v7)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_less64_u cmd/compile/internal/ssa.rewriteValuedec64_OpLess64U
function rewrite_valuedec64_op_less64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_OR_B)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32_U, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_AND_B, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        v4.add_arg2(v1, v2)
        let mutable v5 = b.new_value0(v.pos, OP_LESS32_U, typ.bool)
        let mutable v6 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v6.add_arg(x)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v7.add_arg(y)
        v5.add_arg2(v6, v7)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_load cmd/compile/internal/ssa.rewriteValuedec64_OpLoad
function rewrite_valuedec64_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) and not config.big_endian and t.is_signed()) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.int32)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.int32_ptr)
        v1.aux_int = int64_to_aux_int(4)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        v2.add_arg2(ptr, mem)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) and not config.big_endian and not t.is_signed()) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.u_int32_ptr)
        v1.aux_int = int64_to_aux_int(4)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        v2.add_arg2(ptr, mem)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) and config.big_endian and t.is_signed()) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.int32)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.u_int32_ptr)
        v2.aux_int = int64_to_aux_int(4)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) and config.big_endian and not t.is_signed()) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.u_int32_ptr)
        v2.aux_int = int64_to_aux_int(4)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_lsh16x64 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh16x64
function rewrite_valuedec64_op_lsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LSH16X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_LSH16X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LSH16X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh32x64 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh32x64
function rewrite_valuedec64_op_lsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LSH32X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_LSH32X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LSH32X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh64x16 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh64x16
function rewrite_valuedec64_op_lsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_LSH32X16, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v3.add_arg(x)
        v2.add_arg2(v3, s)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX16, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        let mutable v7 = b.new_value0(v.pos, OP_CONST16, typ.u_int16)
        v7.aux_int = int16_to_aux_int(32)
        v6.add_arg2(v7, s)
        v4.add_arg2(v5, v6)
        v1.add_arg2(v2, v4)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X16, typ.u_int32)
        let mutable v9 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        v9.add_arg2(s, v7)
        v8.add_arg2(v5, v9)
        v0.add_arg2(v1, v8)
        let mutable v10 = b.new_value0(v.pos, OP_LSH32X16, typ.u_int32)
        v10.add_arg2(v5, s)
        v.add_arg2(v0, v10)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh64x32 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh64x32
function rewrite_valuedec64_op_lsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v3.add_arg(x)
        v2.add_arg2(v3, s)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v7.aux_int = int32_to_aux_int(32)
        v6.add_arg2(v7, s)
        v4.add_arg2(v5, v6)
        v1.add_arg2(v2, v4)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v9 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        v9.add_arg2(s, v7)
        v8.add_arg2(v5, v9)
        v0.add_arg2(v1, v8)
        let mutable v10 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v10.add_arg2(v5, s)
        v.add_arg2(v0, v10)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh64x64 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh64x64
function rewrite_valuedec64_op_lsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST64)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LSH64X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_LSH64X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh64x8 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh64x8
function rewrite_valuedec64_op_lsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_LSH32X8, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v3.add_arg(x)
        v2.add_arg2(v3, s)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX8, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        let mutable v7 = b.new_value0(v.pos, OP_CONST8, typ.u_int8)
        v7.aux_int = int8_to_aux_int(32)
        v6.add_arg2(v7, s)
        v4.add_arg2(v5, v6)
        v1.add_arg2(v2, v4)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X8, typ.u_int32)
        let mutable v9 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        v9.add_arg2(s, v7)
        v8.add_arg2(v5, v9)
        v0.add_arg2(v1, v8)
        let mutable v10 = b.new_value0(v.pos, OP_LSH32X8, typ.u_int32)
        v10.add_arg2(v5, s)
        v.add_arg2(v0, v10)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_lsh8x64 cmd/compile/internal/ssa.rewriteValuedec64_OpLsh8x64
function rewrite_valuedec64_op_lsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LSH8X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_LSH8X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LSH8X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_mul64 cmd/compile/internal/ssa.rewriteValuedec64_OpMul64
function rewrite_valuedec64_op_mul64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        x1.add_arg(x)
        let mutable y0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        y1.add_arg(y)
        let mutable x0y0 = b.new_value0(v.pos, OP_MUL32UHILO, types::new_tuple(typ.u_int32, typ.u_int32))
        x0y0.add_arg2(x0, y0)
        let mutable x0y0_hi = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        x0y0_hi.add_arg(x0y0)
        let mutable x0y0_lo = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        x0y0_lo.add_arg(x0y0)
        let mutable v7 = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable v8 = b.new_value0(v.pos, OP_ADD32, typ.u_int32)
        let mutable v9 = b.new_value0(v.pos, OP_ADD32, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        v10.add_arg2(x0, y1)
        let mutable v11 = b.new_value0(v.pos, OP_MUL32, typ.u_int32)
        v11.add_arg2(x1, y0)
        v9.add_arg2(v10, v11)
        v8.add_arg2(x0y0_hi, v9)
        v7.add_arg2(v8, x0y0_lo)
        v.add_args(x0, x1, y0, y1, x0y0, x0y0_hi, x0y0_lo, v7)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_mul64uhilo cmd/compile/internal/ssa.rewriteValuedec64_OpMul64uhilo
function rewrite_valuedec64_op_mul64uhilo(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        x1.add_arg(x)
        let mutable y0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        y1.add_arg(y)
        let mutable x0y0 = b.new_value0(v.pos, OP_MUL32UHILO, types::new_tuple(typ.u_int32, typ.u_int32))
        x0y0.add_arg2(x0, y0)
        let mutable x0y1 = b.new_value0(v.pos, OP_MUL32UHILO, types::new_tuple(typ.u_int32, typ.u_int32))
        x0y1.add_arg2(x0, y1)
        let mutable x1y0 = b.new_value0(v.pos, OP_MUL32UHILO, types::new_tuple(typ.u_int32, typ.u_int32))
        x1y0.add_arg2(x1, y0)
        let mutable x1y1 = b.new_value0(v.pos, OP_MUL32UHILO, types::new_tuple(typ.u_int32, typ.u_int32))
        x1y1.add_arg2(x1, y1)
        let mutable x0y0_hi = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        x0y0_hi.add_arg(x0y0)
        let mutable x0y0_lo = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        x0y0_lo.add_arg(x0y0)
        let mutable x0y1_hi = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        x0y1_hi.add_arg(x0y1)
        let mutable x0y1_lo = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        x0y1_lo.add_arg(x0y1)
        let mutable x1y0_hi = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        x1y0_hi.add_arg(x1y0)
        let mutable x1y0_lo = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        x1y0_lo.add_arg(x1y0)
        let mutable x1y1_hi = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        x1y1_hi.add_arg(x1y1)
        let mutable x1y1_lo = b.new_value0(v.pos, OP_SELECT1, typ.u_int32)
        x1y1_lo.add_arg(x1y1)
        let mutable w1a = b.new_value0(v.pos, OP_ADD32CARRY, types::new_tuple(typ.u_int32, types::type_flags))
        w1a.add_arg2(x0y0_hi, x0y1_lo)
        let mutable w2a = b.new_value0(v.pos, OP_ADD32CARRYWITHCARRY, types::new_tuple(typ.u_int32, types::type_flags))
        let mutable v18 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v18.add_arg(w1a)
        w2a.add_arg3(x0y1_hi, x1y0_hi, v18)
        let mutable w3a = b.new_value0(v.pos, OP_ADD32WITHCARRY, typ.u_int32)
        let mutable v20 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v20.aux_int = int32_to_aux_int(0)
        let mutable v21 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v21.add_arg(w2a)
        w3a.add_arg3(x1y1_hi, v20, v21)
        let mutable w1b = b.new_value0(v.pos, OP_ADD32CARRY, types::new_tuple(typ.u_int32, types::type_flags))
        let mutable v23 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v23.add_arg(w1a)
        w1b.add_arg2(x1y0_lo, v23)
        let mutable w2b = b.new_value0(v.pos, OP_ADD32CARRYWITHCARRY, types::new_tuple(typ.u_int32, types::type_flags))
        let mutable v25 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v25.add_arg(w2a)
        let mutable v26 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v26.add_arg(w1b)
        w2b.add_arg3(x1y1_lo, v25, v26)
        let mutable w3b = b.new_value0(v.pos, OP_ADD32WITHCARRY, typ.u_int32)
        let mutable v28 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v28.add_arg(w2b)
        w3b.add_arg3(w3a, v20, v28)
        let mutable v29 = b.new_value0(v.pos, OP_MAKE_TUPLE, types::new_tuple(typ.u_int64, typ.u_int64))
        let mutable v30 = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable v31 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v31.add_arg(w2b)
        v30.add_arg2(w3b, v31)
        let mutable v32 = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable v33 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v33.add_arg(w1b)
        v32.add_arg2(v33, x0y0_lo)
        v29.add_arg2(v30, v32)
        v.add_args(x0, x1, y0, y1, x0y0, x0y1, x1y0, x1y1, x0y0_hi, x0y0_lo, x0y1_hi, x0y1_lo, x1y0_hi, x1y0_lo, x1y1_hi, x1y1_lo, w1a, w2a, w3a, w1b, w2b, w3b, v29)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_neg64 cmd/compile/internal/ssa.rewriteValuedec64_OpNeg64
function rewrite_valuedec64_op_neg64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_SUB64)
        let mutable v0 = b.new_value0(v.pos, OP_CONST64, t)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_neq64 cmd/compile/internal/ssa.rewriteValuedec64_OpNeq64
function rewrite_valuedec64_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_OR_B)
        let mutable v0 = b.new_value0(v.pos, OP_NEQ32, typ.bool)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_NEQ32, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(y)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_or32 cmd/compile/internal/ssa.rewriteValuedec64_OpOr32
function rewrite_valuedec64_op_or32(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int32 {
            break
        }
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ZEROMASK {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_CONST32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                let y = v_1
                if not (c == 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.copy_of(y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        if v.type != typ.u_int32 {
            break
        }
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_ZEROMASK {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_CONST32 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0_0.aux_int)
                if not (c != 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_CONST32)
                v.type = typ.u_int32
                v.aux_int = int32_to_aux_int(-1)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_valuedec64_op_or64 cmd/compile/internal/ssa.rewriteValuedec64_OpOr64
function rewrite_valuedec64_op_or64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(y)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rotate_left16 cmd/compile/internal/ssa.rewriteValuedec64_OpRotateLeft16
function rewrite_valuedec64_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        v.reset(OP_ROTATE_LEFT16)
        v.add_arg2(x, lo)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_rotate_left32 cmd/compile/internal/ssa.rewriteValuedec64_OpRotateLeft32
function rewrite_valuedec64_op_rotate_left32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        v.reset(OP_ROTATE_LEFT32)
        v.add_arg2(x, lo)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_rotate_left64 cmd/compile/internal/ssa.rewriteValuedec64_OpRotateLeft64
function rewrite_valuedec64_op_rotate_left64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        v.reset(OP_ROTATE_LEFT64)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 63 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 63 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (c & 63 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not (c & 63 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 63 == 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 63 == 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (c & 63 == 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not (c & 63 == 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (0 < c & 63 and c & 63 < 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (0 < c & 63 and c & 63 < 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (0 < c & 63 and c & 63 < 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not (0 < c & 63 and c & 63 < 32) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (32 < c & 63 and c & 63 < 64) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (32 < c & 63 and c & 63 < 64) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST16 {
            break
        }
        let c = aux_int_to_int16(v_1.aux_int)
        if not (32 < c & 63 and c & 63 < 64) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_CONST8 {
            break
        }
        let c = aux_int_to_int8(v_1.aux_int)
        if not (32 < c & 63 and c & 63 < 64) {
            break
        }
        v.reset(OP_INT64_MAKE)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v3.aux_int = int32_to_aux_int((c & 31) as int32)
        v1.add_arg2(v2, v3)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v5.add_arg(x)
        let mutable v6 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v6.aux_int = int32_to_aux_int((32 - (c & 31)) as int32)
        v4.add_arg2(v5, v6)
        v0.add_arg2(v1, v4)
        let mutable v7 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        v8.add_arg2(v5, v3)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        v9.add_arg2(v2, v6)
        v7.add_arg2(v8, v9)
        v.add_arg2(v0, v7)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_rotate_left8 cmd/compile/internal/ssa.rewriteValuedec64_OpRotateLeft8
function rewrite_valuedec64_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        v.reset(OP_ROTATE_LEFT8)
        v.add_arg2(x, lo)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh16Ux64
function rewrite_valuedec64_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH16_UX32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH16_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH16_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh16x64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh16x64
function rewrite_valuedec64_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_SIGNMASK)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH16X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH16X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH16X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh32Ux64
function rewrite_valuedec64_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH32_UX32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH32_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH32_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh32x64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh32x64
function rewrite_valuedec64_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_SIGNMASK)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH32X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH32X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH32X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64Ux16
function rewrite_valuedec64_op_rsh64_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX16, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX16, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X16, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        let mutable v8 = b.new_value0(v.pos, OP_CONST16, typ.u_int16)
        v8.aux_int = int16_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX16, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        v10.add_arg2(s, v8)
        v9.add_arg2(v1, v10)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64Ux32
function rewrite_valuedec64_op_rsh64_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v8.aux_int = int32_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        v10.add_arg2(s, v8)
        v9.add_arg2(v1, v10)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64Ux64
function rewrite_valuedec64_op_rsh64_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST64)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH64_UX32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH64_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64Ux8
function rewrite_valuedec64_op_rsh64_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32_UX8, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX8, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X8, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        let mutable v8 = b.new_value0(v.pos, OP_CONST8, typ.u_int8)
        v8.aux_int = int8_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_RSH32_UX8, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        v10.add_arg2(s, v8)
        v9.add_arg2(v1, v10)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64x16 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64x16
function rewrite_valuedec64_op_rsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X16, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX16, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X16, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        let mutable v8 = b.new_value0(v.pos, OP_CONST16, typ.u_int16)
        v8.aux_int = int16_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_RSH32X16, typ.u_int32)
        let mutable v11 = b.new_value0(v.pos, OP_SUB16, typ.u_int16)
        v11.add_arg2(s, v8)
        v10.add_arg2(v1, v11)
        let mutable v12 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v13 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        let mutable v14 = b.new_value0(v.pos, OP_RSH16_UX32, typ.u_int16)
        let mutable v15 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v15.aux_int = int32_to_aux_int(5)
        v14.add_arg2(s, v15)
        v13.add_arg(v14)
        v12.add_arg(v13)
        v9.add_arg2(v10, v12)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64x32 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64x32
function rewrite_valuedec64_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X32, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        let mutable v8 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v8.aux_int = int32_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_RSH32X32, typ.u_int32)
        let mutable v11 = b.new_value0(v.pos, OP_SUB32, typ.u_int32)
        v11.add_arg2(s, v8)
        v10.add_arg2(v1, v11)
        let mutable v12 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v13 = b.new_value0(v.pos, OP_RSH32_UX32, typ.u_int32)
        let mutable v14 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v14.aux_int = int32_to_aux_int(5)
        v13.add_arg2(s, v14)
        v12.add_arg(v13)
        v9.add_arg2(v10, v12)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64x64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64x64
function rewrite_valuedec64_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg2(v0, v0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH64X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH64X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh64x8 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh64x8
function rewrite_valuedec64_op_rsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let s = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_RSH32X8, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg2(v1, s)
        let mutable v2 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_RSH32_UX8, typ.u_int32)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(x)
        v4.add_arg2(v5, s)
        let mutable v6 = b.new_value0(v.pos, OP_LSH32X8, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        let mutable v8 = b.new_value0(v.pos, OP_CONST8, typ.u_int8)
        v8.aux_int = int8_to_aux_int(32)
        v7.add_arg2(v8, s)
        v6.add_arg2(v1, v7)
        v3.add_arg2(v4, v6)
        let mutable v9 = b.new_value0(v.pos, OP_AND32, typ.u_int32)
        let mutable v10 = b.new_value0(v.pos, OP_RSH32X8, typ.u_int32)
        let mutable v11 = b.new_value0(v.pos, OP_SUB8, typ.u_int8)
        v11.add_arg2(s, v8)
        v10.add_arg2(v1, v11)
        let mutable v12 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v13 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        let mutable v14 = b.new_value0(v.pos, OP_RSH8_UX32, typ.u_int8)
        let mutable v15 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v15.aux_int = int32_to_aux_int(5)
        v14.add_arg2(s, v15)
        v13.add_arg(v14)
        v12.add_arg(v13)
        v9.add_arg2(v10, v12)
        v2.add_arg2(v3, v9)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh8Ux64
function rewrite_valuedec64_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH8_UX32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH8_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH8_UX32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_rsh8x64 cmd/compile/internal/ssa.rewriteValuedec64_OpRsh8x64
function rewrite_valuedec64_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 {
            break
        }
        let c = aux_int_to_int32(v_1_0.aux_int)
        if not (c != 0) {
            break
        }
        v.reset(OP_SIGNMASK)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_CONST32 or aux_int_to_int32(v_1_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RSH8X32)
        v.aux_int = bool_to_aux_int(c)
        v.add_arg2(x, lo)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let hi = v_1.args[0]
        if not (hi.op != OP_CONST32) {
            break
        }
        v.reset(OP_RSH8X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        v1.add_arg(hi)
        v0.add_arg2(v1, lo)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RSH8X32)
        let mutable v0 = b.new_value0(v.pos, OP_OR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZEROMASK, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v1.add_arg(v2)
        let mutable v3 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v3.add_arg(y)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_select0 cmd/compile/internal/ssa.rewriteValuedec64_OpSelect0
function rewrite_valuedec64_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MAKE_TUPLE {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_select1 cmd/compile/internal/ssa.rewriteValuedec64_OpSelect1
function rewrite_valuedec64_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MAKE_TUPLE {
            break
        }
        let y = v_0.args[1]
        v.copy_of(y)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_sign_ext16to64 cmd/compile/internal/ssa.rewriteValuedec64_OpSignExt16to64
function rewrite_valuedec64_op_sign_ext16to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_SIGN_EXT32TO64)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_sign_ext32to64 cmd/compile/internal/ssa.rewriteValuedec64_OpSignExt32to64
function rewrite_valuedec64_op_sign_ext32to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_SIGNMASK, typ.int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_sign_ext8to64 cmd/compile/internal/ssa.rewriteValuedec64_OpSignExt8to64
function rewrite_valuedec64_op_sign_ext8to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_SIGN_EXT32TO64)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_store cmd/compile/internal/ssa.rewriteValuedec64_OpStore
function rewrite_valuedec64_op_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    loop {
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let lo = v_1.args[1]
        let mutable hi = v_1.args[0]
        let mem = v_2
        if not (t.size() == 8 and not config.big_endian) {
            break
        }
        v.reset(OP_STORE)
        v.aux = type_to_aux(hi.type)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, hi.type.ptr_to())
        v0.aux_int = int64_to_aux_int(4)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(lo.type)
        v1.add_arg3(dst, lo, mem)
        v.add_arg3(v0, hi, v1)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        if v_1.op != OP_INT64_MAKE {
            break
        }
        let mutable lo = v_1.args[1]
        let hi = v_1.args[0]
        let mem = v_2
        if not (t.size() == 8 and config.big_endian) {
            break
        }
        v.reset(OP_STORE)
        v.aux = type_to_aux(lo.type)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, lo.type.ptr_to())
        v0.aux_int = int64_to_aux_int(4)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(hi.type)
        v1.add_arg3(dst, hi, mem)
        v.add_arg3(v0, lo, v1)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec64_op_sub64 cmd/compile/internal/ssa.rewriteValuedec64_OpSub64
function rewrite_valuedec64_op_sub64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        x1.add_arg(x)
        let mutable y0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        y1.add_arg(y)
        let mutable sub = b.new_value0(v.pos, OP_SUB32CARRY, types::new_tuple(typ.u_int32, types::type_flags))
        sub.add_arg2(x0, y0)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_MAKE, typ.u_int64)
        let mutable v6 = b.new_value0(v.pos, OP_SUB32WITHCARRY, typ.u_int32)
        let mutable v7 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        v7.add_arg(sub)
        v6.add_arg3(x1, y1, v7)
        let mutable v8 = b.new_value0(v.pos, OP_SELECT0, typ.u_int32)
        v8.add_arg(sub)
        v5.add_arg2(v6, v8)
        v.add_arg6(x0, x1, y0, y1, sub, v5)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_trunc64to16 cmd/compile/internal/ssa.rewriteValuedec64_OpTrunc64to16
function rewrite_valuedec64_op_trunc64to16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_INT64_MAKE {
            break
        }
        let lo = v_0.args[1]
        v.reset(OP_TRUNC32TO16)
        v.add_arg(lo)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_TRUNC32TO16)
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_trunc64to32 cmd/compile/internal/ssa.rewriteValuedec64_OpTrunc64to32
function rewrite_valuedec64_op_trunc64to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_INT64_MAKE {
            break
        }
        let lo = v_0.args[1]
        v.copy_of(lo)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_INT64_LO)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_trunc64to8 cmd/compile/internal/ssa.rewriteValuedec64_OpTrunc64to8
function rewrite_valuedec64_op_trunc64to8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_INT64_MAKE {
            break
        }
        let lo = v_0.args[1]
        v.reset(OP_TRUNC32TO8)
        v.add_arg(lo)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_TRUNC32TO8)
        let mutable v0 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_xor64 cmd/compile/internal/ssa.rewriteValuedec64_OpXor64
function rewrite_valuedec64_op_xor64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_XOR32, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_INT64_HI, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_XOR32, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_INT64_LO, typ.u_int32)
        v5.add_arg(y)
        v3.add_arg2(v4, v5)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_zero_ext16to64 cmd/compile/internal/ssa.rewriteValuedec64_OpZeroExt16to64
function rewrite_valuedec64_op_zero_ext16to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ZERO_EXT32TO64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_zero_ext32to64 cmd/compile/internal/ssa.rewriteValuedec64_OpZeroExt32to64
function rewrite_valuedec64_op_zero_ext32to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_INT64_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_CONST32, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_valuedec64_op_zero_ext8to64 cmd/compile/internal/ssa.rewriteValuedec64_OpZeroExt8to64
function rewrite_valuedec64_op_zero_ext8to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_ZERO_EXT32TO64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_blockdec64 cmd/compile/internal/ssa.rewriteBlockdec64
function rewrite_blockdec64(b: &Block) -> boolean {
    return false
}
