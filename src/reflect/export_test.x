// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/export_test.go
module reflect

import internal.abi
import internal.goarch
import sync
import unsafe

//go:linkname make_ro reflect.MakeRO
// make_ro returns a copy of v with the read-only flag set.
export function make_ro(mutable v: Value) -> Value {
    v.flag |= FLAG_STICKY_RO
    return v
}

//go:linkname is_ro reflect.IsRO
// is_ro reports whether v's read-only flag is set.
export function is_ro(v: Value) -> boolean {
    return v.flag & FLAG_STICKY_RO != 0
}

//go:linkname call_gc reflect.CallGC
export let call_gc = &call_gc_inner

//go:linkname func_layout reflect.FuncLayout
// func_layout calls funcLayout and returns a subset of the results for testing.
// Bitmaps like stack, gc, inReg, and outReg are expanded such that each bit
// takes up one byte, so that writing out test cases is a little clearer.
// If ptrs is false, gc will be nil.
export function func_layout(t: Type, rcvr: Type) -> (Type, uintptr, uintptr, [byte], [byte], [byte], [byte], boolean) {
    let mutable frametype: Type = nil
    let mutable arg_size: uintptr = 0
    let mutable ret_offset: uintptr = 0
    let mutable stack: [byte] = nil
    let mutable gc: [byte] = nil
    let mutable in_reg: [byte] = nil
    let mutable out_reg: [byte] = nil
    let mutable ptrs: boolean = false
    let mutable ft: &abi::Type = nil
    let mutable abid = AbiDesc {}
    if rcvr != nil {
        (ft, _, abid) = func_layout_inner(t.common() as unsafe::Pointer as &FuncType, rcvr.common())
    } else {
        (ft, _, abid) = func_layout_inner(assert_as<&Rtype>(t) as unsafe::Pointer as &FuncType, nil)
    }
    arg_size = abid.stack_call_args_size
    ret_offset = abid.ret_offset
    frametype = to_type(ft)
    {
        let mutable i = 0 as uint32
        while i < abid.stack_ptrs.n {
            stack = stack.appending((abid.stack_ptrs.data[i / 8] >> (i % 8)) & 1)
            i += 1
        }
    }
    let bool2byte = function(b: boolean) -> byte {
        if b {
            return 1
        }
        return 0
    }
    {
        let mutable i = 0
        while i < int_arg_regs {
            in_reg = in_reg.appending(bool2byte(abid.in_reg_ptrs.get(i)))
            out_reg = out_reg.appending(bool2byte(abid.out_reg_ptrs.get(i)))
            i += 1
        }
    }
    ptrs = ft.pointers()
    if ptrs {
        let nptrs = ft.ptr_bytes / goarch::PTR_SIZE
        let gcdata = ft.gc_slice(0, (nptrs + 7) / 8)
        {
            let mutable i = 0 as uintptr
            while i < nptrs {
                gc = gc.appending((gcdata[i / 8] >> (i % 8)) & 1)
                i += 1
            }
        }
    }
    return (frametype, arg_size, ret_offset, stack, gc, in_reg, out_reg, ptrs)
}

//go:linkname type_links reflect.TypeLinks
export function type_links() -> [string] {
    let (first, rest) = compiled_typelinks()
    let mutable r: [string] = nil
    let add_types = function(types: [&abi::Type]) {
        for typ in types {
            r = r.appending(string_for(typ))
        }
    }
    add_types(first)
    for rt in rest {
        add_types(rt)
    }
    return r
}

//go:linkname gc_bits reflect.GCBits
export let gc_bits = gcbits

extern function gcbits(_: any) -> [byte]

export struct EmbedWithUnexpMeth {}

function (EmbedWithUnexpMeth).f() {
}

interface PinUnexpMeth {
    private function f()
}

//go:linkname pin_unexp_meth_i reflect.pinUnexpMethI
let pin_unexp_meth_i = EmbedWithUnexpMeth {} as PinUnexpMeth

//go:linkname first_method_name_bytes reflect.FirstMethodNameBytes
export function first_method_name_bytes(t: Type) -> &byte {
    _ = pin_unexp_meth_i
    let mutable ut = t.uncommon()
    if ut == nil {
        panic("type has no methods")
    }
    let m = ut.methods()[0]
    let mname = (assert_as<&Rtype>(t)).name_off(m.name)
    if *mname.data_checked(0, "name flag field") & (1 << 2) == 0 {
        panic("method name does not have pkgPath *string")
    }
    return mname.bytes
}

export struct OtherPkgFields {
    export other_exported: integer,
    other_unexported: integer,
}

//go:linkname is_exported reflect.IsExported
export function is_exported(t: Type) -> boolean {
    let mutable typ = assert_as<&Rtype>(t)
    let n = typ.name_off(typ.t.str)
    return n.is_exported()
}

//go:linkname resolve_reflect_name reflect.ResolveReflectName
export function resolve_reflect_name(s: string) {
    resolve_reflect_name_inner(new_name(s, "", false, false))
}

export struct Buffer {
    buf: [byte],
}

//go:linkname clear_layout_cache reflect.clearLayoutCache
function clear_layout_cache() {
    layout_cache = sync::Map {}
}

//go:linkname set_arg_regs reflect.SetArgRegs
export function set_arg_regs(ints: integer, floats: integer, float_size: uintptr) -> (integer, integer, uintptr) {
    let mutable old_ints: integer = 0
    let mutable old_floats: integer = 0
    let mutable old_float_size: uintptr = 0
    old_ints = int_arg_regs
    old_floats = float_arg_regs
    old_float_size = float_reg_size
    int_arg_regs = ints
    float_arg_regs = floats
    float_reg_size = float_size
    clear_layout_cache()
    return (old_ints, old_floats, old_float_size)
}

//go:linkname method_value_call_code_ptr reflect.MethodValueCallCodePtr
export let method_value_call_code_ptr = method_value_call_code_ptr_inner

//go:linkname internal_is_zero reflect.InternalIsZero
export let internal_is_zero = is_zero

//go:linkname is_regular_memory reflect.IsRegularMemory
export let is_regular_memory = is_regular_memory_inner

//go:linkname map_group_of reflect.MapGroupOf
export function map_group_of(x: Type, y: Type) -> Type {
    return group_of(x, y)
}
