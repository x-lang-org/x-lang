// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/sym/compilation_unit.go
module sym

import cmd.internal.dwarf

// LoaderSym holds a loader.Sym value. We can't refer to this
// type from the sym package since loader imports sym.
export type LoaderSym = uint32

// A CompilationUnit represents a set of source files that are compiled
// together. Since all Go sources in a Go package are compiled together,
// there's one CompilationUnit per package that represents all Go sources in
// that package, plus one for each assembly file.
// Equivalently, there's one CompilationUnit per object file in each Library
// loaded by the linker.
// These are used for both DWARF and pclntab generation.
export struct CompilationUnit {
    export lib: &Library,
    export pcln_index: integer,
    export p_cs: [dwarf::Range],
    export dw_info: &dwarf::DWDie,
    export file_table: [string],
    export consts: LoaderSym,
    export func_di_es: [LoaderSym],
    export var_di_es: [LoaderSym],
    export abs_fn_di_es: [LoaderSym],
    export range_syms: [LoaderSym],
    export textp: [LoaderSym],
    export addrs: {LoaderSym: uint32},
}
