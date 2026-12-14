// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/symtab.go
module ir

import cmd.compile.internal.types
import cmd.internal.obj

// syms holds known symbols.
export let mutable syms = SymsStruct {}

struct SymsStruct {
    export assert_e2_i: &obj::LSym,
    export assert_e2_i2: &obj::LSym,
    export asanread: &obj::LSym,
    export asanwrite: &obj::LSym,
    export cgo_check_memmove: &obj::LSym,
    export cgo_check_ptr_write: &obj::LSym,
    export check_ptr_alignment: &obj::LSym,
    export deferproc: &obj::LSym,
    export deferprocat: &obj::LSym,
    export deferproc_stack: &obj::LSym,
    export deferreturn: &obj::LSym,
    export duffcopy: &obj::LSym,
    export duffzero: &obj::LSym,
    export gc_write_barrier: [&obj::LSym; 8],
    export goschedguarded: &obj::LSym,
    export growslice: &obj::LSym,
    export growslice_buf: &obj::LSym,
    export growslice_buf_no_alias: &obj::LSym,
    export growslice_no_alias: &obj::LSym,
    export move_slice: &obj::LSym,
    export move_slice_no_scan: &obj::LSym,
    export move_slice_no_cap: &obj::LSym,
    export move_slice_no_cap_no_scan: &obj::LSym,
    export interface_switch: &obj::LSym,
    export malloc_gc: &obj::LSym,
    export malloc_gc_tiny: &obj::LSym,
    export malloc_gc_small_no_scan: [&obj::LSym; 8],
    export malloc_gc_small_scan_no_header: [&obj::LSym; 8],
    export memmove: &obj::LSym,
    export memequal: &obj::LSym,
    export msanread: &obj::LSym,
    export msanwrite: &obj::LSym,
    export msanmove: &obj::LSym,
    export newobject: &obj::LSym,
    export newproc: &obj::LSym,
    export panic_bounds: &obj::LSym,
    export panic_extend: &obj::LSym,
    export panicdivide: &obj::LSym,
    export panicshift: &obj::LSym,
    export panicdottype_e: &obj::LSym,
    export panicdottype_i: &obj::LSym,
    export panicnildottype: &obj::LSym,
    export panicoverflow: &obj::LSym,
    export panic_simd_imm: &obj::LSym,
    export racefuncenter: &obj::LSym,
    export racefuncexit: &obj::LSym,
    export raceread: &obj::LSym,
    export racereadrange: &obj::LSym,
    export racewrite: &obj::LSym,
    export racewriterange: &obj::LSym,
    export type_assert: &obj::LSym,
    export wb_zero: &obj::LSym,
    export wb_move: &obj::LSym,
    export sig_panic: &obj::LSym,
    export staticuint64s: &obj::LSym,
    export typedmemmove: &obj::LSym,
    export udiv: &obj::LSym,
    export write_barrier: &obj::LSym,
    export zerobase: &obj::LSym,
    export zero_val: &obj::LSym,
    export arm64_has_atomics: &obj::LSym,
    export arm_has_vf_pv4: &obj::LSym,
    export loong64_has_lamcas: &obj::LSym,
    export loong64_has_lam_bh: &obj::LSym,
    export loong64_has_dbar_hints: &obj::LSym,
    export loong64_has_lsx: &obj::LSym,
    export riscv64_has_zbb: &obj::LSym,
    export x86_has_avx: &obj::LSym,
    export x86_has_fma: &obj::LSym,
    export x86_has_popcnt: &obj::LSym,
    export x86_has_sse41: &obj::LSym,
    export wasm_div: &obj::LSym,
    export wasm_trunc_s: &obj::LSym,
    export wasm_trunc_u: &obj::LSym,
}

// pkgs holds known packages.
export let mutable pkgs = struct { export go: &types::Pkg, export itab: &types::Pkg, export runtime: &types::Pkg, export internal_maps: &types::Pkg, export coverage: &types::Pkg } {}
