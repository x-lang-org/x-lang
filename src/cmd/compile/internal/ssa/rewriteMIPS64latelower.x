// Code generated from _gen/MIPS64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteMIPS64latelower.go
module ssa

import unsafe as _

//go:linkname rewrite_value_mips64latelower cmd/compile/internal/ssa.rewriteValueMIPS64latelower
function rewrite_value_mips64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_MIPS64_MOV_VCONST => {
            return rewrite_value_mips64latelower_op_mips64_mov_vconst(v)
        }
    }
    return false
}

//go:linkname rewrite_value_mips64latelower_op_mips64_mov_vconst cmd/compile/internal/ssa.rewriteValueMIPS64latelower_OpMIPS64MOVVconst
function rewrite_value_mips64latelower_op_mips64_mov_vconst(mutable v: &Value) -> boolean {
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_MIPS64_ZERO)
        return true
    }
    return false
}

//go:linkname rewrite_block_mips64latelower cmd/compile/internal/ssa.rewriteBlockMIPS64latelower
function rewrite_block_mips64latelower(b: &Block) -> boolean {
    return false
}
