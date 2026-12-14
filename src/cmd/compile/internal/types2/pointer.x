// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/pointer.go
module types2

// A Pointer represents a pointer type.
export struct Pointer {
    base: Type,
}

// new_pointer returns a new pointer type for the given element (base) type.
export function new_pointer(elem: Type) -> &Pointer {
    return &Pointer { base: elem }
}

// Pointer.elem returns the element type for the given pointer p.
export function (p: &Pointer).elem() -> Type {
    return p.base
}

export function (p: &Pointer).underlying() -> Type {
    return p
}

export function (p: &Pointer).string() -> string {
    return type_string(p, nil)
}
