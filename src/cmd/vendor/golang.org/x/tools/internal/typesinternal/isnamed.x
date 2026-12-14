// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/isnamed.go
module typesinternal

import go.types
import slices

// is_type_named reports whether t is (or is an alias for) a
// package-level defined type with the given package path and one of
// the given names. It returns false if t is nil.
// This function avoids allocating the concatenation of "pkg.Name",
// which is important for the performance of syntax matching.
export function is_type_named(t: types::Type, pkg_path: string, names: [string]...) -> boolean {
    {
        let (mutable named, ok) = try_as<&types::Named>(types::unalias(t))
        if ok {
            let mutable tname = named.obj()
            return tname != nil and is_package_level(tname) and tname.object.pkg().path() == pkg_path and slices::contains(names, tname.object.name())
        }
    }
    return false
}

// is_pointer_to_named reports whether t is (or is an alias for) a pointer to a
// package-level defined type with the given package path and one of the given
// names. It returns false if t is not a pointer type.
export function is_pointer_to_named(t: types::Type, pkg_path: string, names: [string]...) -> boolean {
    let r = unpointer(t)
    if r == t {
        return false
    }
    return is_type_named(r, pkg_path, names...)
}

// is_function_named reports whether obj is a package-level function
// defined in the given package and has one of the given names.
// It returns false if obj is nil.
// This function avoids allocating the concatenation of "pkg.Name",
// which is important for the performance of syntax matching.
export function is_function_named(obj: types::Object, pkg_path: string, names: [string]...) -> boolean {
    let (mutable f, ok) = try_as<&types::Func>(obj)
    return ok and is_package_level(obj) and f.pkg().path() == pkg_path and f.signature().recv() == nil and slices::contains(names, f.object.name())
}

// is_method_named reports whether obj is a method defined on a
// package-level type with the given package and type name, and has
// one of the given names. It returns false if obj is nil.
// This function avoids allocating the concatenation of "pkg.TypeName.Name",
// which is important for the performance of syntax matching.
export function is_method_named(obj: types::Object, pkg_path: string, type_name: string, names: [string]...) -> boolean {
    {
        let (mutable fn, ok) = try_as<&types::Func>(obj)
        if ok {
            {
                let recv = fn.signature().recv()
                if recv != nil {
                    let (_, t) = receiver_named(recv)
                    return t != nil and is_type_named(t, pkg_path, type_name) and slices::contains(names, fn.object.name())
                }
            }
        }
    }
    return false
}
