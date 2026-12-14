// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Helper functions exported for the compiler.
// Do not use internally.

// Translated from go1.27.5 src/cmd/compile/internal/types2/compilersupport.go
module types2

// If t is a pointer, AsPointer returns that type, otherwise it returns nil.
export function as_pointer(t: Type) -> &Pointer {
    let (u, _) = try_as<&Pointer>(t.underlying())
    return u
}

// If typ is a type parameter, CoreType returns the single underlying
// type of all types in the corresponding type constraint if it exists, or
// nil otherwise. If the type set contains only unrestricted and restricted
// channel types (with identical element types), the single underlying type
// is the restricted channel type if the restrictions are always the same.
// If typ is not a type parameter, CoreType returns the underlying type.
export function core_type(t: Type) -> Type {
    let (u, _) = common_under(t, nil)
    return u
}

// range_key_val returns the key and value types for a range over typ.
// It panics if range over typ is invalid.
export function range_key_val(typ: Type) -> (Type, Type) {
    let (key, val, _, ok) = range_key_val_inner(nil, typ, nil)
    assert(ok)
    return (key, val)
}
