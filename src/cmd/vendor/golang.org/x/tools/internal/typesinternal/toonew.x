// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/toonew.go
module typesinternal

import go.types
import "golang.org/x/tools/internal/stdlib"
import "golang.org/x/tools/internal/versions"

// too_new_std_symbols computes the set of package-level symbols
// exported by pkg that are not available at the specified version.
// The pkg is allowed to contain type errors.
export function too_new_std_symbols(mutable pkg: &types::Package, version: string) -> {types::Object: stdlib::Symbol} {
    let mutable disallowed = ({types::Object: stdlib::Symbol})::new()
    if pkg.path() == "testing/synctest" and versions::at_least(version, "go1.24") {
        return disallowed
    }
    let symbols = stdlib::package_symbols[pkg.path()]
    for sym in symbols {
        if versions::before(version, sym.version.string()) {
            when sym.kind is {
                stdlib::FUNC | stdlib::VAR | stdlib::CONST | stdlib::TYPE => {
                    disallowed[pkg.scope().lookup(sym.name)] = sym
                }
            }
        }
    }
    let no_sym = stdlib::Symbol {}
    let mutable depth = ({types::Object: integer})::new()
    for sym in symbols {
        if not versions::before(version, sym.version.string()) {
            continue
        }
        let mutable obj: types::Object = nil
        let mutable indices: [integer] = nil
        when sym.kind is {
            stdlib::FIELD => {
                let (typename, name) = sym.split_field()
                {
                    let t = pkg.scope().lookup(typename)
                    if t != nil and disallowed[t] == no_sym {
                        (obj, indices, _) = types::lookup_field_or_method(t.type(), false, pkg, name)
                    }
                }
            }
            stdlib::METHOD => {
                let (ptr, recvname, name) = sym.split_method()
                {
                    let t = pkg.scope().lookup(recvname)
                    if t != nil and disallowed[t] == no_sym {
                        (obj, indices, _) = types::lookup_field_or_method(t.type(), ptr, pkg, name)
                    }
                }
            }
        }
        if obj != nil {
            {
                let (min, ok) = depth[obj]
                if not ok or indices.length() < min {
                    depth[obj] = indices.length()
                    disallowed[obj] = sym
                }
            }
        }
    }
    return disallowed
}
