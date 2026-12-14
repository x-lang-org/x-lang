// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package reflectlite implements lightweight version of reflect, not using
// any package except for "runtime", "unsafe", and "internal/abi"

// Translated from go1.27.5 src/internal/reflectlite/type.go
module reflectlite

import internal.abi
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
    function name() -> string
    function pkg_path() -> string
    function size() -> uintptr
    function kind() -> Kind
    function implements(u: Type) -> boolean
    function assignable_to(u: Type) -> boolean
    function comparable() -> boolean
    function string() -> string
    function elem() -> Type
    private function common() -> &abi::Type
    private function uncommon() -> &UncommonType
}

// A Kind represents the specific kind of type that a Type represents.
// The zero Kind is not a valid kind.
export alias Kind = abi::Kind

export const PTR = abi::POINTER

// Import-and-export these constants as necessary
export const INTERFACE = abi::INTERFACE

export const SLICE = abi::SLICE

export const STRING = abi::STRING

export const STRUCT = abi::STRUCT

alias NameOff = abi::NameOff

alias TypeOff = abi::TypeOff

alias TextOff = abi::TextOff

struct Rtype {
    export type: &abi::Type,
}

export function (self_recv: Rtype).align() -> integer {
    return self_recv.type.align()
}

export function (self_recv: Rtype).array_type() -> &abi::ArrayType {
    return self_recv.type.array_type()
}

export function (self_recv: Rtype).chan_dir() -> abi::ChanDir {
    return self_recv.type.chan_dir()
}

export function (self_recv: Rtype).chan_type() -> &abi::ChanType {
    return self_recv.type.chan_type()
}

export function (self_recv: Rtype).descriptor_size() -> integer {
    return self_recv.type.descriptor_size()
}

export function (self_recv: Rtype).field_align() -> integer {
    return self_recv.type.field_align()
}

export function (self_recv: Rtype).func_type() -> &abi::FuncType {
    return self_recv.type.func_type()
}

export function (self_recv: Rtype).gc_slice(begin: uintptr, end: uintptr) -> [byte] {
    return self_recv.type.gc_slice(begin, end)
}

export function (self_recv: Rtype).has_name() -> boolean {
    return self_recv.type.has_name()
}

export function (self_recv: Rtype).interface_type() -> &abi::InterfaceType {
    return self_recv.type.interface_type()
}

export function (self_recv: Rtype).is_direct_iface() -> boolean {
    return self_recv.type.is_direct_iface()
}

export function (self_recv: Rtype).kind() -> abi::Kind {
    return self_recv.type.kind()
}

export function (self_recv: Rtype).map_type() -> &abi::MapType {
    return self_recv.type.map_type()
}

export function (self_recv: Rtype).pointer_type() -> &abi::PtrType {
    return self_recv.type.pointer_type()
}

export function (self_recv: Rtype).pointers() -> boolean {
    return self_recv.type.pointers()
}

export function (self_recv: Rtype).size() -> uintptr {
    return self_recv.type.size()
}

export function (self_recv: Rtype).slice_type() -> &abi::SliceType {
    return self_recv.type.slice_type()
}

export function (self_recv: Rtype).struct_type() -> &abi::StructType {
    return self_recv.type.struct_type()
}

// UncommonType is present only for defined types or types with methods
// (if T is a defined type, the uncommonTypes for T and *T have methods).
// Using a pointer to this struct reduces the overall size required
// to describe a non-defined type with no methods.
alias UncommonType = abi::UncommonType

// ArrayType represents a fixed array type.
alias ArrayType = abi::ArrayType

// ChanType represents a channel type.
alias ChanType = abi::ChanType

alias FuncType = abi::FuncType

alias InterfaceType = abi::InterfaceType

// PtrType represents a pointer type.
alias PtrType = abi::PtrType

// SliceType represents a slice type.
alias SliceType = abi::SliceType

// StructType represents a struct type.
alias StructType = abi::StructType

// Name is an encoded type name with optional extra data.
// The first byte is a bit field containing:
// 1<<0 the name is exported
// 1<<1 tag data follows the name
// 1<<2 pkgPath nameOff follows the name and tag
// The next two bytes are the data length:
// l := uint16(data[1])<<8 | uint16(data[2])
// Bytes [3:3+l] are the string data.
// If tag data follows then bytes 3+l and 3+l+1 are the tag length,
// with the data following.
// If the import path follows, then 4 bytes at the end of
// the data form a nameOff. The import path is only set for concrete
// methods that are defined in a different package than their type.
// If a name starts with "*", then the exported bit represents
// whether the pointed to type is exported.
struct Name {
    bytes: &byte,
}

function (n: Name).data(off: integer, why_safe: string) -> &byte {
    return add(n.bytes as unsafe::Pointer, off as uintptr, why_safe) as &byte
}

function (n: Name).is_exported() -> boolean {
    return *n.bytes & (1 << 0) != 0
}

function (n: Name).has_tag() -> boolean {
    return *n.bytes & (1 << 1) != 0
}

function (n: Name).embedded() -> boolean {
    return *n.bytes & (1 << 3) != 0
}

// Name.read_varint parses a varint as encoded by encoding/binary.
// It returns the number of encoded bytes and the encoded value.
function (n: Name).read_varint(off: integer) -> (integer, integer) {
    let mutable v = 0
    {
        let mutable i = 0
        loop {
            let x = *n.data(off + i, "read varint")
            v += ((x & 0x7f) as integer) << (7 * i)
            if x & 0x80 == 0 {
                return (i + 1, v)
            }
            i += 1
        }
    }
}

function (n: Name).name() -> string {
    if n.bytes == nil {
        return ""
    }
    let (i, l) = n.read_varint(1)
    return unsafe::string(n.data(1 + i, "non-empty string"), l)
}

function (n: Name).tag() -> string {
    if not n.has_tag() {
        return ""
    }
    let (i, l) = n.read_varint(1)
    let (i2, l2) = n.read_varint(1 + i + l)
    return unsafe::string(n.data(1 + i + l + i2, "non-empty string"), l2)
}

//go:linkname pkg_path internal/reflectlite.pkgPath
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
    let pkg_path_name = Name { bytes: resolve_type_off(n.bytes as unsafe::Pointer, name_off) as &byte }
    return pkg_path_name.name()
}

//go:linkname resolve_name_off internal/reflectlite.resolveNameOff
// resolve_name_off resolves a name offset from a base pointer.
// The (*rtype).nameOff method is a convenience wrapper for this function.
// Implemented in the runtime package.
//go:noescape
extern function resolve_name_off(ptr_in_module: unsafe::Pointer, off: int32) -> unsafe::Pointer

//go:linkname resolve_type_off internal/reflectlite.resolveTypeOff
// resolve_type_off resolves an *rtype offset from a base type.
// The (*rtype).typeOff method is a convenience wrapper for this function.
// Implemented in the runtime package.
//go:noescape
extern function resolve_type_off(rtype: unsafe::Pointer, off: int32) -> unsafe::Pointer

function (t: Rtype).name_off(off: NameOff) -> abi::Name {
    return abi::Name { bytes: resolve_name_off(t.type as unsafe::Pointer, off as int32) as &byte }
}

function (t: Rtype).type_off(off: TypeOff) -> &abi::Type {
    return resolve_type_off(t.type as unsafe::Pointer, off as int32) as &abi::Type
}

function (mutable t: Rtype).uncommon() -> &UncommonType {
    return t.type.uncommon()
}

export function (t: Rtype).string() -> string {
    let s = t.name_off(t.type.str).name()
    if t.type.t_flag & abi::T_FLAG_EXTRA_STAR != 0 {
        return s[1..]
    }
    return s
}

function (t: Rtype).common() -> &abi::Type {
    return t.type
}

function (t: Rtype).exported_methods() -> [abi::Method] {
    let mutable ut = t.uncommon()
    if ut == nil {
        return nil
    }
    return ut.exported_methods()
}

export function (mutable t: Rtype).num_method() -> integer {
    let mutable tt = t.type.interface_type()
    if tt != nil {
        return tt.num_method()
    }
    return t.exported_methods().length()
}

export function (t: Rtype).pkg_path() -> string {
    if t.type.t_flag & abi::T_FLAG_NAMED == 0 {
        return ""
    }
    let ut = t.uncommon()
    if ut == nil {
        return ""
    }
    return t.name_off(ut.pkg_path).name()
}

export function (mutable t: Rtype).name() -> string {
    if not t.type.has_name() {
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

//go:linkname to_r_type internal/reflectlite.toRType
function to_r_type(t: &abi::Type) -> Rtype {
    return Rtype { type: t }
}

function elem(mutable t: &abi::Type) -> &abi::Type {
    let et = t.elem()
    if et != nil {
        return et
    }
    panic("reflect: Elem of invalid type " + to_r_type(t).string())
}

export function (t: Rtype).elem() -> Type {
    return to_type(elem(t.common()))
}

export function (mutable t: Rtype).in(i: integer) -> Type {
    let mutable tt = t.type.func_type()
    if tt == nil {
        panic("reflect: In of non-func type")
    }
    return to_type(tt.in_slice()[i])
}

export function (mutable t: Rtype).key() -> Type {
    let tt = t.type.map_type()
    if tt == nil {
        panic("reflect: Key of non-map type")
    }
    return to_type(tt.key)
}

export function (mutable t: Rtype).len() -> integer {
    let tt = t.type.array_type()
    if tt == nil {
        panic("reflect: Len of non-array type")
    }
    return tt.len as integer
}

export function (mutable t: Rtype).num_field() -> integer {
    let tt = t.type.struct_type()
    if tt == nil {
        panic("reflect: NumField of non-struct type")
    }
    return tt.fields.length()
}

export function (mutable t: Rtype).num_in() -> integer {
    let tt = t.type.func_type()
    if tt == nil {
        panic("reflect: NumIn of non-func type")
    }
    return tt.in_count as integer
}

export function (mutable t: Rtype).num_out() -> integer {
    let mutable tt = t.type.func_type()
    if tt == nil {
        panic("reflect: NumOut of non-func type")
    }
    return tt.num_out()
}

export function (mutable t: Rtype).out(i: integer) -> Type {
    let mutable tt = t.type.func_type()
    if tt == nil {
        panic("reflect: Out of non-func type")
    }
    return to_type(tt.out_slice()[i])
}

// add returns p+x.
// The whySafe string is ignored, so that the function still inlines
// as efficiently as p+x, but all call sites should use the string to
// record why the addition is safe, which is to say why the addition
// does not cause x to advance to the very end of p's allocation
// and therefore point incorrectly at the next block in memory.
function add(p: unsafe::Pointer, x: uintptr, why_safe: string) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

//go:linkname type_of internal/reflectlite.TypeOf
// type_of returns the reflection Type that represents the dynamic type of i.
// If i is a nil interface value, TypeOf returns nil.
export function type_of(i: any) -> Type {
    return to_type(abi::type_of(i))
}

export function (t: Rtype).implements(u: Type) -> boolean {
    if u == nil {
        panic("reflect: nil type passed to Type.Implements")
    }
    if u.kind() != INTERFACE {
        panic("reflect: non-interface type passed to Type.Implements")
    }
    return implements(u.common(), t.common())
}

export function (t: Rtype).assignable_to(u: Type) -> boolean {
    if u == nil {
        panic("reflect: nil type passed to Type.AssignableTo")
    }
    let uu = u.common()
    let tt = t.common()
    return directly_assignable(uu, tt) or implements(uu, tt)
}

export function (t: Rtype).comparable() -> boolean {
    return t.type.equal != nil
}

// implements reports whether the type V implements the interface type T.
function implements(mutable t_1: &abi::Type, mutable v_1: &abi::Type) -> boolean {
    let mutable t = t_1.interface_type()
    if t == nil {
        return false
    }
    if t.methods.length() == 0 {
        return true
    }
    let r_t = to_r_type(t_1)
    let r_v = to_r_type(v_1)
    if v_1.kind() == INTERFACE {
        let mutable v = v_1 as unsafe::Pointer as &InterfaceType
        let mutable i = 0
        {
            let mutable j = 0
            while j < v.methods.length() {
                let tm = &t.methods[i]
                let tm_name = r_t.name_off(tm.name)
                let vm = &v.methods[j]
                let vm_name = r_v.name_off(vm.name)
                if vm_name.name() == tm_name.name() and r_v.type_off(vm.typ) == r_t.type_off(tm.typ) {
                    if not tm_name.is_exported() {
                        let mutable tm_pkg_path = pkg_path(tm_name)
                        if tm_pkg_path == "" {
                            tm_pkg_path = t.pkg_path.name()
                        }
                        let mutable vm_pkg_path = pkg_path(vm_name)
                        if vm_pkg_path == "" {
                            vm_pkg_path = v.pkg_path.name()
                        }
                        if tm_pkg_path != vm_pkg_path {
                            j += 1
                            continue
                        }
                    }
                    {
                        i += 1
                        if i >= t.methods.length() {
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
            let tm = &t.methods[i]
            let tm_name = r_t.name_off(tm.name)
            let vm = vmethods[j]
            let vm_name = r_v.name_off(vm.name)
            if vm_name.name() == tm_name.name() and r_v.type_off(vm.mtyp) == r_t.type_off(tm.typ) {
                if not tm_name.is_exported() {
                    let mutable tm_pkg_path = pkg_path(tm_name)
                    if tm_pkg_path == "" {
                        tm_pkg_path = t.pkg_path.name()
                    }
                    let mutable vm_pkg_path = pkg_path(vm_name)
                    if vm_pkg_path == "" {
                        vm_pkg_path = r_v.name_off(v.pkg_path).name()
                    }
                    if tm_pkg_path != vm_pkg_path {
                        j += 1
                        continue
                    }
                }
                {
                    i += 1
                    if i >= t.methods.length() {
                        return true
                    }
                }
            }
            j += 1
        }
    }
    return false
}

//go:linkname directly_assignable internal/reflectlite.directlyAssignable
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
    return have_identical_underlying_type(t, v, true)
}

//go:linkname have_identical_type internal/reflectlite.haveIdenticalType
function have_identical_type(mutable t: &abi::Type, mutable v: &abi::Type, cmp_tags: boolean) -> boolean {
    if cmp_tags {
        return t == v
    }
    if to_r_type(t).name() != to_r_type(v).name() or t.kind() != v.kind() {
        return false
    }
    return have_identical_underlying_type(t, v, false)
}

//go:linkname have_identical_underlying_type internal/reflectlite.haveIdenticalUnderlyingType
function have_identical_underlying_type(mutable t_1: &abi::Type, mutable v_1: &abi::Type, cmp_tags: boolean) -> boolean {
    if t_1 == v_1 {
        return true
    }
    let kind = t_1.kind()
    if kind != v_1.kind() {
        return false
    }
    if (abi::BOOL <= kind and kind <= abi::COMPLEX128) or kind == abi::STRING or kind == abi::UNSAFE_POINTER {
        return true
    }
    when kind is {
        abi::ARRAY => {
            return t_1.len() == v_1.len() and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        abi::CHAN => {
            if v_1.chan_dir() == abi::BOTH_DIR and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags) {
                return true
            }
            return v_1.chan_dir() == t_1.chan_dir() and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        abi::FUNC => {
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
            if t.methods.length() == 0 and v.methods.length() == 0 {
                return true
            }
            return false
        }
        abi::MAP => {
            return have_identical_type(t_1.key(), v_1.key(), cmp_tags) and have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        PTR | abi::SLICE => {
            return have_identical_type(t_1.elem(), v_1.elem(), cmp_tags)
        }
        abi::STRUCT => {
            let mutable t = t_1 as unsafe::Pointer as &StructType
            let mutable v = v_1 as unsafe::Pointer as &StructType
            if t.fields.length() != v.fields.length() {
                return false
            }
            if t.pkg_path.name() != v.pkg_path.name() {
                return false
            }
            for i in 0..<t.fields.length() {
                let mutable tf = &t.fields[i]
                let mutable vf = &v.fields[i]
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

//go:linkname to_type internal/reflectlite.toType
// to_type converts from a *rtype to a Type that can be returned
// to the client of package reflect. In gc, the only concern is that
// a nil *rtype must be replaced by a nil Type, but in gccgo this
// function takes care of ensuring that multiple *rtype for the same
// type are coalesced into a single Type.
function to_type(t: &abi::Type) -> Type {
    if t == nil {
        return nil
    }
    return to_r_type(t)
}
