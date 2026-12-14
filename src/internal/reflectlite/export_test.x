// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/export_test.go
module reflectlite

import unsafe

//go:linkname field internal/reflectlite.Field
// field returns the i'th field of the struct v.
// It panics if v's Kind is not Struct or i is out of range.
export function field(v: Value, i: integer) -> Value {
    if v.flag.kind() != STRUCT {
        panic(&ValueError { method: "reflect.Value.Field", kind: v.flag.kind() })
    }
    let mutable tt = v.typ() as unsafe::Pointer as &StructType
    if i as uint >= tt.fields.length() as uint {
        panic("reflect: Field index out of range")
    }
    let mutable field = &tt.fields[i]
    let mutable typ = field.typ
    let mutable fl = (v.flag & (FLAG_STICKY_RO | FLAG_INDIR | FLAG_ADDR)) | (typ.kind() as Flag)
    if not field.name.is_exported() {
        if field.embedded() {
            fl |= FLAG_EMBED_RO
        } else {
            fl |= FLAG_STICKY_RO
        }
    }
    let ptr = add(v.ptr, field.offset, "same as non-reflect &v.field")
    return Value { typ_: typ, ptr: ptr, flag: fl }
}

//go:linkname t_field internal/reflectlite.TField
export function t_field(typ: Type, i: integer) -> Type {
    let mutable t = assert_as<Rtype>(typ)
    if t.type.kind() != STRUCT {
        panic("reflect: Field of non-struct type")
    }
    let tt = t.type as unsafe::Pointer as &StructType
    return struct_field_type(tt, i)
}

//go:linkname struct_field_type internal/reflectlite.StructFieldType
// Field returns the i'th struct field.
export function struct_field_type(mutable t: &StructType, i: integer) -> Type {
    if i < 0 or i >= t.fields.length() {
        panic("reflect: Field index out of bounds")
    }
    let p = &t.fields[i]
    return to_type(p.typ)
}

//go:linkname zero internal/reflectlite.Zero
// zero returns a Value representing the zero value for the specified type.
// The result is different from the zero value of the Value struct,
// which represents no value at all.
// For example, Zero(TypeOf(42)) returns a Value with Kind Int and value 0.
// The returned value is neither addressable nor settable.
export function zero(typ: Type) -> Value {
    if typ == nil {
        panic("reflect: Zero(nil)")
    }
    let mutable t = typ.common()
    let fl = t.kind() as Flag
    if not t.is_direct_iface() {
        return Value { typ_: t, ptr: unsafe_new(t), flag: fl | FLAG_INDIR }
    }
    return Value { typ_: t, ptr: nil, flag: fl }
}

//go:linkname to_interface internal/reflectlite.ToInterface
// to_interface returns v's current value as an interface{}.
// It is equivalent to:
// var i interface{} = (v's underlying value)
// It panics if the Value was obtained by accessing
// unexported struct fields.
export function to_interface(v: Value) -> any {
    return value_interface(v)
}

export struct EmbedWithUnexpMeth {}

function (EmbedWithUnexpMeth).f() {
}

interface PinUnexpMeth {
    private function f()
}

//go:linkname pin_unexp_meth_i internal/reflectlite.pinUnexpMethI
let pin_unexp_meth_i = EmbedWithUnexpMeth {} as PinUnexpMeth

//go:linkname first_method_name_bytes internal/reflectlite.FirstMethodNameBytes
export function first_method_name_bytes(t: Type) -> &byte {
    _ = pin_unexp_meth_i
    let mutable ut = t.uncommon()
    if ut == nil {
        panic("type has no methods")
    }
    let m = ut.methods()[0]
    let mname = (assert_as<Rtype>(t)).name_off(m.name)
    if *mname.data_checked(0, "name flag field") & (1 << 2) == 0 {
        panic("method name does not have pkgPath *string")
    }
    return mname.bytes
}

export struct Buffer {
    buf: [byte],
}
