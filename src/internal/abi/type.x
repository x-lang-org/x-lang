// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/abi/type.x
module abi

import internal.goarch
import unsafe

// Type is the runtime representation of a Go type.
// Be careful about accessing this type at build time, as the version
// of this type in the compiler/linker may not have the same layout
// as the version in the target binary, due to pointer width
// differences and any experiments. Use cmd/compile/internal/rttype
// or the functions in compiletype.go to access this type instead.
// (TODO: this admonition applies to every type in this package.
// Put it in some shared location?)
export struct Type {
    export size_: uintptr,
    export ptr_bytes: uintptr,
    export hash: uint32,
    export t_flag: TFlag,
    export align_: uint8,
    export field_align_: uint8,
    export kind_: Kind,
    export equal: (unsafe::Pointer, unsafe::Pointer) -> boolean,
    export gc_data: &byte,
    export str: NameOff,
    export ptr_to_this: TypeOff,
}

// A Kind represents the specific kind of type that a Type represents.
// The zero Kind is not a valid kind.
export type Kind = uint8

export const INVALID: Kind = 0

export const BOOL: Kind = 1

export const INT: Kind = 2

export const INT8: Kind = 3

export const INT16: Kind = 4

export const INT32: Kind = 5

export const INT64: Kind = 6

export const UINT: Kind = 7

export const UINT8: Kind = 8

export const UINT16: Kind = 9

export const UINT32: Kind = 10

export const UINT64: Kind = 11

export const UINTPTR: Kind = 12

export const FLOAT32: Kind = 13

export const FLOAT64: Kind = 14

export const COMPLEX64: Kind = 15

export const COMPLEX128: Kind = 16

export const ARRAY: Kind = 17

export const CHAN: Kind = 18

export const FUNC: Kind = 19

export const INTERFACE: Kind = 20

export const MAP: Kind = 21

export const POINTER: Kind = 22

export const SLICE: Kind = 23

export const STRING: Kind = 24

export const STRUCT: Kind = 25

export const UNSAFE_POINTER: Kind = 26

// TFlag is used by a Type to signal what extra type information is
// available in the memory directly following the Type value.
export type TFlag = uint8

// T_FLAG_UNCOMMON means that there is a data with a type, UncommonType,
// just beyond the shared-per-type common data.  That is, the data
// for struct types will store their UncommonType at one offset, the
// data for interface types will store their UncommonType at a different
// offset.  UncommonType is always accessed via a pointer that is computed
// using trust-us-we-are-the-implementors pointer arithmetic.
// For example, if t.Kind() == Struct and t.tflag&TFlagUncommon != 0,
// then t has UncommonType data and it can be accessed as:
// type structTypeUncommon struct {
// structType
// u UncommonType
// }
// u := &(*structTypeUncommon)(unsafe.Pointer(t)).u
export const T_FLAG_UNCOMMON: TFlag = 1 << 0

// T_FLAG_EXTRA_STAR means the name in the str field has an
// extraneous '*' prefix. This is because for most types T in
// a program, the type *T also exists and reusing the str data
// saves binary size.
export const T_FLAG_EXTRA_STAR: TFlag = 1 << 1

// T_FLAG_NAMED means the type has a name.
export const T_FLAG_NAMED: TFlag = 1 << 2

// T_FLAG_REGULAR_MEMORY means that equal and hash functions can treat
// this type as a single region of t.size bytes.
export const T_FLAG_REGULAR_MEMORY: TFlag = 1 << 3

// T_FLAG_GC_MASK_ON_DEMAND means that the GC pointer bitmask will be
// computed on demand at runtime instead of being precomputed at
// compile time. If this flag is set, the GCData field effectively
// has type **byte instead of *byte. The runtime will store a
// pointer to the GC pointer bitmask in *GCData.
export const T_FLAG_GC_MASK_ON_DEMAND: TFlag = 1 << 4

// T_FLAG_DIRECT_IFACE means that a value of this type is stored directly
// in the data field of an interface, instead of indirectly.
// This flag is just a cached computation of Size_ == PtrBytes == goarch.PtrSize.
export const T_FLAG_DIRECT_IFACE: TFlag = 1 << 5

// Leaving this breadcrumb behind for dlv. It should not be used, and no
// Kind should be big enough to set this bit.
export const KIND_DIRECT_IFACE: Kind = 1 << 5

// NameOff is the offset to a name from moduledata.types.  See resolveNameOff in runtime.
export type NameOff = int32

// TypeOff is the offset to a type from moduledata.types.  See resolveTypeOff in runtime.
export type TypeOff = int32

// TextOff is an offset from the top of a text section.  See (rtype).textOff in runtime.
export type TextOff = int32

// Kind.string returns the name of k.
export function (k: Kind).string() -> string {
    if k as integer < kind_names.length() {
        return kind_names[k]
    }
    return kind_names[0]
}

//x:linkname kind_names internal/abi.kindNames
let kind_names = [
    "invalid", "bool", "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16",
    "uint32", "uint64", "uintptr", "float32", "float64", "complex64", "complex128", "array",
    "chan", "func", "interface", "map", "ptr", "slice", "string", "struct", "unsafe.Pointer"
]

//x:linkname type_of internal/abi.TypeOf
// type_of returns the abi.Type of some value.
export function type_of(mutable a: any) -> &Type {
    let eface = *((&a) as unsafe::Pointer as &EmptyInterface)
    return no_escape(eface.type as unsafe::Pointer) as &Type
}

// type_for returns the abi.Type for a type parameter.
export function type_for<T>() -> &Type {
    return (type_of(nil as &T) as unsafe::Pointer as &PtrType).elem
}

export function (t: &Type).kind() -> Kind {
    return t.kind_
}

export function (t: &Type).has_name() -> boolean {
    return t.t_flag & T_FLAG_NAMED != 0
}

// Type.pointers reports whether t contains pointers.
export function (t: &Type).pointers() -> boolean {
    return t.ptr_bytes != 0
}

// Type.is_direct_iface reports whether t is stored directly in an interface value.
export function (t: &Type).is_direct_iface() -> boolean {
    return t.t_flag & T_FLAG_DIRECT_IFACE != 0
}

export function (t: &Type).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    if t.t_flag & T_FLAG_GC_MASK_ON_DEMAND != 0 {
        panic("GcSlice can't handle on-demand gcdata types")
    }
    return unsafe::slice(t.gc_data, end as integer)[begin..]
}

// Method on non-interface type
export struct Method {
    export name: NameOff,
    export mtyp: TypeOff,
    export ifn: TextOff,
    export tfn: TextOff,
}

// UncommonType is present only for defined types or types with methods
// (if T is a defined type, the uncommonTypes for T and *T have methods).
// Using a pointer to this struct reduces the overall size required
// to describe a non-defined type with no methods.
export struct UncommonType {
    export pkg_path: NameOff,
    export mcount: uint16,
    export xcount: uint16,
    export moff: uint32,
    _: uint32,
}

export function (t: &UncommonType).methods() -> [Method] {
    if t.mcount == 0 {
        return nil
    }
    return (add_checked(t as unsafe::Pointer, t.moff as uintptr, "t.mcount > 0") as &[Method; 1 << 16])[..<t.mcount].clip()
}

export function (t: &UncommonType).exported_methods() -> [Method] {
    if t.xcount == 0 {
        return nil
    }
    return (add_checked(t as unsafe::Pointer, t.moff as uintptr, "t.xcount > 0") as &[Method; 1 << 16])[..<t.xcount].clip()
}

//x:linkname add_checked internal/abi.addChecked
// add_checked returns p+x.
// The whySafe string is ignored, so that the function still inlines
// as efficiently as p+x, but all call sites should use the string to
// record why the addition is safe, which is to say why the addition
// does not cause x to advance to the very end of p's allocation
// and therefore point incorrectly at the next block in memory.
function add_checked(p: unsafe::Pointer, x: uintptr, why_safe: string) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

// Imethod represents a method on an interface type
export struct Imethod {
    export name: NameOff,
    export typ: TypeOff,
}

// ArrayType represents a fixed array type.
export struct ArrayType {
    export type: Type,
    export elem: &Type,
    export slice: &Type,
    export len: uintptr,
}

export function (self_recv: &ArrayType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &ArrayType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &ArrayType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &ArrayType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &ArrayType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &ArrayType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &ArrayType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &ArrayType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &ArrayType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &ArrayType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &ArrayType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &ArrayType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &ArrayType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &ArrayType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &ArrayType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &ArrayType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &ArrayType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &ArrayType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &ArrayType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &ArrayType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &ArrayType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &ArrayType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &ArrayType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

// Type.len returns the length of t if t is an array type, otherwise 0
export function (mutable t: &Type).len() -> integer {
    if t.kind() == ARRAY {
        return (t as unsafe::Pointer as &ArrayType).len as integer
    }
    return 0
}

export function (t: &Type).common() -> &Type {
    return t
}

export type ChanDir = integer

export const RECV_DIR: ChanDir = 1

export const SEND_DIR: ChanDir = 2

export const BOTH_DIR = RECV_DIR | SEND_DIR

export const INVALID_DIR: ChanDir = 0

// ChanType represents a channel type
export struct ChanType {
    export type: Type,
    export elem: &Type,
    export dir: ChanDir,
}

export function (self_recv: &ChanType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &ChanType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &ChanType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &ChanType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &ChanType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &ChanType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &ChanType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &ChanType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &ChanType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &ChanType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &ChanType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &ChanType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &ChanType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &ChanType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &ChanType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &ChanType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &ChanType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &ChanType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &ChanType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &ChanType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &ChanType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &ChanType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &ChanType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &ChanType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

struct StructTypeUncommon {
    export struct_type: StructType,
    u: UncommonType,
}

export function (self_recv: &StructTypeUncommon).align() -> integer {
    return self_recv.struct_type.type.align()
}

export function (self_recv: &StructTypeUncommon).array_type() -> &ArrayType {
    return self_recv.struct_type.type.array_type()
}

export function (self_recv: &StructTypeUncommon).chan_dir() -> ChanDir {
    return self_recv.struct_type.type.chan_dir()
}

export function (self_recv: &StructTypeUncommon).chan_type() -> &ChanType {
    return self_recv.struct_type.type.chan_type()
}

export function (self_recv: &StructTypeUncommon).common() -> &Type {
    return self_recv.struct_type.type.common()
}

export function (self_recv: &StructTypeUncommon).descriptor_size() -> integer {
    return self_recv.struct_type.type.descriptor_size()
}

export function (self_recv: &StructTypeUncommon).elem() -> &Type {
    return self_recv.struct_type.type.elem()
}

export function (self_recv: &StructTypeUncommon).exported_methods() -> [Method] {
    return self_recv.struct_type.type.exported_methods()
}

export function (self_recv: &StructTypeUncommon).field_align() -> integer {
    return self_recv.struct_type.type.field_align()
}

export function (self_recv: &StructTypeUncommon).func_type() -> &FuncType {
    return self_recv.struct_type.type.func_type()
}

export function (self_recv: &StructTypeUncommon).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.struct_type.type.gc_slice(begin, end)
}

export function (self_recv: &StructTypeUncommon).has_name() -> boolean {
    return self_recv.struct_type.type.has_name()
}

export function (self_recv: &StructTypeUncommon).interface_type() -> &InterfaceType {
    return self_recv.struct_type.type.interface_type()
}

export function (self_recv: &StructTypeUncommon).is_direct_iface() -> boolean {
    return self_recv.struct_type.type.is_direct_iface()
}

export function (self_recv: &StructTypeUncommon).key() -> &Type {
    return self_recv.struct_type.type.key()
}

export function (self_recv: &StructTypeUncommon).kind() -> Kind {
    return self_recv.struct_type.type.kind()
}

export function (self_recv: &StructTypeUncommon).len() -> integer {
    return self_recv.struct_type.type.len()
}

export function (self_recv: &StructTypeUncommon).map_type() -> &MapType {
    return self_recv.struct_type.type.map_type()
}

export function (self_recv: &StructTypeUncommon).num_method() -> integer {
    return self_recv.struct_type.type.num_method()
}

export function (self_recv: &StructTypeUncommon).pointer_type() -> &PtrType {
    return self_recv.struct_type.type.pointer_type()
}

export function (self_recv: &StructTypeUncommon).pointers() -> boolean {
    return self_recv.struct_type.type.pointers()
}

export function (self_recv: &StructTypeUncommon).size() -> uintptr {
    return self_recv.struct_type.type.size()
}

export function (self_recv: &StructTypeUncommon).slice_type() -> &SliceType {
    return self_recv.struct_type.type.slice_type()
}

export function (self_recv: &StructTypeUncommon).uncommon() -> &UncommonType {
    return self_recv.struct_type.type.uncommon()
}

function (self_recv: &StructTypeUncommon).descriptor_sizes() -> (integer, integer) {
    return self_recv.struct_type.descriptor_sizes()
}

// Type.chan_dir returns the direction of t if t is a channel type, otherwise InvalidDir (0).
export function (mutable t: &Type).chan_dir() -> ChanDir {
    if t.kind() == CHAN {
        let ch = t as unsafe::Pointer as &ChanType
        return ch.dir
    }
    return INVALID_DIR
}

// Type.uncommon returns a pointer to T's "uncommon" data if there is any, otherwise nil
export function (mutable t: &Type).uncommon() -> &UncommonType {
    if t.t_flag & T_FLAG_UNCOMMON == 0 {
        return nil
    }
    when t.kind() is {
        STRUCT => {
            return &(t as unsafe::Pointer as &StructTypeUncommon).u
        }
        POINTER => {
            return &(t as unsafe::Pointer as &U_type_0).u
        }
        FUNC => {
            return &(t as unsafe::Pointer as &U_type_1).u
        }
        SLICE => {
            return &(t as unsafe::Pointer as &U_type_2).u
        }
        ARRAY => {
            return &(t as unsafe::Pointer as &U_type_3).u
        }
        CHAN => {
            return &(t as unsafe::Pointer as &U_type_4).u
        }
        MAP => {
            return &(t as unsafe::Pointer as &U_type_5).u
        }
        INTERFACE => {
            return &(t as unsafe::Pointer as &U_type_6).u
        }
        _ => {
            return &(t as unsafe::Pointer as &U_type_7).u
        }
    }
}

// Type.elem returns the element type for t if t is an array, channel, map, pointer, or slice, otherwise nil.
export function (mutable t: &Type).elem() -> &Type {
    when t.kind() is {
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            return tt.elem
        }
        CHAN => {
            let tt = t as unsafe::Pointer as &ChanType
            return tt.elem
        }
        MAP => {
            let tt = t as unsafe::Pointer as &MapType
            return tt.elem
        }
        POINTER => {
            let tt = t as unsafe::Pointer as &PtrType
            return tt.elem
        }
        SLICE => {
            let tt = t as unsafe::Pointer as &SliceType
            return tt.elem
        }
    }
    return nil
}

// Type.struct_type returns t cast to a *StructType, or nil if its tag does not match.
export function (mutable t: &Type).struct_type() -> &StructType {
    if t.kind() != STRUCT {
        return nil
    }
    return t as unsafe::Pointer as &StructType
}

// Type.map_type returns t cast to a *MapType, or nil if its tag does not match.
export function (mutable t: &Type).map_type() -> &MapType {
    if t.kind() != MAP {
        return nil
    }
    return t as unsafe::Pointer as &MapType
}

// Type.pointer_type returns t cast to a *PtrType, or nil if its tag does not match.
export function (mutable t: &Type).pointer_type() -> &PtrType {
    if t.kind() != POINTER {
        return nil
    }
    return t as unsafe::Pointer as &PtrType
}

// Type.slice_type returns t cast to a *SliceType, or nil if its tag does not match.
export function (mutable t: &Type).slice_type() -> &SliceType {
    if t.kind() != SLICE {
        return nil
    }
    return t as unsafe::Pointer as &SliceType
}

// Type.array_type returns t cast to a *ArrayType, or nil if its tag does not match.
export function (mutable t: &Type).array_type() -> &ArrayType {
    if t.kind() != ARRAY {
        return nil
    }
    return t as unsafe::Pointer as &ArrayType
}

// Type.chan_type returns t cast to a *ChanType, or nil if its tag does not match.
export function (mutable t: &Type).chan_type() -> &ChanType {
    if t.kind() != CHAN {
        return nil
    }
    return t as unsafe::Pointer as &ChanType
}

// Type.func_type returns t cast to a *FuncType, or nil if its tag does not match.
export function (mutable t: &Type).func_type() -> &FuncType {
    if t.kind() != FUNC {
        return nil
    }
    return t as unsafe::Pointer as &FuncType
}

// Type.interface_type returns t cast to a *InterfaceType, or nil if its tag does not match.
export function (mutable t: &Type).interface_type() -> &InterfaceType {
    if t.kind() != INTERFACE {
        return nil
    }
    return t as unsafe::Pointer as &InterfaceType
}

// Type.size returns the size of data with type t.
export function (t: &Type).size() -> uintptr {
    return t.size_
}

// Type.align returns the alignment of data with type t.
export function (t: &Type).align() -> integer {
    return t.align_ as integer
}

export function (t: &Type).field_align() -> integer {
    return t.field_align_ as integer
}

export struct InterfaceType {
    export type: Type,
    export pkg_path: Name,
    export methods: [Imethod],
}

export function (self_recv: &InterfaceType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &InterfaceType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &InterfaceType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &InterfaceType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &InterfaceType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &InterfaceType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &InterfaceType).elem() -> &Type {
    return self_recv.type.elem()
}

export function (self_recv: &InterfaceType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &InterfaceType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &InterfaceType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &InterfaceType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &InterfaceType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &InterfaceType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &InterfaceType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &InterfaceType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &InterfaceType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &InterfaceType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &InterfaceType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &InterfaceType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &InterfaceType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &InterfaceType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &InterfaceType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &InterfaceType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &InterfaceType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export function (mutable t: &Type).exported_methods() -> [Method] {
    let mutable ut = t.uncommon()
    if ut == nil {
        return nil
    }
    return ut.exported_methods()
}

export function (mutable t: &Type).num_method() -> integer {
    if t.kind() == INTERFACE {
        let mutable tt = t as unsafe::Pointer as &InterfaceType
        return tt.num_method()
    }
    return t.exported_methods().length()
}

// InterfaceType.num_method returns the number of interface methods in the type's method set.
export function (t: &InterfaceType).num_method() -> integer {
    return t.methods.length()
}

export function (mutable t: &Type).key() -> &Type {
    if t.kind() == MAP {
        return (t as unsafe::Pointer as &MapType).key
    }
    return nil
}

export struct SliceType {
    export type: Type,
    export elem: &Type,
}

export function (self_recv: &SliceType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &SliceType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &SliceType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &SliceType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &SliceType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &SliceType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &SliceType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &SliceType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &SliceType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &SliceType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &SliceType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &SliceType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &SliceType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &SliceType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &SliceType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &SliceType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &SliceType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &SliceType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &SliceType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &SliceType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &SliceType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &SliceType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &SliceType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &SliceType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

// FuncType represents a function type.
// A *Type for each in and out parameter is stored in an array that
// directly follows the funcType (and possibly its uncommonType). So
// a function type with one method, one input, and one output is:
// struct {
// funcType
// uncommonType
// [2]*rtype    // [0] is in, [1] is out
// }
export struct FuncType {
    export type: Type,
    export in_count: uint16,
    export out_count: uint16,
}

export function (self_recv: &FuncType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &FuncType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &FuncType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &FuncType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &FuncType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &FuncType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &FuncType).elem() -> &Type {
    return self_recv.type.elem()
}

export function (self_recv: &FuncType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &FuncType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &FuncType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &FuncType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &FuncType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &FuncType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &FuncType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &FuncType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &FuncType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &FuncType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &FuncType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &FuncType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &FuncType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &FuncType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &FuncType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &FuncType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &FuncType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &FuncType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export function (mutable t: &FuncType).in(i: integer) -> &Type {
    return t.in_slice()[i]
}

export function (t: &FuncType).num_in() -> integer {
    return t.in_count as integer
}

export function (t: &FuncType).num_out() -> integer {
    return (t.out_count & ((1 << 15) - 1)) as integer
}

export function (mutable t: &FuncType).out(i: integer) -> &Type {
    return t.out_slice()[i]
}

export function (t: &FuncType).in_slice() -> [&Type] {
    let mutable uadd = unsafe::sizeof(*t)
    if t.type.t_flag & T_FLAG_UNCOMMON != 0 {
        uadd += unsafe::sizeof(UncommonType {})
    }
    if t.in_count == 0 {
        return nil
    }
    return (add_checked(t as unsafe::Pointer, uadd, "t.inCount > 0") as &[&Type; 1 << 16])[..<t.in_count].clip()
}

export function (mutable t: &FuncType).out_slice() -> [&Type] {
    let out_count = t.num_out() as uint16
    if out_count == 0 {
        return nil
    }
    let mutable uadd = unsafe::sizeof(*t)
    if t.type.t_flag & T_FLAG_UNCOMMON != 0 {
        uadd += unsafe::sizeof(UncommonType {})
    }
    return (add_checked(t as unsafe::Pointer, uadd, "outCount > 0") as &[&Type; 1 << 17])[t.in_count..<t.in_count + out_count].clip()
}

export function (t: &FuncType).is_variadic() -> boolean {
    return t.out_count & (1 << 15) != 0
}

export struct PtrType {
    export type: Type,
    export elem: &Type,
}

export function (self_recv: &PtrType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &PtrType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &PtrType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &PtrType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &PtrType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &PtrType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &PtrType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &PtrType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &PtrType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &PtrType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &PtrType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &PtrType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &PtrType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &PtrType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &PtrType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &PtrType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &PtrType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &PtrType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &PtrType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &PtrType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &PtrType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &PtrType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &PtrType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &PtrType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export struct StructField {
    export name: Name,
    export typ: &Type,
    export offset: uintptr,
}

export function (f: &StructField).embedded() -> boolean {
    return f.name.is_embedded()
}

export struct StructType {
    export type: Type,
    export pkg_path: Name,
    export fields: [StructField],
}

export function (self_recv: &StructType).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &StructType).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &StructType).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &StructType).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &StructType).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &StructType).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &StructType).elem() -> &Type {
    return self_recv.type.elem()
}

export function (self_recv: &StructType).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &StructType).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &StructType).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &StructType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &StructType).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &StructType).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &StructType).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &StructType).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &StructType).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &StructType).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &StructType).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &StructType).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &StructType).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &StructType).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &StructType).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &StructType).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &StructType).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &StructType).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}

export struct Name {
    export bytes: &byte,
}

// Name.data_checked does pointer arithmetic on n's Bytes, and that arithmetic is asserted to
// be safe for the reason in whySafe (which can appear in a backtrace, etc.)
export function (n: Name).data_checked(off: integer, why_safe: string) -> &byte {
    return add_checked(n.bytes as unsafe::Pointer, off as uintptr, why_safe) as &byte
}

// Name.data does pointer arithmetic on n's Bytes, and that arithmetic is asserted to
// be safe because the runtime made the call (other packages use DataChecked)
export function (n: Name).data(off: integer) -> &byte {
    return add_checked(n.bytes as unsafe::Pointer, off as uintptr, "the runtime doesn't need to give you a reason") as &byte
}

// Name.is_exported returns "is n exported?"
export function (n: Name).is_exported() -> boolean {
    return *n.bytes & (1 << 0) != 0
}

// Name.has_tag returns true iff there is tag data following this name
export function (n: Name).has_tag() -> boolean {
    return *n.bytes & (1 << 1) != 0
}

// Name.is_embedded returns true iff n is embedded (an anonymous field).
export function (n: Name).is_embedded() -> boolean {
    return *n.bytes & (1 << 3) != 0
}

// Name.read_varint parses a varint as encoded by encoding/binary.
// It returns the number of encoded bytes and the encoded value.
export function (n: Name).read_varint(off: integer) -> (integer, integer) {
    let mutable v = 0
    {
        let mutable i = 0
        loop {
            let x = *n.data_checked(off + i, "read varint")
            v += ((x & 0x7f) as integer) << (7 * i)
            if x & 0x80 == 0 {
                return (i + 1, v)
            }
            i += 1
        }
    }
}

// Name.is_blank indicates whether n is "_".
export function (n: Name).is_blank() -> boolean {
    if n.bytes == nil {
        return false
    }
    let (_, l) = n.read_varint(1)
    return l == 1 and *n.data(2) == '_'
}

//x:linkname write_varint internal/abi.writeVarint
// write_varint writes n to buf in varint form. Returns the
// number of bytes written. n must be nonnegative.
// Writes at most 10 bytes.
function write_varint(mutable buf: [byte], mutable n: integer) -> integer {
    {
        let mutable i = 0
        loop {
            let b = (n & 0x7f) as byte
            n >>= 7
            if n == 0 {
                buf[i] = b
                return i + 1
            }
            buf[i] = b | 0x80
            i += 1
        }
    }
}

// Name.name returns the name of n, or empty if it does not actually have a name.
export function (n: Name).name() -> string {
    if n.bytes == nil {
        return ""
    }
    let (i, l) = n.read_varint(1)
    return unsafe::string(n.data_checked(1 + i, "non-empty string"), l)
}

// Name.tag returns the tag string for n, or empty if there is none.
export function (n: Name).tag() -> string {
    if not n.has_tag() {
        return ""
    }
    let (i, l) = n.read_varint(1)
    let (i2, l2) = n.read_varint(1 + i + l)
    return unsafe::string(n.data_checked(1 + i + l + i2, "non-empty string"), l2)
}

//x:linkname new_name internal/abi.NewName
export function new_name(n: string, tag: string, exported: boolean, embedded: boolean) -> Name {
    if n.length() >= 1 << 29 {
        panic("abi.NewName: name too long: " + n[..<1024] + "...")
    }
    if tag.length() >= 1 << 29 {
        panic("abi.NewName: tag too long: " + tag[..<1024] + "...")
    }
    let name_len: [byte; 10] = ([byte; 10])::zero()
    let tag_len: [byte; 10] = ([byte; 10])::zero()
    let name_len_len = write_varint(name_len[..], n.length())
    let tag_len_len = write_varint(tag_len[..], tag.length())
    let mutable bits: byte = 0
    let mutable l = 1 + name_len_len + n.length()
    if exported {
        bits |= 1 << 0
    }
    if tag.length() > 0 {
        l += tag_len_len + tag.length()
        bits |= 1 << 1
    }
    if embedded {
        bits |= 1 << 3
    }
    let mutable b = ([byte])::with_length(l)
    b[0] = bits
    b[1..].copy_from(name_len[..<name_len_len])
    b[1 + name_len_len..].copy_from(n)
    if tag.length() > 0 {
        let tb = b[1 + name_len_len + n.length()..]
        tb.copy_from(tag_len[..<tag_len_len])
        tb[tag_len_len..].copy_from(tag)
    }
    return Name { bytes: &b[0] }
}

// Type.descriptor_size returns the contiguous size taken in memory by the
// type descriptor. This is the size of the Type struct,
// plus other fields used by some type kinds, plus the UncommonType
// struct if present, plus other optional information.
// This is just the size of the bytes that appear contiguously in memory.
// It does not include the size of things like type strings
// and field names that appear elsewhere.
// This code must match the data structures build by
// cmd/compile/internal/reflectdata/reflect.go:writeType.
export function (mutable t: &Type).descriptor_size() -> integer {
    let mutable base_size: integer = 0
    let mutable add_size: integer = 0
    when t.kind_ is {
        ARRAY => {
            (base_size, add_size) = t.array_type().descriptor_sizes()
        }
        CHAN => {
            (base_size, add_size) = t.chan_type().descriptor_sizes()
        }
        FUNC => {
            (base_size, add_size) = t.func_type().descriptor_sizes()
        }
        INTERFACE => {
            (base_size, add_size) = t.interface_type().descriptor_sizes()
        }
        MAP => {
            (base_size, add_size) = t.map_type().descriptor_sizes()
        }
        POINTER => {
            (base_size, add_size) = t.pointer_type().descriptor_sizes()
        }
        SLICE => {
            (base_size, add_size) = t.slice_type().descriptor_sizes()
        }
        STRUCT => {
            (base_size, add_size) = t.struct_type().descriptor_sizes()
        }
        BOOL | INT | INT8 | INT16 | INT32 | INT64 | UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR | FLOAT32 | FLOAT64 | COMPLEX64 | COMPLEX128 | STRING | UNSAFE_POINTER => {
            base_size = unsafe::sizeof(*t) as integer
            add_size = 0
        }
        _ => {
            panic("DescriptorSize: invalid type descriptor")
        }
    }
    let mutable ret = base_size
    let mutable mcount = 0
    let ut = t.uncommon()
    if ut != nil {
        ret += unsafe::sizeof(*ut) as integer
        mcount = ut.mcount as integer
    }
    ret += add_size
    ret += mcount * (unsafe::sizeof(Method {}) as integer)
    return ret
}

function (at: &ArrayType).descriptor_sizes() -> (integer, integer) {
    return (unsafe::sizeof(*at) as integer, 0)
}

function (ct: &ChanType).descriptor_sizes() -> (integer, integer) {
    return (unsafe::sizeof(*ct) as integer, 0)
}

function (mutable ft: &FuncType).descriptor_sizes() -> (integer, integer) {
    let mutable base: integer = 0
    let mutable add: integer = 0
    base = unsafe::sizeof(*ft) as integer
    add = (ft.num_in() + ft.num_out()) * goarch::PTR_SIZE
    return (base, add)
}

function (it: &InterfaceType).descriptor_sizes() -> (integer, integer) {
    let mutable base: integer = 0
    let mutable add: integer = 0
    base = unsafe::sizeof(*it) as integer
    add = it.methods.length() * (unsafe::sizeof(Imethod {}) as integer)
    return (base, add)
}

function (mt: &MapType).descriptor_sizes() -> (integer, integer) {
    return (unsafe::sizeof(*mt) as integer, 0)
}

function (pt: &PtrType).descriptor_sizes() -> (integer, integer) {
    return (unsafe::sizeof(*pt) as integer, 0)
}

function (st: &SliceType).descriptor_sizes() -> (integer, integer) {
    return (unsafe::sizeof(*st) as integer, 0)
}

function (st: &StructType).descriptor_sizes() -> (integer, integer) {
    let mutable base: integer = 0
    let mutable add: integer = 0
    base = unsafe::sizeof(*st) as integer
    add = st.fields.length() * (unsafe::sizeof(StructField {}) as integer)
    return (base, add)
}

export const TRACE_ARGS_LIMIT = 10

export const TRACE_ARGS_MAX_DEPTH = 5

// maxLen is a (conservative) upper bound of the byte stream length. For
// each arg/component, it has no more than 2 bytes of data (size, offset),
// and no more than one {, }, ... at each level (it cannot have both the
// data and ... unless it is the last one, just be conservative). Plus 1
// for _endSeq.
export const TRACE_ARGS_MAX_LEN = (TRACE_ARGS_MAX_DEPTH * 3 + 2) * TRACE_ARGS_LIMIT + 1

export const TRACE_ARGS_END_SEQ = 0xff

export const TRACE_ARGS_START_AGG = 0xfe

export const TRACE_ARGS_END_AGG = 0xfd

export const TRACE_ARGS_DOTDOTDOT = 0xfc

export const TRACE_ARGS_OFFSET_TOO_LARGE = 0xfb

export const TRACE_ARGS_SPECIAL = 0xf0

// MAX_PTRMASK_BYTES is the maximum length of a GC ptrmask bitmap,
// which holds 1-bit entries describing where pointers are in a given type.
// Above this length, the runtime computes the GC ptrmask bitmap as needed.
// The information is used by the runtime to initialize the heap bitmap.
// There is a bit of overhead to computing the GC ptrmask bitmap
// the first time. On the other hand building GC ptrmask bitmaps
// for all types at compile time takes space in the binary for
// large types that have a lot of pointers, such as large array types.
// Using 16 means that types that keep their pointers in the first
// 512 (on 32-bit) or 1024 (on 64-bit) bytes are computed at compile time,
// and types with more pointers are computed at run time.
// This tradeoff sounds reasonable, and 16 was the cutoff back when
// we used GC programs, but this has not been benchmarked.
export const MAX_PTRMASK_BYTES = 16

struct U_type_0 {
    export ptr_type: PtrType,
    u: UncommonType,
}

export function (self_recv: &U_type_0).align() -> integer {
    return self_recv.ptr_type.type.align()
}

export function (self_recv: &U_type_0).array_type() -> &ArrayType {
    return self_recv.ptr_type.type.array_type()
}

export function (self_recv: &U_type_0).chan_dir() -> ChanDir {
    return self_recv.ptr_type.type.chan_dir()
}

export function (self_recv: &U_type_0).chan_type() -> &ChanType {
    return self_recv.ptr_type.type.chan_type()
}

export function (self_recv: &U_type_0).common() -> &Type {
    return self_recv.ptr_type.type.common()
}

export function (self_recv: &U_type_0).descriptor_size() -> integer {
    return self_recv.ptr_type.type.descriptor_size()
}

export function (self_recv: &U_type_0).exported_methods() -> [Method] {
    return self_recv.ptr_type.type.exported_methods()
}

export function (self_recv: &U_type_0).field_align() -> integer {
    return self_recv.ptr_type.type.field_align()
}

export function (self_recv: &U_type_0).func_type() -> &FuncType {
    return self_recv.ptr_type.type.func_type()
}

export function (self_recv: &U_type_0).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.ptr_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_0).has_name() -> boolean {
    return self_recv.ptr_type.type.has_name()
}

export function (self_recv: &U_type_0).interface_type() -> &InterfaceType {
    return self_recv.ptr_type.type.interface_type()
}

export function (self_recv: &U_type_0).is_direct_iface() -> boolean {
    return self_recv.ptr_type.type.is_direct_iface()
}

export function (self_recv: &U_type_0).key() -> &Type {
    return self_recv.ptr_type.type.key()
}

export function (self_recv: &U_type_0).kind() -> Kind {
    return self_recv.ptr_type.type.kind()
}

export function (self_recv: &U_type_0).len() -> integer {
    return self_recv.ptr_type.type.len()
}

export function (self_recv: &U_type_0).map_type() -> &MapType {
    return self_recv.ptr_type.type.map_type()
}

export function (self_recv: &U_type_0).num_method() -> integer {
    return self_recv.ptr_type.type.num_method()
}

export function (self_recv: &U_type_0).pointer_type() -> &PtrType {
    return self_recv.ptr_type.type.pointer_type()
}

export function (self_recv: &U_type_0).pointers() -> boolean {
    return self_recv.ptr_type.type.pointers()
}

export function (self_recv: &U_type_0).size() -> uintptr {
    return self_recv.ptr_type.type.size()
}

export function (self_recv: &U_type_0).slice_type() -> &SliceType {
    return self_recv.ptr_type.type.slice_type()
}

export function (self_recv: &U_type_0).struct_type() -> &StructType {
    return self_recv.ptr_type.type.struct_type()
}

export function (self_recv: &U_type_0).uncommon() -> &UncommonType {
    return self_recv.ptr_type.type.uncommon()
}

function (self_recv: &U_type_0).descriptor_sizes() -> (integer, integer) {
    return self_recv.ptr_type.descriptor_sizes()
}

struct U_type_1 {
    export func_type: FuncType,
    u: UncommonType,
}

export function (self_recv: &U_type_1).align() -> integer {
    return self_recv.func_type.type.align()
}

export function (self_recv: &U_type_1).array_type() -> &ArrayType {
    return self_recv.func_type.type.array_type()
}

export function (self_recv: &U_type_1).chan_dir() -> ChanDir {
    return self_recv.func_type.type.chan_dir()
}

export function (self_recv: &U_type_1).chan_type() -> &ChanType {
    return self_recv.func_type.type.chan_type()
}

export function (self_recv: &U_type_1).common() -> &Type {
    return self_recv.func_type.type.common()
}

export function (self_recv: &U_type_1).descriptor_size() -> integer {
    return self_recv.func_type.type.descriptor_size()
}

export function (self_recv: &U_type_1).elem() -> &Type {
    return self_recv.func_type.type.elem()
}

export function (self_recv: &U_type_1).exported_methods() -> [Method] {
    return self_recv.func_type.type.exported_methods()
}

export function (self_recv: &U_type_1).field_align() -> integer {
    return self_recv.func_type.type.field_align()
}

export function (self_recv: &U_type_1).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.func_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_1).has_name() -> boolean {
    return self_recv.func_type.type.has_name()
}

export function (self_recv: &U_type_1).in(i: integer) -> &Type {
    return self_recv.func_type.in(i)
}

export function (self_recv: &U_type_1).in_slice() -> [&Type] {
    return self_recv.func_type.in_slice()
}

export function (self_recv: &U_type_1).interface_type() -> &InterfaceType {
    return self_recv.func_type.type.interface_type()
}

export function (self_recv: &U_type_1).is_direct_iface() -> boolean {
    return self_recv.func_type.type.is_direct_iface()
}

export function (self_recv: &U_type_1).is_variadic() -> boolean {
    return self_recv.func_type.is_variadic()
}

export function (self_recv: &U_type_1).key() -> &Type {
    return self_recv.func_type.type.key()
}

export function (self_recv: &U_type_1).kind() -> Kind {
    return self_recv.func_type.type.kind()
}

export function (self_recv: &U_type_1).len() -> integer {
    return self_recv.func_type.type.len()
}

export function (self_recv: &U_type_1).map_type() -> &MapType {
    return self_recv.func_type.type.map_type()
}

export function (self_recv: &U_type_1).num_in() -> integer {
    return self_recv.func_type.num_in()
}

export function (self_recv: &U_type_1).num_method() -> integer {
    return self_recv.func_type.type.num_method()
}

export function (self_recv: &U_type_1).num_out() -> integer {
    return self_recv.func_type.num_out()
}

export function (self_recv: &U_type_1).out(i: integer) -> &Type {
    return self_recv.func_type.out(i)
}

export function (self_recv: &U_type_1).out_slice() -> [&Type] {
    return self_recv.func_type.out_slice()
}

export function (self_recv: &U_type_1).pointer_type() -> &PtrType {
    return self_recv.func_type.type.pointer_type()
}

export function (self_recv: &U_type_1).pointers() -> boolean {
    return self_recv.func_type.type.pointers()
}

export function (self_recv: &U_type_1).size() -> uintptr {
    return self_recv.func_type.type.size()
}

export function (self_recv: &U_type_1).slice_type() -> &SliceType {
    return self_recv.func_type.type.slice_type()
}

export function (self_recv: &U_type_1).struct_type() -> &StructType {
    return self_recv.func_type.type.struct_type()
}

export function (self_recv: &U_type_1).uncommon() -> &UncommonType {
    return self_recv.func_type.type.uncommon()
}

function (self_recv: &U_type_1).descriptor_sizes() -> (integer, integer) {
    return self_recv.func_type.descriptor_sizes()
}

struct U_type_2 {
    export slice_type: SliceType,
    u: UncommonType,
}

export function (self_recv: &U_type_2).align() -> integer {
    return self_recv.slice_type.type.align()
}

export function (self_recv: &U_type_2).array_type() -> &ArrayType {
    return self_recv.slice_type.type.array_type()
}

export function (self_recv: &U_type_2).chan_dir() -> ChanDir {
    return self_recv.slice_type.type.chan_dir()
}

export function (self_recv: &U_type_2).chan_type() -> &ChanType {
    return self_recv.slice_type.type.chan_type()
}

export function (self_recv: &U_type_2).common() -> &Type {
    return self_recv.slice_type.type.common()
}

export function (self_recv: &U_type_2).descriptor_size() -> integer {
    return self_recv.slice_type.type.descriptor_size()
}

export function (self_recv: &U_type_2).exported_methods() -> [Method] {
    return self_recv.slice_type.type.exported_methods()
}

export function (self_recv: &U_type_2).field_align() -> integer {
    return self_recv.slice_type.type.field_align()
}

export function (self_recv: &U_type_2).func_type() -> &FuncType {
    return self_recv.slice_type.type.func_type()
}

export function (self_recv: &U_type_2).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.slice_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_2).has_name() -> boolean {
    return self_recv.slice_type.type.has_name()
}

export function (self_recv: &U_type_2).interface_type() -> &InterfaceType {
    return self_recv.slice_type.type.interface_type()
}

export function (self_recv: &U_type_2).is_direct_iface() -> boolean {
    return self_recv.slice_type.type.is_direct_iface()
}

export function (self_recv: &U_type_2).key() -> &Type {
    return self_recv.slice_type.type.key()
}

export function (self_recv: &U_type_2).kind() -> Kind {
    return self_recv.slice_type.type.kind()
}

export function (self_recv: &U_type_2).len() -> integer {
    return self_recv.slice_type.type.len()
}

export function (self_recv: &U_type_2).map_type() -> &MapType {
    return self_recv.slice_type.type.map_type()
}

export function (self_recv: &U_type_2).num_method() -> integer {
    return self_recv.slice_type.type.num_method()
}

export function (self_recv: &U_type_2).pointer_type() -> &PtrType {
    return self_recv.slice_type.type.pointer_type()
}

export function (self_recv: &U_type_2).pointers() -> boolean {
    return self_recv.slice_type.type.pointers()
}

export function (self_recv: &U_type_2).size() -> uintptr {
    return self_recv.slice_type.type.size()
}

export function (self_recv: &U_type_2).struct_type() -> &StructType {
    return self_recv.slice_type.type.struct_type()
}

export function (self_recv: &U_type_2).uncommon() -> &UncommonType {
    return self_recv.slice_type.type.uncommon()
}

function (self_recv: &U_type_2).descriptor_sizes() -> (integer, integer) {
    return self_recv.slice_type.descriptor_sizes()
}

struct U_type_3 {
    export array_type: ArrayType,
    u: UncommonType,
}

export function (self_recv: &U_type_3).align() -> integer {
    return self_recv.array_type.type.align()
}

export function (self_recv: &U_type_3).chan_dir() -> ChanDir {
    return self_recv.array_type.type.chan_dir()
}

export function (self_recv: &U_type_3).chan_type() -> &ChanType {
    return self_recv.array_type.type.chan_type()
}

export function (self_recv: &U_type_3).common() -> &Type {
    return self_recv.array_type.type.common()
}

export function (self_recv: &U_type_3).descriptor_size() -> integer {
    return self_recv.array_type.type.descriptor_size()
}

export function (self_recv: &U_type_3).exported_methods() -> [Method] {
    return self_recv.array_type.type.exported_methods()
}

export function (self_recv: &U_type_3).field_align() -> integer {
    return self_recv.array_type.type.field_align()
}

export function (self_recv: &U_type_3).func_type() -> &FuncType {
    return self_recv.array_type.type.func_type()
}

export function (self_recv: &U_type_3).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.array_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_3).has_name() -> boolean {
    return self_recv.array_type.type.has_name()
}

export function (self_recv: &U_type_3).interface_type() -> &InterfaceType {
    return self_recv.array_type.type.interface_type()
}

export function (self_recv: &U_type_3).is_direct_iface() -> boolean {
    return self_recv.array_type.type.is_direct_iface()
}

export function (self_recv: &U_type_3).key() -> &Type {
    return self_recv.array_type.type.key()
}

export function (self_recv: &U_type_3).kind() -> Kind {
    return self_recv.array_type.type.kind()
}

export function (self_recv: &U_type_3).map_type() -> &MapType {
    return self_recv.array_type.type.map_type()
}

export function (self_recv: &U_type_3).num_method() -> integer {
    return self_recv.array_type.type.num_method()
}

export function (self_recv: &U_type_3).pointer_type() -> &PtrType {
    return self_recv.array_type.type.pointer_type()
}

export function (self_recv: &U_type_3).pointers() -> boolean {
    return self_recv.array_type.type.pointers()
}

export function (self_recv: &U_type_3).size() -> uintptr {
    return self_recv.array_type.type.size()
}

export function (self_recv: &U_type_3).slice_type() -> &SliceType {
    return self_recv.array_type.type.slice_type()
}

export function (self_recv: &U_type_3).struct_type() -> &StructType {
    return self_recv.array_type.type.struct_type()
}

export function (self_recv: &U_type_3).uncommon() -> &UncommonType {
    return self_recv.array_type.type.uncommon()
}

function (self_recv: &U_type_3).descriptor_sizes() -> (integer, integer) {
    return self_recv.array_type.descriptor_sizes()
}

struct U_type_4 {
    export chan_type: ChanType,
    u: UncommonType,
}

export function (self_recv: &U_type_4).align() -> integer {
    return self_recv.chan_type.type.align()
}

export function (self_recv: &U_type_4).array_type() -> &ArrayType {
    return self_recv.chan_type.type.array_type()
}

export function (self_recv: &U_type_4).chan_dir() -> ChanDir {
    return self_recv.chan_type.type.chan_dir()
}

export function (self_recv: &U_type_4).common() -> &Type {
    return self_recv.chan_type.type.common()
}

export function (self_recv: &U_type_4).descriptor_size() -> integer {
    return self_recv.chan_type.type.descriptor_size()
}

export function (self_recv: &U_type_4).exported_methods() -> [Method] {
    return self_recv.chan_type.type.exported_methods()
}

export function (self_recv: &U_type_4).field_align() -> integer {
    return self_recv.chan_type.type.field_align()
}

export function (self_recv: &U_type_4).func_type() -> &FuncType {
    return self_recv.chan_type.type.func_type()
}

export function (self_recv: &U_type_4).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.chan_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_4).has_name() -> boolean {
    return self_recv.chan_type.type.has_name()
}

export function (self_recv: &U_type_4).interface_type() -> &InterfaceType {
    return self_recv.chan_type.type.interface_type()
}

export function (self_recv: &U_type_4).is_direct_iface() -> boolean {
    return self_recv.chan_type.type.is_direct_iface()
}

export function (self_recv: &U_type_4).key() -> &Type {
    return self_recv.chan_type.type.key()
}

export function (self_recv: &U_type_4).kind() -> Kind {
    return self_recv.chan_type.type.kind()
}

export function (self_recv: &U_type_4).len() -> integer {
    return self_recv.chan_type.type.len()
}

export function (self_recv: &U_type_4).map_type() -> &MapType {
    return self_recv.chan_type.type.map_type()
}

export function (self_recv: &U_type_4).num_method() -> integer {
    return self_recv.chan_type.type.num_method()
}

export function (self_recv: &U_type_4).pointer_type() -> &PtrType {
    return self_recv.chan_type.type.pointer_type()
}

export function (self_recv: &U_type_4).pointers() -> boolean {
    return self_recv.chan_type.type.pointers()
}

export function (self_recv: &U_type_4).size() -> uintptr {
    return self_recv.chan_type.type.size()
}

export function (self_recv: &U_type_4).slice_type() -> &SliceType {
    return self_recv.chan_type.type.slice_type()
}

export function (self_recv: &U_type_4).struct_type() -> &StructType {
    return self_recv.chan_type.type.struct_type()
}

export function (self_recv: &U_type_4).uncommon() -> &UncommonType {
    return self_recv.chan_type.type.uncommon()
}

function (self_recv: &U_type_4).descriptor_sizes() -> (integer, integer) {
    return self_recv.chan_type.descriptor_sizes()
}

struct U_type_5 {
    export map_type: MapType,
    u: UncommonType,
}

export function (self_recv: &U_type_5).align() -> integer {
    return self_recv.map_type.type.align()
}

export function (self_recv: &U_type_5).array_type() -> &ArrayType {
    return self_recv.map_type.type.array_type()
}

export function (self_recv: &U_type_5).chan_dir() -> ChanDir {
    return self_recv.map_type.type.chan_dir()
}

export function (self_recv: &U_type_5).chan_type() -> &ChanType {
    return self_recv.map_type.type.chan_type()
}

export function (self_recv: &U_type_5).common() -> &Type {
    return self_recv.map_type.type.common()
}

export function (self_recv: &U_type_5).descriptor_size() -> integer {
    return self_recv.map_type.type.descriptor_size()
}

export function (self_recv: &U_type_5).exported_methods() -> [Method] {
    return self_recv.map_type.type.exported_methods()
}

export function (self_recv: &U_type_5).field_align() -> integer {
    return self_recv.map_type.type.field_align()
}

export function (self_recv: &U_type_5).func_type() -> &FuncType {
    return self_recv.map_type.type.func_type()
}

export function (self_recv: &U_type_5).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.map_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_5).has_name() -> boolean {
    return self_recv.map_type.type.has_name()
}

export function (self_recv: &U_type_5).hash_might_panic() -> boolean {
    return self_recv.map_type.hash_might_panic()
}

export function (self_recv: &U_type_5).indirect_elem() -> boolean {
    return self_recv.map_type.indirect_elem()
}

export function (self_recv: &U_type_5).indirect_key() -> boolean {
    return self_recv.map_type.indirect_key()
}

export function (self_recv: &U_type_5).interface_type() -> &InterfaceType {
    return self_recv.map_type.type.interface_type()
}

export function (self_recv: &U_type_5).is_direct_iface() -> boolean {
    return self_recv.map_type.type.is_direct_iface()
}

export function (self_recv: &U_type_5).kind() -> Kind {
    return self_recv.map_type.type.kind()
}

export function (self_recv: &U_type_5).len() -> integer {
    return self_recv.map_type.type.len()
}

export function (self_recv: &U_type_5).need_key_update() -> boolean {
    return self_recv.map_type.need_key_update()
}

export function (self_recv: &U_type_5).num_method() -> integer {
    return self_recv.map_type.type.num_method()
}

export function (self_recv: &U_type_5).pointer_type() -> &PtrType {
    return self_recv.map_type.type.pointer_type()
}

export function (self_recv: &U_type_5).pointers() -> boolean {
    return self_recv.map_type.type.pointers()
}

export function (self_recv: &U_type_5).size() -> uintptr {
    return self_recv.map_type.type.size()
}

export function (self_recv: &U_type_5).slice_type() -> &SliceType {
    return self_recv.map_type.type.slice_type()
}

export function (self_recv: &U_type_5).struct_type() -> &StructType {
    return self_recv.map_type.type.struct_type()
}

export function (self_recv: &U_type_5).uncommon() -> &UncommonType {
    return self_recv.map_type.type.uncommon()
}

function (self_recv: &U_type_5).descriptor_sizes() -> (integer, integer) {
    return self_recv.map_type.descriptor_sizes()
}

struct U_type_6 {
    export interface_type: InterfaceType,
    u: UncommonType,
}

export function (self_recv: &U_type_6).align() -> integer {
    return self_recv.interface_type.type.align()
}

export function (self_recv: &U_type_6).array_type() -> &ArrayType {
    return self_recv.interface_type.type.array_type()
}

export function (self_recv: &U_type_6).chan_dir() -> ChanDir {
    return self_recv.interface_type.type.chan_dir()
}

export function (self_recv: &U_type_6).chan_type() -> &ChanType {
    return self_recv.interface_type.type.chan_type()
}

export function (self_recv: &U_type_6).common() -> &Type {
    return self_recv.interface_type.type.common()
}

export function (self_recv: &U_type_6).descriptor_size() -> integer {
    return self_recv.interface_type.type.descriptor_size()
}

export function (self_recv: &U_type_6).elem() -> &Type {
    return self_recv.interface_type.type.elem()
}

export function (self_recv: &U_type_6).exported_methods() -> [Method] {
    return self_recv.interface_type.type.exported_methods()
}

export function (self_recv: &U_type_6).field_align() -> integer {
    return self_recv.interface_type.type.field_align()
}

export function (self_recv: &U_type_6).func_type() -> &FuncType {
    return self_recv.interface_type.type.func_type()
}

export function (self_recv: &U_type_6).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.interface_type.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_6).has_name() -> boolean {
    return self_recv.interface_type.type.has_name()
}

export function (self_recv: &U_type_6).is_direct_iface() -> boolean {
    return self_recv.interface_type.type.is_direct_iface()
}

export function (self_recv: &U_type_6).key() -> &Type {
    return self_recv.interface_type.type.key()
}

export function (self_recv: &U_type_6).kind() -> Kind {
    return self_recv.interface_type.type.kind()
}

export function (self_recv: &U_type_6).len() -> integer {
    return self_recv.interface_type.type.len()
}

export function (self_recv: &U_type_6).map_type() -> &MapType {
    return self_recv.interface_type.type.map_type()
}

export function (self_recv: &U_type_6).num_method() -> integer {
    return self_recv.interface_type.num_method()
}

export function (self_recv: &U_type_6).pointer_type() -> &PtrType {
    return self_recv.interface_type.type.pointer_type()
}

export function (self_recv: &U_type_6).pointers() -> boolean {
    return self_recv.interface_type.type.pointers()
}

export function (self_recv: &U_type_6).size() -> uintptr {
    return self_recv.interface_type.type.size()
}

export function (self_recv: &U_type_6).slice_type() -> &SliceType {
    return self_recv.interface_type.type.slice_type()
}

export function (self_recv: &U_type_6).struct_type() -> &StructType {
    return self_recv.interface_type.type.struct_type()
}

export function (self_recv: &U_type_6).uncommon() -> &UncommonType {
    return self_recv.interface_type.type.uncommon()
}

function (self_recv: &U_type_6).descriptor_sizes() -> (integer, integer) {
    return self_recv.interface_type.descriptor_sizes()
}

struct U_type_7 {
    export type: Type,
    u: UncommonType,
}

export function (self_recv: &U_type_7).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &U_type_7).array_type() -> &ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &U_type_7).chan_dir() -> ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &U_type_7).chan_type() -> &ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &U_type_7).common() -> &Type {
    return self_recv.type.common()
}

export function (self_recv: &U_type_7).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &U_type_7).elem() -> &Type {
    return self_recv.type.elem()
}

export function (self_recv: &U_type_7).exported_methods() -> [Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &U_type_7).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &U_type_7).func_type() -> &FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &U_type_7).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &U_type_7).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &U_type_7).interface_type() -> &InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &U_type_7).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &U_type_7).key() -> &Type {
    return self_recv.type.key()
}

export function (self_recv: &U_type_7).kind() -> Kind {
    return self_recv.type.kind()
}

export function (self_recv: &U_type_7).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &U_type_7).map_type() -> &MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &U_type_7).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &U_type_7).pointer_type() -> &PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &U_type_7).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &U_type_7).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &U_type_7).slice_type() -> &SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &U_type_7).struct_type() -> &StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &U_type_7).uncommon() -> &UncommonType {
    return self_recv.type.uncommon()
}
