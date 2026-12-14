// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/types/typeutil/ui.go
module typeutil

import go.types

// intuitive_method_set returns the intuitive method set of a type T,
// which is the set of methods you can call on an addressable value of
// that type.
// The result always contains MethodSet(T), and is exactly MethodSet(T)
// for interface types and for pointer-to-concrete types.
// For all other concrete types T, the result additionally
// contains each method belonging to *T if there is no identically
// named method on T itself.
// This corresponds to user intuition about method sets;
// this function is intended only for user interfaces.
// The order of the result is as for types.MethodSet(T).
export function intuitive_method_set(t: types::Type, mutable msets: &MethodSetCache) -> [&types::Selection] {
    let is_pointer_to_concrete = function(t: types::Type) -> boolean {
        let (mutable ptr, ok) = try_as<&types::Pointer>(types::unalias(t))
        return ok and not types::is_interface(ptr.elem())
    }
    let mutable result: [&types::Selection] = nil
    let mutable mset = msets.method_set(t)
    if types::is_interface(t) or is_pointer_to_concrete(t) {
        {
            let mutable i = 0
            let n = mset.len()
            while i < n {
                result = result.appending(mset.at(i))
                i += 1
            }
        }
    } else {
        let mutable pmset = msets.method_set(types::new_pointer(t))
        {
            let mutable i = 0
            let n = pmset.len()
            while i < n {
                let mutable meth = pmset.at(i)
                {
                    let m = mset.lookup(meth.obj().pkg(), meth.obj().name())
                    if m != nil {
                        meth = m
                    }
                }
                result = result.appending(meth)
                i += 1
            }
        }
    }
    return result
}
