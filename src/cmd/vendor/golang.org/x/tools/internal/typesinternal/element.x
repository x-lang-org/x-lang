// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/element.go
module typesinternal

import fmt
import go.types
import "golang.org/x/tools/go/types/typeutil"

// for_each_element calls f for type T and each type reachable from its
// type through reflection. It does this by recursively stripping off
// type constructors; in addition, for each named type N, the type *N
// is added to the result as it may have additional methods.
// The caller must provide an initially empty set used to de-duplicate
// identical types, potentially across multiple calls to ForEachElement.
// (Its final value holds all the elements seen, matching the arguments
// passed to f.)
// TODO(adonovan): share/harmonize with go/callgraph/rta.
export function for_each_element(mutable rtypes: &typeutil::Map, mutable msets: &typeutil::MethodSetCache, t: types::Type, f: (types::Type) -> unit) {
    let mutable visit: (types::Type, boolean) -> unit = nil
    visit = function(t: types::Type, skip: boolean) {
        if not skip {
            {
                let (seen, _) = try_as<boolean>(rtypes.set(t, true))
                if seen {
                    return
                }
            }
            f(t)
        }
        let mutable tmset = msets.method_set(t)
        for method in tmset.methods() {
            let mutable sig = assert_as<&types::Signature>(method.type())
            if sig.type_params() != nil {
                continue
            }
            visit(sig.params(), true)
            visit(sig.results(), true)
        }
        {
            let t = t
            when t is {
                &types::Alias as t => {
                    visit(types::unalias(t), skip)
                }
                &types::Basic => {
                }
                &types::Interface => {
                }
                &types::Pointer as t => {
                    visit(t.elem(), false)
                }
                &types::Slice as t => {
                    visit(t.elem(), false)
                }
                &types::Chan as t => {
                    visit(t.elem(), false)
                }
                &types::Map as t => {
                    visit(t.key(), false)
                    visit(t.elem(), false)
                }
                &types::Signature as t => {
                    if t.recv() != nil {
                        panic(fmt::sprintf("Signature %s has Recv %s", t, t.recv()))
                    }
                    visit(t.params(), true)
                    visit(t.results(), true)
                }
                &types::Named as t => {
                    visit(types::new_pointer(t), false)
                    visit(t.underlying(), true)
                }
                &types::Array as t => {
                    visit(t.elem(), false)
                }
                &types::Struct as t => {
                    {
                        let mutable i = 0
                        let n = t.num_fields()
                        while i < n {
                            visit(t.field(i).type(), false)
                            i += 1
                        }
                    }
                }
                &types::Tuple as t => {
                    {
                        let mutable i = 0
                        let n = t.len()
                        while i < n {
                            visit(t.at(i).type(), false)
                            i += 1
                        }
                    }
                }
                &types::TypeParam | &types::Union as t => {
                    panic(fmt::sprintf("ForEachElement called on type containing %T", t))
                }
                _ => {
                    panic(fmt::sprintf("ForEachElement called on unexpected type %T", t))
                }
            }
        }
    }
    visit(t, false)
}
