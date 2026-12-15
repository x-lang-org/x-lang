// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/reflect/export_test.x
module reflect

import internal.abi
import internal.goarch
import sync
import unsafe
import iter

//x:linkname make_ro reflect.MakeRO
// make_ro returns a copy of v with the read-only flag set.
export function make_ro(mutable v: Value) -> Value {
    v.flag |= FLAG_STICKY_RO
    return v
}

//x:linkname is_ro reflect.IsRO
// is_ro reports whether v's read-only flag is set.
export function is_ro(v: Value) -> boolean {
    return v.flag & FLAG_STICKY_RO != 0
}

//x:linkname call_gc reflect.CallGC
export let call_gc = &call_gc_inner

//x:linkname func_layout reflect.FuncLayout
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

//x:linkname type_links reflect.TypeLinks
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

//x:linkname gc_bits reflect.GCBits
export let gc_bits = gcbits

extern function gcbits(_: any) -> [byte]

export struct EmbedWithUnexpMeth {}

function (EmbedWithUnexpMeth).f() {
}

interface PinUnexpMeth {
    private function f()
}

//x:linkname pin_unexp_meth_i reflect.pinUnexpMethI
let pin_unexp_meth_i = EmbedWithUnexpMeth {} as PinUnexpMeth

//x:linkname first_method_name_bytes reflect.FirstMethodNameBytes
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

//x:linkname is_exported reflect.IsExported
export function is_exported(t: Type) -> boolean {
    let mutable typ = assert_as<&Rtype>(t)
    let n = typ.name_off(typ.t.str)
    return n.is_exported()
}

//x:linkname resolve_reflect_name reflect.ResolveReflectName
export function resolve_reflect_name(s: string) {
    resolve_reflect_name_inner(new_name(s, "", false, false))
}

export struct Buffer {
    buf: [byte],
}

//x:linkname clear_layout_cache reflect.clearLayoutCache
function clear_layout_cache() {
    layout_cache = sync::Map {}
}

//x:linkname set_arg_regs reflect.SetArgRegs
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

//x:linkname method_value_call_code_ptr reflect.MethodValueCallCodePtr
export let method_value_call_code_ptr = method_value_call_code_ptr_inner

//x:linkname internal_is_zero reflect.InternalIsZero
export let internal_is_zero = is_zero

//x:linkname is_regular_memory reflect.IsRegularMemory
export let is_regular_memory = is_regular_memory_inner

//x:linkname map_group_of reflect.MapGroupOf
export function map_group_of(x: Type, y: Type) -> Type {
    return group_of(x, y)
}

export struct Issue80332ZeroLen {
    export type: Type,
}

export function (self_recv: Issue80332ZeroLen).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332ZeroLen).assignable_to(u: Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332ZeroLen).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332ZeroLen).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332ZeroLen).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332ZeroLen).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Issue80332ZeroLen).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332ZeroLen).convertible_to(u: Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332ZeroLen).elem() -> Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332ZeroLen).field(i: integer) -> StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332ZeroLen).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332ZeroLen).field_by_index(index: [integer]) -> StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332ZeroLen).field_by_name(name: string) -> (StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332ZeroLen).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332ZeroLen).fields() -> iter::Seq<StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332ZeroLen).implements(u: Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332ZeroLen).in(i: integer) -> Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332ZeroLen).ins() -> iter::Seq<Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332ZeroLen).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332ZeroLen).key() -> Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332ZeroLen).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: Issue80332ZeroLen).method(p_0: integer) -> Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332ZeroLen).method_by_name(p_0: string) -> (Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332ZeroLen).methods() -> iter::Seq<Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332ZeroLen).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332ZeroLen).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332ZeroLen).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332ZeroLen).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332ZeroLen).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332ZeroLen).out(i: integer) -> Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332ZeroLen).outs() -> iter::Seq<Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332ZeroLen).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332ZeroLen).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332ZeroLen).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332ZeroLen).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332ZeroLen).string() -> string {
    return self_recv.type.string()
}

function (self_recv: Issue80332ZeroLen).common() -> &abi::Type {
    return self_recv.type.common()
}

function (self_recv: Issue80332ZeroLen).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export function (z: Issue80332ZeroLen).len() -> integer {
    return 0
}

export struct Issue80332FakeChan {
    export type: Type,
}

export function (self_recv: Issue80332FakeChan).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332FakeChan).assignable_to(u: Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332FakeChan).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332FakeChan).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332FakeChan).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332FakeChan).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332FakeChan).convertible_to(u: Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332FakeChan).elem() -> Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332FakeChan).field(i: integer) -> StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332FakeChan).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332FakeChan).field_by_index(index: [integer]) -> StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332FakeChan).field_by_name(name: string) -> (StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332FakeChan).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332FakeChan).fields() -> iter::Seq<StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332FakeChan).implements(u: Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332FakeChan).in(i: integer) -> Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332FakeChan).ins() -> iter::Seq<Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332FakeChan).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332FakeChan).key() -> Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332FakeChan).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: Issue80332FakeChan).method(p_0: integer) -> Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332FakeChan).method_by_name(p_0: string) -> (Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332FakeChan).methods() -> iter::Seq<Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332FakeChan).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332FakeChan).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332FakeChan).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332FakeChan).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332FakeChan).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332FakeChan).out(i: integer) -> Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332FakeChan).outs() -> iter::Seq<Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332FakeChan).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332FakeChan).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332FakeChan).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332FakeChan).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332FakeChan).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332FakeChan).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332FakeChan).string() -> string {
    return self_recv.type.string()
}

function (self_recv: Issue80332FakeChan).common() -> &abi::Type {
    return self_recv.type.common()
}

function (self_recv: Issue80332FakeChan).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export function (c: Issue80332FakeChan).kind() -> Kind {
    return CHAN
}

export function (c: Issue80332FakeChan).chan_dir() -> ChanDir {
    return BOTH_DIR
}

export struct Issue80332FakeMap {
    export type: Type,
}

export function (self_recv: Issue80332FakeMap).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Issue80332FakeMap).assignable_to(u: Type) -> boolean {
    return self_recv.type.assignable_to(u)
}

export function (self_recv: Issue80332FakeMap).bits() -> integer {
    return self_recv.type.bits()
}

export function (self_recv: Issue80332FakeMap).can_seq() -> boolean {
    return self_recv.type.can_seq()
}

export function (self_recv: Issue80332FakeMap).can_seq2() -> boolean {
    return self_recv.type.can_seq2()
}

export function (self_recv: Issue80332FakeMap).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Issue80332FakeMap).comparable() -> boolean {
    return self_recv.type.comparable()
}

export function (self_recv: Issue80332FakeMap).convertible_to(u: Type) -> boolean {
    return self_recv.type.convertible_to(u)
}

export function (self_recv: Issue80332FakeMap).elem() -> Type {
    return self_recv.type.elem()
}

export function (self_recv: Issue80332FakeMap).field(i: integer) -> StructField {
    return self_recv.type.field(i)
}

export function (self_recv: Issue80332FakeMap).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Issue80332FakeMap).field_by_index(index: [integer]) -> StructField {
    return self_recv.type.field_by_index(index)
}

export function (self_recv: Issue80332FakeMap).field_by_name(name: string) -> (StructField, boolean) {
    return self_recv.type.field_by_name(name)
}

export function (self_recv: Issue80332FakeMap).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    return self_recv.type.field_by_name_func(match)
}

export function (self_recv: Issue80332FakeMap).fields() -> iter::Seq<StructField> {
    return self_recv.type.fields()
}

export function (self_recv: Issue80332FakeMap).implements(u: Type) -> boolean {
    return self_recv.type.implements(u)
}

export function (self_recv: Issue80332FakeMap).in(i: integer) -> Type {
    return self_recv.type.in(i)
}

export function (self_recv: Issue80332FakeMap).ins() -> iter::Seq<Type> {
    return self_recv.type.ins()
}

export function (self_recv: Issue80332FakeMap).is_variadic() -> boolean {
    return self_recv.type.is_variadic()
}

export function (self_recv: Issue80332FakeMap).key() -> Type {
    return self_recv.type.key()
}

export function (self_recv: Issue80332FakeMap).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: Issue80332FakeMap).method(p_0: integer) -> Method {
    return self_recv.type.method(p_0)
}

export function (self_recv: Issue80332FakeMap).method_by_name(p_0: string) -> (Method, boolean) {
    return self_recv.type.method_by_name(p_0)
}

export function (self_recv: Issue80332FakeMap).methods() -> iter::Seq<Method> {
    return self_recv.type.methods()
}

export function (self_recv: Issue80332FakeMap).name() -> string {
    return self_recv.type.name()
}

export function (self_recv: Issue80332FakeMap).num_field() -> integer {
    return self_recv.type.num_field()
}

export function (self_recv: Issue80332FakeMap).num_in() -> integer {
    return self_recv.type.num_in()
}

export function (self_recv: Issue80332FakeMap).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: Issue80332FakeMap).num_out() -> integer {
    return self_recv.type.num_out()
}

export function (self_recv: Issue80332FakeMap).out(i: integer) -> Type {
    return self_recv.type.out(i)
}

export function (self_recv: Issue80332FakeMap).outs() -> iter::Seq<Type> {
    return self_recv.type.outs()
}

export function (self_recv: Issue80332FakeMap).overflow_complex(x: complex64) -> boolean {
    return self_recv.type.overflow_complex(x)
}

export function (self_recv: Issue80332FakeMap).overflow_float(x: float) -> boolean {
    return self_recv.type.overflow_float(x)
}

export function (self_recv: Issue80332FakeMap).overflow_int(x: int64) -> boolean {
    return self_recv.type.overflow_int(x)
}

export function (self_recv: Issue80332FakeMap).overflow_uint(x: uint64) -> boolean {
    return self_recv.type.overflow_uint(x)
}

export function (self_recv: Issue80332FakeMap).pkg_path() -> string {
    return self_recv.type.pkg_path()
}

export function (self_recv: Issue80332FakeMap).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Issue80332FakeMap).string() -> string {
    return self_recv.type.string()
}

function (self_recv: Issue80332FakeMap).common() -> &abi::Type {
    return self_recv.type.common()
}

function (self_recv: Issue80332FakeMap).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export function (m: Issue80332FakeMap).kind() -> Kind {
    return MAP
}
