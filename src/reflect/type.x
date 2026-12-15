// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package reflect implements run-time reflection, allowing a program to
// manipulate objects with arbitrary types. The typical use is to take a value
// with static type interface{} and extract its dynamic type information by
// calling TypeOf, which returns a Type.
//
// A call to ValueOf returns a Value representing the run-time data.
// Zero takes a Type and returns a Value representing a zero value
// for that type.
//
// See "The Laws of Reflection" for an introduction to reflection in Go:
// https://golang.org/doc/articles/laws_of_reflection.html

// X 0.0.1 — src/reflect/type.x
module reflect

import internal.abi
import internal.goarch
import iter
import runtime
import strconv
import sync
import unicode
import unicode.utf8
import unsafe

// Type is the representation of a Go type.
// Not all methods apply to all kinds of types. Restrictions,
// if any, are noted in the documentation for each method.
// Use the Kind method to find out the kind of type before
// calling kind-specific methods. Calling a method
// inappropriate to the kind of type causes a run-time panic.
// Type values are comparable, such as with the == operator,
// so they can be used as map keys.
// Two Type values are equal if they represent identical types.
export interface Type {
    function align() -> integer
    function field_align() -> integer
    function method(_: integer) -> Method
    function methods() -> iter::Seq<Method>
    function method_by_name(_: string) -> (Method, boolean)
    function num_method() -> integer
    function name() -> string
    function pkg_path() -> string
    function size() -> uintptr
    function string() -> string
    function kind() -> Kind
    function implements(u: Type) -> boolean
    function assignable_to(u: Type) -> boolean
    function convertible_to(u: Type) -> boolean
    function comparable() -> boolean
    function bits() -> integer
    function chan_dir() -> ChanDir
    function is_variadic() -> boolean
    function elem() -> Type
    function field(i: integer) -> StructField
    function fields() -> iter::Seq<StructField>
    function field_by_index(index: [integer]) -> StructField
    function field_by_name(name: string) -> (StructField, boolean)
    function field_by_name_func(match: (string) -> boolean) -> (StructField, boolean)
    function in(i: integer) -> Type
    function ins() -> iter::Seq<Type>
    function key() -> Type
    function len() -> integer
    function num_field() -> integer
    function num_in() -> integer
    function num_out() -> integer
    function out(i: integer) -> Type
    function outs() -> iter::Seq<Type>
    function overflow_complex(x: complex64) -> boolean
    function overflow_float(x: float) -> boolean
    function overflow_int(x: int64) -> boolean
    function overflow_uint(x: uint64) -> boolean
    function can_seq() -> boolean
    function can_seq2() -> boolean
    private function common() -> &abi::Type
    private function uncommon() -> &UncommonType
}

// A Kind represents the specific kind of type that a `Type` represents.
// The zero Kind is not a valid kind.
export type Kind = uint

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

// PTR is the old name for the `POINTER` kind.
//x:fix inline
export const PTR = POINTER

// UncommonType is present only for defined types or types with methods
// (if T is a defined type, the uncommonTypes for T and *T have methods).
// When present, the uncommonType struct immediately follows the
// abi.Type struct in memory.
// The abi.TFlagUncommon indicates the presence of uncommonType.
// Using an optional struct reduces the overall size required
// to describe a non-defined type with no methods.
alias UncommonType = abi::UncommonType

// Embed this type to get common/uncommon
struct Common {
    export type: abi::Type,
}

export function (self_recv: &Common).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: &Common).array_type() -> &abi::ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: &Common).chan_dir() -> abi::ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: &Common).chan_type() -> &abi::ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: &Common).common() -> &abi::Type {
    return self_recv.type.common()
}

export function (self_recv: &Common).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: &Common).elem() -> &abi::Type {
    return self_recv.type.elem()
}

export function (self_recv: &Common).exported_methods() -> [abi::Method] {
    return self_recv.type.exported_methods()
}

export function (self_recv: &Common).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: &Common).func_type() -> &abi::FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: &Common).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: &Common).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: &Common).interface_type() -> &abi::InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: &Common).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: &Common).key() -> &abi::Type {
    return self_recv.type.key()
}

export function (self_recv: &Common).kind() -> abi::Kind {
    return self_recv.type.kind()
}

export function (self_recv: &Common).len() -> integer {
    return self_recv.type.len()
}

export function (self_recv: &Common).map_type() -> &abi::MapType {
    return self_recv.type.map_type()
}

export function (self_recv: &Common).num_method() -> integer {
    return self_recv.type.num_method()
}

export function (self_recv: &Common).pointer_type() -> &abi::PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: &Common).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: &Common).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: &Common).slice_type() -> &abi::SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: &Common).struct_type() -> &abi::StructType {
    return self_recv.type.struct_type()
}

export function (self_recv: &Common).uncommon() -> &abi::UncommonType {
    return self_recv.type.uncommon()
}

// Rtype is the common implementation of most values.
// It is embedded in other struct types.
struct Rtype {
    t: abi::Type,
}

function (mutable t: &Rtype).common() -> &abi::Type {
    return &t.t
}

function (mutable t: &Rtype).uncommon() -> &abi::UncommonType {
    return t.t.uncommon()
}

alias ANameOff = abi::NameOff

alias ATypeOff = abi::TypeOff

alias ATextOff = abi::TextOff

// ChanDir represents a channel type's direction.
export type ChanDir = integer

export const RECV_DIR: ChanDir = 1

export const SEND_DIR: ChanDir = 2

export const BOTH_DIR = RECV_DIR | SEND_DIR

// ArrayType represents a fixed array type.
alias ArrayType = abi::ArrayType

// ChanType represents a channel type.
alias ChanType = abi::ChanType

// FuncType represents a function type.
// A *rtype for each in and out parameter is stored in an array that
// directly follows the funcType (and possibly its uncommonType). So
// a function type with one method, one input, and one output is:
// struct {
// funcType
// uncommonType
// [2]*rtype    // [0] is in, [1] is out
// }
alias FuncType = abi::FuncType

// InterfaceType represents an interface type.
struct InterfaceType {
    export interface_type: abi::InterfaceType,
}

export function (self_recv: &InterfaceType).align() -> integer {
    return self_recv.interface_type.type.align()
}

export function (self_recv: &InterfaceType).array_type() -> &abi::ArrayType {
    return self_recv.interface_type.type.array_type()
}

export function (self_recv: &InterfaceType).chan_dir() -> abi::ChanDir {
    return self_recv.interface_type.type.chan_dir()
}

export function (self_recv: &InterfaceType).chan_type() -> &abi::ChanType {
    return self_recv.interface_type.type.chan_type()
}

export function (self_recv: &InterfaceType).descriptor_size() -> integer {
    return self_recv.interface_type.type.descriptor_size()
}

export function (self_recv: &InterfaceType).elem() -> &abi::Type {
    return self_recv.interface_type.type.elem()
}

export function (self_recv: &InterfaceType).exported_methods() -> [abi::Method] {
    return self_recv.interface_type.type.exported_methods()
}

export function (self_recv: &InterfaceType).field_align() -> integer {
    return self_recv.interface_type.type.field_align()
}

export function (self_recv: &InterfaceType).func_type() -> &abi::FuncType {
    return self_recv.interface_type.type.func_type()
}

export function (self_recv: &InterfaceType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.interface_type.type.gc_slice(begin, end)
}

export function (self_recv: &InterfaceType).has_name() -> boolean {
    return self_recv.interface_type.type.has_name()
}

export function (self_recv: &InterfaceType).is_direct_iface() -> boolean {
    return self_recv.interface_type.type.is_direct_iface()
}

export function (self_recv: &InterfaceType).key() -> &abi::Type {
    return self_recv.interface_type.type.key()
}

export function (self_recv: &InterfaceType).kind() -> abi::Kind {
    return self_recv.interface_type.type.kind()
}

export function (self_recv: &InterfaceType).len() -> integer {
    return self_recv.interface_type.type.len()
}

export function (self_recv: &InterfaceType).map_type() -> &abi::MapType {
    return self_recv.interface_type.type.map_type()
}

export function (self_recv: &InterfaceType).pointer_type() -> &abi::PtrType {
    return self_recv.interface_type.type.pointer_type()
}

export function (self_recv: &InterfaceType).pointers() -> boolean {
    return self_recv.interface_type.type.pointers()
}

export function (self_recv: &InterfaceType).size() -> uintptr {
    return self_recv.interface_type.type.size()
}

export function (self_recv: &InterfaceType).slice_type() -> &abi::SliceType {
    return self_recv.interface_type.type.slice_type()
}

export function (self_recv: &InterfaceType).struct_type() -> &abi::StructType {
    return self_recv.interface_type.type.struct_type()
}

function (mutable t: &InterfaceType).name_off(off: ANameOff) -> abi::Name {
    return to_r_type(&t.interface_type.type).name_off(off)
}

//x:linkname name_off_for reflect.nameOffFor
function name_off_for(t: &abi::Type, off: ANameOff) -> abi::Name {
    return to_r_type(t).name_off(off)
}

//x:linkname type_off_for reflect.typeOffFor
function type_off_for(t: &abi::Type, off: ATypeOff) -> &abi::Type {
    return to_r_type(t).type_off(off)
}

function (mutable t: &InterfaceType).type_off(off: ATypeOff) -> &abi::Type {
    return to_r_type(&t.interface_type.type).type_off(off)
}

function (mutable t: &InterfaceType).common() -> &abi::Type {
    return &t.interface_type.type
}

function (mutable t: &InterfaceType).uncommon() -> &abi::UncommonType {
    return t.interface_type.type.uncommon()
}

// PtrType represents a pointer type.
struct PtrType {
    export ptr_type: abi::PtrType,
}

export function (self_recv: &PtrType).align() -> integer {
    return self_recv.ptr_type.type.align()
}

export function (self_recv: &PtrType).array_type() -> &abi::ArrayType {
    return self_recv.ptr_type.type.array_type()
}

export function (self_recv: &PtrType).chan_dir() -> abi::ChanDir {
    return self_recv.ptr_type.type.chan_dir()
}

export function (self_recv: &PtrType).chan_type() -> &abi::ChanType {
    return self_recv.ptr_type.type.chan_type()
}

export function (self_recv: &PtrType).common() -> &abi::Type {
    return self_recv.ptr_type.type.common()
}

export function (self_recv: &PtrType).descriptor_size() -> integer {
    return self_recv.ptr_type.type.descriptor_size()
}

export function (self_recv: &PtrType).exported_methods() -> [abi::Method] {
    return self_recv.ptr_type.type.exported_methods()
}

export function (self_recv: &PtrType).field_align() -> integer {
    return self_recv.ptr_type.type.field_align()
}

export function (self_recv: &PtrType).func_type() -> &abi::FuncType {
    return self_recv.ptr_type.type.func_type()
}

export function (self_recv: &PtrType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.ptr_type.type.gc_slice(begin, end)
}

export function (self_recv: &PtrType).has_name() -> boolean {
    return self_recv.ptr_type.type.has_name()
}

export function (self_recv: &PtrType).interface_type() -> &abi::InterfaceType {
    return self_recv.ptr_type.type.interface_type()
}

export function (self_recv: &PtrType).is_direct_iface() -> boolean {
    return self_recv.ptr_type.type.is_direct_iface()
}

export function (self_recv: &PtrType).key() -> &abi::Type {
    return self_recv.ptr_type.type.key()
}

export function (self_recv: &PtrType).kind() -> abi::Kind {
    return self_recv.ptr_type.type.kind()
}

export function (self_recv: &PtrType).len() -> integer {
    return self_recv.ptr_type.type.len()
}

export function (self_recv: &PtrType).map_type() -> &abi::MapType {
    return self_recv.ptr_type.type.map_type()
}

export function (self_recv: &PtrType).num_method() -> integer {
    return self_recv.ptr_type.type.num_method()
}

export function (self_recv: &PtrType).pointer_type() -> &abi::PtrType {
    return self_recv.ptr_type.type.pointer_type()
}

export function (self_recv: &PtrType).pointers() -> boolean {
    return self_recv.ptr_type.type.pointers()
}

export function (self_recv: &PtrType).size() -> uintptr {
    return self_recv.ptr_type.type.size()
}

export function (self_recv: &PtrType).slice_type() -> &abi::SliceType {
    return self_recv.ptr_type.type.slice_type()
}

export function (self_recv: &PtrType).struct_type() -> &abi::StructType {
    return self_recv.ptr_type.type.struct_type()
}

export function (self_recv: &PtrType).uncommon() -> &abi::UncommonType {
    return self_recv.ptr_type.type.uncommon()
}

// SliceType represents a slice type.
struct SliceType {
    export slice_type: abi::SliceType,
}

export function (self_recv: &SliceType).align() -> integer {
    return self_recv.slice_type.type.align()
}

export function (self_recv: &SliceType).array_type() -> &abi::ArrayType {
    return self_recv.slice_type.type.array_type()
}

export function (self_recv: &SliceType).chan_dir() -> abi::ChanDir {
    return self_recv.slice_type.type.chan_dir()
}

export function (self_recv: &SliceType).chan_type() -> &abi::ChanType {
    return self_recv.slice_type.type.chan_type()
}

export function (self_recv: &SliceType).common() -> &abi::Type {
    return self_recv.slice_type.type.common()
}

export function (self_recv: &SliceType).descriptor_size() -> integer {
    return self_recv.slice_type.type.descriptor_size()
}

export function (self_recv: &SliceType).exported_methods() -> [abi::Method] {
    return self_recv.slice_type.type.exported_methods()
}

export function (self_recv: &SliceType).field_align() -> integer {
    return self_recv.slice_type.type.field_align()
}

export function (self_recv: &SliceType).func_type() -> &abi::FuncType {
    return self_recv.slice_type.type.func_type()
}

export function (self_recv: &SliceType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.slice_type.type.gc_slice(begin, end)
}

export function (self_recv: &SliceType).has_name() -> boolean {
    return self_recv.slice_type.type.has_name()
}

export function (self_recv: &SliceType).interface_type() -> &abi::InterfaceType {
    return self_recv.slice_type.type.interface_type()
}

export function (self_recv: &SliceType).is_direct_iface() -> boolean {
    return self_recv.slice_type.type.is_direct_iface()
}

export function (self_recv: &SliceType).key() -> &abi::Type {
    return self_recv.slice_type.type.key()
}

export function (self_recv: &SliceType).kind() -> abi::Kind {
    return self_recv.slice_type.type.kind()
}

export function (self_recv: &SliceType).len() -> integer {
    return self_recv.slice_type.type.len()
}

export function (self_recv: &SliceType).map_type() -> &abi::MapType {
    return self_recv.slice_type.type.map_type()
}

export function (self_recv: &SliceType).num_method() -> integer {
    return self_recv.slice_type.type.num_method()
}

export function (self_recv: &SliceType).pointer_type() -> &abi::PtrType {
    return self_recv.slice_type.type.pointer_type()
}

export function (self_recv: &SliceType).pointers() -> boolean {
    return self_recv.slice_type.type.pointers()
}

export function (self_recv: &SliceType).size() -> uintptr {
    return self_recv.slice_type.type.size()
}

export function (self_recv: &SliceType).struct_type() -> &abi::StructType {
    return self_recv.slice_type.type.struct_type()
}

export function (self_recv: &SliceType).uncommon() -> &abi::UncommonType {
    return self_recv.slice_type.type.uncommon()
}

// Struct field
alias StructField_inner = abi::StructField

// StructType represents a struct type.
struct StructType {
    export struct_type: abi::StructType,
}

export function (self_recv: &StructType).align() -> integer {
    return self_recv.struct_type.type.align()
}

export function (self_recv: &StructType).array_type() -> &abi::ArrayType {
    return self_recv.struct_type.type.array_type()
}

export function (self_recv: &StructType).chan_dir() -> abi::ChanDir {
    return self_recv.struct_type.type.chan_dir()
}

export function (self_recv: &StructType).chan_type() -> &abi::ChanType {
    return self_recv.struct_type.type.chan_type()
}

export function (self_recv: &StructType).common() -> &abi::Type {
    return self_recv.struct_type.type.common()
}

export function (self_recv: &StructType).descriptor_size() -> integer {
    return self_recv.struct_type.type.descriptor_size()
}

export function (self_recv: &StructType).elem() -> &abi::Type {
    return self_recv.struct_type.type.elem()
}

export function (self_recv: &StructType).exported_methods() -> [abi::Method] {
    return self_recv.struct_type.type.exported_methods()
}

export function (self_recv: &StructType).field_align() -> integer {
    return self_recv.struct_type.type.field_align()
}

export function (self_recv: &StructType).func_type() -> &abi::FuncType {
    return self_recv.struct_type.type.func_type()
}

export function (self_recv: &StructType).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.struct_type.type.gc_slice(begin, end)
}

export function (self_recv: &StructType).has_name() -> boolean {
    return self_recv.struct_type.type.has_name()
}

export function (self_recv: &StructType).interface_type() -> &abi::InterfaceType {
    return self_recv.struct_type.type.interface_type()
}

export function (self_recv: &StructType).is_direct_iface() -> boolean {
    return self_recv.struct_type.type.is_direct_iface()
}

export function (self_recv: &StructType).key() -> &abi::Type {
    return self_recv.struct_type.type.key()
}

export function (self_recv: &StructType).kind() -> abi::Kind {
    return self_recv.struct_type.type.kind()
}

export function (self_recv: &StructType).len() -> integer {
    return self_recv.struct_type.type.len()
}

export function (self_recv: &StructType).map_type() -> &abi::MapType {
    return self_recv.struct_type.type.map_type()
}

export function (self_recv: &StructType).num_method() -> integer {
    return self_recv.struct_type.type.num_method()
}

export function (self_recv: &StructType).pointer_type() -> &abi::PtrType {
    return self_recv.struct_type.type.pointer_type()
}

export function (self_recv: &StructType).pointers() -> boolean {
    return self_recv.struct_type.type.pointers()
}

export function (self_recv: &StructType).size() -> uintptr {
    return self_recv.struct_type.type.size()
}

export function (self_recv: &StructType).slice_type() -> &abi::SliceType {
    return self_recv.struct_type.type.slice_type()
}

export function (self_recv: &StructType).uncommon() -> &abi::UncommonType {
    return self_recv.struct_type.type.uncommon()
}

//x:linkname pkg_path reflect.pkgPath
function pkg_path(n: abi::Name) -> string {
    if n.bytes == nil or *n.data_checked(0, "name flag field") & (1 << 2) == 0 {
        return ""
    }
    let (i, l) = n.read_varint(1)
    let mutable off = 1 + i + l
    if n.has_tag() {
        let (i2, l2) = n.read_varint(off)
        off += i2 + l2
    }
    let mutable name_off: int32 = 0
    ((&name_off) as unsafe::Pointer as &[byte; 4])[..].copy_from((n.data_checked(off, "name offset field") as unsafe::Pointer as &[byte; 4])[..])
    let pkg_path_name = abi::Name { bytes: resolve_type_off(n.bytes as unsafe::Pointer, name_off) as &byte }
    return pkg_path_name.name()
}

//x:linkname new_name reflect.newName
function new_name(n: string, tag: string, exported: boolean, embedded: boolean) -> abi::Name {
    return abi::new_name(n, tag, exported, embedded)
}

// Method represents a single method.
export struct Method {
    export name: string,
    export pkg_path: string,
    export type: Type,
    export func: Value,
    export index: integer,
}

// Method.is_exported reports whether the method is exported.
export function (m: Method).is_exported() -> boolean {
    return m.pkg_path == ""
}

// Kind.string returns the name of k.
export function (k: Kind).string() -> string {
    if k as uint < kind_names.length() as uint {
        return kind_names[k as uint]
    }
    return "kind" + strconv::itoa(k as integer)
}

//x:linkname kind_names reflect.kindNames
let kind_names = [
    "invalid", "bool", "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16",
    "uint32", "uint64", "uintptr", "float32", "float64", "complex64", "complex128", "array",
    "chan", "func", "interface", "map", "ptr", "slice", "string", "struct", "unsafe.Pointer"
]

//x:linkname resolve_name_off reflect.resolveNameOff
// resolve_name_off resolves a name offset from a base pointer.
// The (*rtype).nameOff method is a convenience wrapper for this function.
// Implemented in the runtime package.
//x:noescape
extern function resolve_name_off(ptr_in_module: unsafe::Pointer, off: int32) -> unsafe::Pointer

//x:linkname resolve_type_off reflect.resolveTypeOff
// resolve_type_off resolves an *rtype offset from a base type.
// The (*rtype).typeOff method is a convenience wrapper for this function.
// Implemented in the runtime package.
//x:noescape
extern function resolve_type_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer

//x:linkname resolve_text_off reflect.resolveTextOff
// resolve_text_off resolves a function pointer offset from a base type.
// The (*rtype).textOff method is a convenience wrapper for this function.
// Implemented in the runtime package.
//x:noescape
extern function resolve_text_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer

// add_reflect_off adds a pointer to the reflection lookup map in the runtime.
// It returns a new ID that can be used as a typeOff or textOff, and will
// be resolved correctly. Implemented in the runtime package.
// addReflectOff should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goplus/reflectx
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname add_reflect_off reflect.addReflectOff
//x:noescape
extern function add_reflect_off(ptr: unsafe::Pointer) -> int32

//x:linkname resolve_reflect_name_inner reflect.resolveReflectName
// resolve_reflect_name_inner adds a name to the reflection lookup map in the runtime.
// It returns a new nameOff that can be used to refer to the pointer.
function resolve_reflect_name_inner(n: abi::Name) -> ANameOff {
    return add_reflect_off(n.bytes as unsafe::Pointer) as ANameOff
}

//x:linkname resolve_reflect_type reflect.resolveReflectType
// resolve_reflect_type adds a *rtype to the reflection lookup map in the runtime.
// It returns a new typeOff that can be used to refer to the pointer.
function resolve_reflect_type(t: &abi::Type) -> ATypeOff {
    return add_reflect_off(t as unsafe::Pointer) as ATypeOff
}

//x:linkname resolve_reflect_text reflect.resolveReflectText
// resolve_reflect_text adds a function pointer to the reflection lookup map in
// the runtime. It returns a new textOff that can be used to refer to the
// pointer.
function resolve_reflect_text(ptr: unsafe::Pointer) -> ATextOff {
    return add_reflect_off(ptr) as ATextOff
}

function (t: &Rtype).name_off(off: ANameOff) -> abi::Name {
    return abi::Name { bytes: resolve_name_off(t as unsafe::Pointer, off as int32) as &byte }
}

function (t: &Rtype).type_off(off: ATypeOff) -> &abi::Type {
    return resolve_type_off(t as unsafe::Pointer, off as int32) as &abi::Type
}

function (t: &Rtype).text_off(off: ATextOff) -> unsafe::Pointer {
    return resolve_text_off(t as unsafe::Pointer, off as int32)
}

//x:linkname text_off_for reflect.textOffFor
function text_off_for(t: &abi::Type, off: ATextOff) -> unsafe::Pointer {
    return to_r_type(t).text_off(off)
}

export function (mutable t: &Rtype).string() -> string {
    let s = t.name_off(t.t.str).name()
    if t.t.t_flag & abi::T_FLAG_EXTRA_STAR != 0 {
        return s[1..]
    }
    return s
}

export function (mutable t: &Rtype).size() -> uintptr {
    return t.t.size()
}

export function (mutable t: &Rtype).bits() -> integer {
    if t == nil {
        panic("reflect: Bits of nil Type")
    }
    let k = t.kind()
    if k < INT or k > COMPLEX128 {
        panic("reflect: Bits of non-arithmetic Type " + t.string())
    }
    return (t.t.size_ as integer) * 8
}

export function (mutable t: &Rtype).align() -> integer {
    return t.t.align()
}

export function (mutable t: &Rtype).field_align() -> integer {
    return t.t.field_align()
}

export function (mutable t: &Rtype).kind() -> Kind {
    return t.t.kind() as Kind
}

function (mutable t: &Rtype).exported_methods() -> [abi::Method] {
    let mutable ut = t.uncommon()
    if ut == nil {
        return nil
    }
    return ut.exported_methods()
}

export function (mutable t: &Rtype).num_method() -> integer {
    if t.kind() == INTERFACE {
        let mutable tt = t as unsafe::Pointer as &InterfaceType
        return tt.num_method()
    }
    return t.exported_methods().length()
}

export function (mutable t: &Rtype).method(i: integer) -> Method {
    let mutable m = Method {}
    if t.kind() == INTERFACE {
        let mutable tt = t as unsafe::Pointer as &InterfaceType
        return tt.method(i)
    }
    let methods = t.exported_methods()
    if i < 0 or i >= methods.length() {
        panic("reflect: Method index out of range")
    }
    let p = methods[i]
    let pname = t.name_off(p.name)
    m.name = pname.name()
    let fl = FUNC as Flag
    let mtyp = t.type_off(p.mtyp)
    let mutable ft = mtyp as unsafe::Pointer as &FuncType
    let mutable in = ([Type])::with_capacity(1 + ft.num_in())
    in = in.appending(t)
    for arg in ft.in_slice() {
        in = in.appending(to_r_type(arg))
    }
    let mutable out = ([Type])::with_capacity(ft.num_out())
    for ret in ft.out_slice() {
        out = out.appending(to_r_type(ret))
    }
    let mt = func_of(in, out, ft.is_variadic())
    m.type = mt
    let mutable tfn = t.text_off(p.tfn)
    let fn = (&tfn) as unsafe::Pointer
    m.func = Value { typ_: &(assert_as<&Rtype>(mt)).t, ptr: fn, flag: fl }
    m.index = i
    return m
}

export function (mutable t: &Rtype).method_by_name(name: string) -> (Method, boolean) {
    if t.kind() == INTERFACE {
        let mutable tt = t as unsafe::Pointer as &InterfaceType
        return tt.method_by_name(name)
    }
    let mutable ut = t.uncommon()
    if ut == nil {
        return (Method {}, false)
    }
    let methods = ut.exported_methods()
    let mutable i = 0
    let mutable j = methods.length()
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if not (t.name_off(methods[h].name).name() >= name) {
            i = h + 1
        } else {
            j = h
        }
    }
    if i < methods.length() and name == t.name_off(methods[i].name).name() {
        return (t.method(i), true)
    }
    return (Method {}, false)
}

export function (mutable t: &Rtype).pkg_path() -> string {
    if t.t.t_flag & abi::T_FLAG_NAMED == 0 {
        return ""
    }
    let ut = t.uncommon()
    if ut == nil {
        return ""
    }
    return t.name_off(ut.pkg_path).name()
}

//x:linkname pkg_path_for reflect.pkgPathFor
function pkg_path_for(t: &abi::Type) -> string {
    return to_r_type(t).pkg_path()
}

export function (mutable t: &Rtype).name() -> string {
    if not t.t.has_name() {
        return ""
    }
    let s = t.string()
    let mutable i = s.length() - 1
    let mutable sq_brackets = 0
    while i >= 0 and (s[i] != '.' or sq_brackets != 0) {
        when s[i] is {
            ']' => {
                sq_brackets += 1
            }
            '[' => {
                sq_brackets -= 1
            }
        }
        i -= 1
    }
    return s[i + 1..]
}

//x:linkname name_for reflect.nameFor
function name_for(t: &abi::Type) -> string {
    return to_r_type(t).name()
}

export function (mutable t: &Rtype).chan_dir() -> ChanDir {
    if t.kind() != CHAN {
        panic("reflect: ChanDir of non-chan type " + t.string())
    }
    let tt = t as unsafe::Pointer as &abi::ChanType
    return tt.dir as ChanDir
}

//x:linkname to_r_type reflect.toRType
function to_r_type(t: &abi::Type) -> &Rtype {
    return t as unsafe::Pointer as &Rtype
}

function elem(mutable t: &abi::Type) -> &abi::Type {
    let et = t.elem()
    if et != nil {
        return et
    }
    panic("reflect: Elem of invalid type " + string_for(t))
}

export function (mutable t: &Rtype).elem() -> Type {
    return to_type(elem(t.common()))
}

export function (mutable t: &Rtype).field(i: integer) -> StructField {
    if t.kind() != STRUCT {
        panic("reflect: Field of non-struct type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &StructType
    return tt.field(i)
}

export function (mutable t: &Rtype).field_by_index(index: [integer]) -> StructField {
    if t.kind() != STRUCT {
        panic("reflect: FieldByIndex of non-struct type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &StructType
    return tt.field_by_index(index)
}

export function (mutable t: &Rtype).field_by_name(name: string) -> (StructField, boolean) {
    if t.kind() != STRUCT {
        panic("reflect: FieldByName of non-struct type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &StructType
    return tt.field_by_name(name)
}

export function (mutable t: &Rtype).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    if t.kind() != STRUCT {
        panic("reflect: FieldByNameFunc of non-struct type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &StructType
    return tt.field_by_name_func(match)
}

export function (mutable t: &Rtype).len() -> integer {
    if t.kind() != ARRAY {
        panic("reflect: Len of non-array type " + t.string())
    }
    let tt = t as unsafe::Pointer as &ArrayType
    return tt.len as integer
}

export function (mutable t: &Rtype).num_field() -> integer {
    if t.kind() != STRUCT {
        panic("reflect: NumField of non-struct type " + t.string())
    }
    let tt = t as unsafe::Pointer as &StructType
    return tt.struct_type.fields.length()
}

export function (mutable t: &Rtype).in(i: integer) -> Type {
    if t.kind() != FUNC {
        panic("reflect: In of non-func type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &abi::FuncType
    return to_type(tt.in_slice()[i])
}

export function (mutable t: &Rtype).num_in() -> integer {
    if t.kind() != FUNC {
        panic("reflect: NumIn of non-func type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &abi::FuncType
    return tt.num_in()
}

export function (mutable t: &Rtype).num_out() -> integer {
    if t.kind() != FUNC {
        panic("reflect: NumOut of non-func type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &abi::FuncType
    return tt.num_out()
}

export function (mutable t: &Rtype).out(i: integer) -> Type {
    if t.kind() != FUNC {
        panic("reflect: Out of non-func type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &abi::FuncType
    return to_type(tt.out_slice()[i])
}

export function (mutable t: &Rtype).is_variadic() -> boolean {
    if t.kind() != FUNC {
        panic("reflect: IsVariadic of non-func type " + t.string())
    }
    let mutable tt = t as unsafe::Pointer as &abi::FuncType
    return tt.is_variadic()
}

export function (mutable t: &Rtype).overflow_complex(x: complex64) -> boolean {
    let k = t.kind()
    when k is {
        COMPLEX64 => {
            return overflow_float32(x.real()) or overflow_float32(x.imag())
        }
        COMPLEX128 => {
            return false
        }
    }
    panic("reflect: OverflowComplex of non-complex type " + t.string())
}

export function (mutable t: &Rtype).overflow_float(x: float) -> boolean {
    let k = t.kind()
    when k is {
        FLOAT32 => {
            return overflow_float32(x)
        }
        FLOAT64 => {
            return false
        }
    }
    panic("reflect: OverflowFloat of non-float type " + t.string())
}

export function (mutable t: &Rtype).overflow_int(x: int64) -> boolean {
    let k = t.kind()
    when k is {
        INT | INT8 | INT16 | INT32 | INT64 => {
            let bit_size = t.size() * 8
            let trunc = (x << (64 - bit_size)) >> (64 - bit_size)
            return x != trunc
        }
    }
    panic("reflect: OverflowInt of non-int type " + t.string())
}

export function (mutable t: &Rtype).overflow_uint(x: uint64) -> boolean {
    let k = t.kind()
    when k is {
        UINT | UINTPTR | UINT8 | UINT16 | UINT32 | UINT64 => {
            let bit_size = t.size() * 8
            let trunc = (x << (64 - bit_size)) >> (64 - bit_size)
            return x != trunc
        }
    }
    panic("reflect: OverflowUint of non-uint type " + t.string())
}

export function (mutable t: &Rtype).can_seq() -> boolean {
    when t.kind() is {
        INT8 | INT16 | INT32 | INT64 | INT | UINT8 | UINT16 | UINT32 | UINT64 | UINT | UINTPTR | ARRAY | SLICE | CHAN | STRING | MAP => {
            return true
        }
        FUNC => {
            return can_range_func(&t.t, 1)
        }
        POINTER => {
            return t.elem().kind() == ARRAY
        }
    }
    return false
}

export function (mutable t: &Rtype).can_seq2() -> boolean {
    when t.kind() is {
        ARRAY | SLICE | STRING | MAP => {
            return true
        }
        FUNC => {
            return can_range_func(&t.t, 2)
        }
        POINTER => {
            return t.elem().kind() == ARRAY
        }
    }
    return false
}

//x:linkname can_range_func reflect.canRangeFunc
function can_range_func(mutable t: &abi::Type, seq: uint16) -> boolean {
    if t.kind() != abi::FUNC {
        return false
    }
    let mutable f = t.func_type()
    if f.in_count != 1 or f.out_count != 0 {
        return false
    }
    let mutable y = f.in(0)
    if y.kind() != abi::FUNC {
        return false
    }
    let mutable yield = y.func_type()
    return yield.in_count == seq and yield.out_count == 1 and yield.out(0).kind() == abi::BOOL and to_r_type(yield.out(0)).pkg_path() == ""
}

export function (mutable t: &Rtype).fields() -> iter::Seq<StructField> {
    if t.kind() != STRUCT {
        panic("reflect: Fields of non-struct type " + t.string())
    }
    return function(yield: (StructField) -> boolean) {
        for i in 0..<t.num_field() {
            if not yield(t.field(i)) {
                return
            }
        }
    }
}

export function (mutable t: &Rtype).methods() -> iter::Seq<Method> {
    return function(yield: (Method) -> boolean) {
        for i in 0..<t.num_method() {
            if not yield(t.method(i)) {
                return
            }
        }
    }
}

export function (mutable t: &Rtype).ins() -> iter::Seq<Type> {
    if t.kind() != FUNC {
        panic("reflect: Ins of non-func type " + t.string())
    }
    return function(yield: (Type) -> boolean) {
        for i in 0..<t.num_in() {
            if not yield(t.in(i)) {
                return
            }
        }
    }
}

export function (mutable t: &Rtype).outs() -> iter::Seq<Type> {
    if t.kind() != FUNC {
        panic("reflect: Outs of non-func type " + t.string())
    }
    return function(yield: (Type) -> boolean) {
        for i in 0..<t.num_out() {
            if not yield(t.out(i)) {
                return
            }
        }
    }
}

// add returns p+x.
// The whySafe string is ignored, so that the function still inlines
// as efficiently as p+x, but all call sites should use the string to
// record why the addition is safe, which is to say why the addition
// does not cause x to advance to the very end of p's allocation
// and therefore point incorrectly at the next block in memory.
// add should be an internal detail (and is trivially copyable),
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/pinpoint-apm/pinpoint-go-agent
// - github.com/vmware/govmomi
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname add reflect.add
function add(p: unsafe::Pointer, x: uintptr, why_safe: string) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

export function (d: ChanDir).string() -> string {
    when d is {
        SEND_DIR => {
            return "chan<-"
        }
        RECV_DIR => {
            return "<-chan"
        }
        BOTH_DIR => {
            return "chan"
        }
    }
    return "ChanDir" + strconv::itoa(d as integer)
}

// InterfaceType.method returns the i'th method in the type's method set.
export function (mutable t: &InterfaceType).method(i: integer) -> Method {
    let mutable m = Method {}
    if i < 0 or i >= t.interface_type.methods.length() {
        return m
    }
    let p = &t.interface_type.methods[i]
    let pname = t.name_off(p.name)
    m.name = pname.name()
    if not pname.is_exported() {
        m.pkg_path = pkg_path(pname)
        if m.pkg_path == "" {
            m.pkg_path = t.interface_type.pkg_path.name()
        }
    }
    m.type = to_type(t.type_off(p.typ))
    m.index = i
    return m
}

// InterfaceType.num_method returns the number of interface methods in the type's method set.
export function (t: &InterfaceType).num_method() -> integer {
    return t.interface_type.methods.length()
}

// InterfaceType.method_by_name method with the given name in the type's method set.
export function (mutable t: &InterfaceType).method_by_name(name: string) -> (Method, boolean) {
    let m = Method {}
    let ok: boolean = false
    if t == nil {
        return (m, ok)
    }
    let mutable p: &abi::Imethod = nil
    for i in 0..<t.interface_type.methods.length() {
        p = &t.interface_type.methods[i]
        if t.name_off(p.name).name() == name {
            return (t.method(i), true)
        }
    }
    return (m, ok)
}

// A StructField describes a single field in a struct.
export struct StructField {
    export name: string,
    export pkg_path: string,
    export type: Type,
    export tag: StructTag,
    export offset: uintptr,
    export index: [integer],
    export anonymous: boolean,
}

// StructField.is_exported reports whether the field is exported.
export function (f: StructField).is_exported() -> boolean {
    return f.pkg_path == ""
}

// A StructTag is the tag string in a struct field.
// By convention, tag strings are a concatenation of
// optionally space-separated key:"value" pairs.
// Each key is a non-empty string consisting of non-control
// characters other than space (U+0020 ' '), quote (U+0022 '"'),
// and colon (U+003A ':').  Each value is quoted using U+0022 '"'
// characters and Go string literal syntax.
export type StructTag = string

// StructTag.get returns the value associated with key in the tag string.
// If there is no such key in the tag, Get returns the empty string.
// If the tag does not have the conventional format, the value
// returned by Get is unspecified. To determine whether a tag is
// explicitly set to the empty string, use `StructTag.lookup`.
export function (tag: StructTag).get(key: string) -> string {
    let (v, _) = tag.lookup(key)
    return v
}

// StructTag.lookup returns the value associated with key in the tag string.
// If the key is present in the tag the value (which may be empty)
// is returned. Otherwise the returned value will be the empty string.
// The ok return value reports whether the value was explicitly set in
// the tag string. If the tag does not have the conventional format,
// the value returned by Lookup is unspecified.
export function (mutable tag: StructTag).lookup(key: string) -> (string, boolean) {
    while tag != "" {
        let mutable i = 0
        while i < tag.length() and tag[i] == ' ' {
            i += 1
        }
        tag = tag[i..]
        if tag == "" {
            break
        }
        i = 0
        while i < tag.length() and tag[i] > ' ' and tag[i] != ':' and tag[i] != '"' and tag[i] != 0x7f {
            i += 1
        }
        if i == 0 or i + 1 >= tag.length() or tag[i] != ':' or tag[i + 1] != '"' {
            break
        }
        let name = tag[..<i] as string
        tag = tag[i + 1..]
        i = 1
        while i < tag.length() and tag[i] != '"' {
            if tag[i] == '\\' {
                i += 1
            }
            i += 1
        }
        if i >= tag.length() {
            break
        }
        let qvalue = tag[..<i + 1] as string
        tag = tag[i + 1..]
        if key == name {
            let (value, err) = strconv::unquote(qvalue)
            if err != nil {
                break
            }
            return (value, true)
        }
    }
    return ("", false)
}

// StructType.field returns the i'th struct field.
export function (mutable t: &StructType).field(i: integer) -> StructField {
    let mutable f = StructField {}
    if i < 0 or i >= t.struct_type.fields.length() {
        panic("reflect: Field index out of bounds")
    }
    let mutable p = &t.struct_type.fields[i]
    f.type = to_type(p.typ)
    f.name = p.name.name()
    f.anonymous = p.embedded()
    if not p.name.is_exported() {
        f.pkg_path = t.struct_type.pkg_path.name()
    }
    {
        let tag = p.name.tag()
        if tag != "" {
            f.tag = tag as StructTag
        }
    }
    f.offset = p.offset
    if i < 256 and runtime::GOOS != "js" and runtime::GOOS != "wasip1" {
        let mutable staticuint64s = get_staticuint64s()
        let mutable p = (&(*staticuint64s)[i]) as unsafe::Pointer
        if unsafe::sizeof(0 as integer) == 4 and goarch::BIG_ENDIAN {
            p = unsafe::add(p, 4)
        }
        f.index = unsafe::slice(p as &integer, 1)
    } else {
        f.index = [i]
    }
    return f
}

// get_staticuint64s returns a pointer to an array of 256 uint64 values,
// defined in the runtime package in read-only memory.
// staticuint64s[0] == 0, staticuint64s[1] == 1, and so forth.
//x:linkname get_staticuint64s runtime.getStaticuint64s
extern function get_staticuint64s() -> &[uint64; 256]

// StructType.field_by_index returns the nested field corresponding to index.
export function (mutable t: &StructType).field_by_index(index: [integer]) -> StructField {
    let mutable f = StructField {}
    f.type = to_type(&t.struct_type.type)
    for (i, x) in index {
        if i > 0 {
            let mutable ft = f.type
            if ft.kind() == POINTER and ft.elem().kind() == STRUCT {
                ft = ft.elem()
            }
            f.type = ft
        }
        f = f.type.field(x)
    }
    return f
}

// A fieldScan represents an item on the fieldByNameFunc scan work list.
struct FieldScan {
    typ: &StructType,
    index: [integer],
}

// StructType.field_by_name_func returns the struct field with a name that satisfies the
// match function and a boolean to indicate if the field was found.
export function (t: &StructType).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    let mutable result = StructField {}
    let mutable ok: boolean = false
    let mutable current = ([FieldScan])::with_length(0)
    let mutable next: [FieldScan] = [FieldScan { typ: t }]
    let mutable next_count: {&StructType: integer} = nil
    let mutable visited = ({&StructType: boolean})::new()
    while next.length() > 0 {
        (current, next) = (next, current[..<0])
        let count = next_count
        next_count = nil
        for scan in current {
            let mutable t = scan.typ
            if visited[t] {
                continue
            }
            visited[t] = true
            for i in 0..<t.struct_type.fields.length() {
                let mutable f = &t.struct_type.fields[i]
                let fname = f.name.name()
                let mutable ntyp: &abi::Type = nil
                if f.embedded() {
                    ntyp = f.typ
                    if ntyp.kind() == abi::POINTER {
                        ntyp = ntyp.elem()
                    }
                }
                if match(fname) {
                    if count[t] > 1 or ok {
                        return (StructField {}, false)
                    }
                    result = t.field(i)
                    result.index = nil
                    result.index = result.index.extend(scan.index)
                    result.index = result.index.appending(i)
                    ok = true
                    continue
                }
                if ok or ntyp == nil or ntyp.kind() != abi::STRUCT {
                    continue
                }
                let styp = ntyp as unsafe::Pointer as &StructType
                if next_count[styp] > 0 {
                    next_count[styp] = 2
                    continue
                }
                if next_count == nil {
                    next_count = ({&StructType: integer})::new()
                }
                next_count[styp] = 1
                if count[t] > 1 {
                    next_count[styp] = 2
                }
                let mutable index: [integer] = nil
                index = index.extend(scan.index)
                index = index.appending(i)
                next = next.appending(FieldScan { typ: styp, index: index })
            }
        }
        if ok {
            break
        }
    }
    return (result, ok)
}

// StructType.field_by_name returns the struct field with the given name
// and a boolean to indicate if the field was found.
export function (mutable t: &StructType).field_by_name(name: string) -> (StructField, boolean) {
    let f = StructField {}
    let present: boolean = false
    let mutable has_embeds = false
    if name != "" {
        for i in 0..<t.struct_type.fields.length() {
            let mutable tf = &t.struct_type.fields[i]
            if tf.name.name() == name {
                return (t.field(i), true)
            }
            if tf.embedded() {
                has_embeds = true
            }
        }
    }
    if not has_embeds {
        return (f, present)
    }
    return t.field_by_name_func(function(s: string) -> boolean {
        return s == name
    })
}

//x:linkname type_of reflect.TypeOf
// type_of returns the reflection `Type` that represents the dynamic type of i.
// If i is a nil interface value, TypeOf returns nil.
export function type_of(i: any) -> Type {
    return to_type(abi::type_of(i))
}

// type_for returns the `Type` that represents the type argument T.
export function type_for<T>() -> Type {
    return to_r_type(abi::type_for<T>())
}

//x:linkname rtype_of reflect.rtypeOf
// rtype_of directly extracts the *rtype of the provided value.
function rtype_of(i: any) -> &abi::Type {
    return abi::type_of(i)
}

//x:linkname ptr_map reflect.ptrMap
// ptr_map is the cache for PointerTo.
let mutable ptr_map: sync::Map

//x:linkname ptr_to reflect.PtrTo
// ptr_to returns the pointer type with element t.
// For example, if t represents type Foo, PtrTo(t) represents *Foo.
// PtrTo is the old spelling of `pointer_to`.
// The two functions behave identically.
// Deprecated: Superseded by `pointer_to`.
//x:fix inline
export function ptr_to(t: Type) -> Type {
    return pointer_to(t)
}

//x:linkname pointer_to reflect.PointerTo
// pointer_to returns the pointer type with element t.
// For example, if t represents type Foo, PointerTo(t) represents *Foo.
export function pointer_to(t: Type) -> Type {
    return to_r_type((assert_as<&Rtype>(t)).ptr_to())
}

function (mutable t: &Rtype).ptr_to() -> &abi::Type {
    let at = &t.t
    if at.ptr_to_this != 0 {
        return t.type_off(at.ptr_to_this)
    }
    {
        let (pi, ok) = ptr_map.load(t)
        if ok {
            return &(assert_as<&PtrType>(pi)).ptr_type.type
        }
    }
    let s = "*" + t.string()
    for tt in types_by_string(s) {
        let p = tt as unsafe::Pointer as &PtrType
        if p.ptr_type.elem != &t.t {
            continue
        }
        let (pi, _) = ptr_map.load_or_store(t, p)
        return &(assert_as<&PtrType>(pi)).ptr_type.type
    }
    let mutable iptr: any = nil as &unsafe::Pointer
    let prototype = *((&iptr) as unsafe::Pointer as &&PtrType)
    let mutable pp = *prototype
    pp.ptr_type.type.str = resolve_reflect_name_inner(new_name(s, "", false, false))
    pp.ptr_type.type.ptr_to_this = 0
    pp.ptr_type.type.hash = fnv1(t.t.hash, '*')
    pp.ptr_type.elem = at
    let (pi, _) = ptr_map.load_or_store(t, &pp)
    return &(assert_as<&PtrType>(pi)).ptr_type.type
}

//x:linkname ptr_to_inner reflect.ptrTo
function ptr_to_inner(t: &abi::Type) -> &abi::Type {
    return to_r_type(t).ptr_to()
}

// fnv1 incorporates the list of bytes into the hash x using the FNV-1 hash function.
function fnv1(mutable x: uint32, list: [byte]...) -> uint32 {
    for b in list {
        x = (x * 16777619) ^ (b as uint32)
    }
    return x
}

export function (mutable t: &Rtype).implements(u: Type) -> boolean {
    if u == nil {
        panic("reflect: nil type passed to Type.Implements")
    }
    if u.kind() != INTERFACE {
        panic("reflect: non-interface type passed to Type.Implements")
    }
    return implements(u.common(), t.common())
}

export function (mutable t: &Rtype).assignable_to(u: Type) -> boolean {
    if u == nil {
        panic("reflect: nil type passed to Type.AssignableTo")
    }
    let uu = u.common()
    return directly_assignable(uu, t.common()) or implements(uu, t.common())
}

export function (mutable t: &Rtype).convertible_to(u: Type) -> boolean {
    if u == nil {
        panic("reflect: nil type passed to Type.ConvertibleTo")
    }
    return convert_op(u.common(), t.common()) != nil
}

export function (t: &Rtype).comparable() -> boolean {
    return t.t.equal != nil
}

// implements reports whether the type V implements the interface type T.
function implements(mutable t_1: &abi::Type, mutable v_1: &abi::Type) -> boolean {
    if t_1.kind() != abi::INTERFACE {
        return false
    }
    let mutable t = t_1 as unsafe::Pointer as &InterfaceType
    if t.interface_type.methods.length() == 0 {
        return true
    }
    if v_1.kind() == abi::INTERFACE {
        let mutable v = v_1 as unsafe::Pointer as &InterfaceType
        let mutable i = 0
        {
            let mutable j = 0
            while j < v.interface_type.methods.length() {
                let tm = &t.interface_type.methods[i]
                let tm_name = t.name_off(tm.name)
                let vm = &v.interface_type.methods[j]
                let vm_name = name_off_for(v_1, vm.name)
                if vm_name.name() == tm_name.name() and type_off_for(v_1, vm.typ) == t.type_off(tm.typ) {
                    if not tm_name.is_exported() {
                        let mutable tm_pkg_path = pkg_path(tm_name)
                        if tm_pkg_path == "" {
                            tm_pkg_path = t.interface_type.pkg_path.name()
                        }
                        let mutable vm_pkg_path = pkg_path(vm_name)
                        if vm_pkg_path == "" {
                            vm_pkg_path = v.interface_type.pkg_path.name()
                        }
                        if tm_pkg_path != vm_pkg_path {
                            j += 1
                            continue
                        }
                    }
                    {
                        i += 1
                        if i >= t.interface_type.methods.length() {
                            return true
                        }
                    }
                }
                j += 1
            }
        }
        return false
    }
    let mutable v = v_1.uncommon()
    if v == nil {
        return false
    }
    let mutable i = 0
    let vmethods = v.methods()
    {
        let mutable j = 0
        while j < v.mcount as integer {
            let tm = &t.interface_type.methods[i]
            let tm_name = t.name_off(tm.name)
            let vm = vmethods[j]
            let vm_name = name_off_for(v_1, vm.name)
            if vm_name.name() == tm_name.name() and type_off_for(v_1, vm.mtyp) == t.type_off(tm.typ) {
                if not tm_name.is_exported() {
                    let mutable tm_pkg_path = pkg_path(tm_name)
                    if tm_pkg_path == "" {
                        tm_pkg_path = t.interface_type.pkg_path.name()
                    }
                    let mutable vm_pkg_path = pkg_path(vm_name)
                    if vm_pkg_path == "" {
                        vm_pkg_path = name_off_for(v_1, v.pkg_path).name()
                    }
                    if tm_pkg_path != vm_pkg_path {
                        j += 1
                        continue
                    }
                }
                {
                    i += 1
                    if i >= t.interface_type.methods.length() {
                        return true
                    }
                }
            }
            j += 1
        }
    }
    return false
}

//x:linkname special_channel_assignability reflect.specialChannelAssignability
// special_channel_assignability reports whether a value x of channel type V
// can be directly assigned (using memmove) to another channel type T.
// https://golang.org/doc/go_spec.html#Assignability
// T and V must be both of Chan kind.
function special_channel_assignability(mutable t: &abi::Type, mutable v: &abi::Type) -> boolean {
    return v.chan_dir() == abi::BOTH_DIR and (name_for(t) == "" or name_for(v) == "") and have_identical_type(t.elem(), v.elem(), true)
}

//x:linkname directly_assignable reflect.directlyAssignable
// directly_assignable reports whether a value x of type V can be directly
// assigned (using memmove) to a value of type T.
// https://golang.org/doc/go_spec.html#Assignability
// Ignoring the interface rules (implemented elsewhere)
// and the ideal constant rules (no ideal constants at run time).
function directly_assignable(mutable t: &abi::Type, mutable v: &abi::Type) -> boolean {
    if t == v {
        return true
    }
    if (t.has_name() and v.has_name()) or t.kind() != v.kind() {
        return false
    }
    if t.kind() == abi::CHAN and special_channel_assignability(t, v) {
        return true
    }
    return have_identical_underlying_type(t, v, true)
}

//x:linkname have_identical_type reflect.haveIdenticalType
function have_identical_type(mutable t: &abi::Type, mutable v: &abi::Type, cmp_tags: boolean) -> boolean {
    if cmp_tags {
        return t == v
    }
    if name_for(t) != name_for(v) or t.kind() != v.kind() or pkg_path_for(t) != pkg_path_for(v) {
        return false
    }
    return have_identical_underlying_type(t, v, false)
}

//x:linkname have_identical_underlying_type reflect.haveIdenticalUnderlyingType
function have_identical_underlying_type(mutable t_1: &abi::Type, mutable v_1: &abi::Type, cmp_tags: boolean) -> boolean {
    if t_1 == v_1 {
        return true
    }
    let kind = t_1.kind() as Kind
    if kind != v_1.kind() as Kind {
        return false
    }
    if (BOOL <= kind and kind <= COMPLEX128) or kind == STRING or kind == UNSAFE_POINTER {
        return true
    }
    when kind is {
        ARRAY => {
            return t_1.len() == v_1.len() and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        CHAN => {
            return v_1.chan_dir() == t_1.chan_dir() and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        FUNC => {
            let mutable t = t_1 as unsafe::Pointer as &FuncType
            let mutable v = v_1 as unsafe::Pointer as &FuncType
            if t.out_count != v.out_count or t.in_count != v.in_count {
                return false
            }
            {
                let mutable i = 0
                while i < t.num_in() {
                    if not have_identical_type(t.in(i), v.in(i), cmp_tags) {
                        return false
                    }
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < t.num_out() {
                    if not have_identical_type(t.out(i), v.out(i), cmp_tags) {
                        return false
                    }
                    i += 1
                }
            }
            return true
        }
        INTERFACE => {
            let t = t_1 as unsafe::Pointer as &InterfaceType
            let v = v_1 as unsafe::Pointer as &InterfaceType
            if t.interface_type.methods.length() == 0 and v.interface_type.methods.length() == 0 {
                return true
            }
            return false
        }
        MAP => {
            return have_identical_type(t_1.key(), v_1.key(), cmp_tags) and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        POINTER | SLICE => {
            return have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        STRUCT => {
            let mutable t = t_1 as unsafe::Pointer as &StructType
            let mutable v = v_1 as unsafe::Pointer as &StructType
            if t.struct_type.fields.length() != v.struct_type.fields.length() {
                return false
            }
            if t.struct_type.pkg_path.name() != v.struct_type.pkg_path.name() {
                return false
            }
            for i in 0..<t.struct_type.fields.length() {
                let mutable tf = &t.struct_type.fields[i]
                let mutable vf = &v.struct_type.fields[i]
                if tf.name.name() != vf.name.name() {
                    return false
                }
                if not have_identical_type(tf.typ, vf.typ, cmp_tags) {
                    return false
                }
                if cmp_tags and tf.name.tag() != vf.name.tag() {
                    return false
                }
                if tf.offset != vf.offset {
                    return false
                }
                if tf.embedded() != vf.embedded() {
                    return false
                }
            }
            return true
        }
    }
    return false
}

// compiled_typelinks is implemented in package runtime.
// It returns the types defined by the first module,
// and a slice of types defined in any other modules.
// Each slice of types is sorted by string.
// Note that strings are not unique identifiers for types:
// there can be more than one with a given string.
// Only types we might want to look up are included:
// pointers, channels, maps, slices, and arrays.
//x:linknamestd compiled_typelinks reflect.compiledTypelinks
extern function compiled_typelinks() -> ([&abi::Type], [[&abi::Type]])

// rtype_off should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/goccy/go-json
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname rtype_off reflect.rtypeOff
function rtype_off(section: unsafe::Pointer, off: int32) -> &abi::Type {
    return add(section, off as uintptr, "sizeof(rtype) > 0") as &abi::Type
}

// types_by_string returns all known types whose elements have
// the given string representation.
// It may be empty (no known types with that string) or may have
// multiple elements (multiple types with that string).
// typesByString should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/aristanetworks/goarista
// - fortio.org/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname types_by_string reflect.typesByString
function types_by_string(s: string) -> [&abi::Type] {
    let (first, rest) = compiled_typelinks()
    let mutable ret: [&abi::Type] = nil
    let search_types = function(types: [&abi::Type]) {
        let mutable i = 0
        let mutable j = types.length()
        while i < j {
            let h = (((i + j) as uint) >> 1) as integer
            if not (string_for(types[h]) >= s) {
                i = h + 1
            } else {
                j = h
            }
        }
        {
            let mutable j = i
            while j < types.length() {
                let typ = types[j]
                if string_for(typ) != s {
                    break
                }
                ret = ret.appending(typ)
                j += 1
            }
        }
    }
    search_types(first)
    for r in rest {
        search_types(r)
    }
    return ret
}

//x:linkname lookup_cache reflect.lookupCache
// The lookupCache caches ArrayOf, ChanOf, MapOf and SliceOf lookups.
let mutable lookup_cache: sync::Map

// A cacheKey is the key for use in the lookupCache.
// Four values describe any of the types we are looking for:
// type kind, one or two subtypes, and an extra integer.
struct CacheKey {
    kind: Kind,
    t1: &abi::Type,
    t2: &abi::Type,
    extra: uintptr,
}

//x:linkname func_lookup_cache reflect.funcLookupCache
// The funcLookupCache caches FuncOf lookups.
// FuncOf does not share the common lookupCache since cacheKey is not
// sufficient to represent functions unambiguously.
let mutable func_lookup_cache: struct { export mutex: sync::Mutex, m: sync::Map }

//x:linkname chan_of reflect.ChanOf
// chan_of returns the channel type with the given direction and element type.
// For example, if t represents int, ChanOf(RecvDir, t) represents <-chan int.
// The gc runtime imposes a limit of 64 kB on channel element types.
// If t's size is equal to or exceeds this limit, ChanOf panics.
export function chan_of(dir: ChanDir, mutable t: Type) -> Type {
    let typ = t.common()
    t = to_type(typ)
    let ckey = CacheKey { kind: CHAN, t1: typ, t2: nil, extra: dir as uintptr }
    {
        let (ch, ok) = lookup_cache.load(ckey)
        if ok {
            return assert_as<&Rtype>(ch)
        }
    }
    if typ.size_ >= 1 << 16 {
        panic("reflect.ChanOf: element size too large")
    }
    let mutable s: string = ""
    when dir is {
        SEND_DIR => {
            s = "chan<- " + string_for(typ)
        }
        RECV_DIR => {
            s = "<-chan " + string_for(typ)
        }
        BOTH_DIR => {
            let type_str = string_for(typ)
            if type_str[0] == '<' {
                s = "chan (" + type_str + ")"
            } else {
                s = "chan " + type_str
            }
        }
        _ => {
            panic("reflect.ChanOf: invalid dir")
        }
    }
    for tt in types_by_string(s) {
        let ch = tt as unsafe::Pointer as &ChanType
        if ch.elem == typ and ch.dir == dir as abi::ChanDir {
            let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(tt))
            return assert_as<Type>(ti)
        }
    }
    let mutable ichan: any = nil as Channel<unsafe::Pointer>
    let prototype = *((&ichan) as unsafe::Pointer as &&ChanType)
    let mutable ch = *prototype
    ch.type.t_flag = abi::T_FLAG_REGULAR_MEMORY | abi::T_FLAG_DIRECT_IFACE
    ch.dir = dir as abi::ChanDir
    ch.type.str = resolve_reflect_name_inner(new_name(s, "", false, false))
    ch.type.hash = fnv1(typ.hash, 'c', dir as byte)
    ch.elem = typ
    let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(&ch.type))
    return assert_as<Type>(ti)
}

//x:linkname func_types reflect.funcTypes
let mutable func_types: [Type]

//x:linkname func_types_mutex reflect.funcTypesMutex
let mutable func_types_mutex: sync::Mutex

//x:linkname init_func_types reflect.initFuncTypes
function init_func_types(n: integer) -> Type {
    func_types_mutex.lock()
    defer func_types_mutex.unlock()
    if n >= func_types.length() {
        let new_func_types = ([Type])::with_length(n + 1)
        new_func_types.copy_from(func_types)
        func_types = new_func_types
    }
    if func_types[n] != nil {
        return func_types[n]
    }
    func_types[n] = struct_of([StructField { name: "FuncType", type: type_of(FuncType {}) }, StructField { name: "Args", type: array_of(n, type_of(&Rtype {})) }])
    return func_types[n]
}

//x:linkname func_of reflect.FuncOf
// func_of returns the function type with the given argument and result types.
// For example if k represents int and e represents string,
// FuncOf([]Type{k}, []Type{e}, false) represents func(int) string.
// The variadic argument controls whether the function is variadic. FuncOf
// panics if the in[in.length()-1] does not represent a slice and variadic is
// true.
export function func_of(in: [Type], out: [Type], variadic: boolean) -> Type {
    if variadic and (in.length() == 0 or to_type(in[in.length() - 1].common()).kind() != SLICE) {
        panic("reflect.FuncOf: last arg of variadic func must be slice")
    }
    let mutable ifunc: any = nil as () -> unit
    let prototype = *((&ifunc) as unsafe::Pointer as &&FuncType)
    let n = in.length() + out.length()
    if n > 128 {
        panic("reflect.FuncOf: too many arguments")
    }
    let o = new(init_func_types(n)).elem()
    let mutable ft = o.field(0).addr().pointer() as unsafe::Pointer as &FuncType
    let mutable args = unsafe::slice(o.field(1).addr().pointer() as unsafe::Pointer as &&Rtype, n)[0..<0].with_max_capacity(n)
    *ft = *prototype
    let mutable hash: uint32 = 0
    for in in in {
        let t = assert_as<&Rtype>(in)
        args = args.appending(t)
        hash = fnv1(hash, (t.t.hash >> 24) as byte, (t.t.hash >> 16) as byte, (t.t.hash >> 8) as byte, t.t.hash as byte)
    }
    if variadic {
        hash = fnv1(hash, 'v')
    }
    hash = fnv1(hash, '.')
    for out in out {
        let t = assert_as<&Rtype>(out)
        args = args.appending(t)
        hash = fnv1(hash, (t.t.hash >> 24) as byte, (t.t.hash >> 16) as byte, (t.t.hash >> 8) as byte, t.t.hash as byte)
    }
    ft.type.t_flag = abi::T_FLAG_DIRECT_IFACE
    ft.type.hash = hash
    ft.in_count = in.length() as uint16
    ft.out_count = out.length() as uint16
    if variadic {
        ft.out_count |= 1 << 15
    }
    {
        let (ts, ok) = func_lookup_cache.m.load(hash)
        if ok {
            for t in assert_as<[&abi::Type]>(ts) {
                if have_identical_underlying_type(&ft.type, t, true) {
                    return to_r_type(t)
                }
            }
        }
    }
    func_lookup_cache.mutex.lock()
    defer func_lookup_cache.mutex.unlock()
    {
        let (ts, ok) = func_lookup_cache.m.load(hash)
        if ok {
            for t in assert_as<[&abi::Type]>(ts) {
                if have_identical_underlying_type(&ft.type, t, true) {
                    return to_r_type(t)
                }
            }
        }
    }
    let add_to_cache = function(tt: &abi::Type) -> Type {
        let mutable rts: [&abi::Type] = nil
        {
            let (rti, ok) = func_lookup_cache.m.load(hash)
            if ok {
                rts = assert_as<[&abi::Type]>(rti)
            }
        }
        func_lookup_cache.m.store(hash, rts.appending(tt))
        return to_type(tt)
    }
    let str = func_str(ft)
    for tt in types_by_string(str) {
        if have_identical_underlying_type(&ft.type, tt, true) {
            return add_to_cache(tt)
        }
    }
    ft.type.str = resolve_reflect_name_inner(new_name(str, "", false, false))
    ft.type.ptr_to_this = 0
    return add_to_cache(&ft.type)
}

//x:linkname string_for reflect.stringFor
function string_for(t: &abi::Type) -> string {
    return to_r_type(t).string()
}

//x:linkname func_str reflect.funcStr
// func_str builds a string representation of a funcType.
function func_str(mutable ft: &FuncType) -> string {
    let mutable repr = ([byte])::with_capacity(64)
    repr = repr.extend("func(")
    for (i, t) in ft.in_slice() {
        if i > 0 {
            repr = repr.extend(", ")
        }
        if ft.is_variadic() and i == (ft.in_count as integer) - 1 {
            repr = repr.extend("...")
            repr = repr.extend(string_for((t as unsafe::Pointer as &SliceType).slice_type.elem))
        } else {
            repr = repr.extend(string_for(t))
        }
    }
    repr = repr.appending(')')
    let out = ft.out_slice()
    if out.length() == 1 {
        repr = repr.appending(' ')
    } else if out.length() > 1 {
        repr = repr.extend(" (")
    }
    for (i, t) in out {
        if i > 0 {
            repr = repr.extend(", ")
        }
        repr = repr.extend(string_for(t))
    }
    if out.length() > 1 {
        repr = repr.appending(')')
    }
    return repr as string
}

//x:linkname is_reflexive reflect.isReflexive
// is_reflexive reports whether the == operation on the type is reflexive.
// That is, x == x for all values x of type t.
function is_reflexive(mutable t: &abi::Type) -> boolean {
    when t.kind() as Kind is {
        BOOL | INT | INT8 | INT16 | INT32 | INT64 | UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR | CHAN | POINTER | STRING | UNSAFE_POINTER => {
            return true
        }
        FLOAT32 | FLOAT64 | COMPLEX64 | COMPLEX128 | INTERFACE => {
            return false
        }
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            return is_reflexive(tt.elem)
        }
        STRUCT => {
            let tt = t as unsafe::Pointer as &StructType
            for f in tt.struct_type.fields {
                if not is_reflexive(f.typ) {
                    return false
                }
            }
            return true
        }
        _ => {
            panic("isReflexive called on non-key type " + string_for(t))
        }
    }
}

//x:linkname need_key_update reflect.needKeyUpdate
// need_key_update reports whether map overwrites require the key to be copied.
function need_key_update(mutable t: &abi::Type) -> boolean {
    when t.kind() as Kind is {
        BOOL | INT | INT8 | INT16 | INT32 | INT64 | UINT | UINT8 | UINT16 | UINT32 | UINT64 | UINTPTR | CHAN | POINTER | UNSAFE_POINTER => {
            return false
        }
        FLOAT32 | FLOAT64 | COMPLEX64 | COMPLEX128 | INTERFACE | STRING => {
            return true
        }
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            return need_key_update(tt.elem)
        }
        STRUCT => {
            let tt = t as unsafe::Pointer as &StructType
            for f in tt.struct_type.fields {
                if need_key_update(f.typ) {
                    return true
                }
            }
            return false
        }
        _ => {
            panic("needKeyUpdate called on non-key type " + string_for(t))
        }
    }
}

//x:linkname hash_might_panic reflect.hashMightPanic
// hash_might_panic reports whether the hash of a map key of type t might panic.
function hash_might_panic(mutable t: &abi::Type) -> boolean {
    when t.kind() as Kind is {
        INTERFACE => {
            return true
        }
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            return hash_might_panic(tt.elem)
        }
        STRUCT => {
            let tt = t as unsafe::Pointer as &StructType
            for f in tt.struct_type.fields {
                if hash_might_panic(f.typ) {
                    return true
                }
            }
            return false
        }
        _ => {
            return false
        }
    }
}

//x:linkname emit_gc_mask reflect.emitGCMask
// emit_gc_mask writes the GC mask for [n]typ into out, starting at bit
// offset base.
function emit_gc_mask(mutable out: [byte], base: uintptr, mutable typ: &abi::Type, n: uintptr) {
    let ptrs = typ.ptr_bytes / goarch::PTR_SIZE
    let words = typ.size_ / goarch::PTR_SIZE
    let mask = typ.gc_slice(0, (ptrs + 7) / 8)
    {
        let mutable j = 0 as uintptr
        while j < ptrs {
            if (mask[j / 8] >> (j % 8)) & 1 != 0 {
                {
                    let mutable i = 0 as uintptr
                    while i < n {
                        let k = base + i * words + j
                        out[k / 8] |= 1 << (k % 8)
                        i += 1
                    }
                }
            }
            j += 1
        }
    }
}

//x:linkname slice_of reflect.SliceOf
// slice_of returns the slice type with element type t.
// For example, if t represents int, SliceOf(t) represents []int.
export function slice_of(mutable t: Type) -> Type {
    let typ = t.common()
    t = to_type(typ)
    let ckey = CacheKey { kind: SLICE, t1: typ, t2: nil, extra: 0 }
    {
        let (slice, ok) = lookup_cache.load(ckey)
        if ok {
            return assert_as<Type>(slice)
        }
    }
    let s = "[]" + string_for(typ)
    for tt in types_by_string(s) {
        let slice = tt as unsafe::Pointer as &SliceType
        if slice.slice_type.elem == typ {
            let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(tt))
            return assert_as<Type>(ti)
        }
    }
    let mutable islice: any = nil as [unsafe::Pointer]
    let prototype = *((&islice) as unsafe::Pointer as &&SliceType)
    let mutable slice = *prototype
    slice.slice_type.type.t_flag = 0
    slice.slice_type.type.str = resolve_reflect_name_inner(new_name(s, "", false, false))
    slice.slice_type.type.hash = fnv1(typ.hash, '[')
    slice.slice_type.elem = typ
    slice.slice_type.type.ptr_to_this = 0
    let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(&slice.slice_type.type))
    return assert_as<Type>(ti)
}

//x:linkname struct_lookup_cache reflect.structLookupCache
// The structLookupCache caches StructOf lookups.
// StructOf does not share the common lookupCache since we need to pin
// the memory associated with *structTypeFixedN.
let mutable struct_lookup_cache: struct { export mutex: sync::Mutex, m: sync::Map }

struct StructTypeUncommon {
    export struct_type: StructType,
    u: UncommonType,
}

export function (self_recv: &StructTypeUncommon).align() -> integer {
    return self_recv.struct_type.struct_type.type.align()
}

export function (self_recv: &StructTypeUncommon).array_type() -> &abi::ArrayType {
    return self_recv.struct_type.struct_type.type.array_type()
}

export function (self_recv: &StructTypeUncommon).chan_dir() -> abi::ChanDir {
    return self_recv.struct_type.struct_type.type.chan_dir()
}

export function (self_recv: &StructTypeUncommon).chan_type() -> &abi::ChanType {
    return self_recv.struct_type.struct_type.type.chan_type()
}

export function (self_recv: &StructTypeUncommon).common() -> &abi::Type {
    return self_recv.struct_type.struct_type.type.common()
}

export function (self_recv: &StructTypeUncommon).descriptor_size() -> integer {
    return self_recv.struct_type.struct_type.type.descriptor_size()
}

export function (self_recv: &StructTypeUncommon).elem() -> &abi::Type {
    return self_recv.struct_type.struct_type.type.elem()
}

export function (self_recv: &StructTypeUncommon).exported_methods() -> [abi::Method] {
    return self_recv.struct_type.struct_type.type.exported_methods()
}

export function (self_recv: &StructTypeUncommon).field(i: integer) -> StructField {
    return self_recv.struct_type.field(i)
}

export function (self_recv: &StructTypeUncommon).field_align() -> integer {
    return self_recv.struct_type.struct_type.type.field_align()
}

export function (self_recv: &StructTypeUncommon).field_by_index(index: [integer]) -> StructField {
    return self_recv.struct_type.field_by_index(index)
}

export function (self_recv: &StructTypeUncommon).field_by_name(name: string) -> (StructField, boolean) {
    return self_recv.struct_type.field_by_name(name)
}

export function (self_recv: &StructTypeUncommon).field_by_name_func(match: (string) -> boolean) -> (StructField, boolean) {
    return self_recv.struct_type.field_by_name_func(match)
}

export function (self_recv: &StructTypeUncommon).func_type() -> &abi::FuncType {
    return self_recv.struct_type.struct_type.type.func_type()
}

export function (self_recv: &StructTypeUncommon).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.struct_type.struct_type.type.gc_slice(begin, end)
}

export function (self_recv: &StructTypeUncommon).has_name() -> boolean {
    return self_recv.struct_type.struct_type.type.has_name()
}

export function (self_recv: &StructTypeUncommon).interface_type() -> &abi::InterfaceType {
    return self_recv.struct_type.struct_type.type.interface_type()
}

export function (self_recv: &StructTypeUncommon).is_direct_iface() -> boolean {
    return self_recv.struct_type.struct_type.type.is_direct_iface()
}

export function (self_recv: &StructTypeUncommon).key() -> &abi::Type {
    return self_recv.struct_type.struct_type.type.key()
}

export function (self_recv: &StructTypeUncommon).kind() -> abi::Kind {
    return self_recv.struct_type.struct_type.type.kind()
}

export function (self_recv: &StructTypeUncommon).len() -> integer {
    return self_recv.struct_type.struct_type.type.len()
}

export function (self_recv: &StructTypeUncommon).map_type() -> &abi::MapType {
    return self_recv.struct_type.struct_type.type.map_type()
}

export function (self_recv: &StructTypeUncommon).num_method() -> integer {
    return self_recv.struct_type.struct_type.type.num_method()
}

export function (self_recv: &StructTypeUncommon).pointer_type() -> &abi::PtrType {
    return self_recv.struct_type.struct_type.type.pointer_type()
}

export function (self_recv: &StructTypeUncommon).pointers() -> boolean {
    return self_recv.struct_type.struct_type.type.pointers()
}

export function (self_recv: &StructTypeUncommon).size() -> uintptr {
    return self_recv.struct_type.struct_type.type.size()
}

export function (self_recv: &StructTypeUncommon).slice_type() -> &abi::SliceType {
    return self_recv.struct_type.struct_type.type.slice_type()
}

export function (self_recv: &StructTypeUncommon).uncommon() -> &abi::UncommonType {
    return self_recv.struct_type.struct_type.type.uncommon()
}

//x:linkname is_letter reflect.isLetter
// is_letter reports whether a given 'character' is classified as a Letter.
function is_letter(ch: character) -> boolean {
    return ('a' <= ch and ch <= 'z') or ('A' <= ch and ch <= 'Z') or ch == '_' or (ch >= utf8::RUNE_SELF and unicode::is_letter(ch))
}

//x:linkname is_valid_field_name reflect.isValidFieldName
// is_valid_field_name checks if a string is a valid (struct) field name or not.
// According to the language spec, a field name should be an identifier.
// identifier = letter { letter | unicode_digit } .
// letter = unicode_letter | "_" .
function is_valid_field_name(field_name: string) -> boolean {
    for (i, c) in field_name {
        if i == 0 and not is_letter(c) {
            return false
        }
        if not (is_letter(c) or unicode::is_digit(c)) {
            return false
        }
    }
    return field_name.length() > 0
}

//x:linkname is_regular_memory_inner reflect.isRegularMemory
// This must match cmd/compile/internal/compare.IsRegularMemory
function is_regular_memory_inner(t: Type) -> boolean {
    when t.kind() is {
        ARRAY => {
            let elem = t.elem()
            if is_regular_memory_inner(elem) {
                return true
            }
            return elem.comparable() and t.len() == 0
        }
        INT8 | INT16 | INT32 | INT64 | INT | UINT8 | UINT16 | UINT32 | UINT64 | UINT | UINTPTR | CHAN | POINTER | BOOL | UNSAFE_POINTER => {
            return true
        }
        STRUCT => {
            let num = t.num_field()
            when num is {
                0 => {
                    return true
                }
                1 => {
                    let field = t.field(0)
                    if field.name == "_" {
                        return false
                    }
                    return is_regular_memory_inner(field.type)
                }
                _ => {
                    for i in 0..<num {
                        let field = t.field(i)
                        if field.name == "_" or not is_regular_memory_inner(field.type) or is_padded_field(t, i) {
                            return false
                        }
                    }
                    return true
                }
            }
        }
    }
    return false
}

//x:linkname is_padded_field reflect.isPaddedField
// is_padded_field reports whether the i'th field of struct type t is followed
// by padding.
function is_padded_field(t: Type, i: integer) -> boolean {
    let field = t.field(i)
    if i + 1 < t.num_field() {
        return field.offset + field.type.size() != t.field(i + 1).offset
    }
    return field.offset + field.type.size() != t.size()
}

//x:linkname struct_of reflect.StructOf
// struct_of returns the struct type containing fields.
// The Offset and Index fields are ignored and computed as they would be
// by the compiler.
// StructOf currently does not support promoted methods of embedded fields
// and panics if passed unexported StructFields.
export function struct_of(fields: [StructField]) -> Type {
    let mutable hash = fnv1(0, "struct {" as [byte]...)
    let mutable size: uintptr = 0
    let mutable typalign: uint8 = 0
    let mutable comparable_val = true
    let mutable methods: [abi::Method] = nil
    let mutable fs = ([StructField_inner])::with_length(fields.length())
    let mutable repr = ([byte])::with_capacity(64)
    let mutable fset = ({string: struct {}})::new()
    let mutable lastzero = 0 as uintptr
    repr = repr.extend("struct {")
    let mutable pkgpath = ""
    for (i, field) in fields {
        if field.name == "" {
            panic("reflect.StructOf: field " + strconv::itoa(i) + " has no name")
        }
        if not is_valid_field_name(field.name) {
            panic("reflect.StructOf: field " + strconv::itoa(i) + " has invalid name")
        }
        if field.type == nil {
            panic("reflect.StructOf: field " + strconv::itoa(i) + " has no type")
        }
        let (mutable f, fpkgpath) = runtime_struct_field(field)
        let mutable ft = f.typ
        if fpkgpath != "" {
            if pkgpath == "" {
                pkgpath = fpkgpath
            } else if pkgpath != fpkgpath {
                panic("reflect.StructOf: fields with different PkgPath " + pkgpath + " and " + fpkgpath)
            }
        }
        let name = f.name.name()
        hash = fnv1(hash, name as [byte]...)
        if not f.embedded() {
            repr = repr.extend(" " + name)
        } else {
            if f.typ.kind() == abi::POINTER {
                let mutable elem = ft.elem()
                {
                    let k = elem.kind()
                    if k == abi::POINTER or k == abi::INTERFACE {
                        panic("reflect.StructOf: illegal embedded field type " + string_for(ft))
                    }
                }
            }
            when f.typ.kind() as Kind is {
                INTERFACE => {
                    let mutable ift = ft as unsafe::Pointer as &InterfaceType
                    for m in ift.interface_type.methods {
                        if pkg_path(ift.name_off(m.name)) != "" {
                            panic("reflect: embedded interface with unexported method(s) not implemented")
                        }
                        let fn_stub = resolve_reflect_text(abi::func_pcabi_internal(embedded_iface_meth_stub) as unsafe::Pointer)
                        methods = methods.appending(abi::Method {
                            name: resolve_reflect_name_inner(ift.name_off(m.name)),
                            mtyp: resolve_reflect_type(ift.type_off(m.typ)),
                            ifn: fn_stub,
                            tfn: fn_stub,
                        })
                    }
                }
                POINTER => {
                    let mutable ptr = ft as unsafe::Pointer as &PtrType
                    {
                        let mutable unt = ptr.ptr_type.type.uncommon()
                        if unt != nil {
                            if i > 0 and unt.mcount > 0 {
                                panic("reflect: embedded type with methods not implemented if type is not first field")
                            }
                            if fields.length() > 1 {
                                panic("reflect: embedded type with methods not implemented if there is more than one field")
                            }
                            for m in unt.methods() {
                                let mname = name_off_for(ft, m.name)
                                if pkg_path(mname) != "" {
                                    panic("reflect: embedded interface with unexported method(s) not implemented")
                                }
                                methods = methods.appending(abi::Method {
                                    name: resolve_reflect_name_inner(mname),
                                    mtyp: resolve_reflect_type(type_off_for(ft, m.mtyp)),
                                    ifn: resolve_reflect_text(text_off_for(ft, m.ifn)),
                                    tfn: resolve_reflect_text(text_off_for(ft, m.tfn)),
                                })
                            }
                        }
                    }
                    {
                        let mutable unt = ptr.ptr_type.elem.uncommon()
                        if unt != nil {
                            for m in unt.methods() {
                                let mname = name_off_for(ft, m.name)
                                if pkg_path(mname) != "" {
                                    panic("reflect: embedded interface with unexported method(s) not implemented")
                                }
                                methods = methods.appending(abi::Method {
                                    name: resolve_reflect_name_inner(mname),
                                    mtyp: resolve_reflect_type(type_off_for(ptr.ptr_type.elem, m.mtyp)),
                                    ifn: resolve_reflect_text(text_off_for(ptr.ptr_type.elem, m.ifn)),
                                    tfn: resolve_reflect_text(text_off_for(ptr.ptr_type.elem, m.tfn)),
                                })
                            }
                        }
                    }
                }
                _ => {
                    {
                        let mutable unt = ft.uncommon()
                        if unt != nil {
                            if i > 0 and unt.mcount > 0 {
                                panic("reflect: embedded type with methods not implemented if type is not first field")
                            }
                            if fields.length() > 1 and ft.is_direct_iface() {
                                panic("reflect: embedded type with methods not implemented for non-pointer type")
                            }
                            for m in unt.methods() {
                                let mname = name_off_for(ft, m.name)
                                if pkg_path(mname) != "" {
                                    panic("reflect: embedded interface with unexported method(s) not implemented")
                                }
                                methods = methods.appending(abi::Method {
                                    name: resolve_reflect_name_inner(mname),
                                    mtyp: resolve_reflect_type(type_off_for(ft, m.mtyp)),
                                    ifn: resolve_reflect_text(text_off_for(ft, m.ifn)),
                                    tfn: resolve_reflect_text(text_off_for(ft, m.tfn)),
                                })
                            }
                        }
                    }
                }
            }
        }
        {
            let (_, dup) = fset[name]
            if dup and name != "_" {
                panic("reflect.StructOf: duplicate field " + name)
            }
        }
        fset[name] = struct {}
        hash = fnv1(hash, (ft.hash >> 24) as byte, (ft.hash >> 16) as byte, (ft.hash >> 8) as byte, ft.hash as byte)
        repr = repr.extend(" " + string_for(ft))
        if f.name.has_tag() {
            hash = fnv1(hash, f.name.tag() as [byte]...)
            repr = repr.extend(" " + strconv::quote(f.name.tag()))
        }
        if i < fields.length() - 1 {
            repr = repr.appending(';')
        }
        comparable_val = comparable_val and ft.equal != nil
        let offset = align(size, ft.align_ as uintptr)
        if offset < size {
            panic("reflect.StructOf: struct size would exceed virtual address space")
        }
        if ft.align_ > typalign {
            typalign = ft.align_
        }
        size = offset + ft.size_
        if size < offset {
            panic("reflect.StructOf: struct size would exceed virtual address space")
        }
        f.offset = offset
        if ft.size_ == 0 {
            lastzero = size
        }
        fs[i] = f
    }
    if size > 0 and lastzero == size {
        size += 1
        if size == 0 {
            panic("reflect.StructOf: struct size would exceed virtual address space")
        }
    }
    let mutable typ: &StructType = nil
    let mutable ut: &UncommonType = nil
    if methods.length() == 0 {
        let mutable t = &StructTypeUncommon {}
        typ = &t.struct_type
        ut = &t.u
    } else {
        let tt = new(struct_of([StructField { name: "S", type: type_of(StructType {}) }, StructField { name: "U", type: type_of(UncommonType {}) }, StructField { name: "M", type: array_of(methods.length(), type_of(methods[0])) }]))
        typ = tt.elem().field(0).addr().unsafe_pointer() as &StructType
        ut = tt.elem().field(1).addr().unsafe_pointer() as &UncommonType
        (assert_as<[abi::Method]>(tt.elem().field(2).slice(0, methods.length()).interface())).copy_from(methods)
    }
    ut.mcount = methods.length() as uint16
    ut.xcount = ut.mcount
    ut.moff = unsafe::sizeof(UncommonType {}) as uint32
    if fs.length() > 0 {
        repr = repr.appending(' ')
    }
    repr = repr.appending('}')
    hash = fnv1(hash, '}')
    let str = repr as string
    let s = align(size, typalign as uintptr)
    if s < size {
        panic("reflect.StructOf: struct size would exceed virtual address space")
    }
    size = s
    let mutable istruct: any = struct {}
    let prototype = *((&istruct) as unsafe::Pointer as &&StructType)
    *typ = *prototype
    typ.struct_type.fields = fs
    if pkgpath != "" {
        typ.struct_type.pkg_path = new_name(pkgpath, "", false, false)
    }
    {
        let (ts, ok) = struct_lookup_cache.m.load(hash)
        if ok {
            for st in assert_as<[Type]>(ts) {
                let t = st.common()
                if have_identical_underlying_type(&typ.struct_type.type, t, true) {
                    return to_type(t)
                }
            }
        }
    }
    struct_lookup_cache.mutex.lock()
    defer struct_lookup_cache.mutex.unlock()
    {
        let (ts, ok) = struct_lookup_cache.m.load(hash)
        if ok {
            for st in assert_as<[Type]>(ts) {
                let t = st.common()
                if have_identical_underlying_type(&typ.struct_type.type, t, true) {
                    return to_type(t)
                }
            }
        }
    }
    let add_to_cache = function(t: Type) -> Type {
        let mutable ts: [Type] = nil
        {
            let (ti, ok) = struct_lookup_cache.m.load(hash)
            if ok {
                ts = assert_as<[Type]>(ti)
            }
        }
        struct_lookup_cache.m.store(hash, ts.appending(t))
        return t
    }
    for t in types_by_string(str) {
        if have_identical_underlying_type(&typ.struct_type.type, t, true) {
            return add_to_cache(to_type(t))
        }
    }
    typ.struct_type.type.str = resolve_reflect_name_inner(new_name(str, "", false, false))
    if is_regular_memory_inner(to_type(&typ.struct_type.type)) {
        typ.struct_type.type.t_flag = abi::T_FLAG_REGULAR_MEMORY
    } else {
        typ.struct_type.type.t_flag = 0
    }
    typ.struct_type.type.hash = hash
    typ.struct_type.type.size_ = size
    typ.struct_type.type.ptr_bytes = typeptrdata(&typ.struct_type.type)
    typ.struct_type.type.align_ = typalign
    typ.struct_type.type.field_align_ = typalign
    typ.struct_type.type.ptr_to_this = 0
    if methods.length() > 0 {
        typ.struct_type.type.t_flag |= abi::T_FLAG_UNCOMMON
    }
    if typ.struct_type.type.ptr_bytes == 0 {
        typ.struct_type.type.gc_data = nil
    } else if typ.struct_type.type.ptr_bytes <= abi::MAX_PTRMASK_BYTES * 8 * goarch::PTR_SIZE {
        let mutable bv = &BitVector {}
        add_type_bits(bv, 0, &typ.struct_type.type)
        typ.struct_type.type.gc_data = &bv.data[0]
    } else {
        typ.struct_type.type.t_flag |= abi::T_FLAG_GC_MASK_ON_DEMAND
        typ.struct_type.type.gc_data = (&uintptr::zero()) as unsafe::Pointer as &byte
        if runtime::GOOS == "aix" {
            typ.struct_type.type.gc_data = adjust_aixgc_data(typ.struct_type.type.gc_data)
        }
    }
    typ.struct_type.type.equal = nil
    if comparable_val {
        typ.struct_type.type.equal = function(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
            for ft in typ.struct_type.fields {
                let pi = add(p, ft.offset, "&x.field safe")
                let qi = add(q, ft.offset, "&x.field safe")
                if not ft.typ.equal(pi, qi) {
                    return false
                }
            }
            return true
        }
    }
    when {
        typ.struct_type.type.size_ == goarch::PTR_SIZE and typ.struct_type.type.ptr_bytes == goarch::PTR_SIZE => {
            typ.struct_type.type.t_flag |= abi::T_FLAG_DIRECT_IFACE
        }
        _ => {
            typ.struct_type.type.t_flag &= ~(abi::T_FLAG_DIRECT_IFACE as abi::TFlag)
        }
    }
    return add_to_cache(to_type(&typ.struct_type.type))
}

//x:linkname embedded_iface_meth_stub reflect.embeddedIfaceMethStub
function embedded_iface_meth_stub() {
    panic("reflect: StructOf does not support methods of embedded interfaces")
}

//x:linkname runtime_struct_field reflect.runtimeStructField
// runtime_struct_field takes a StructField value passed to StructOf and
// returns both the corresponding internal representation, of type
// structField, and the pkgpath value to use for this field.
function runtime_struct_field(field: StructField) -> (StructField_inner, string) {
    if field.anonymous and field.pkg_path != "" {
        panic("reflect.StructOf: field \"" + field.name + "\" is anonymous but has PkgPath set")
    }
    if field.is_exported() {
        let c = field.name[0]
        if ('a' <= c and c <= 'z') or c == '_' {
            panic("reflect.StructOf: field \"" + field.name + "\" is unexported but missing PkgPath")
        }
    }
    resolve_reflect_type(field.type.common())
    let f = StructField_inner { name: new_name(field.name, field.tag as string, field.is_exported(), field.anonymous), typ: field.type.common(), offset: 0 }
    return (f, field.pkg_path)
}

// typeptrdata returns the length in bytes of the prefix of t
// containing pointer data. Anything after this offset is scalar data.
// keep in sync with ../cmd/compile/internal/reflectdata/reflect.go
function typeptrdata(mutable t: &abi::Type) -> uintptr {
    when t.kind() is {
        abi::STRUCT => {
            let st = t as unsafe::Pointer as &StructType
            let mutable field = -1
            for i in 0..<st.struct_type.fields.length() {
                let mutable ft = st.struct_type.fields[i].typ
                if ft.pointers() {
                    field = i
                }
            }
            if field == -1 {
                return 0
            }
            let f = st.struct_type.fields[field]
            return f.offset + f.typ.ptr_bytes
        }
        _ => {
            panic("reflect.typeptrdata: unexpected type, " + string_for(t))
        }
    }
}

//x:linkname array_of reflect.ArrayOf
// array_of returns the array type with the given length and element type.
// For example, if t represents int, ArrayOf(5, t) represents [5]int.
// If the resulting type would be larger than the available address space,
// ArrayOf panics.
export function array_of(length: integer, mutable elem: Type) -> Type {
    if length < 0 {
        panic("reflect: negative length passed to ArrayOf")
    }
    let mutable typ = elem.common()
    elem = to_type(typ)
    let ckey = CacheKey { kind: ARRAY, t1: typ, t2: nil, extra: length as uintptr }
    {
        let (array, ok) = lookup_cache.load(ckey)
        if ok {
            return assert_as<Type>(array)
        }
    }
    let s = "[" + strconv::itoa(length) + "]" + string_for(typ)
    for tt in types_by_string(s) {
        let array = tt as unsafe::Pointer as &ArrayType
        if array.elem == typ {
            let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(tt))
            return assert_as<Type>(ti)
        }
    }
    let mutable iarray: any = ([unsafe::Pointer; 1])::zero()
    let prototype = *((&iarray) as unsafe::Pointer as &&ArrayType)
    let mutable array = *prototype
    array.type.t_flag = typ.t_flag & abi::T_FLAG_REGULAR_MEMORY
    array.type.str = resolve_reflect_name_inner(new_name(s, "", false, false))
    array.type.hash = fnv1(typ.hash, '[')
    {
        let mutable n = length as uint32
        while n > 0 {
            array.type.hash = fnv1(array.type.hash, n as byte)
            n >>= 8
        }
    }
    array.type.hash = fnv1(array.type.hash, ']')
    array.elem = typ
    array.type.ptr_to_this = 0
    if typ.size_ > 0 {
        let max = ~(0 as uintptr) / typ.size_
        if length as uintptr > max {
            panic("reflect.ArrayOf: array size would exceed virtual address space")
        }
    }
    array.type.size_ = typ.size_ * (length as uintptr)
    if length > 0 and typ.pointers() {
        array.type.ptr_bytes = typ.size_ * ((length - 1) as uintptr) + typ.ptr_bytes
    } else {
        array.type.ptr_bytes = 0
    }
    array.type.align_ = typ.align_
    array.type.field_align_ = typ.field_align_
    array.len = length as uintptr
    array.slice = &(assert_as<&Rtype>(slice_of(elem))).t
    when {
        array.type.ptr_bytes == 0 => {
            array.type.gc_data = nil
        }
        length == 1 => {
            array.type.t_flag |= typ.t_flag & abi::T_FLAG_GC_MASK_ON_DEMAND
            array.type.gc_data = typ.gc_data
        }
        array.type.ptr_bytes <= abi::MAX_PTRMASK_BYTES * 8 * goarch::PTR_SIZE => {
            let mutable n = (array.type.ptr_bytes / goarch::PTR_SIZE + 7) / 8
            n = (n + goarch::PTR_SIZE - 1) & ~((goarch::PTR_SIZE - 1) as uintptr)
            let mutable mask = ([byte])::with_length(n)
            emit_gc_mask(mask, 0, typ, array.len)
            array.type.gc_data = &mask[0]
        }
        _ => {
            array.type.t_flag |= abi::T_FLAG_GC_MASK_ON_DEMAND
            array.type.gc_data = (&uintptr::zero()) as unsafe::Pointer as &byte
            if runtime::GOOS == "aix" {
                array.type.gc_data = adjust_aixgc_data(array.type.gc_data)
            }
        }
    }
    let mutable etyp = typ
    let esize = etyp.size()
    array.type.equal = nil
    {
        let eequal = etyp.equal
        if eequal != nil {
            array.type.equal = function(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean {
                {
                    let mutable i = 0
                    while i < length {
                        let pi = array_at(p, i, esize, "i < length")
                        let qi = array_at(q, i, esize, "i < length")
                        if not eequal(pi, qi) {
                            return false
                        }
                        i += 1
                    }
                }
                return true
            }
        }
    }
    when {
        array.type.size_ == goarch::PTR_SIZE and array.type.ptr_bytes == goarch::PTR_SIZE => {
            array.type.t_flag |= abi::T_FLAG_DIRECT_IFACE
        }
        _ => {
            array.type.t_flag &= ~(abi::T_FLAG_DIRECT_IFACE as abi::TFlag)
        }
    }
    let (ti, _) = lookup_cache.load_or_store(ckey, to_r_type(&array.type))
    return assert_as<Type>(ti)
}

//x:linkname adjust_aixgc_data reflect.adjustAIXGCData
// adjust_aixgc_data adjusts the GCData field pointer for AIX.
// See runtime.getGCMaskOnDemand.
function adjust_aixgc_data(addr: &byte) -> &byte {
    let adjusted = adjust_aixgc_data_for_runtime(addr)
    if adjusted != addr {
        pin_aixgc_data_mu.lock()
        pin_aixgc_data = pin_aixgc_data.appending(addr)
        pin_aixgc_data_mu.unlock()
    }
    return adjusted
}

// adjust_aixgc_data_for_runtime adjusts the GCData field pointer
// as the runtime requires for AIX. See runtime.getGCMaskOnDemand.
//x:linknamestd adjust_aixgc_data_for_runtime reflect.adjustAIXGCDataForRuntime
//x:noescape
extern function adjust_aixgc_data_for_runtime(_: &byte) -> &byte

//x:linkname pin_aixgc_data_mu reflect.pinAIXGCDataMu
// pin_aixgc_data_mu proects pinAIXGCData.
let mutable pin_aixgc_data_mu: sync::Mutex

//x:linkname pin_aixgc_data reflect.pinAIXGCData
// pin_aixgc_data keeps the actual GCData pointer alive on AIX.
// On AIX we need to use adjustAIXGCData to convert the GC pointer
// to the value that the runtime expects. That means that the rtype
// no longer refers to the original pointer. This slice keeps it alive.
let mutable pin_aixgc_data: [&byte]

//x:linkname append_varint reflect.appendVarint
function append_varint(mutable x: [byte], mutable v: uintptr) -> [byte] {
    while v >= 0x80 {
        x = x.appending((v | 0x80) as byte)
        v >>= 7
    }
    x = x.appending(v as byte)
    return x
}

// to_type converts from a *rtype to a Type that can be returned
// to the client of package reflect. In gc, the only concern is that
// a nil *rtype must be replaced by a nil Type, but in gccgo this
// function takes care of ensuring that multiple *rtype for the same
// type are coalesced into a single Type.
// toType should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - fortio.org/log
// - github.com/goccy/go-json
// - github.com/goccy/go-reflect
// - github.com/sohaha/zlsgo
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname to_type reflect.toType
function to_type(t: &abi::Type) -> Type {
    if t == nil {
        return nil
    }
    return to_r_type(t)
}

struct LayoutKey {
    ftyp: &FuncType,
    rcvr: &abi::Type,
}

struct LayoutType {
    t: &abi::Type,
    frame_pool: &sync::Pool,
    abid: AbiDesc,
}

//x:linkname layout_cache reflect.layoutCache
let mutable layout_cache: sync::Map

//x:linkname func_layout_inner reflect.funcLayout
// func_layout_inner computes a struct type representing the layout of the
// stack-assigned function arguments and return values for the function
// type t.
// If rcvr != nil, rcvr specifies the type of the receiver.
// The returned type exists only for GC, so we only fill out GC relevant info.
// Currently, that's just size and the GC program. We also fill in
// the name for possible debugging use.
function func_layout_inner(mutable t: &FuncType, mutable rcvr: &abi::Type) -> (&abi::Type, &sync::Pool, AbiDesc) {
    let mutable frame_pool: &sync::Pool = nil
    let mutable abid = AbiDesc {}
    if t.type.kind() != abi::FUNC {
        panic("reflect: funcLayout of non-func type " + string_for(&t.type))
    }
    if rcvr != nil and rcvr.kind() == abi::INTERFACE {
        panic("reflect: funcLayout with interface receiver " + string_for(rcvr))
    }
    let k = LayoutKey { ftyp: t, rcvr: rcvr }
    {
        let (lti, ok) = layout_cache.load(k)
        if ok {
            let lt = assert_as<LayoutType>(lti)
            return (lt.t, lt.frame_pool, lt.abid)
        }
    }
    abid = new_abi_desc(t, rcvr)
    let mutable x = &abi::Type { align_: goarch::PTR_SIZE, size_: align(abid.ret_offset + abid.ret.stack_bytes, goarch::PTR_SIZE), ptr_bytes: (abid.stack_ptrs.n as uintptr) * goarch::PTR_SIZE }
    if abid.stack_ptrs.n > 0 {
        x.gc_data = &abid.stack_ptrs.data[0]
    }
    let mutable s: string = ""
    if rcvr != nil {
        s = "methodargs(" + string_for(rcvr) + ")(" + string_for(&t.type) + ")"
    } else {
        s = "funcargs(" + string_for(&t.type) + ")"
    }
    x.str = resolve_reflect_name_inner(new_name(s, "", false, false))
    frame_pool = &sync::Pool { new: function() -> any {
        return unsafe_new(x)
    } }
    let (lti, _) = layout_cache.load_or_store(k, LayoutType { t: x, frame_pool: frame_pool, abid: abid })
    let lt = assert_as<LayoutType>(lti)
    return (lt.t, lt.frame_pool, lt.abid)
}

// Note: this type must agree with runtime.bitvector.
struct BitVector {
    n: uint32,
    data: [byte],
}

// BitVector.append a bit to the bitmap.
function (mutable bv: &BitVector).append(bit: uint8) {
    if bv.n % (8 * goarch::PTR_SIZE) == 0 {
        {
            let mutable i = 0
            while i < goarch::PTR_SIZE {
                bv.data = bv.data.appending(0)
                i += 1
            }
        }
    }
    bv.data[bv.n / 8] |= bit << (bv.n % 8)
    bv.n += 1
}

//x:linkname add_type_bits reflect.addTypeBits
function add_type_bits(mutable bv: &BitVector, offset: uintptr, mutable t: &abi::Type) {
    if not t.pointers() {
        return
    }
    when t.kind() as Kind is {
        CHAN | FUNC | MAP | POINTER | SLICE | STRING | UNSAFE_POINTER => {
            while bv.n < (offset / goarch::PTR_SIZE) as uint32 {
                bv.append(0)
            }
            bv.append(1)
        }
        INTERFACE => {
            while bv.n < (offset / goarch::PTR_SIZE) as uint32 {
                bv.append(0)
            }
            bv.append(1)
            bv.append(1)
        }
        ARRAY => {
            let tt = t as unsafe::Pointer as &ArrayType
            {
                let mutable i = 0
                while i < tt.len as integer {
                    add_type_bits(bv, offset + (i as uintptr) * tt.elem.size_, tt.elem)
                    i += 1
                }
            }
        }
        STRUCT => {
            let mutable tt = t as unsafe::Pointer as &StructType
            for i in 0..<tt.struct_type.fields.length() {
                let f = &tt.struct_type.fields[i]
                add_type_bits(bv, offset + f.offset, f.typ)
            }
        }
    }
}
