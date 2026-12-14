// Code generated from _gen/dec.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritedec.go
module ssa

import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_valuedec cmd/compile/internal/ssa.rewriteValuedec
function rewrite_valuedec(v: &Value) -> boolean {
    when v.op is {
        OP_ARRAY_MAKE1 => {
            return rewrite_valuedec_op_array_make1(v)
        }
        OP_ARRAY_SELECT => {
            return rewrite_valuedec_op_array_select(v)
        }
        OP_COMPLEX_IMAG => {
            return rewrite_valuedec_op_complex_imag(v)
        }
        OP_COMPLEX_REAL => {
            return rewrite_valuedec_op_complex_real(v)
        }
        OP_I_DATA => {
            return rewrite_valuedec_op_i_data(v)
        }
        OP_I_MAKE => {
            return rewrite_valuedec_op_i_make(v)
        }
        OP_I_TAB => {
            return rewrite_valuedec_op_i_tab(v)
        }
        OP_LOAD => {
            return rewrite_valuedec_op_load(v)
        }
        OP_SLICE_CAP => {
            return rewrite_valuedec_op_slice_cap(v)
        }
        OP_SLICE_LEN => {
            return rewrite_valuedec_op_slice_len(v)
        }
        OP_SLICE_PTR => {
            return rewrite_valuedec_op_slice_ptr(v)
        }
        OP_SLICE_PTR_UNCHECKED => {
            return rewrite_valuedec_op_slice_ptr_unchecked(v)
        }
        OP_STORE => {
            return rewrite_valuedec_op_store(v)
        }
        OP_STRING_LEN => {
            return rewrite_valuedec_op_string_len(v)
        }
        OP_STRING_PTR => {
            return rewrite_valuedec_op_string_ptr(v)
        }
        OP_STRUCT_MAKE => {
            return rewrite_valuedec_op_struct_make(v)
        }
        OP_STRUCT_SELECT => {
            return rewrite_valuedec_op_struct_select(v)
        }
    }
    return false
}

//go:linkname rewrite_valuedec_op_array_make1 cmd/compile/internal/ssa.rewriteValuedec_OpArrayMake1
function rewrite_valuedec_op_array_make1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable x = v_0
        if not x.type.is_ptr_shaped() {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_array_select cmd/compile/internal/ssa.rewriteValuedec_OpArraySelect
function rewrite_valuedec_op_array_select(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let mutable x = v_0
        if not x.type.is_ptr_shaped() {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_ARRAY_MAKE1 {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 or v_0.op != OP_I_DATA {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_I_DATA)
        v.add_arg(x)
        return true
    }
    loop {
        let i = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, v.type)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, v.type.ptr_to())
        v1.aux_int = int64_to_aux_int(t.elem().size() * i)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_complex_imag cmd/compile/internal/ssa.rewriteValuedec_OpComplexImag
function rewrite_valuedec_op_complex_imag(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_COMPLEX_MAKE {
            break
        }
        let imag = v_0.args[1]
        v.copy_of(imag)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (t.is_complex() and t.size() == 8) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float32)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.float32_ptr)
        v1.aux_int = int64_to_aux_int(4)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (t.is_complex() and t.size() == 16) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.float64_ptr)
        v1.aux_int = int64_to_aux_int(8)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_complex_real cmd/compile/internal/ssa.rewriteValuedec_OpComplexReal
function rewrite_valuedec_op_complex_real(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_COMPLEX_MAKE {
            break
        }
        let real = v_0.args[0]
        v.copy_of(real)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (t.is_complex() and t.size() == 8) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float32)
        v.copy_of(v0)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (t.is_complex() and t.size() == 16) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float64)
        v.copy_of(v0)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_i_data cmd/compile/internal/ssa.rewriteValuedec_OpIData
function rewrite_valuedec_op_i_data(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_I_MAKE {
            break
        }
        let data = v_0.args[1]
        if not (data.op != OP_STRUCT_MAKE and data.op != OP_ARRAY_MAKE1) {
            break
        }
        v.copy_of(data)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_interface() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.byte_ptr)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.byte_ptr_ptr)
        v1.aux_int = int64_to_aux_int(config.ptr_size)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_i_make cmd/compile/internal/ssa.rewriteValuedec_OpIMake
function rewrite_valuedec_op_i_make(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_STRUCT_MAKE {
            break
        }
        v.copy_of(imake_of_struct_make(v))
        return true
    }
    loop {
        let typ = v_0
        if v_1.op != OP_ARRAY_MAKE1 {
            break
        }
        let val = v_1.args[0]
        v.reset(OP_I_MAKE)
        v.add_arg2(typ, val)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_i_tab cmd/compile/internal/ssa.rewriteValuedec_OpITab
function rewrite_valuedec_op_i_tab(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_I_MAKE {
            break
        }
        let itab = v_0.args[0]
        v.copy_of(itab)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_interface() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.uintptr)
        v.copy_of(v0)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_load cmd/compile/internal/ssa.rewriteValuedec_OpLoad
function rewrite_valuedec_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.is_complex() and t.size() == 8) {
            break
        }
        v.reset(OP_COMPLEX_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float32)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.float32)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.float32_ptr)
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
        if not (t.is_complex() and t.size() == 16) {
            break
        }
        v.reset(OP_COMPLEX_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.float64)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.float64)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.float64_ptr)
        v2.aux_int = int64_to_aux_int(8)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_string() {
            break
        }
        v.reset(OP_STRING_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.byte_ptr)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.int)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v2.aux_int = int64_to_aux_int(config.ptr_size)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_slice() {
            break
        }
        v.reset(OP_SLICE_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, t.elem().ptr_to())
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.int)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v2.aux_int = int64_to_aux_int(config.ptr_size)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        let mutable v3 = b.new_value0(v.pos, OP_LOAD, typ.int)
        let mutable v4 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v4.aux_int = int64_to_aux_int(2 * config.ptr_size)
        v4.add_arg(ptr)
        v3.add_arg2(v4, mem)
        v.add_arg3(v0, v1, v3)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_interface() {
            break
        }
        v.reset(OP_I_MAKE)
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.uintptr)
        v0.add_arg2(ptr, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOAD, typ.byte_ptr)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.byte_ptr_ptr)
        v2.aux_int = int64_to_aux_int(config.ptr_size)
        v2.add_arg(ptr)
        v1.add_arg2(v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_slice_cap cmd/compile/internal/ssa.rewriteValuedec_OpSliceCap
function rewrite_valuedec_op_slice_cap(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_SLICE_MAKE {
            break
        }
        let cap = v_0.args[2]
        v.copy_of(cap)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_slice() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.int)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v1.aux_int = int64_to_aux_int(2 * config.ptr_size)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_slice_len cmd/compile/internal/ssa.rewriteValuedec_OpSliceLen
function rewrite_valuedec_op_slice_len(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_SLICE_MAKE {
            break
        }
        let len = v_0.args[1]
        v.copy_of(len)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_slice() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.int)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v1.aux_int = int64_to_aux_int(config.ptr_size)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_slice_ptr cmd/compile/internal/ssa.rewriteValuedec_OpSlicePtr
function rewrite_valuedec_op_slice_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_SLICE_MAKE {
            break
        }
        let ptr = v_0.args[0]
        v.copy_of(ptr)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_slice() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, t.elem().ptr_to())
        v.copy_of(v0)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_slice_ptr_unchecked cmd/compile/internal/ssa.rewriteValuedec_OpSlicePtrUnchecked
function rewrite_valuedec_op_slice_ptr_unchecked(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_SLICE_MAKE {
            break
        }
        let ptr = v_0.args[0]
        v.copy_of(ptr)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_store cmd/compile/internal/ssa.rewriteValuedec_OpStore
function rewrite_valuedec_op_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let mutable t = aux_to_type(v.aux)
        let mem = v_2
        if not (t.size() == 0) {
            break
        }
        v.copy_of(mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        if v_1.op != OP_COMPLEX_MAKE {
            break
        }
        let imag = v_1.args[1]
        let real = v_1.args[0]
        let mem = v_2
        if not (t.size() == 8) {
            break
        }
        v.reset(OP_STORE)
        v.aux = type_to_aux(typ.float32)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, typ.float32_ptr)
        v0.aux_int = int64_to_aux_int(4)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(typ.float32)
        v1.add_arg3(dst, real, mem)
        v.add_arg3(v0, imag, v1)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        if v_1.op != OP_COMPLEX_MAKE {
            break
        }
        let imag = v_1.args[1]
        let real = v_1.args[0]
        let mem = v_2
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_STORE)
        v.aux = type_to_aux(typ.float64)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, typ.float64_ptr)
        v0.aux_int = int64_to_aux_int(8)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(typ.float64)
        v1.add_arg3(dst, real, mem)
        v.add_arg3(v0, imag, v1)
        return true
    }
    loop {
        let dst = v_0
        if v_1.op != OP_STRING_MAKE {
            break
        }
        let len = v_1.args[1]
        let ptr = v_1.args[0]
        let mem = v_2
        v.reset(OP_STORE)
        v.aux = type_to_aux(typ.int)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v0.aux_int = int64_to_aux_int(config.ptr_size)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(typ.byte_ptr)
        v1.add_arg3(dst, ptr, mem)
        v.add_arg3(v0, len, v1)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        if v_1.op != OP_SLICE_MAKE {
            break
        }
        let cap = v_1.args[2]
        let ptr = v_1.args[0]
        let len = v_1.args[1]
        let mem = v_2
        v.reset(OP_STORE)
        v.aux = type_to_aux(typ.int)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v0.aux_int = int64_to_aux_int(2 * config.ptr_size)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(typ.int)
        let mutable v2 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v2.aux_int = int64_to_aux_int(config.ptr_size)
        v2.add_arg(dst)
        let mutable v3 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v3.aux = type_to_aux(t.elem().ptr_to())
        v3.add_arg3(dst, ptr, mem)
        v1.add_arg3(v2, len, v3)
        v.add_arg3(v0, cap, v1)
        return true
    }
    loop {
        let dst = v_0
        if v_1.op != OP_I_MAKE {
            break
        }
        let data = v_1.args[1]
        let itab = v_1.args[0]
        let mem = v_2
        v.reset(OP_STORE)
        v.aux = type_to_aux(typ.byte_ptr)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, typ.byte_ptr_ptr)
        v0.aux_int = int64_to_aux_int(config.ptr_size)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP_STORE, types::type_mem)
        v1.aux = type_to_aux(typ.uintptr)
        v1.add_arg3(dst, itab, mem)
        v.add_arg3(v0, data, v1)
        return true
    }
    loop {
        if v_1.op != OP_STRUCT_MAKE {
            break
        }
        v.copy_of(rewrite_struct_store(v))
        return true
    }
    loop {
        let dst = v_0
        if v_1.op != OP_ARRAY_MAKE1 {
            break
        }
        let e = v_1.args[0]
        let mem = v_2
        v.reset(OP_STORE)
        v.aux = type_to_aux(e.type)
        v.add_arg3(dst, e, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_string_len cmd/compile/internal/ssa.rewriteValuedec_OpStringLen
function rewrite_valuedec_op_string_len(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_STRING_MAKE {
            break
        }
        let len = v_0.args[1]
        v.copy_of(len)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_string() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.int)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, typ.int_ptr)
        v1.aux_int = int64_to_aux_int(config.ptr_size)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_string_ptr cmd/compile/internal/ssa.rewriteValuedec_OpStringPtr
function rewrite_valuedec_op_string_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_STRING_MAKE {
            break
        }
        let ptr = v_0.args[0]
        v.copy_of(ptr)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        if not t.is_string() {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, typ.byte_ptr)
        v.copy_of(v0)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_struct_make cmd/compile/internal/ssa.rewriteValuedec_OpStructMake
function rewrite_valuedec_op_struct_make(mutable v: &Value) -> boolean {
    loop {
        if v.args.length() != 1 {
            break
        }
        let mutable x = v.args[0]
        if not x.type.is_ptr_shaped() {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_valuedec_op_struct_select cmd/compile/internal/ssa.rewriteValuedec_OpStructSelect
function rewrite_valuedec_op_struct_select(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_I_DATA {
            break
        }
        let x = v_0.args[0]
        if not (v.type.size() > 0) {
            break
        }
        v.reset(OP_I_DATA)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_I_DATA {
            break
        }
        if not (v.type.size() == 0) {
            break
        }
        v.reset(OP_EMPTY)
        return true
    }
    loop {
        let i = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_STRUCT_MAKE {
            break
        }
        v.copy_of(x.args[i])
        return true
    }
    loop {
        let mutable x = v_0
        if not x.type.is_ptr_shaped() {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let i = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_LOAD {
            break
        }
        let mutable t = x.type
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_LOAD, v.type)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_OFF_PTR, v.type.ptr_to())
        v1.aux_int = int64_to_aux_int(t.field_off(i as integer))
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_blockdec cmd/compile/internal/ssa.rewriteBlockdec
function rewrite_blockdec(b: &Block) -> boolean {
    return false
}
