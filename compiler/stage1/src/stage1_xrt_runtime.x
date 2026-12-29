// X stage1 pure-X runtime assembly entry (module stage1_xrt_runtime)
//
// WIRED (Round 3).  This module is the single compilation/assembly entry for
// the 28 pure-X runtime-core modules (`stage1_xrt*.x`).  Importing it pulls
// the complete pure-X runtime surface (GC policy, GC facade, four collector
// backends, stack maps, allocation, bytes/bits/binary/float/fmt/math/unicode/
// encoding/fenv/path/time/fs/io/os/sync/list/map helpers) into one
// type-checked program, and exposes a small summary surface for the Round 3
// acceptance selftest and Round 4 integration.
//
// Public API (qualified as stage1_xrt_runtime.<name>):
//   gc_names() -> [string]          names of every selectable collector
//   default_gc_name() -> string     name of the default collector ("lxr")
//   module_count() -> integer       number of pure-X runtime-core modules
//   summary() -> string             human-readable wiring summary
//
// Round 4 flat-ABI AOT/LLVM four-GC runtime facade (re-exported from
// stage1_xrt_aot_runtime.x):
//   xrt_aot_gc_init() -> integer
//   xrt_aot_gc_select_name(name: string) -> integer
//   xrt_aot_gc_default_name() -> string
//   xrt_aot_gc_active_name() -> string
//   xrt_aot_gc_alloc(ref_fields: integer) -> integer
//   xrt_aot_gc_write_barrier(owner: integer, field: integer, target: integer) -> integer
//   xrt_aot_gc_read_barrier(owner: integer, field: integer) -> integer
//   xrt_aot_gc_push_root(handle: integer) -> integer
//   xrt_aot_gc_pop_roots(count: integer) -> integer
//   xrt_aot_gc_safepoint() -> integer
//   xrt_aot_gc_collect() -> integer
//   xrt_aot_gc_stats_summary() -> string
//   xrt_aot_gc_last_error() -> string

module stage1_xrt_runtime

import stage1_xrt
import stage1_xrt_aot_runtime
import stage1_xrt_alloc
import stage1_xrt_binary
import stage1_xrt_bits
import stage1_xrt_bytes_api
import stage1_xrt_bytes_primitives
import stage1_xrt_datas
import stage1_xrt_encoding
import stage1_xrt_fenv
import stage1_xrt_float
import stage1_xrt_fmt
import stage1_xrt_fs
import stage1_xrt_gc
import stage1_xrt_gc_facade
import stage1_xrt_greentea
import stage1_xrt_io
import stage1_xrt_list
import stage1_xrt_lxr
import stage1_xrt_map
import stage1_xrt_math
import stage1_xrt_mem
import stage1_xrt_os
import stage1_xrt_path
import stage1_xrt_stackmaps
import stage1_xrt_sync
import stage1_xrt_time
import stage1_xrt_unicode
import stage1_xrt_zgc

constant RUNTIME_MODULE_COUNT: integer = 28

function gc_names() -> [string] {
    let kinds = stage1_xrt_gc.available_kinds()
    let mutable out: [string] = []
    let mutable i = 0
    while i < kinds.length() {
        out.push(stage1_xrt_gc.kind_name(kinds[i]))
        i += 1
    }
    return out
}

function default_gc_name() -> string {
    return stage1_xrt_gc.kind_name(stage1_xrt_gc.default_kind())
}

function module_count() -> integer {
    return RUNTIME_MODULE_COUNT
}

function summary() -> string {
    let names = gc_names()
    return "stage1_xrt_runtime modules=" + string(RUNTIME_MODULE_COUNT) + " default_gc=" + default_gc_name() + " gcs=" + string(names.length())
}

// ---------------------------------------------------------------- AOT/LLVM GC flat ABI exports

function xrt_aot_gc_init() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_init()
}

function xrt_aot_gc_select_name(name: string) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_select_name(name)
}

function xrt_aot_gc_default_name() -> string {
    return stage1_xrt_aot_runtime.xrt_aot_gc_default_name()
}

function xrt_aot_gc_active_name() -> string {
    return stage1_xrt_aot_runtime.xrt_aot_gc_active_name()
}

function xrt_aot_gc_alloc(ref_fields: integer) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_alloc(ref_fields)
}

function xrt_aot_gc_write_barrier(owner: integer, field: integer, target: integer) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_write_barrier(owner, field, target)
}

function xrt_aot_gc_read_barrier(owner: integer, field: integer) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_read_barrier(owner, field)
}

function xrt_aot_gc_push_root(handle: integer) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_push_root(handle)
}

function xrt_aot_gc_pop_roots(count: integer) -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_pop_roots(count)
}

function xrt_aot_gc_safepoint() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_safepoint()
}

function xrt_aot_gc_collect() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_collect()
}

function xrt_aot_gc_stats_summary() -> string {
    return stage1_xrt_aot_runtime.xrt_aot_gc_stats_summary()
}

function xrt_aot_gc_last_error() -> string {
    return stage1_xrt_aot_runtime.xrt_aot_gc_last_error()
}

function xrt_aot_gc_live_objects() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_live_objects()
}

function xrt_aot_gc_reclaimed_objects() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_reclaimed_objects()
}

function xrt_aot_gc_allocations() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_allocations()
}

function xrt_aot_gc_collection_count() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_collection_count()
}

function xrt_aot_gc_roots() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_roots()
}

function xrt_aot_gc_root_stack() -> integer {
    return stage1_xrt_aot_runtime.xrt_aot_gc_root_stack()
}
