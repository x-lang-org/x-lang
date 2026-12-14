// Code generated from _gen/RISCV64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteRISCV64latelower.go
module ssa

import unsafe as _

//go:linkname rewrite_value_riscv64latelower cmd/compile/internal/ssa.rewriteValueRISCV64latelower
function rewrite_value_riscv64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_RISCV64_AND => {
            return rewrite_value_riscv64latelower_op_riscv64_and(v)
        }
        OP_RISCV64_NOT => {
            return rewrite_value_riscv64latelower_op_riscv64_not(v)
        }
        OP_RISCV64_OR => {
            return rewrite_value_riscv64latelower_op_riscv64_or(v)
        }
        OP_RISCV64_SLLI => {
            return rewrite_value_riscv64latelower_op_riscv64_slli(v)
        }
        OP_RISCV64_SRAI => {
            return rewrite_value_riscv64latelower_op_riscv64_srai(v)
        }
        OP_RISCV64_SRLI => {
            return rewrite_value_riscv64latelower_op_riscv64_srli(v)
        }
        OP_RISCV64_XOR => {
            return rewrite_value_riscv64latelower_op_riscv64_xor(v)
        }
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_and cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64AND
function rewrite_value_riscv64latelower_op_riscv64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_NOT {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_RISCV64_ANDN)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_not cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64NOT
function rewrite_value_riscv64latelower_op_riscv64_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_RISCV64_XOR {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_RISCV64_XNOR)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_or cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64OR
function rewrite_value_riscv64latelower_op_riscv64_or(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_NOT {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_RISCV64_ORN)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_slli cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64SLLI
function rewrite_value_riscv64latelower_op_riscv64_slli(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c <= 56) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(56 - c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(56)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c <= 48) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(48 - c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(48)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c <= 32) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(32 - c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_srai cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64SRAI
function rewrite_value_riscv64latelower_op_riscv64_srai(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_BREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 8) {
            break
        }
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(56 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.int64)
        v0.aux_int = int64_to_aux_int(56)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_HREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 16) {
            break
        }
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(48 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.int64)
        v0.aux_int = int64_to_aux_int(48)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_WREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 32) {
            break
        }
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(32 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.int64)
        v0.aux_int = int64_to_aux_int(32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_srli cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64SRLI
function rewrite_value_riscv64latelower_op_riscv64_srli(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 8) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(56 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(56)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 16) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(48 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(48)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        if not (c < 32) {
            break
        }
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(32 + c)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v0.aux_int = int64_to_aux_int(32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64latelower_op_riscv64_xor cmd/compile/internal/ssa.rewriteValueRISCV64latelower_OpRISCV64XOR
function rewrite_value_riscv64latelower_op_riscv64_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_NOT {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_RISCV64_XNOR)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_block_riscv64latelower cmd/compile/internal/ssa.rewriteBlockRISCV64latelower
function rewrite_block_riscv64latelower(b: &Block) -> boolean {
    return false
}
