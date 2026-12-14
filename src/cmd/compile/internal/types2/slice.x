// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/slice.go
module types2

// A Slice represents a slice type.
export struct Slice {
    elem_field: Type,
}

// new_slice returns a new slice type for the given element type.
export function new_slice(elem: Type) -> &Slice {
    return &Slice { elem_field: elem }
}

// Slice.elem returns the element type of slice s.
export function (s: &Slice).elem() -> Type {
    return s.elem_field
}

export function (s: &Slice).underlying() -> Type {
    return s
}

export function (s: &Slice).string() -> string {
    return type_string(s, nil)
}
