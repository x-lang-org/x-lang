// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/array.go
module types2

// An Array represents an array type.
export struct Array {
    len_field: int64,
    elem_field: Type,
}

// new_array returns a new array type for the given element type and length.
// A negative length indicates an unknown length.
export function new_array(elem: Type, len: int64) -> &Array {
    return &Array { len_field: len, elem_field: elem }
}

// Array.len returns the length of array a.
// A negative result indicates an unknown length.
export function (a: &Array).len() -> int64 {
    return a.len_field
}

// Array.elem returns element type of array a.
export function (a: &Array).elem() -> Type {
    return a.elem_field
}

export function (a: &Array).underlying() -> Type {
    return a
}

export function (a: &Array).string() -> string {
    return type_string(a, nil)
}
