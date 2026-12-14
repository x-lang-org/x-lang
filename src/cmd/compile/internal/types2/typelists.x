// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/typelists.go
module types2

import bytes

// TypeParamList holds a list of type parameters.
export struct TypeParamList {
    tparams: [&TypeParam],
}

// TypeParamList.len returns the number of type parameters in the list.
// It is safe to call on a nil receiver.
export function (mutable l: &TypeParamList).len() -> integer {
    return l.list().length()
}

// TypeParamList.at returns the i'th type parameter in the list.
export function (l: &TypeParamList).at(i: integer) -> &TypeParam {
    return l.tparams[i]
}

// TypeParamList.list is for internal use where we expect a []*TypeParam.
// TODO(rfindley): list should probably be eliminated: we can pass around a
// TypeParamList instead.
function (l: &TypeParamList).list() -> [&TypeParam] {
    if l == nil {
        return nil
    }
    return l.tparams
}

export function (l: &TypeParamList).string() -> string {
    let mutable buf = bytes::Buffer {}
    buf.write_byte('[')
    for (i, tparam) in l.tparams {
        if i > 0 {
            buf.write_string(", ")
        }
        write_type(&buf, tparam, nil)
    }
    buf.write_byte(']')
    return buf.string()
}

// TypeList holds a list of types.
export struct TypeList {
    types: [Type],
}

// new_type_list returns a new TypeList with the types in list.
function new_type_list(list: [Type]) -> &TypeList {
    if list.length() == 0 {
        return nil
    }
    return &TypeList { types: list }
}

// TypeList.len returns the number of types in the list.
// It is safe to call on a nil receiver.
export function (mutable l: &TypeList).len() -> integer {
    return l.list().length()
}

// TypeList.at returns the i'th type in the list.
export function (l: &TypeList).at(i: integer) -> Type {
    return l.types[i]
}

// TypeList.list is for internal use where we expect a []Type.
// TODO(rfindley): list should probably be eliminated: we can pass around a
// TypeList instead.
function (l: &TypeList).list() -> [Type] {
    if l == nil {
        return nil
    }
    return l.types
}

export function (l: &TypeList).string() -> string {
    let mutable buf = bytes::Buffer {}
    buf.write_byte('[')
    for (i, t) in l.types {
        if i > 0 {
            buf.write_string(", ")
        }
        write_type(&buf, t, nil)
    }
    buf.write_byte(']')
    return buf.string()
}

function bind_t_params(list: [&TypeParam]) -> &TypeParamList {
    if list.length() == 0 {
        return nil
    }
    for (i, typ) in list {
        if typ.index_field >= 0 {
            panic("type parameter bound more than once")
        }
        typ.index_field = i
    }
    return &TypeParamList { tparams: list }
}
