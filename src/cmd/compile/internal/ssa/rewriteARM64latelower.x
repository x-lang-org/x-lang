// Code generated from _gen/ARM64latelower.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteARM64latelower.go
module ssa

import unsafe as _

//go:linkname rewrite_value_arm64latelower cmd/compile/internal/ssa.rewriteValueARM64latelower
function rewrite_value_arm64latelower(v: &Value) -> boolean {
    when v.op is {
        OP_ARM64_ADD_SCONSTFLAGS => {
            return rewrite_value_arm64latelower_op_arm64_add_sconstflags(v)
        }
        OP_ARM64_AD_DCONST => {
            return rewrite_value_arm64latelower_op_arm64_ad_dconst(v)
        }
        OP_ARM64_AN_DCONST => {
            return rewrite_value_arm64latelower_op_arm64_an_dconst(v)
        }
        OP_ARM64_CMN_WCONST => {
            return rewrite_value_arm64latelower_op_arm64_cmn_wconst(v)
        }
        OP_ARM64_CM_NCONST => {
            return rewrite_value_arm64latelower_op_arm64_cm_nconst(v)
        }
        OP_ARM64_CMP_WCONST => {
            return rewrite_value_arm64latelower_op_arm64_cmp_wconst(v)
        }
        OP_ARM64_CM_PCONST => {
            return rewrite_value_arm64latelower_op_arm64_cm_pconst(v)
        }
        OP_ARM64_MOVB_UREG => {
            return rewrite_value_arm64latelower_op_arm64_movb_ureg(v)
        }
        OP_ARM64_MOV_BREG => {
            return rewrite_value_arm64latelower_op_arm64_mov_breg(v)
        }
        OP_ARM64_MOV_DCONST => {
            return rewrite_value_arm64latelower_op_arm64_mov_dconst(v)
        }
        OP_ARM64_MOV_DNOP => {
            return rewrite_value_arm64latelower_op_arm64_mov_dnop(v)
        }
        OP_ARM64_MOV_DREG => {
            return rewrite_value_arm64latelower_op_arm64_mov_dreg(v)
        }
        OP_ARM64_MOVH_UREG => {
            return rewrite_value_arm64latelower_op_arm64_movh_ureg(v)
        }
        OP_ARM64_MOV_HREG => {
            return rewrite_value_arm64latelower_op_arm64_mov_hreg(v)
        }
        OP_ARM64_MOVW_UREG => {
            return rewrite_value_arm64latelower_op_arm64_movw_ureg(v)
        }
        OP_ARM64_MOV_WREG => {
            return rewrite_value_arm64latelower_op_arm64_mov_wreg(v)
        }
        OP_ARM64_O_RCONST => {
            return rewrite_value_arm64latelower_op_arm64_o_rconst(v)
        }
        OP_ARM64_SL_LCONST => {
            return rewrite_value_arm64latelower_op_arm64_sl_lconst(v)
        }
        OP_ARM64_SU_BCONST => {
            return rewrite_value_arm64latelower_op_arm64_su_bconst(v)
        }
        OP_ARM64_TST_WCONST => {
            return rewrite_value_arm64latelower_op_arm64_tst_wconst(v)
        }
        OP_ARM64_TS_TCONST => {
            return rewrite_value_arm64latelower_op_arm64_ts_tconst(v)
        }
        OP_ARM64_XO_RCONST => {
            return rewrite_value_arm64latelower_op_arm64_xo_rconst(v)
        }
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_add_sconstflags cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64ADDSconstflags
function rewrite_value_arm64latelower_op_arm64_add_sconstflags(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c)) {
            break
        }
        v.reset(OP_ARM64_ADD_SFLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_ad_dconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64ADDconst
function rewrite_value_arm64latelower_op_arm64_ad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c)) {
            break
        }
        v.reset(OP_ARM64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_an_dconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64ANDconst
function rewrite_value_arm64latelower_op_arm64_an_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64bitcon(c as uint64)) {
            break
        }
        v.reset(OP_ARM64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_cmn_wconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64CMNWconst
function rewrite_value_arm64latelower_op_arm64_cmn_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c as int64)) {
            break
        }
        v.reset(OP_ARM64_CMNW)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c as int64)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_cm_nconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64CMNconst
function rewrite_value_arm64latelower_op_arm64_cm_nconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c)) {
            break
        }
        v.reset(OP_ARM64_CMN)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_cmp_wconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64CMPWconst
function rewrite_value_arm64latelower_op_arm64_cmp_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c as int64)) {
            break
        }
        v.reset(OP_ARM64_CMPW)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c as int64)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_cm_pconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64CMPconst
function rewrite_value_arm64latelower_op_arm64_cm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c)) {
            break
        }
        v.reset(OP_ARM64_CMP)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_movb_ureg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVBUreg
function rewrite_value_arm64latelower_op_arm64_movb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARM64_EQUAL {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_NOT_EQUAL {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_THAN {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_THAN_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_THAN_F {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_EQUAL {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_EQUAL_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_LESS_EQUAL_F {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_THAN {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_THAN_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_THAN_F {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_EQUAL {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_EQUAL_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_GREATER_EQUAL_F {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_breg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVBreg
function rewrite_value_arm64latelower_op_arm64_mov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_dconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVDconst
function rewrite_value_arm64latelower_op_arm64_mov_dconst(mutable v: &Value) -> boolean {
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_ARM64_ZERO)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_dnop cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVDnop
function rewrite_value_arm64latelower_op_arm64_mov_dnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_ARM64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_ARM64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_dreg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVDreg
function rewrite_value_arm64latelower_op_arm64_mov_dreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_ARM64_MOV_DNOP)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_movh_ureg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVHUreg
function rewrite_value_arm64latelower_op_arm64_movh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX2 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_hreg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVHreg
function rewrite_value_arm64latelower_op_arm64_mov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOADIDX2 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_movw_ureg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVWUreg
function rewrite_value_arm64latelower_op_arm64_movw_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not zero_upper32_bits(x, 3) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVW_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVW_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX2 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVW_ULOADIDX4 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVW_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_mov_wreg cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64MOVWreg
function rewrite_value_arm64latelower_op_arm64_mov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_WLOAD {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_WLOADIDX {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HLOADIDX2 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVH_ULOADIDX2 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_WLOADIDX4 {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_BREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOVB_UREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_HREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARM64_MOV_WREG {
            break
        }
        v.reset(OP_ARM64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_o_rconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64ORconst
function rewrite_value_arm64latelower_op_arm64_o_rconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64bitcon(c as uint64)) {
            break
        }
        v.reset(OP_ARM64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_sl_lconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64SLLconst
function rewrite_value_arm64latelower_op_arm64_sl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let x = v_0
        v.reset(OP_ARM64_ADD)
        v.add_arg2(x, x)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_su_bconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64SUBconst
function rewrite_value_arm64latelower_op_arm64_su_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64addcon(c)) {
            break
        }
        v.reset(OP_ARM64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_tst_wconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64TSTWconst
function rewrite_value_arm64latelower_op_arm64_tst_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (not is_arm64bitcon((c as uint64) | ((c as uint64) << 32))) {
            break
        }
        v.reset(OP_ARM64_TSTW)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c as int64)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_ts_tconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64TSTconst
function rewrite_value_arm64latelower_op_arm64_ts_tconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64bitcon(c as uint64)) {
            break
        }
        v.reset(OP_ARM64_TST)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_arm64latelower_op_arm64_xo_rconst cmd/compile/internal/ssa.rewriteValueARM64latelower_OpARM64XORconst
function rewrite_value_arm64latelower_op_arm64_xo_rconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (not is_arm64bitcon(c as uint64)) {
            break
        }
        v.reset(OP_ARM64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_ARM64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_block_arm64latelower cmd/compile/internal/ssa.rewriteBlockARM64latelower
function rewrite_block_arm64latelower(b: &Block) -> boolean {
    return false
}
