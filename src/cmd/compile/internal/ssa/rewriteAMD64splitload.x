// Code generated from _gen/AMD64splitload.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteAMD64splitload.go
module ssa

import unsafe as _

//go:linkname rewrite_value_amd64splitload cmd/compile/internal/ssa.rewriteValueAMD64splitload
function rewrite_value_amd64splitload(v: &Value) -> boolean {
    when v.op is {
        OP_AMD64_CMP_BCONSTLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_bconstload(v)
        }
        OP_AMD64_CMP_BCONSTLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_bconstloadidx1(v)
        }
        OP_AMD64_CMP_BLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_bload(v)
        }
        OP_AMD64_CMP_BLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_bloadidx1(v)
        }
        OP_AMD64_CMP_LCONSTLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lconstload(v)
        }
        OP_AMD64_CMP_LCONSTLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx1(v)
        }
        OP_AMD64_CMP_LCONSTLOADIDX4 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx4(v)
        }
        OP_AMD64_CMP_LLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lload(v)
        }
        OP_AMD64_CMP_LLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lloadidx1(v)
        }
        OP_AMD64_CMP_LLOADIDX4 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_lloadidx4(v)
        }
        OP_AMD64_CMP_QCONSTLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qconstload(v)
        }
        OP_AMD64_CMP_QCONSTLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx1(v)
        }
        OP_AMD64_CMP_QCONSTLOADIDX8 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx8(v)
        }
        OP_AMD64_CMP_QLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qload(v)
        }
        OP_AMD64_CMP_QLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qloadidx1(v)
        }
        OP_AMD64_CMP_QLOADIDX8 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_qloadidx8(v)
        }
        OP_AMD64_CMP_WCONSTLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wconstload(v)
        }
        OP_AMD64_CMP_WCONSTLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx1(v)
        }
        OP_AMD64_CMP_WCONSTLOADIDX2 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx2(v)
        }
        OP_AMD64_CMP_WLOAD => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wload(v)
        }
        OP_AMD64_CMP_WLOADIDX1 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wloadidx1(v)
        }
        OP_AMD64_CMP_WLOADIDX2 => {
            return rewrite_value_amd64splitload_op_amd64_cmp_wloadidx2(v)
        }
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_bconstload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPBconstload
function rewrite_value_amd64splitload_op_amd64_cmp_bconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTB)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_BLOAD, typ.u_int8)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg2(ptr, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_BCONST)
        v.aux_int = int8_to_aux_int(vo.val8())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_BLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_bconstloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPBconstloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_bconstloadidx1(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTB)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_BLOADIDX1, typ.u_int8)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_BCONST)
        v.aux_int = int8_to_aux_int(vo.val8())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_BLOADIDX1, typ.u_int8)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_bload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPBload
function rewrite_value_amd64splitload_op_amd64_cmp_bload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let x = v_1
        let mem = v_2
        v.reset(OP_AMD64_CMPB)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_BLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_bloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPBloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_bloadidx1(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPB)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_BLOADIDX1, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lconstload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLconstload
function rewrite_value_amd64splitload_op_amd64_cmp_lconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTL)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_LLOAD, typ.u_int32)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg2(ptr, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_LCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLconstloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx1(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTL)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX1, typ.u_int32)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_LCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX1, typ.u_int32)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx4 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLconstloadidx4
function rewrite_value_amd64splitload_op_amd64_cmp_lconstloadidx4(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTL)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX4, typ.u_int32)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_LCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX4, typ.u_int32)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLload
function rewrite_value_amd64splitload_op_amd64_cmp_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let x = v_1
        let mem = v_2
        v.reset(OP_AMD64_CMPL)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_lloadidx1(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPL)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX1, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_lloadidx4 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPLloadidx4
function rewrite_value_amd64splitload_op_amd64_cmp_lloadidx4(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPL)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_LLOADIDX4, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qconstload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQconstload
function rewrite_value_amd64splitload_op_amd64_cmp_qconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTQ)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_QLOAD, typ.u_int64)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg2(ptr, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_QCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQconstloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx1(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTQ)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX1, typ.u_int64)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_QCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX1, typ.u_int64)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx8 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQconstloadidx8
function rewrite_value_amd64splitload_op_amd64_cmp_qconstloadidx8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTQ)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX8, typ.u_int64)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_QCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX8, typ.u_int64)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQload
function rewrite_value_amd64splitload_op_amd64_cmp_qload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let x = v_1
        let mem = v_2
        v.reset(OP_AMD64_CMPQ)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_qloadidx1(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPQ)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX1, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_qloadidx8 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPQloadidx8
function rewrite_value_amd64splitload_op_amd64_cmp_qloadidx8(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPQ)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_QLOADIDX8, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wconstload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWconstload
function rewrite_value_amd64splitload_op_amd64_cmp_wconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTW)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_WLOAD, typ.u_int16)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg2(ptr, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_WCONST)
        v.aux_int = int16_to_aux_int(vo.val16())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWconstloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx1(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTW)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX1, typ.u_int16)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_WCONST)
        v.aux_int = int16_to_aux_int(vo.val16())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX1, typ.u_int16)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx2 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWconstloadidx2
function rewrite_value_amd64splitload_op_amd64_cmp_wconstloadidx2(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() == 0) {
            break
        }
        v.reset(OP_AMD64_TESTW)
        let mutable x = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX2, typ.u_int16)
        x.aux_int = int32_to_aux_int(vo.off())
        x.aux = sym_to_aux(sym)
        x.add_arg3(ptr, idx, mem)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let mem = v_2
        if not (vo.val() != 0) {
            break
        }
        v.reset(OP_AMD64_CMP_WCONST)
        v.aux_int = int16_to_aux_int(vo.val16())
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX2, typ.u_int16)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wload cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWload
function rewrite_value_amd64splitload_op_amd64_cmp_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let x = v_1
        let mem = v_2
        v.reset(OP_AMD64_CMPW)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wloadidx1 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWloadidx1
function rewrite_value_amd64splitload_op_amd64_cmp_wloadidx1(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPW)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX1, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_amd64splitload_op_amd64_cmp_wloadidx2 cmd/compile/internal/ssa.rewriteValueAMD64splitload_OpAMD64CMPWloadidx2
function rewrite_value_amd64splitload_op_amd64_cmp_wloadidx2(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let x = v_2
        let mem = v_3
        v.reset(OP_AMD64_CMPW)
        let mutable v0 = b.new_value0(v.pos, OP_AMD64_MOV_WLOADIDX2, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_block_amd64splitload cmd/compile/internal/ssa.rewriteBlockAMD64splitload
function rewrite_block_amd64splitload(b: &Block) -> boolean {
    return false
}
