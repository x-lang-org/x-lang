// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// * Plan 9 a.out constants and data structures
// 

// Translated from go1.27.5 src/debug/plan9obj/plan9obj.go
module plan9obj

// Plan 9 Program header.
struct Prog {
    export magic: uint32,
    export text: uint32,
    export data: uint32,
    export bss: uint32,
    export syms: uint32,
    export entry: uint32,
    export spsz: uint32,
    export pcsz: uint32,
}

// Plan 9 symbol table entries.
struct Sym_inner {
    value: uint64,
    typ: byte,
    name: [byte],
}

export const MAGIC64 = 0x8000

export const MAGIC386 = (4 * 11 + 0) * 11 + 7

export const MAGIC_AMD64 = (4 * 26 + 0) * 26 + 7 + MAGIC64

export const MAGIC_ARM = (4 * 20 + 0) * 20 + 7
