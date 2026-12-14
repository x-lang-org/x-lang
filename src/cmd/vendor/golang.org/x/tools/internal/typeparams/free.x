// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typeparams/free.go
module typeparams

import go.types

// Free is a memoization of the set of free type parameters within a
// type. It makes a sequence of calls to `Free.has` for overlapping
// types more efficient. The zero value is ready for use.
// NOTE: Adapted from go/types/infer.go. If it is later exported, factor.
export struct Free {
    seen: {types::Type: boolean},
}

// Free.has reports whether the specified type has a free type parameter.
export function (mutable w: &Free).has(typ: types::Type) -> boolean {
    let res: boolean = false
    {
        let (x, ok) = w.seen[typ]
        if ok {
            return x
        }
    }
    if w.seen == nil {
        w.seen = ({types::Type: boolean})::new()
    }
    w.seen[typ] = false
    defer function() {
        w.seen[typ] = res
    }()
    {
        let t = typ
        when t is {
            nil | &types::Basic => {
                break
            }
            &types::Alias as t => {
                if t.type_params().len() > t.type_args().len() {
                    return true
                }
                return w.has(types::unalias(t))
            }
            &types::Array as t => {
                return w.has(t.elem())
            }
            &types::Slice as t => {
                return w.has(t.elem())
            }
            &types::Struct as t => {
                {
                    let mutable i = 0
                    let n = t.num_fields()
                    while i < n {
                        if w.has(t.field(i).type()) {
                            return true
                        }
                        i += 1
                    }
                }
            }
            &types::Pointer as t => {
                return w.has(t.elem())
            }
            &types::Tuple as t => {
                let n = t.len()
                for i in 0..<n {
                    if w.has(t.at(i).type()) {
                        return true
                    }
                }
            }
            &types::Signature as t => {
                return w.has(t.params()) or w.has(t.results())
            }
            &types::Interface as t => {
                {
                    let mutable i = 0
                    let n = t.num_methods()
                    while i < n {
                        if w.has(t.method(i).type()) {
                            return true
                        }
                        i += 1
                    }
                }
                let (terms, err) = interface_term_set(t)
                if err != nil {
                    return false
                }
                for term in terms {
                    if w.has(term.type()) {
                        return true
                    }
                }
            }
            &types::Map as t => {
                return w.has(t.key()) or w.has(t.elem())
            }
            &types::Chan as t => {
                return w.has(t.elem())
            }
            &types::Named as t => {
                let mutable args = t.type_args()
                {
                    let mutable params = t.type_params()
                    if params.len() > args.len() {
                        return true
                    }
                }
                {
                    let mutable i = 0
                    let n = args.len()
                    while i < n {
                        if w.has(args.at(i)) {
                            return true
                        }
                        i += 1
                    }
                }
                return w.has(t.underlying())
            }
            &types::TypeParam => {
                return true
            }
            _ => {
                panic(t)
            }
        }
    }
    return false
}
