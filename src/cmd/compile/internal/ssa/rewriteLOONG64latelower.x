// Code generated from _gen/LOONG64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteLOONG64latelower.go
module ssa

import unsafe as _

//go:linkname rewrite_value_loong64latelower cmd/compile/internal/ssa.rewriteValueLOONG64latelower
function rewrite_value_loong64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_LOONG64_MOV_VCONST => {
            return rewrite_value_loong64latelower_op_loong64_mov_vconst(v)
        }
        OP_LOONG64_SLL_VCONST => {
            return rewrite_value_loong64latelower_op_loong64_sll_vconst(v)
        }
    }
    return false
}

//go:linkname rewrite_value_loong64latelower_op_loong64_mov_vconst cmd/compile/internal/ssa.rewriteValueLOONG64latelower_OpLOONG64MOVVconst
function rewrite_value_loong64latelower_op_loong64_mov_vconst(mutable v: &Value) -> boolean {
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_LOONG64_ZERO)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64latelower_op_loong64_sll_vconst cmd/compile/internal/ssa.rewriteValueLOONG64latelower_OpLOONG64SLLVconst
function rewrite_value_loong64latelower_op_loong64_sll_vconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let x = v_0
        v.reset(OP_LOONG64_ADDV)
        v.add_arg2(x, x)
        return true
    }
    return false
}

//go:linkname rewrite_block_loong64latelower cmd/compile/internal/ssa.rewriteBlockLOONG64latelower
function rewrite_block_loong64latelower(mutable b: &Block) -> boolean {
    when b.kind is {
        BLOCK_LOONG64_EQZ => {
            while b.controls[0].op == OP_LOONG64_XOR {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        b.reset_with_control2(BLOCK_LOONG64_BEQ, x, y)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
        }
        BLOCK_LOONG64_NEZ => {
            while b.controls[0].op == OP_LOONG64_XOR {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        b.reset_with_control2(BLOCK_LOONG64_BNE, x, y)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
        }
    }
    return false
}
