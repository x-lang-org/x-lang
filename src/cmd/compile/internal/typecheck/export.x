// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/export.go
module typecheck

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.src

// importfunc declares symbol s as an imported function with type t.
function importfunc(s: &types::Sym, t: &types::Type) {
    let fn = ir::new_func(src::no_x_pos, src::no_x_pos, s, t)
    importsym(fn.nname)
}

// importvar declares symbol s as an imported variable with type t.
function importvar(s: &types::Sym, t: &types::Type) {
    let mutable n = ir::new_name_at(src::no_x_pos, s, t)
    n.class = ir::PEXTERN
    importsym(n)
}

function importsym(mutable name: &ir::Name) {
    let mutable sym = name.sym()
    if sym.def != nil {
        base::fatalf("importsym of symbol that already exists: %v", sym.def)
    }
    sym.def = name
}
