// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Debug arguments, set by -d flag.

// X 0.0.2 — src/cmd/compile/internal/base/debug.x
module base

// debug holds the parsed debugging configuration values.
export let mutable debug: DebugFlags

// DebugFlags defines the debugging configuration values (see var Debug).
// Each struct field is a different value, named for the lower-case of the field name.
// Each field must be an int or string and must have a `help` struct tag.
// Don't forget to note that concurrency is "ok" when it is,
// else the compiler will serialize for that flag.
// The -d option takes a comma-separated list of settings.
// Each setting is name=value; for ints, name is short for name=1.
export struct DebugFlags {
    export align_hot: integer `help:"enable hot block alignment (currently requires -pgo)" concurrent:"ok"`,
    export append: integer `help:"print information about append compilation"`,
    export ast_dump: string `help:"for specified function/method, dump AST/IR at interesting points in compilation, to file pkg.func.ast. Use leading ~ for regular expression match."`,
    export checkptr: integer `help:"instrument unsafe pointer conversions\n0: instrumentation disabled\n1: conversions involving unsafe.Pointer are instrumented\n2: conversions to unsafe.Pointer force heap allocation" concurrent:"ok"`,
    export closure: integer `help:"print information about closure compilation"`,
    export compress_instructions: integer `help:"use compressed instructions when possible (if supported by architecture)" concurrent:"ok"`,
    export converthash: string `help:"hash value for use in debugging changes to platform-dependent float-to-[u]int conversion" concurrent:"ok"`,
    export defer: integer `help:"print information about defer compilation"`,
    export disable_nil: integer `help:"disable nil checks" concurrent:"ok"`,
    export dump_inl_func_props: string `help:"dump function properties from inl heuristics to specified file"`,
    export dump_inl_call_site_scores: integer `help:"dump scored callsites during inlining"`,
    export inl_score_adj: string `help:"set inliner score adjustments (ex: -d=inlscoreadj=panicPathAdj:10/passConstToNestedIfAdj:-90)" concurrent:"ok"`,
    export inl_budget_slack: integer `help:"amount to expand the initial inline budget when new inliner enabled. Defaults to 80 if option not set." concurrent:"ok"`,
    export dump_ptrs: integer `help:"show Node pointers values in dump output"`,
    export dwarf_inl: integer `help:"print information about DWARF inlined function creation"`,
    export escape_mutations_calls: integer `help:"print extra escape analysis diagnostics about mutations and calls" concurrent:"ok"`,
    export escape_debug: integer `help:"print information about escape analysis and resulting optimizations" concurrent:"ok"`,
    export escape_alias: integer `help:"print information about alias analysis" concurrent:"ok"`,
    export escape_alias_check: integer `help:"enable additional validation for alias analysis" concurrent:"ok"`,
    export export: integer `help:"print export data"`,
    export fips_hash: string `help:"hash value for FIPS debugging" concurrent:"ok"`,
    export fmahash: string `help:"hash value for use in debugging platform-dependent multiply-add use" concurrent:"ok"`,
    export free_append: integer `help:"insert frees of append results when proven safe (0 disabled, 1 enabled, 2 enabled + log)" concurrent:"ok"`,
    export gc_adjust: integer `help:"log adjustments to GOGC" concurrent:"ok"`,
    export gc_check: integer `help:"check heap/gc use by compiler" concurrent:"ok"`,
    export gc_prog: integer `help:"print dump of GC programs"`,
    export gc_start: integer `help:"specify \"starting\" compiler's heap size in MiB" concurrent:"ok"`,
    export gossahash: string `help:"hash value for use in debugging the compiler"`,
    export inl_funcs_with_closures: integer `help:"allow functions with closures to be inlined" concurrent:"ok"`,
    export inl_static_init: integer `help:"allow static initialization of inlined calls" concurrent:"ok"`,
    export interface_cycles: integer `help:"allow anonymous interface cycles" concurrent:"ok"`,
    export libfuzzer: integer `help:"enable coverage instrumentation for libfuzzer"`,
    export literal_alloc_hash: string `help:"hash value for use in debugging literal allocation optimizations" concurrent:"ok"`,
    export loop_var: integer `help:"shared (0), 1 (private loop variables, default), 2, private + log" concurrent:"ok"`,
    export loop_var_hash: string `help:"for debugging changes in loop behavior. Overrides experiment and loopvar flag." concurrent:"ok"`,
    export location_lists: integer `help:"print information about DWARF location list creation"`,
    export max_shape_len: integer `help:"hash shape names longer than this threshold (default 500)" concurrent:"ok"`,
    export merge_locals: integer `help:"merge together non-interfering local stack slots" concurrent:"ok"`,
    export merge_locals_dump_func: string `help:"dump specified func in merge locals"`,
    export merge_locals_hash: string `help:"hash value for debugging stack slot merging of local variables" concurrent:"ok"`,
    export merge_locals_trace: integer `help:"trace debug output for locals merging"`,
    export merge_locals_h_trace: integer `help:"hash-selected trace debug output for locals merging"`,
    export nil_val: integer `help:"print information about nil checks"`,
    export no_dead_locals: integer `help:"disable deadlocals pass" concurrent:"ok"`,
    export no_open_defer: integer `help:"disable open-coded defers" concurrent:"ok"`,
    export no_ref_name: integer `help:"do not include referenced symbol names in object file" concurrent:"ok"`,
    export pc_tab: string `help:"print named pc-value table\nOne of: pctospadj, pctofile, pctoline, pctoinline, pctopcdata"`,
    export panic: integer `help:"show all compiler panics"`,
    export reshape: integer `help:"print information about expression reshaping"`,
    export shapify: integer `help:"print information about shaping recursive types"`,
    export simd: integer `help:"print information about simd analysis and code transformation" concurrent:"ok"`,
    export slice: integer `help:"print information about slice compilation"`,
    export soft_float: integer `help:"force compiler to emit soft-float code" concurrent:"ok"`,
    export static_copy: integer `help:"print information about missed static copies" concurrent:"ok"`,
    export sync_frames: integer `help:"how many writer stack frames to include at sync points in unified export data" concurrent:"ok"`,
    export tail_call: integer `help:"print information about tail calls"`,
    export type_assert: integer `help:"print information about type assertion inlining"`,
    export wb: integer `help:"print information about write barriers"`,
    export abi_wrap: integer `help:"print information about ABI wrapper generation"`,
    export may_more_stack: string `help:"call named function before all stack growth checks" concurrent:"ok"`,
    export pgo_debug: integer `help:"debug profile-guided optimizations"`,
    export pgo_hash: string `help:"hash value for debugging profile-guided optimizations" concurrent:"ok"`,
    export pgo_inline: integer `help:"enable profile-guided inlining" concurrent:"ok"`,
    export pgo_inline_cdf_threshold: string `help:"cumulative threshold percentage for determining call sites as hot candidates for inlining" concurrent:"ok"`,
    export pgo_inline_budget: integer `help:"inline budget for hot functions" concurrent:"ok"`,
    export pgo_devirtualize: integer `help:"enable profile-guided devirtualization; 0 to disable, 1 to enable interface devirtualization, 2 to enable function devirtualization" concurrent:"ok"`,
    export range_func_check: integer `help:"insert code to check behavior of range iterator functions" concurrent:"ok"`,
    export variable_make_hash: string `help:"hash value for debugging stack allocation of variable-sized make results" concurrent:"ok"`,
    export variable_make_threshold: integer `help:"threshold in bytes for possible stack allocation of variable-sized make results" concurrent:"ok"`,
    export wrap_global_map_dbg: integer `help:"debug trace output for global map init wrapping"`,
    export wrap_global_map_ctl: integer `help:"global map init wrap control (0 => default, 1 => off, 2 => stress mode, no size cutoff)" concurrent:"ok"`,
    export zero_copy: integer `help:"enable zero-copy string->[]byte conversions" concurrent:"ok"`,
    export concurrent_ok: boolean,
}

// debug_ssa is called to set a -d ssa/... option.
// If nil, those options are reported as invalid options.
// If DebugSSA returns a non-empty string, that text is reported as a compiler error.
export let mutable debug_ssa: (string, string, integer, string) -> string
