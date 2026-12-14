// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Debug arguments, set by -d flag.

// Translated from go1.27.5 src/cmd/compile/internal/base/debug.go
module base

// debug holds the parsed debugging configuration values.
export let mutable debug = DebugFlags {}

// DebugFlags defines the debugging configuration values (see var Debug).
// Each struct field is a different value, named for the lower-case of the field name.
// Each field must be an int or string and must have a `help` struct tag.
// Don't forget to note that concurrency is "ok" when it is,
// else the compiler will serialize for that flag.
// The -d option takes a comma-separated list of settings.
// Each setting is name=value; for ints, name is short for name=1.
export struct DebugFlags {
    export align_hot: integer,
    export append: integer,
    export ast_dump: string,
    export checkptr: integer,
    export closure: integer,
    export compress_instructions: integer,
    export converthash: string,
    export defer: integer,
    export disable_nil: integer,
    export dump_inl_func_props: string,
    export dump_inl_call_site_scores: integer,
    export inl_score_adj: string,
    export inl_budget_slack: integer,
    export dump_ptrs: integer,
    export dwarf_inl: integer,
    export escape_mutations_calls: integer,
    export escape_debug: integer,
    export escape_alias: integer,
    export escape_alias_check: integer,
    export export: integer,
    export fips_hash: string,
    export fmahash: string,
    export free_append: integer,
    export gc_adjust: integer,
    export gc_check: integer,
    export gc_prog: integer,
    export gc_start: integer,
    export gossahash: string,
    export inl_funcs_with_closures: integer,
    export inl_static_init: integer,
    export interface_cycles: integer,
    export libfuzzer: integer,
    export literal_alloc_hash: string,
    export loop_var: integer,
    export loop_var_hash: string,
    export location_lists: integer,
    export max_shape_len: integer,
    export merge_locals: integer,
    export merge_locals_dump_func: string,
    export merge_locals_hash: string,
    export merge_locals_trace: integer,
    export merge_locals_h_trace: integer,
    export nil_val: integer,
    export no_dead_locals: integer,
    export no_open_defer: integer,
    export no_ref_name: integer,
    export pc_tab: string,
    export panic: integer,
    export reshape: integer,
    export shapify: integer,
    export simd: integer,
    export slice: integer,
    export soft_float: integer,
    export static_copy: integer,
    export sync_frames: integer,
    export tail_call: integer,
    export type_assert: integer,
    export wb: integer,
    export abi_wrap: integer,
    export may_more_stack: string,
    export pgo_debug: integer,
    export pgo_hash: string,
    export pgo_inline: integer,
    export pgo_inline_cdf_threshold: string,
    export pgo_inline_budget: integer,
    export pgo_devirtualize: integer,
    export range_func_check: integer,
    export variable_make_hash: string,
    export variable_make_threshold: integer,
    export wrap_global_map_dbg: integer,
    export wrap_global_map_ctl: integer,
    export zero_copy: integer,
    export concurrent_ok: boolean,
}

// debug_ssa is called to set a -d ssa/... option.
// If nil, those options are reported as invalid options.
// If DebugSSA returns a non-empty string, that text is reported as a compiler error.
export let mutable debug_ssa: (string, string, integer, string) -> string = nil
