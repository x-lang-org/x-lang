// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/map.go
module types2

// A Map represents a map type.
export struct Map {
    key_field: Type,
    elem_field: Type,
}

// new_map returns a new map for the given key and element types.
export function new_map(key: Type, elem: Type) -> &Map {
    return &Map { key_field: key, elem_field: elem }
}

// Map.key returns the key type of map m.
export function (m: &Map).key() -> Type {
    return m.key_field
}

// Map.elem returns the element type of map m.
export function (m: &Map).elem() -> Type {
    return m.elem_field
}

export function (t: &Map).underlying() -> Type {
    return t
}

export function (t: &Map).string() -> string {
    return type_string(t, nil)
}
