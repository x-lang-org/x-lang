// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/qualifier.go
module typesinternal

import go.ast
import go.types
import strconv

// file_qualifier returns a `types::Qualifier` function that qualifies
// imported symbols appropriately based on the import environment of a given
// file.
// If the same package is imported multiple times, the last appearance is
// recorded.
// TODO(adonovan): this function ignores the effect of shadowing. It
// should accept a `token::Pos` and a `types::Info` and compute only the
// set of imports that are not shadowed at that point, analogous to
// [analysis.AddImport]. It could also compute (as a side
// effect) the set of additional imports required to ensure that there
// is an accessible import for each necessary package, making it
// converge even more closely with AddImport.
export function file_qualifier(f: &ast::File, pkg: &types::Package) -> types::Qualifier {
    let mutable imports = ({string: string})::new()
    for imp in f.imports {
        if imp.name != nil and imp.name.name != "_" {
            let (path, _) = strconv::unquote(imp.path.value)
            imports[path] = imp.name.name
        }
    }
    return function(mutable p: &types::Package) -> string {
        if p == nil or p == pkg {
            return ""
        }
        {
            let (name, ok) = imports[p.path()]
            if ok {
                if name == "." {
                    return ""
                } else {
                    return name
                }
            }
        }
        return p.name()
    }
}
