// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/package.go
module ir

import cmd.compile.internal.types

// A Package holds information about the package being compiled.
export struct Package {
    export imports: [&types::Pkg],
    export inits: [&Func],
    export funcs: [&Func],
    export externs: [&Name],
    export asm_hdr_decls: [&Name],
    export cgo_pragmas: [[string]],
    export embeds: [&Name],
    export plugin_exports: [&Name],
}
