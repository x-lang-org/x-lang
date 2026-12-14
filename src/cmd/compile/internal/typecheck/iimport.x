// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Indexed package import.
// See iexport.go for the export data format.

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/iimport.go
module typecheck

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types

// have_inline_body reports whether we have fn's inline body available
// for inlining.
// It's a function literal so that it can be overridden for
// GOEXPERIMENT=unified.
export let have_inline_body = function(fn: &ir::Func) -> boolean {
    base::fatalf("HaveInlineBody not overridden")
    panic("unreachable")
}

export function set_base_type_index(mutable t: &types::Type, i: int64, pi: int64) {
    if t.obj() == nil {
        base::fatalf("SetBaseTypeIndex on non-defined type %v", t)
    }
    if i != -1 and pi != -1 {
        type_sym_idx[t] = ([int64; 2]) { i, pi }
    }
}

// Map imported type T to the index of type descriptor symbols of T and *T,
// so we can use index to reference the symbol.
// TODO(mdempsky): Store this information directly in the Type's Name.
let mutable type_sym_idx = ({&types::Type: [int64; 2]})::new()

export function base_type_index(mutable t: &types::Type) -> int64 {
    let mutable tbase = t
    if t.is_ptr() and t.sym() == nil and t.elem().sym() != nil {
        tbase = t.elem()
    }
    let (i, ok) = type_sym_idx[tbase]
    if not ok {
        return -1
    }
    if t != tbase {
        return i[1]
    }
    return i[0]
}
