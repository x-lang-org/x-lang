// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/decompose.go
module ssa

import cmd.compile.internal.types
import cmp
import slices
import unsafe as _

//go:linkname decompose_builtin cmd/compile/internal/ssa.decomposeBuiltin
// decompose converts phi ops on compound builtin types into phi
// ops on simple types, then invokes rewrite rules to decompose
// other ops on those types.
function decompose_builtin(mutable f: &Func) {
    for b in f.blocks {
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            decompose_builtin_phi(v)
        }
    }
    apply_rewrite(f, rewrite_blockdec, rewrite_valuedec, LEAVE_DEAD_VALUES)
    if f.config.reg_size == 4 {
        apply_rewrite(f, rewrite_blockdec64, rewrite_valuedec64, LEAVE_DEAD_VALUES)
    }
    let mutable to_delete: [NamedVal] = nil
    let mutable new_names: [&LocalSlot] = nil
    for (i, name) in f.names {
        let mutable t = name.type
        when {
            t.is_integer() and t.size() > f.config.reg_size => {
                let (hi_name, lo_name) = f.split_int64(name)
                new_names = maybe_append2(f, new_names, hi_name, lo_name)
                for (j, v) in f.named_values[*name] {
                    if v.op != OP_INT64_MAKE {
                        continue
                    }
                    f.named_values[*hi_name] = f.named_values[*hi_name].appending(v.args[0])
                    f.named_values[*lo_name] = f.named_values[*lo_name].appending(v.args[1])
                    to_delete = to_delete.appending(NamedVal { loc_index: i, val_index: j })
                }
            }
            t.is_complex() => {
                let (r_name, i_name) = f.split_complex(name)
                new_names = maybe_append2(f, new_names, r_name, i_name)
                for (j, v) in f.named_values[*name] {
                    if v.op != OP_COMPLEX_MAKE {
                        continue
                    }
                    f.named_values[*r_name] = f.named_values[*r_name].appending(v.args[0])
                    f.named_values[*i_name] = f.named_values[*i_name].appending(v.args[1])
                    to_delete = to_delete.appending(NamedVal { loc_index: i, val_index: j })
                }
            }
            t.is_string() => {
                let (ptr_name, len_name) = f.split_string(name)
                new_names = maybe_append2(f, new_names, ptr_name, len_name)
                for (j, v) in f.named_values[*name] {
                    if v.op != OP_STRING_MAKE {
                        continue
                    }
                    f.named_values[*ptr_name] = f.named_values[*ptr_name].appending(v.args[0])
                    f.named_values[*len_name] = f.named_values[*len_name].appending(v.args[1])
                    to_delete = to_delete.appending(NamedVal { loc_index: i, val_index: j })
                }
            }
            t.is_slice() => {
                let (ptr_name, len_name, cap_name) = f.split_slice(name)
                new_names = maybe_append2(f, new_names, ptr_name, len_name)
                new_names = maybe_append(f, new_names, cap_name)
                for (j, v) in f.named_values[*name] {
                    if v.op != OP_SLICE_MAKE {
                        continue
                    }
                    f.named_values[*ptr_name] = f.named_values[*ptr_name].appending(v.args[0])
                    f.named_values[*len_name] = f.named_values[*len_name].appending(v.args[1])
                    f.named_values[*cap_name] = f.named_values[*cap_name].appending(v.args[2])
                    to_delete = to_delete.appending(NamedVal { loc_index: i, val_index: j })
                }
            }
            t.is_interface() => {
                let (type_name, data_name) = f.split_interface(name)
                new_names = maybe_append2(f, new_names, type_name, data_name)
                for (j, v) in f.named_values[*name] {
                    if v.op != OP_I_MAKE {
                        continue
                    }
                    f.named_values[*type_name] = f.named_values[*type_name].appending(v.args[0])
                    f.named_values[*data_name] = f.named_values[*data_name].appending(v.args[1])
                    to_delete = to_delete.appending(NamedVal { loc_index: i, val_index: j })
                }
            }
            t.is_float() => {
            }
            t.size() > f.config.reg_size and not t.is_simd() => {
                f.fatalf("undecomposed named type %s %v", name, t)
            }
        }
    }
    delete_named_vals(f, to_delete)
    f.names = f.names.extend(new_names)
}

//go:linkname maybe_append cmd/compile/internal/ssa.maybeAppend
function maybe_append(mutable f: &Func, ss: [&LocalSlot], s: &LocalSlot) -> [&LocalSlot] {
    {
        let (_, ok) = f.named_values[*s]
        if not ok {
            f.named_values[*s] = nil
            return ss.appending(s)
        }
    }
    return ss
}

//go:linkname maybe_append2 cmd/compile/internal/ssa.maybeAppend2
function maybe_append2(f: &Func, ss: [&LocalSlot], s1: &LocalSlot, s2: &LocalSlot) -> [&LocalSlot] {
    return maybe_append(f, maybe_append(f, ss, s1), s2)
}

//go:linkname decompose_builtin_phi cmd/compile/internal/ssa.decomposeBuiltinPhi
function decompose_builtin_phi(mutable v: &Value) {
    when {
        v.type.is_integer() and v.type.size() > v.block.func.config.reg_size => {
            decompose_int64_phi(v)
        }
        v.type.is_complex() => {
            decompose_complex_phi(v)
        }
        v.type.is_string() => {
            decompose_string_phi(v)
        }
        v.type.is_slice() => {
            decompose_slice_phi(v)
        }
        v.type.is_interface() => {
            decompose_interface_phi(v)
        }
        v.type.is_float() => {
        }
        v.type.size() > v.block.func.config.reg_size and not v.type.is_simd() => {
            v.fatalf("%v undecomposed type %v", v, v.type)
        }
    }
}

//go:linkname decompose_string_phi cmd/compile/internal/ssa.decomposeStringPhi
function decompose_string_phi(mutable v: &Value) {
    let types = &v.block.func.config.types
    let ptr_type = types.byte_ptr
    let len_type = types.int
    let mutable ptr = v.block.new_value0(v.pos, OP_PHI, ptr_type)
    let mutable len = v.block.new_value0(v.pos, OP_PHI, len_type)
    for a in v.args {
        ptr.add_arg(a.block.new_value1(v.pos, OP_STRING_PTR, ptr_type, a))
        len.add_arg(a.block.new_value1(v.pos, OP_STRING_LEN, len_type, a))
    }
    v.reset(OP_STRING_MAKE)
    v.add_arg(ptr)
    v.add_arg(len)
}

//go:linkname decompose_slice_phi cmd/compile/internal/ssa.decomposeSlicePhi
function decompose_slice_phi(mutable v: &Value) {
    let types = &v.block.func.config.types
    let ptr_type = v.type.elem().ptr_to()
    let len_type = types.int
    let mutable ptr = v.block.new_value0(v.pos, OP_PHI, ptr_type)
    let mutable len = v.block.new_value0(v.pos, OP_PHI, len_type)
    let mutable cap = v.block.new_value0(v.pos, OP_PHI, len_type)
    for a in v.args {
        ptr.add_arg(a.block.new_value1(v.pos, OP_SLICE_PTR, ptr_type, a))
        len.add_arg(a.block.new_value1(v.pos, OP_SLICE_LEN, len_type, a))
        cap.add_arg(a.block.new_value1(v.pos, OP_SLICE_CAP, len_type, a))
    }
    v.reset(OP_SLICE_MAKE)
    v.add_arg(ptr)
    v.add_arg(len)
    v.add_arg(cap)
}

//go:linkname decompose_int64_phi cmd/compile/internal/ssa.decomposeInt64Phi
function decompose_int64_phi(mutable v: &Value) {
    let cfgtypes = &v.block.func.config.types
    let mutable part_type: &types::Type = nil
    if v.type.is_signed() {
        part_type = cfgtypes.int32
    } else {
        part_type = cfgtypes.u_int32
    }
    let mutable hi = v.block.new_value0(v.pos, OP_PHI, part_type)
    let mutable lo = v.block.new_value0(v.pos, OP_PHI, cfgtypes.u_int32)
    for a in v.args {
        hi.add_arg(a.block.new_value1(v.pos, OP_INT64_HI, part_type, a))
        lo.add_arg(a.block.new_value1(v.pos, OP_INT64_LO, cfgtypes.u_int32, a))
    }
    v.reset(OP_INT64_MAKE)
    v.add_arg(hi)
    v.add_arg(lo)
}

//go:linkname decompose_complex_phi cmd/compile/internal/ssa.decomposeComplexPhi
function decompose_complex_phi(mutable v: &Value) {
    let cfgtypes = &v.block.func.config.types
    let mutable part_type: &types::Type = nil
    {
        let z = v.type.size()
        when z is {
            8 => {
                part_type = cfgtypes.float32
            }
            16 => {
                part_type = cfgtypes.float64
            }
            _ => {
                v.fatalf("decomposeComplexPhi: bad complex size %d", z)
            }
        }
    }
    let mutable real = v.block.new_value0(v.pos, OP_PHI, part_type)
    let mutable imag = v.block.new_value0(v.pos, OP_PHI, part_type)
    for a in v.args {
        real.add_arg(a.block.new_value1(v.pos, OP_COMPLEX_REAL, part_type, a))
        imag.add_arg(a.block.new_value1(v.pos, OP_COMPLEX_IMAG, part_type, a))
    }
    v.reset(OP_COMPLEX_MAKE)
    v.add_arg(real)
    v.add_arg(imag)
}

//go:linkname decompose_interface_phi cmd/compile/internal/ssa.decomposeInterfacePhi
function decompose_interface_phi(mutable v: &Value) {
    let uintptr_type = v.block.func.config.types.uintptr
    let ptr_type = v.block.func.config.types.byte_ptr
    let mutable itab = v.block.new_value0(v.pos, OP_PHI, uintptr_type)
    let mutable data = v.block.new_value0(v.pos, OP_PHI, ptr_type)
    for a in v.args {
        itab.add_arg(a.block.new_value1(v.pos, OP_I_TAB, uintptr_type, a))
        data.add_arg(a.block.new_value1(v.pos, OP_I_DATA, ptr_type, a))
    }
    v.reset(OP_I_MAKE)
    v.add_arg(itab)
    v.add_arg(data)
}

//go:linkname decompose_user cmd/compile/internal/ssa.decomposeUser
function decompose_user(mutable f: &Func) {
    for b in f.blocks {
        for v in b.values {
            if v.op != OP_PHI {
                continue
            }
            decompose_user_phi(v)
        }
    }
    let mutable i = 0
    let mutable new_names: [&LocalSlot] = nil
    for name in f.names {
        let mutable t = name.type
        when {
            is_struct_not_simd(t) => {
                new_names = decompose_user_struct_into(f, name, new_names)
            }
            t.is_array() => {
                new_names = decompose_user_array_into(f, name, new_names)
            }
            _ => {
                f.names[i] = name
                i += 1
            }
        }
    }
    f.names = f.names[..<i]
    f.names = f.names.extend(new_names)
}

//go:linkname decompose_user_array_into cmd/compile/internal/ssa.decomposeUserArrayInto
// decompose_user_array_into creates names for the element(s) of arrays referenced
// by name where possible, and appends those new names to slots, which is then
// returned.
function decompose_user_array_into(mutable f: &Func, name: &LocalSlot, slots: [&LocalSlot]) -> [&LocalSlot] {
    let mutable t = name.type
    if t.size() == 0 {
        return slots
    }
    if t.num_elem() != 1 {
        f.fatalf("array not of size 1")
    }
    let elem_name = f.split_array(name)
    let mutable keep: [&Value] = nil
    for v in f.named_values[*name] {
        if v.op != OP_ARRAY_MAKE1 {
            keep = keep.appending(v)
            continue
        }
        f.named_values[*elem_name] = f.named_values[*elem_name].appending(v.args[0])
    }
    if keep.length() == 0 {
        f.named_values.remove(*name)
    } else {
        f.named_values[*name] = keep
    }
    if t.elem().is_array() {
        return decompose_user_array_into(f, elem_name, slots)
    } else if is_struct_not_simd(t.elem()) {
        return decompose_user_struct_into(f, elem_name, slots)
    }
    return slots.appending(elem_name)
}

//go:linkname decompose_user_struct_into cmd/compile/internal/ssa.decomposeUserStructInto
// decompose_user_struct_into creates names for the fields(s) of structs referenced
// by name where possible, and appends those new names to slots, which is then
// returned.
function decompose_user_struct_into(mutable f: &Func, mutable name: &LocalSlot, mutable slots: [&LocalSlot]) -> [&LocalSlot] {
    let mutable fnames: [&LocalSlot] = []
    let mutable t = name.type
    let n = t.num_fields()
    {
        let mutable i = 0
        while i < n {
            let mutable fs = f.split_struct(name, i)
            fnames = fnames.appending(fs)
            if not fs.type.is_array() and not is_struct_not_simd(fs.type) {
                slots = maybe_append(f, slots, fs)
            }
            i += 1
        }
    }
    let mutable keep: [&Value] = nil
    for v in f.named_values[*name] {
        if v.op != OP_STRUCT_MAKE or v.args.length() != n {
            keep = keep.appending(v)
            continue
        }
        {
            let mutable i = 0
            while i < fnames.length() {
                f.named_values[*fnames[i]] = f.named_values[*fnames[i]].appending(v.args[i])
                i += 1
            }
        }
    }
    if keep.length() == 0 {
        f.named_values.remove(*name)
    } else {
        f.named_values[*name] = keep
    }
    {
        let mutable i = 0
        while i < n {
            if is_struct_not_simd(name.type.field_type(i)) {
                slots = decompose_user_struct_into(f, fnames[i], slots)
                f.named_values.remove(*fnames[i])
            } else if name.type.field_type(i).is_array() {
                slots = decompose_user_array_into(f, fnames[i], slots)
                f.named_values.remove(*fnames[i])
            }
            i += 1
        }
    }
    return slots
}

//go:linkname decompose_user_phi cmd/compile/internal/ssa.decomposeUserPhi
function decompose_user_phi(mutable v: &Value) {
    when {
        is_struct_not_simd(v.type) => {
            decompose_struct_phi(v)
        }
        v.type.is_array() => {
            decompose_array_phi(v)
        }
    }
}

//go:linkname decompose_struct_phi cmd/compile/internal/ssa.decomposeStructPhi
// decompose_struct_phi replaces phi-of-struct with structmake(phi-for-each-field),
// and then recursively decomposes the phis for each field.
function decompose_struct_phi(mutable v: &Value) {
    let mutable t = v.type
    if t.size() == 0 {
        v.reset(OP_EMPTY)
        return
    }
    let n = t.num_fields()
    let mutable fields = ([&Value])::with_capacity(MAX_STRUCT)
    {
        let mutable i = 0
        while i < n {
            fields = fields.appending(v.block.new_value0(v.pos, OP_PHI, t.field_type(i)))
            i += 1
        }
    }
    for a in v.args {
        {
            let mutable i = 0
            while i < n {
                fields[i].add_arg(a.block.new_value1_i(v.pos, OP_STRUCT_SELECT, t.field_type(i), i as int64, a))
                i += 1
            }
        }
    }
    v.reset(OP_STRUCT_MAKE)
    v.add_args(fields...)
    for f in fields {
        decompose_user_phi(f)
    }
}

//go:linkname decompose_array_phi cmd/compile/internal/ssa.decomposeArrayPhi
// decompose_array_phi replaces phi-of-array with arraymake(phi-of-array-element),
// and then recursively decomposes the element phi.
function decompose_array_phi(mutable v: &Value) {
    let mutable t = v.type
    if t.size() == 0 {
        v.reset(OP_EMPTY)
        return
    }
    if t.num_elem() != 1 {
        v.fatalf("SSAable array must have no more than 1 element")
    }
    let mutable elem = v.block.new_value0(v.pos, OP_PHI, t.elem())
    for a in v.args {
        elem.add_arg(a.block.new_value1_i(v.pos, OP_ARRAY_SELECT, t.elem(), 0, a))
    }
    v.reset(OP_ARRAY_MAKE1)
    v.add_arg(elem)
    decompose_user_phi(elem)
}

// MAX_STRUCT is the maximum number of fields a struct
// can have and still be SSAable.
export const MAX_STRUCT = 4

struct NamedVal {
    loc_index: integer,
    val_index: integer,
}

//go:linkname delete_named_vals cmd/compile/internal/ssa.deleteNamedVals
// delete_named_vals removes particular values with debugger names from f's naming data structures,
// removes all values with OpInvalid, and re-sorts the list of Names.
function delete_named_vals(mutable f: &Func, to_delete: [NamedVal]) {
    slices::sort_func(to_delete, function(a: NamedVal, b: NamedVal) -> integer {
        if a.loc_index != b.loc_index {
            return cmp::compare(b.loc_index, a.loc_index)
        }
        return cmp::compare(b.val_index, a.val_index)
    })
    for d in to_delete {
        let loc = f.names[d.loc_index]
        let mutable vals = f.named_values[*loc]
        let l = vals.length() - 1
        if l > 0 {
            vals[d.val_index] = vals[l]
        }
        vals[l] = nil
        f.named_values[*loc] = vals[..<l]
    }
    let mutable end = f.names.length()
    {
        let mutable i = f.names.length() - 1
        while i >= 0 {
            let loc = f.names[i]
            let mutable vals = f.named_values[*loc]
            let mutable last = vals.length()
            {
                let mutable j = vals.length() - 1
                while j >= 0 {
                    if vals[j].op == OP_INVALID {
                        last -= 1
                        vals[j] = vals[last]
                        vals[last] = nil
                    }
                    j -= 1
                }
            }
            if last < vals.length() {
                f.named_values[*loc] = vals[..<last]
            }
            if vals.length() == 0 {
                f.named_values.remove(*loc)
                end -= 1
                f.names[i] = f.names[end]
                f.names[end] = nil
            }
            i -= 1
        }
    }
    f.names = f.names[..<end]
}

//go:linkname is_struct_not_simd cmd/compile/internal/ssa.isStructNotSIMD
function is_struct_not_simd(mutable t: &types::Type) -> boolean {
    return t.is_struct() and not t.is_simd()
}
