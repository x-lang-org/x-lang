// Code generated from _gen/386splitload.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewrite386splitload.go
module ssa

import unsafe as _

//go:linkname rewrite_value386splitload cmd/compile/internal/ssa.rewriteValue386splitload
function rewrite_value386splitload(v: &Value) -> boolean {
    when v.op is {
        OP386_CMP_BCONSTLOAD => {
            return rewrite_value386splitload_op386_cmp_bconstload(v)
        }
        OP386_CMP_BLOAD => {
            return rewrite_value386splitload_op386_cmp_bload(v)
        }
        OP386_CMP_LCONSTLOAD => {
            return rewrite_value386splitload_op386_cmp_lconstload(v)
        }
        OP386_CMP_LLOAD => {
            return rewrite_value386splitload_op386_cmp_lload(v)
        }
        OP386_CMP_WCONSTLOAD => {
            return rewrite_value386splitload_op386_cmp_wconstload(v)
        }
        OP386_CMP_WLOAD => {
            return rewrite_value386splitload_op386_cmp_wload(v)
        }
    }
    return false
}

//go:linkname rewrite_value386splitload_op386_cmp_bconstload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPBconstload
function rewrite_value386splitload_op386_cmp_bconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        v.reset(OP386_CMP_BCONST)
        v.aux_int = int8_to_aux_int(vo.val8())
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_BLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386splitload_op386_cmp_bload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPBload
function rewrite_value386splitload_op386_cmp_bload(mutable v: &Value) -> boolean {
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
        v.reset(OP386_CMPB)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_BLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value386splitload_op386_cmp_lconstload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPLconstload
function rewrite_value386splitload_op386_cmp_lconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        v.reset(OP386_CMP_LCONST)
        v.aux_int = int32_to_aux_int(vo.val())
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386splitload_op386_cmp_lload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPLload
function rewrite_value386splitload_op386_cmp_lload(mutable v: &Value) -> boolean {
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
        v.reset(OP386_CMPL)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value386splitload_op386_cmp_wconstload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPWconstload
function rewrite_value386splitload_op386_cmp_wconstload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let vo = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let mem = v_1
        v.reset(OP386_CMP_WCONST)
        v.aux_int = int16_to_aux_int(vo.val16())
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_WLOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(vo.off())
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386splitload_op386_cmp_wload cmd/compile/internal/ssa.rewriteValue386splitload_Op386CMPWload
function rewrite_value386splitload_op386_cmp_wload(mutable v: &Value) -> boolean {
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
        v.reset(OP386_CMPW)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_WLOAD, x.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_block386splitload cmd/compile/internal/ssa.rewriteBlock386splitload
function rewrite_block386splitload(b: &Block) -> boolean {
    return false
}
