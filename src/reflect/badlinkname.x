// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/badlinkname.go
module reflect

import internal.abi
import unsafe
import unsafe as _

// ifaceIndir reports whether t is stored indirectly in an interface value.
// It is no longer used by this package and is here entirely for the
// linkname uses.
//go:linkname unused_iface_indir reflect.ifaceIndir
function unused_iface_indir(mutable t: &abi::Type) -> boolean {
    return not t.is_direct_iface()
}

//go:linkname badlinkname_rtype_align reflect.(*rtype).Align
extern function badlinkname_rtype_align(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_assignable_to reflect.(*rtype).AssignableTo
extern function badlinkname_rtype_assignable_to(_: &Rtype, _: Type) -> boolean

//go:linkname badlinkname_rtype_bits reflect.(*rtype).Bits
extern function badlinkname_rtype_bits(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_chan_dir reflect.(*rtype).ChanDir
extern function badlinkname_rtype_chan_dir(_: &Rtype) -> ChanDir

//go:linkname badlinkname_rtype_comparable reflect.(*rtype).Comparable
extern function badlinkname_rtype_comparable(_: &Rtype) -> boolean

//go:linkname badlinkname_rtype_convertible_to reflect.(*rtype).ConvertibleTo
extern function badlinkname_rtype_convertible_to(_: &Rtype, _: Type) -> boolean

//go:linkname badlinkname_rtype_elem reflect.(*rtype).Elem
extern function badlinkname_rtype_elem(_: &Rtype) -> Type

//go:linkname badlinkname_rtype_field reflect.(*rtype).Field
extern function badlinkname_rtype_field(_: &Rtype, _: integer) -> StructField

//go:linkname badlinkname_rtype_field_align reflect.(*rtype).FieldAlign
extern function badlinkname_rtype_field_align(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_field_by_index reflect.(*rtype).FieldByIndex
extern function badlinkname_rtype_field_by_index(_: &Rtype, _: [integer]) -> StructField

//go:linkname badlinkname_rtype_field_by_name reflect.(*rtype).FieldByName
extern function badlinkname_rtype_field_by_name(_: &Rtype, _: string) -> (StructField, boolean)

//go:linkname badlinkname_rtype_field_by_name_func reflect.(*rtype).FieldByNameFunc
extern function badlinkname_rtype_field_by_name_func(_: &Rtype, _: (string) -> boolean) -> (StructField, boolean)

//go:linkname badlinkname_rtype_implements reflect.(*rtype).Implements
extern function badlinkname_rtype_implements(_: &Rtype, _: Type) -> boolean

//go:linkname badlinkname_rtype_in reflect.(*rtype).In
extern function badlinkname_rtype_in(_: &Rtype, _: integer) -> Type

//go:linkname badlinkname_rtype_is_variadic reflect.(*rtype).IsVariadic
extern function badlinkname_rtype_is_variadic(_: &Rtype) -> boolean

//go:linkname badlinkname_rtype_key reflect.(*rtype).Key
extern function badlinkname_rtype_key(_: &Rtype) -> Type

//go:linkname badlinkname_rtype_kind reflect.(*rtype).Kind
extern function badlinkname_rtype_kind(_: &Rtype) -> Kind

//go:linkname badlinkname_rtype_len reflect.(*rtype).Len
extern function badlinkname_rtype_len(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_method reflect.(*rtype).Method
extern function badlinkname_rtype_method(_: &Rtype, _: integer) -> Method

//go:linkname badlinkname_rtype_method_by_name reflect.(*rtype).MethodByName
extern function badlinkname_rtype_method_by_name(_: &Rtype, _: string) -> (Method, boolean)

//go:linkname badlinkname_rtype_name reflect.(*rtype).Name
extern function badlinkname_rtype_name(_: &Rtype) -> string

//go:linkname badlinkname_rtype_num_field reflect.(*rtype).NumField
extern function badlinkname_rtype_num_field(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_num_in reflect.(*rtype).NumIn
extern function badlinkname_rtype_num_in(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_num_method reflect.(*rtype).NumMethod
extern function badlinkname_rtype_num_method(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_num_out reflect.(*rtype).NumOut
extern function badlinkname_rtype_num_out(_: &Rtype) -> integer

//go:linkname badlinkname_rtype_out reflect.(*rtype).Out
extern function badlinkname_rtype_out(_: &Rtype, _: integer) -> Type

//go:linkname badlinkname_rtype_pkg_path reflect.(*rtype).PkgPath
extern function badlinkname_rtype_pkg_path(_: &Rtype) -> string

//go:linkname badlinkname_rtype_size reflect.(*rtype).Size
extern function badlinkname_rtype_size(_: &Rtype) -> uintptr

//go:linkname badlinkname_rtype_string reflect.(*rtype).String
extern function badlinkname_rtype_string(_: &Rtype) -> string

//go:linkname badlinkname_rtype_ptr_to reflect.(*rtype).ptrTo
extern function badlinkname_rtype_ptr_to(_: &Rtype) -> &abi::Type

//go:linkname badlinkname_value_pointer reflect.(*Value).pointer
extern function badlinkname_value_pointer(_: Value) -> unsafe::Pointer

//go:linkname value_interface reflect.valueInterface
