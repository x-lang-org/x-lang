// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/types.go
module noder

import cmd.compile.internal.types
import cmd.compile.internal.types2

let basics: [&&types::Type; 26] = [
    &(&types::Type)::zero(), &types::types[types::TBOOL], &types::types[types::TINT],
    &types::types[types::TINT8], &types::types[types::TINT16], &types::types[types::TINT32],
    &types::types[types::TINT64], &types::types[types::TUINT], &types::types[types::TUINT8],
    &types::types[types::TUINT16], &types::types[types::TUINT32],
    &types::types[types::TUINT64], &types::types[types::TUINTPTR],
    &types::types[types::TFLOAT32], &types::types[types::TFLOAT64],
    &types::types[types::TCOMPLEX64], &types::types[types::TCOMPLEX128],
    &types::types[types::TSTRING], &types::types[types::TUNSAFEPTR], &types::untyped_bool,
    &types::untyped_int, &types::untyped_rune, &types::untyped_float, &types::untyped_complex,
    &types::untyped_string, &types::types[types::TNIL]
]

let dirs: [types::ChanDir; 3] = [types::CBOTH, types::CSEND, types::CRECV]

// deref2 does a single deref of types2 type t, if it is a pointer type.
function deref2(mutable t: types2::Type) -> types2::Type {
    {
        let mutable ptr = types2::as_pointer(t)
        if ptr != nil {
            t = ptr.elem()
        }
    }
    return t
}
