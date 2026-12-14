// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/recv.go
module typesinternal

import go.types

// receiver_named returns the named type (if any) associated with the
// type of recv, which may be of the form N or *N, or aliases thereof.
// It also reports whether a Pointer was present.
// The named result may be nil if recv is from a method on an
// anonymous interface or struct types or in ill-typed code.
export function receiver_named(mutable recv: &types::Var) -> (boolean, &types::Named) {
    let mutable is_ptr: boolean = false
    let mutable named: &types::Named = nil
    let mutable t = recv.object.type()
    {
        let (mutable ptr, ok) = try_as<&types::Pointer>(types::unalias(t))
        if ok {
            is_ptr = true
            t = ptr.elem()
        }
    }
    (named, _) = try_as<&types::Named>(types::unalias(t))
    return (is_ptr, named)
}

// unpointer returns T given *T or an alias thereof.
// For all other types it is the identity function.
// It does not look at underlying types.
// The result may be an alias.
// Use this function to strip off the optional pointer on a receiver
// in a field or method selection, without losing the named type
// (which is needed to compute the method set).
// See also [typeparams.MustDeref], which removes one level of
// indirection from the type, regardless of named types (analogous to
// a LOAD instruction).
export function unpointer(t: types::Type) -> types::Type {
    {
        let (mutable ptr, ok) = try_as<&types::Pointer>(types::unalias(t))
        if ok {
            return ptr.elem()
        }
    }
    return t
}
