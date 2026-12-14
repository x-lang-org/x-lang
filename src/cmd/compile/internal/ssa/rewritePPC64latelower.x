// Code generated from _gen/PPC64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritePPC64latelower.go
module ssa

import internal.buildcfg
import unsafe as _

//go:linkname rewrite_value_ppc64latelower cmd/compile/internal/ssa.rewriteValuePPC64latelower
function rewrite_value_ppc64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_PPC64_ADD => {
            return rewrite_value_ppc64latelower_op_ppc64_add(v)
        }
        OP_PPC64_AND => {
            return rewrite_value_ppc64latelower_op_ppc64_and(v)
        }
        OP_PPC64_AN_DCONST => {
            return rewrite_value_ppc64latelower_op_ppc64_an_dconst(v)
        }
        OP_PPC64_CM_PCONST => {
            return rewrite_value_ppc64latelower_op_ppc64_cm_pconst(v)
        }
        OP_PPC64_ISEL => {
            return rewrite_value_ppc64latelower_op_ppc64_isel(v)
        }
        OP_PPC64_RLDICL => {
            return rewrite_value_ppc64latelower_op_ppc64_rldicl(v)
        }
        OP_PPC64_RLDICLCC => {
            return rewrite_value_ppc64latelower_op_ppc64_rldiclcc(v)
        }
        OP_PPC64_SETBC => {
            return rewrite_value_ppc64latelower_op_ppc64_setbc(v)
        }
        OP_PPC64_SETBCR => {
            return rewrite_value_ppc64latelower_op_ppc64_setbcr(v)
        }
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_add cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64ADD
function rewrite_value_ppc64latelower_op_ppc64_add(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if not (supports_ppc64_pc_rel() and (m << 30) >> 30 == m) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AD_DCONST)
                v.aux_int = int64_to_aux_int(m)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_and cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64AND
function rewrite_value_ppc64latelower_op_ppc64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if x.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(x.aux_int)
                let n = v_1
                if not is_ppc64_valid_shift_mask(m) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLDICL)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 64))
                v.add_arg(n)
                return true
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
                if x.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(x.aux_int)
                let n = v_1
                if not (m != 0 and is_ppc64_valid_shift_mask(~m)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLDICR)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 64))
                v.add_arg(n)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if x.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(x.aux_int)
                let n = v_1
                if not (t.size() == 4 and is_ppc64_word_rotate_mask(m)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 32))
                v.add_arg(n)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_an_dconst cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64ANDconst
function rewrite_value_ppc64latelower_op_ppc64_an_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let m = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not is_ppc64_valid_shift_mask(m) {
            break
        }
        v.reset(OP_PPC64_RLDICL)
        v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 64))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_cm_pconst cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64CMPconst
function rewrite_value_ppc64latelower_op_ppc64_cm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_ADD {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_ANDN {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_OR {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_SUB {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_NOR {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_XOR {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_MULHDU {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_NEG {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_CNTLZD {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_RLDICL {
            break
        }
        if not (v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(z.aux_int)
        if not (c as int16 as int64 == c and v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(z.aux_int)
        if not (c as uint16 as int64 == c and v.block == z.block) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(convert_ppc64_op_to_op_cc(z))
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ADDCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ANDCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ANDNCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ORCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_SUBCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_NORCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_XORCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_MULHDUCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ADDC_CCONST {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_ANDC_CCONST {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_NEGCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_CNTLZDCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    loop {
        let t = v.type
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_SELECT0 {
            break
        }
        let z = v_0.args[0]
        if z.op != OP_PPC64_RLDICLCC {
            break
        }
        v.reset(OP_SELECT1)
        v.type = t
        v.add_arg(z)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_isel cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64ISEL
function rewrite_value_ppc64latelower_op_ppc64_isel(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_int32(v.aux_int)
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let z = v_2
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(a)
        v.add_arg2(x, z)
        return true
    }
    loop {
        let a = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let y = v_1
        let z = v_2
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(a ^ 0x4)
        v.add_arg2(y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_rldicl cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64RLDICL
function rewrite_value_ppc64latelower_op_ppc64_rldicl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let em = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_PPC64_SR_DCONST {
            break
        }
        let s = aux_int_to_int64(x.aux_int)
        let a = x.args[0]
        if not (em & 0xFF0000 == 0) {
            break
        }
        v.reset(OP_PPC64_RLDICL)
        v.aux_int = int64_to_aux_int(merge_ppc64_rldic_land_sr_dconst(em, s))
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_rldiclcc cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64RLDICLCC
function rewrite_value_ppc64latelower_op_ppc64_rldiclcc(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let a = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (convert_ppc64_rldicl_andccconst(a) != 0) {
            break
        }
        v.reset(OP_PPC64_ANDC_CCONST)
        v.aux_int = int64_to_aux_int(convert_ppc64_rldicl_andccconst(a))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_setbc cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64SETBC
function rewrite_value_ppc64latelower_op_ppc64_setbc(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int32(v.aux_int) != 2 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64latelower_op_ppc64_setbcr cmd/compile/internal/ssa.rewriteValuePPC64latelower_OpPPC64SETBCR
function rewrite_value_ppc64latelower_op_ppc64_setbcr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int32(v.aux_int) != 2 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let cmp = v_0
        if not (buildcfg::goppc64 <= 9) {
            break
        }
        v.reset(OP_PPC64_ISELZ)
        v.aux_int = int32_to_aux_int(5)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(1)
        v.add_arg2(v0, cmp)
        return true
    }
    return false
}

//go:linkname rewrite_block_ppc64latelower cmd/compile/internal/ssa.rewriteBlockPPC64latelower
function rewrite_block_ppc64latelower(b: &Block) -> boolean {
    return false
}
