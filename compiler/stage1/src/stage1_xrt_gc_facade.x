// X stage1 runtime-core pure-X GC facade (module stage1_xrt_gc_facade)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a wiring-layer prototype that connects
// the selectable GC policy layer (`stage1_xrt_gc.x`) to the pure-X runtime GC
// collector prototypes and adds stack-map root scanning from
// `stage1_xrt_stackmaps.x`.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only
// exercised by `compiler/stage1/tests/xrt_gc_facade_smoke.x`,
// `compiler/stage1/tests/xrt_gc_roots_smoke.x`, and
// `compiler/stage1/tests/xrt_gc_wave8_smoke.x`.  It does not implement a
// collector itself and never fabricates collection results: `collect`,
// `collect_full`, and `collect_minor` call the backend's real collection entry
// point and map its real result and statistics.
//
// Backend wiring (honest status):
//   mark-sweep (stage1_xrt_alloc): full allocation (bytes/words/refs/string),
//     explicit free, reference fields, roots, mark-sweep collection, stats, and
//     verify.  Live object ids remain valid across collection.
//   zgc (stage1_xrt_zgc): real alloc_bytes/alloc_words/alloc_refs, references
//     (facade ids are encoded to colored refs for the store barrier; reads use
//     the load barrier and decode), roots, full/major and minor collection,
//     stats, and verify.  Relocation may move live objects to new ids; the
//     legacy facade entry points do not expose handles, so raw old ids are not
//     stable across a collection that relocates (the backend heals roots and
//     references).  Extended `resolve_id` resolves forwarded ids only while the
//     forwarding stub exists; extended handles are refreshed inside the
//     facade's step-wise zgc cycle before `finish_cycle` frees the stubs, so
//     handles remain valid across relocating collections.
//   greentea (stage1_xrt_greentea): real alloc_bytes/alloc_words/alloc_refs,
//     references, roots, collect, stats, and verify; live object ids are
//     stable.  Legacy facade entry points keep the conservative behavior
//     asserted by the existing smokes (alloc_words maps to alloc(size*8) +
//     set_word fill; non-zero byte fill, string objects, and explicit free are
//     rejected).  The backend and the extended facade entry points
//     (`alloc_bytes_fill`, `alloc_words_fill`, `alloc_string_ext`,
//     `string_value_ext`, `free_ext`, `get_byte_ext`/`set_byte_ext`,
//     `get_word_ext`/`set_word_ext`) support non-zero byte fill, explicit free
//     while idle, and immutable UTF-8 string objects.
//   lxr (stage1_xrt_lxr): real alloc_bytes/alloc_words/alloc_refs, references,
//     roots, collect, stats, and verify.  Opportunistic defragmentation
//     evacuation may move live objects to new ids (old ids become forwarded
//     stubs), so ids are not guaranteed stable across collection; extended
//     `resolve_id` follows forwarding stubs and extended handles track the
//     current live id.
//   datas (stage1_xrt_datas): real alloc/alloc_words/alloc_refs, references,
//     roots, policy-driven collect, non-compacting full collect, minor (gen0)
//     collect, stats, and verify.  The backend renumbers object ids after every
//     collection, so raw ids must not be reused across a collection.  Legacy
//     facade entry points keep rejecting non-zero byte/word fill and word
//     payload access; the backend and extended facade entry points
//     (`alloc_bytes_fill`, `alloc_words_fill`, `get_byte_ext`/`set_byte_ext`,
//     `get_word_ext`/`set_word_ext`) support byte/word payload fill and access.
//     The facade assigns each datas object a unique tag so extended handles
//     can locate the object after renumbering; `resolve_id` is unsupported
//     for datas (use handles).
//
// Stack-map root scanning (wired in Round 3 via `stage1_interp_heap.x` root_sync):
//   The facade imports `stage1_xrt_stackmaps` and turns stack-map root lists
//   into backend roots for a simulated frame of slot values.
//   - A `Stage1XrtGcRootFrame` holds `rf_slot_count` and `rf_slots`, where
//     `rf_slots[slot]` is the integer word at frame slot `slot` (slot 0 is
//     `[rbp-8]`, slot 1 is `[rbp-16]`, matching stackmaps' frame ABI).  The
//     frame is simulated data only: this module never reads real stack memory,
//     registers, saved registers, or globals.
//   - Root lists come from a `Stage1XrtStackFunctionMap` (entry/all/safepoint
//     roots), a `Stage1XrtStackSafepoint`, a `Stage1XrtStackDesc` analyzed via
//     `stage1_xrt_stackmaps.analyze_desc`, or a caller-built root list.
//     `Stage1XrtGcRootScope` selects `rscope_entry`, `rscope_all`, or
//     `rscope_safepoint`; `safepoint_index` is used only for
//     `rscope_safepoint` and ignored for entry/all.
//   - Every root descriptor is validated before any backend root is added:
//     negative slot, slot outside the frame's `rf_slot_count`, offset not
//     equal to `stage1_xrt_stackmaps.slot_offset(slot)`, or a non-root-eligible
//     kind are typed `stage1_xrt_gc_facade:` errors and leave roots, root
//     counters, and diagnostics unchanged.
//   - Scan filtering and dedup: duplicate root slot entries are counted and
//     skipped (first entry wins); root slots whose index is beyond
//     `rf_slots.length()` are counted as missing and skipped; `NULL_REF` (-1)
//     values are counted as null and skipped; negative non-null values and
//     values that are not live object ids in the selected backend are counted
//     as invalid and skipped; duplicate object ids across distinct root slots
//     are counted and added once.  Applied root entries preserve root-list
//     order and carry offset, slot, and object id.
//   - Dedup is per scan.  Existing backend roots are neither cleared nor
//     consulted; callers manage root lifetime with `root_remove`/`root_clear`
//     as before.  Backend `root_add` errors roll back roots added by that scan
//     and propagate unchanged.
//   - `collect_roots` / `collect_map_roots` / `collect_desc_roots` scan roots
//     and then run `collect`, `collect_full`, or `collect_minor` selected by
//     `Stage1XrtGcCollectionMode` (`gcm_collect` -> collect; `gcm_full` ->
//     collect_full; `gcm_minor` -> collect_minor).  Minor mode is rejected
//     before scanning for backends that do not support minor collection
//     (mark-sweep/greentea/lxr).  A successful scan remains applied if the
//     subsequent backend collection itself returns an error.
//   - Root diagnostics: each scan returns `Stage1XrtGcRootScan` counts and
//     applied entries; `root_stats` reports cumulative scan counters plus the
//     backend's current root count.  Manual root_add/root_remove/root_clear do
//     not change cumulative scan counters (only current roots).
//   - Id stability caveat: applied entries hold the object ids observed at
//     scan time.  zgc/lxr may relocate objects and datas renumbers ids during
//     collection (backends heal their own roots); callers must not reuse old
//     ids from a scan after a moving/renumbering collection.
//
// Errors: unknown kind/name errors come from `stage1_xrt_gc` (prefix
// `stage1_xrt_gc:`); malformed stack-map descriptors propagate
// `stage1_xrt_stackmaps:` errors from `analyze_desc`; unsupported facade
// operations return typed `Stage1XrtError` values with prefix
// `stage1_xrt_gc_facade:`; backend errors are propagated unchanged.  No
// panics for API misuse.
//
// Determinism: no time, randomness, hash maps, locale, threads, or I/O.  Heap
// creation and every dispatch call are deterministic; identical call sequences
// produce identical ids, collection results, statistics, and error messages.
//
// Public API (qualified as stage1_xrt_gc_facade.<name>):
//   Records/constants:
//     NULL_REF = -1 (facade-level null reference id)
//     Stage1XrtGcFacade, Stage1XrtGcFacadeCapabilities,
//     Stage1XrtGcFacadeStats, Stage1XrtGcFacadeCollection
//     Stage1XrtGcRootFrame, Stage1XrtGcRootEntry, Stage1XrtGcRootScan,
//     Stage1XrtGcRootCounters, Stage1XrtGcFacadeRootStats,
//     Stage1XrtGcRootScope, Stage1XrtGcCollectionMode,
//     Stage1XrtGcRootCollection
//   Creation and selection:
//     create() -> Stage1XrtGcFacade
//     create_with_kind(kind) -> Result<Stage1XrtGcFacade, Stage1XrtError>
//     create_with_name(name) -> Result<Stage1XrtGcFacade, Stage1XrtError>
//     create_with_selection(sel, name) -> Result<Stage1XrtGcFacade, Stage1XrtError>
//     active_kind(facade) -> Stage1XrtGcKind
//     active_name(facade) -> string
//     active_descriptor(facade) -> Stage1XrtGcDescriptor
//     selection(facade) -> Stage1XrtGcSelection
//     capabilities(facade) -> Stage1XrtGcFacadeCapabilities
//     capabilities_for_kind(kind) -> Stage1XrtGcFacadeCapabilities
//   Allocation and object operations:
//     alloc_bytes(mutable facade, size, fill = 0) -> Result<integer, Stage1XrtError>
//     alloc_words(mutable facade, size, fill = 0) -> Result<integer, Stage1XrtError>
//     alloc_refs(mutable facade, size) -> Result<integer, Stage1XrtError>
//     alloc_string(mutable facade, text) -> Result<integer, Stage1XrtError>
//     free(mutable facade, id) -> Result<unit, Stage1XrtError>
//     get_ref(mutable facade, owner, index) -> Result<integer, Stage1XrtError>
//     set_ref(mutable facade, owner, index, target) -> Result<unit, Stage1XrtError>
//     get_word(mutable facade, id, index) -> Result<integer, Stage1XrtError>
//     set_word(mutable facade, id, index, value) -> Result<unit, Stage1XrtError>
//     is_live(facade, id) -> boolean
//     object_bytes(facade, id) -> Result<integer, Stage1XrtError>
//   Roots:
//     root_add(mutable facade, id) -> Result<unit, Stage1XrtError>
//     root_remove(mutable facade, id) -> boolean
//     root_clear(mutable facade)
//     root_count(facade) -> integer
//     root_contains(facade, id) -> boolean
//   Collection, statistics, invariants:
//     collect(mutable facade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError>
//       // mark-sweep/greentea/lxr: collect; zgc: collect (major); datas: policy collect
//     collect_full(mutable facade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError>
//       // zgc: collect_major; datas: collect_full(false); others: collect
//     collect_minor(mutable facade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError>
//       // zgc: collect_minor; datas: collect_gen0; others: typed error
//     stats(facade) -> Stage1XrtGcFacadeStats
//     verify(facade) -> Result<unit, Stage1XrtError>
//   Root scanning and diagnostics:
//     root_frame(slot_count, slots) -> Result<Stage1XrtGcRootFrame, Stage1XrtError>
//     scan_roots(mutable facade, roots, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_entry_roots(mutable facade, map, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_all_roots(mutable facade, map, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_safepoint_roots(mutable facade, map, instruction_index, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_safepoint(mutable facade, sp, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_map_roots(mutable facade, map, scope, safepoint_index, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     scan_desc_roots(mutable facade, desc, scope, safepoint_index, frame) -> Result<Stage1XrtGcRootScan, Stage1XrtError>
//     collect_with_mode(mutable facade, mode) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError>
//     collect_roots(mutable facade, roots, frame, mode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError>
//     collect_map_roots(mutable facade, map, scope, safepoint_index, frame, mode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError>
//     collect_desc_roots(mutable facade, desc, scope, safepoint_index, frame, mode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError>
//     root_stats(facade) -> Stage1XrtGcFacadeRootStats
//     root_scan_offsets(scan) -> [integer]
//     root_scan_values(scan) -> [integer]
//     root_scan_value_at_offset(scan, offset) -> Option<integer>
//     root_scan_value_at_slot(scan, slot) -> Option<integer>
//     encode_root_entry(entry) -> string
//     encode_root_scan(scan) -> string
//     encode_root_stats(stats) -> string
//
// Extended capability API (additive; legacy entry points above keep their
// original behavior so existing smoke tests stay valid):
//   Allocation/access:
//     alloc_bytes_fill(mutable facade, size, fill) -> Result<integer, ...>
//     alloc_words_fill(mutable facade, size, fill) -> Result<integer, ...>
//     alloc_string_ext(mutable facade, text) -> Result<integer, ...>
//     string_value_ext(facade, id) -> Result<string, ...>
//     free_ext(mutable facade, id) -> Result<unit, ...>
//     get_byte_ext(facade, id, index) -> Result<integer, ...>
//     set_byte_ext(mutable facade, id, index, value) -> Result<unit, ...>
//     get_word_ext(facade, id, index) -> Result<integer, ...>
//     set_word_ext(mutable facade, id, index, value) -> Result<unit, ...>
//     resolve_id(facade, id) -> Result<integer, ...>
//       // current live id (follows forwarding for zgc/lxr); datas unsupported
//   Stable handles:
//     handle_create(mutable facade, id) -> Result<integer, ...>
//     handle_get(mutable facade, handle) -> Result<integer, ...>
//     handle_update(mutable facade, handle, id) -> Result<unit, ...>
//     handle_release(mutable facade, handle) -> boolean
//     handle_count(facade) -> integer
//     handle_contains(facade, handle) -> boolean
//     // Handles are facade-owned slots: mark-sweep/greentea ids are stable,
//     // lxr handles follow forwarding on access, zgc handles are refreshed
//     // during the facade's step-wise collection before stubs are freed, and
//     // datas handles resolve by the facade-assigned unique object tag after
//     // renumbering.  A handle whose object was collected/freed returns a typed
//     // error from handle_get until handle_update/release.

module stage1_xrt_gc_facade

import stage1_xrt
import stage1_xrt_gc
import stage1_xrt_alloc
import stage1_xrt_zgc
import stage1_xrt_greentea
import stage1_xrt_lxr
import stage1_xrt_datas
import stage1_xrt_stackmaps

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_GC_FACADE_NULL_REF = -1

// ---------------------------------------------------------------- types

// Facade-owned state: the resolved selection, the active kind, one heap per
// backend, and cumulative root-scan counters.  Only the heap matching the
// active kind is ever used; the others remain fresh and deterministic.
// Record fields are public for inspection, but callers must mutate heaps only
// through this module's API.
record Stage1XrtGcFacade {
    gf_selection: Stage1XrtGcSelection,
    gf_kind: Stage1XrtGcKind,
    gf_alloc_heap: Stage1XrtAllocHeap,
    gf_zgc_heap: Stage1XrtZgcHeap,
    gf_greentea_heap: Stage1XrtGreenteaHeap,
    gf_lxr_heap: Stage1XrtLxrHeap,
    gf_datas_heap: Stage1XrtDatasHeap,
    gf_root_counters: Stage1XrtGcRootCounters,
    gf_handles: [Stage1XrtGcHandle],
    gf_datas_next_tag: integer,
}

// One facade handle slot.  `h_used` marks an active handle; `h_live` tracks
// whether the last refresh saw a live target; `h_id` is the last known object
// id (for datas it is informational, resolution uses `h_tag`); `h_tag` is the
// unique datas object tag assigned by the facade.
record Stage1XrtGcHandle {
    h_used: boolean,
    h_live: boolean,
    h_id: integer,
    h_tag: integer,
}

// Programmatic description of what each backend actually supports through the
// facade.  These flags match the dispatch behavior in this module.
record Stage1XrtGcFacadeCapabilities {
    cap_alloc_string: boolean,
    cap_explicit_free: boolean,
    cap_byte_fill: boolean,
    cap_word_objects: boolean,
    cap_word_fill: boolean,
    cap_word_access: boolean,
    cap_stable_object_ids: boolean,
    cap_minor_collection: boolean,
    cap_byte_fill_ext: boolean,
    cap_word_fill_ext: boolean,
    cap_byte_access: boolean,
    cap_string_ext: boolean,
    cap_free_ext: boolean,
    cap_word_access_ext: boolean,
    cap_resolve_id: boolean,
    cap_handles: boolean,
}

// Unified statistics snapshot using only fields that every backend reports.
// `fs_reclaimed_objects` is cumulative reclaimed objects (mark-sweep reclaimed,
// zgc swept_objects_total, greentea reclaimed_objects, lxr rc_reclaimed +
// trace_reclaimed, datas reclaimed_objects).
record Stage1XrtGcFacadeStats {
    fs_kind: Stage1XrtGcKind,
    fs_allocations: integer,
    fs_collections: integer,
    fs_reclaimed_objects: integer,
    fs_live_objects: integer,
    fs_live_bytes: integer,
    fs_roots: integer,
    fs_frees: integer,
    fs_handles: integer,
}

// Unified collection result mapped from the backend's real collection result.
// For lxr, reclaimed counts are the delta of cumulative stats across the call
// (covering pause, trace, and post-pause lazy reclamation).
record Stage1XrtGcFacadeCollection {
    col_kind: Stage1XrtGcKind,
    col_reclaimed_objects: integer,
    col_reclaimed_bytes: integer,
    col_live_objects: integer,
    col_live_bytes: integer,
    col_collections: integer,
}

// Simulated stack frame for root scanning.  `rf_slots[slot]` is the integer
// value held in frame slot `slot` (slot 0 is [rbp-8], slot 1 is [rbp-16],
// matching stackmaps' frame ABI).  NULL_REF (-1) is a null reference;
// non-negative values are candidate facade object ids.  `rf_slots` may be
// shorter than `rf_slot_count` to model missing/unavailable frame words; root
// slots whose index is beyond `rf_slots.length()` are skipped and counted as
// missing.
record Stage1XrtGcRootFrame {
    rf_slot_count: integer,
    rf_slots: [integer],
}

// One applied root slot identified by scanning: stack-map offset/slot and the
// facade object id value found in the simulated frame.
record Stage1XrtGcRootEntry {
    re_offset: integer,
    re_slot: integer,
    re_value: integer,
}

// Result and diagnostics of one root scan.  `rs_map_slots` is the input root
// list length; `rs_unique_slots` is the count of distinct root slots after
// slot dedup; `rs_null_slots`, `rs_missing_slots`, `rs_invalid_values`,
// `rs_duplicate_slots`, and `rs_duplicate_values` count skipped entries;
// `rs_applied_roots` is the number of unique live object ids added through the
// backend's root_add; `rs_slots` lists applied root entries (offset -> value)
// in root-list order; `rs_root_count_before`/`rs_root_count_after` bracket the
// backend root count across the scan.
record Stage1XrtGcRootScan {
    rs_kind: Stage1XrtGcKind,
    rs_map_slots: integer,
    rs_unique_slots: integer,
    rs_applied_roots: integer,
    rs_null_slots: integer,
    rs_missing_slots: integer,
    rs_invalid_values: integer,
    rs_duplicate_slots: integer,
    rs_duplicate_values: integer,
    rs_root_count_before: integer,
    rs_root_count_after: integer,
    rs_slots: [Stage1XrtGcRootEntry],
}

// Cumulative counters for successful root scans on a facade.  Stored on the
// facade; `root_stats` returns these plus the current backend root count.
record Stage1XrtGcRootCounters {
    grc_scans: integer,
    grc_map_slots: integer,
    grc_unique_slots: integer,
    grc_applied_roots: integer,
    grc_null_slots: integer,
    grc_missing_slots: integer,
    grc_invalid_values: integer,
    grc_duplicate_slots: integer,
    grc_duplicate_values: integer,
}

// Public root-set diagnostics snapshot: cumulative scan counters plus the
// backend's current root count (reflecting all root_add/root_remove/root_clear
// and scan-applied roots).
record Stage1XrtGcFacadeRootStats {
    grs_scans: integer,
    grs_map_slots: integer,
    grs_unique_slots: integer,
    grs_applied_roots: integer,
    grs_null_slots: integer,
    grs_missing_slots: integer,
    grs_invalid_values: integer,
    grs_duplicate_slots: integer,
    grs_duplicate_values: integer,
    grs_current_roots: integer,
}

// Scope selector for stack-map root scans.
choice Stage1XrtGcRootScope {
    rscope_entry,
    rscope_all,
    rscope_safepoint,
}

// Collection mode selector for scan-then-collect integration.
choice Stage1XrtGcCollectionMode {
    gcm_collect,
    gcm_full,
    gcm_minor,
}

// Result of scanning roots and then collecting: the applied root scan plus the
// backend collection result.
record Stage1XrtGcRootCollection {
    rcol_scan: Stage1XrtGcRootScan,
    rcol_collection: Stage1XrtGcFacadeCollection,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_gc_facade_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_gc_facade: " + message)
}

function stage1_xrt_gc_facade_internal_zero_counters() -> Stage1XrtGcRootCounters {
    return Stage1XrtGcRootCounters(
        grc_scans: 0,
        grc_map_slots: 0,
        grc_unique_slots: 0,
        grc_applied_roots: 0,
        grc_null_slots: 0,
        grc_missing_slots: 0,
        grc_invalid_values: 0,
        grc_duplicate_slots: 0,
        grc_duplicate_values: 0)
}

function stage1_xrt_gc_facade_internal_empty_scan(kind: Stage1XrtGcKind) -> Stage1XrtGcRootScan {
    return Stage1XrtGcRootScan(
        rs_kind: kind,
        rs_map_slots: 0,
        rs_unique_slots: 0,
        rs_applied_roots: 0,
        rs_null_slots: 0,
        rs_missing_slots: 0,
        rs_invalid_values: 0,
        rs_duplicate_slots: 0,
        rs_duplicate_values: 0,
        rs_root_count_before: 0,
        rs_root_count_after: 0,
        rs_slots: [])
}

function stage1_xrt_gc_facade_internal_copy_ints(items: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    return out
}

function stage1_xrt_gc_facade_internal_list_contains(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_xrt_gc_facade_internal_make(sel: Stage1XrtGcSelection, kind: Stage1XrtGcKind) -> Stage1XrtGcFacade {
    let alloc_heap = stage1_xrt_alloc.heap_new()
    let zgc_heap = stage1_xrt_zgc.heap_new()
    let greentea_heap = stage1_xrt_greentea.heap_new()
    let lxr_heap = stage1_xrt_lxr.heap_new()
    let datas_heap = stage1_xrt_datas.heap_new()
    return Stage1XrtGcFacade(
        gf_selection: sel,
        gf_kind: kind,
        gf_alloc_heap: alloc_heap,
        gf_zgc_heap: zgc_heap,
        gf_greentea_heap: greentea_heap,
        gf_lxr_heap: lxr_heap,
        gf_datas_heap: datas_heap,
        gf_root_counters: stage1_xrt_gc_facade_internal_zero_counters(),
        gf_handles: [],
        gf_datas_next_tag: 0)
}

// Maps a facade-level reference target (-1 for null, otherwise an object id)
// to a raw colored reference accepted by the zgc store barrier.
function stage1_xrt_gc_facade_internal_zgc_ref(target: integer) -> Result<integer, Stage1XrtError> {
    if target == STAGE1_XRT_GC_FACADE_NULL_REF then {
        return Result.ok(value: stage1_xrt_zgc.NULL_REF)
    }
    if target < 0 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "zgc backend reference target " + string(target) + " must be -1 or a live object id"))
    }
    return stage1_xrt_zgc.encode(target, stage1_xrt_zgc.COLOR_REMAPPED)
}

// greentea has no alloc_words entry point.  Allocate size*8 bytes with no
// pointer words (so every word is a data word), then apply fill with set_word.
function stage1_xrt_gc_facade_internal_alloc_words_greentea(mutable h: Stage1XrtGreenteaHeap, size: integer, fill: integer) -> Result<integer, Stage1XrtError> {
    let max_words = stage1_xrt_greentea.MAX_OBJECT_BYTES / stage1_xrt_greentea.WORD_BYTES
    if size < 1 or size > max_words then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "greentea backend word object size " + string(size) + " must be between 1 and " + string(max_words)))
    }
    let mutable no_pointers: [integer] = []
    let mutable id = -1
    when stage1_xrt_greentea.alloc(h, size * stage1_xrt_greentea.WORD_BYTES, no_pointers) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if fill != 0 then {
        let mutable index = 0
        while index < size {
            when stage1_xrt_greentea.set_word(h, id, index, fill) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            index += 1
        }
    }
    return Result.ok(value: id)
}

// datas models opaque payload bytes; alloc_words maps to size*8 payload bytes
// with no reference fields.  Payload contents are not stored, so fill must be 0.
function stage1_xrt_gc_facade_internal_alloc_words_datas(mutable h: Stage1XrtDatasHeap, size: integer, fill: integer, tag: integer) -> Result<integer, Stage1XrtError> {
    if fill != 0 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "datas backend does not store word payload contents (word fill must be 0)"))
    }
    let max_words = stage1_xrt_datas.MAX_PAYLOAD_BYTES / stage1_xrt_datas.WORD_BYTES
    if size < 0 or size > max_words then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "datas backend word object size " + string(size) + " must be between 0 and " + string(max_words)))
    }
    return stage1_xrt_datas.alloc(h, size * stage1_xrt_datas.WORD_BYTES, 0, tag)
}

// Reserves the next unique datas object tag (1-based) on the facade.  Facade
// datas allocations pass this tag so extended handles can locate objects after
// datas renumbers ids on collection.
function stage1_xrt_gc_facade_internal_datas_tag(mutable facade: Stage1XrtGcFacade) -> integer {
    let next = facade.gf_datas_next_tag + 1
    facade.gf_datas_next_tag = next
    return next
}

// ---------------------------------------------------------------- creation and selection

// Creates a facade using the default selection from stage1_xrt_gc.
function stage1_xrt_gc_facade_create() -> Stage1XrtGcFacade {
    let mutable sel = stage1_xrt_gc.selection_new()
    let mutable kind = stage1_xrt_gc.default_kind()
    when stage1_xrt_gc.selection_resolve(sel, "default") is {
        Result.ok(value: resolved) => { kind = resolved }
        Result.error(problem: _) => { kind = stage1_xrt_gc.default_kind() }
    }
    return stage1_xrt_gc_facade_internal_make(sel, kind)
}

function stage1_xrt_gc_facade_create_with_kind(kind: Stage1XrtGcKind) -> Result<Stage1XrtGcFacade, Stage1XrtError> {
    let mutable sel = stage1_xrt_gc.selection_new()
    when stage1_xrt_gc.selection_set_default(sel, kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable resolved = kind
    when stage1_xrt_gc.selection_resolve(sel, "default") is {
        Result.ok(value: selected) => { resolved = selected }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: stage1_xrt_gc_facade_internal_make(sel, resolved))
}

function stage1_xrt_gc_facade_create_with_name(name: string) -> Result<Stage1XrtGcFacade, Stage1XrtError> {
    let mutable sel = stage1_xrt_gc.selection_new()
    let mutable resolved = stage1_xrt_gc.default_kind()
    when stage1_xrt_gc.selection_resolve(sel, name) is {
        Result.ok(value: selected) => { resolved = selected }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_gc.selection_set_default(sel, resolved) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: stage1_xrt_gc_facade_internal_make(sel, resolved))
}

// Copies the caller's selection default into a fresh selection, resolves
// `name` against it ("default"/empty uses the copied default; explicit names
// override it), and stores the resolved kind as the facade's active kind.
// The caller's selection record is never mutated.
function stage1_xrt_gc_facade_create_with_selection(sel: Stage1XrtGcSelection, name: string) -> Result<Stage1XrtGcFacade, Stage1XrtError> {
    let mutable copy = stage1_xrt_gc.selection_new()
    when stage1_xrt_gc.selection_set_default(copy, stage1_xrt_gc.selection_default(sel)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable resolved = stage1_xrt_gc.selection_default(copy)
    when stage1_xrt_gc.selection_resolve(copy, name) is {
        Result.ok(value: selected) => { resolved = selected }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_gc.selection_set_default(copy, resolved) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: stage1_xrt_gc_facade_internal_make(copy, resolved))
}

function stage1_xrt_gc_facade_active_kind(facade: Stage1XrtGcFacade) -> Stage1XrtGcKind {
    return facade.gf_kind
}

function stage1_xrt_gc_facade_active_name(facade: Stage1XrtGcFacade) -> string {
    return stage1_xrt_gc.kind_name(facade.gf_kind)
}

function stage1_xrt_gc_facade_active_descriptor(facade: Stage1XrtGcFacade) -> Stage1XrtGcDescriptor {
    return stage1_xrt_gc.describe(facade.gf_kind)
}

function stage1_xrt_gc_facade_selection(facade: Stage1XrtGcFacade) -> Stage1XrtGcSelection {
    return facade.gf_selection
}

function stage1_xrt_gc_facade_capabilities_for_kind(kind: Stage1XrtGcKind) -> Stage1XrtGcFacadeCapabilities {
    let code = stage1_xrt_gc.kind_code(kind)
    if code == 0 then {
        return Stage1XrtGcFacadeCapabilities(
            cap_alloc_string: true,
            cap_explicit_free: true,
            cap_byte_fill: true,
            cap_word_objects: true,
            cap_word_fill: true,
            cap_word_access: true,
            cap_stable_object_ids: true,
            cap_minor_collection: false,
            cap_byte_fill_ext: true,
            cap_word_fill_ext: true,
            cap_byte_access: true,
            cap_string_ext: true,
            cap_free_ext: true,
            cap_word_access_ext: true,
            cap_resolve_id: true,
            cap_handles: true)
    }
    if code == 1 then {
        return Stage1XrtGcFacadeCapabilities(
            cap_alloc_string: false,
            cap_explicit_free: false,
            cap_byte_fill: true,
            cap_word_objects: true,
            cap_word_fill: true,
            cap_word_access: true,
            cap_stable_object_ids: false,
            cap_minor_collection: true,
            cap_byte_fill_ext: true,
            cap_word_fill_ext: true,
            cap_byte_access: true,
            cap_string_ext: false,
            cap_free_ext: false,
            cap_word_access_ext: true,
            cap_resolve_id: true,
            cap_handles: true)
    }
    if code == 2 then {
        return Stage1XrtGcFacadeCapabilities(
            cap_alloc_string: false,
            cap_explicit_free: false,
            cap_byte_fill: false,
            cap_word_objects: true,
            cap_word_fill: true,
            cap_word_access: true,
            cap_stable_object_ids: true,
            cap_minor_collection: false,
            cap_byte_fill_ext: true,
            cap_word_fill_ext: true,
            cap_byte_access: true,
            cap_string_ext: true,
            cap_free_ext: true,
            cap_word_access_ext: true,
            cap_resolve_id: true,
            cap_handles: true)
    }
    if code == 3 then {
        return Stage1XrtGcFacadeCapabilities(
            cap_alloc_string: false,
            cap_explicit_free: false,
            cap_byte_fill: true,
            cap_word_objects: true,
            cap_word_fill: true,
            cap_word_access: true,
            cap_stable_object_ids: false,
            cap_minor_collection: false,
            cap_byte_fill_ext: true,
            cap_word_fill_ext: true,
            cap_byte_access: true,
            cap_string_ext: false,
            cap_free_ext: false,
            cap_word_access_ext: true,
            cap_resolve_id: true,
            cap_handles: true)
    }
    return Stage1XrtGcFacadeCapabilities(
        cap_alloc_string: false,
        cap_explicit_free: false,
        cap_byte_fill: false,
        cap_word_objects: true,
        cap_word_fill: false,
        cap_word_access: false,
        cap_stable_object_ids: false,
        cap_minor_collection: true,
        cap_byte_fill_ext: true,
        cap_word_fill_ext: true,
        cap_byte_access: true,
        cap_string_ext: false,
        cap_free_ext: false,
        cap_word_access_ext: true,
        cap_resolve_id: false,
        cap_handles: true)
}

function stage1_xrt_gc_facade_capabilities(facade: Stage1XrtGcFacade) -> Stage1XrtGcFacadeCapabilities {
    return stage1_xrt_gc_facade_capabilities_for_kind(facade.gf_kind)
}

// ---------------------------------------------------------------- allocation

function stage1_xrt_gc_facade_alloc_bytes(mutable facade: Stage1XrtGcFacade, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_bytes(h, size, fill)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.alloc_bytes(h, size, fill)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        if fill != 0 then {
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "greentea backend does not support non-zero byte fill"))
        }
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.alloc_bytes(h, size)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.alloc_bytes(h, size, fill)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        if fill != 0 then {
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "datas backend does not store payload bytes (byte fill must be 0)"))
        }
        let tag = stage1_xrt_gc_facade_internal_datas_tag(facade)
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.alloc(h, size, 0, tag)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_alloc_words(mutable facade: Stage1XrtGcFacade, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_words(h, size, fill)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.alloc_words(h, size, fill)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_gc_facade_internal_alloc_words_greentea(h, size, fill)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.alloc_words(h, size, fill)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let tag = stage1_xrt_gc_facade_internal_datas_tag(facade)
        let result = stage1_xrt_gc_facade_internal_alloc_words_datas(h, size, fill, tag)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_alloc_refs(mutable facade: Stage1XrtGcFacade, size: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_refs(h, size)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.alloc_refs(h, size)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.alloc_refs(h, size)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.alloc_refs(h, size)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let tag = stage1_xrt_gc_facade_internal_datas_tag(facade)
        let result = stage1_xrt_datas.alloc(h, 0, size, tag)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_alloc_string(mutable facade: Stage1XrtGcFacade, text: string) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_string(h, text)
        facade.gf_alloc_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "alloc_string is only supported by the mark-sweep backend (active kind: "
            + stage1_xrt_gc.kind_name(facade.gf_kind) + ")"))
}

function stage1_xrt_gc_facade_free(mutable facade: Stage1XrtGcFacade, id: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.free(h, id)
        facade.gf_alloc_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "explicit free is only supported by the mark-sweep backend (active kind: "
            + stage1_xrt_gc.kind_name(facade.gf_kind) + ")"))
}

// ---------------------------------------------------------------- reference and word access

function stage1_xrt_gc_facade_get_ref(mutable facade: Stage1XrtGcFacade, owner: integer, index: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.get_ref(facade.gf_alloc_heap, owner, index)
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.load_ref(h, owner, index)
        facade.gf_zgc_heap = h
        when result is {
            Result.ok(value: raw) => { return Result.ok(value: stage1_xrt_zgc.decode(raw)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
    }
    if code == 2 then {
        return stage1_xrt_greentea.get_ref(facade.gf_greentea_heap, owner, index)
    }
    if code == 3 then {
        return stage1_xrt_lxr.get_ref(facade.gf_lxr_heap, owner, index)
    }
    if code == 4 then {
        return stage1_xrt_datas.get_ref(facade.gf_datas_heap, owner, index)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_set_ref(mutable facade: Stage1XrtGcFacade, owner: integer, index: integer, target: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.set_ref(h, owner, index, target)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable raw = stage1_xrt_zgc.NULL_REF
        when stage1_xrt_gc_facade_internal_zgc_ref(target) is {
            Result.ok(value: encoded) => { raw = encoded }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.set_ref(h, owner, index, raw)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.store_ref(h, owner, index, target)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.set_ref(h, owner, index, target)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.store_ref(h, owner, index, target)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_get_word(mutable facade: Stage1XrtGcFacade, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.get_word(facade.gf_alloc_heap, id, index)
    }
    if code == 1 then {
        return stage1_xrt_zgc.get_word(facade.gf_zgc_heap, id, index)
    }
    if code == 2 then {
        return stage1_xrt_greentea.get_word(facade.gf_greentea_heap, id, index)
    }
    if code == 3 then {
        return stage1_xrt_lxr.get_word(facade.gf_lxr_heap, id, index)
    }
    if code == 4 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "datas backend does not store word payload contents"))
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_set_word(mutable facade: Stage1XrtGcFacade, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.set_word(h, id, index, value)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.set_word(h, id, index, value)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.set_word(h, id, index, value)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.set_word(h, id, index, value)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "datas backend does not store word payload contents"))
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

// ---------------------------------------------------------------- extended capability dispatch

// Resolves an object id to its current live id for the active backend.
// mark-sweep/greentea ids are stable; zgc follows forwarding (while the stub
// exists) and lxr follows forwarding stubs; datas renumbers ids and is
// unsupported (use handles).
function stage1_xrt_gc_facade_internal_resolve_live(facade: Stage1XrtGcFacade, id: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        if stage1_xrt_alloc.is_live(facade.gf_alloc_heap, id) then {
            return Result.ok(value: id)
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "object id " + string(id) + " is not live in the mark-sweep backend"))
    }
    if code == 1 then {
        let h = facade.gf_zgc_heap
        when stage1_xrt_zgc.resolve(h, id) is {
            Result.ok(value: resolved) => {
                if stage1_xrt_zgc.is_live(h, resolved) then {
                    return Result.ok(value: resolved)
                }
                return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                    "object id " + string(id) + " resolved to non-live id " + string(resolved)))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
    }
    if code == 2 then {
        if stage1_xrt_greentea.object_live(facade.gf_greentea_heap, id) then {
            return Result.ok(value: id)
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "object id " + string(id) + " is not live in the greentea backend"))
    }
    if code == 3 then {
        let resolved = stage1_xrt_lxr.resolve(facade.gf_lxr_heap, id)
        if resolved >= 0 and stage1_xrt_lxr.is_live(facade.gf_lxr_heap, resolved) then {
            return Result.ok(value: resolved)
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "object id " + string(id) + " is not live in the lxr backend"))
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "datas backend renumbers object ids after collection and does not support id resolution (use handles)"))
}

function stage1_xrt_gc_facade_resolve_id(facade: Stage1XrtGcFacade, id: integer) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_gc_facade_internal_resolve_live(facade, id)
}

function stage1_xrt_gc_facade_alloc_bytes_fill(mutable facade: Stage1XrtGcFacade, size: integer, fill: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_bytes(h, size, fill)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.alloc_bytes(h, size, fill)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.alloc_bytes(h, size, fill)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.alloc_bytes(h, size, fill)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let tag = stage1_xrt_gc_facade_internal_datas_tag(facade)
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.alloc_bytes(h, size, fill, tag)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_alloc_words_fill(mutable facade: Stage1XrtGcFacade, size: integer, fill: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_words(h, size, fill)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.alloc_words(h, size, fill)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.alloc_words(h, size, fill)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.alloc_words(h, size, fill)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let tag = stage1_xrt_gc_facade_internal_datas_tag(facade)
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.alloc_words(h, size, fill, tag)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_alloc_string_ext(mutable facade: Stage1XrtGcFacade, text: string) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.alloc_string(h, text)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.alloc_string(h, text)
        facade.gf_greentea_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "extended alloc_string is supported by the mark-sweep and greentea backends (active kind: "
            + stage1_xrt_gc.kind_name(facade.gf_kind) + ")"))
}

function stage1_xrt_gc_facade_string_value_ext(facade: Stage1XrtGcFacade, id: integer) -> Result<string, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.string_value(facade.gf_alloc_heap, id)
    }
    if code == 2 then {
        return stage1_xrt_greentea.string_value(facade.gf_greentea_heap, id)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "string_value_ext is supported by the mark-sweep and greentea backends (active kind: "
            + stage1_xrt_gc.kind_name(facade.gf_kind) + ")"))
}

function stage1_xrt_gc_facade_free_ext(mutable facade: Stage1XrtGcFacade, id: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.free(h, id)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.free(h, id)
        facade.gf_greentea_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
        "extended explicit free is supported by the mark-sweep and greentea backends (active kind: "
            + stage1_xrt_gc.kind_name(facade.gf_kind) + ")"))
}

function stage1_xrt_gc_facade_get_byte_ext(facade: Stage1XrtGcFacade, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.get_byte(facade.gf_alloc_heap, id, index)
    }
    if code == 1 then {
        return stage1_xrt_zgc.get_byte(facade.gf_zgc_heap, id, index)
    }
    if code == 2 then {
        return stage1_xrt_greentea.get_byte(facade.gf_greentea_heap, id, index)
    }
    if code == 3 then {
        return stage1_xrt_lxr.get_byte(facade.gf_lxr_heap, id, index)
    }
    if code == 4 then {
        return stage1_xrt_datas.get_byte(facade.gf_datas_heap, id, index)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_set_byte_ext(mutable facade: Stage1XrtGcFacade, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.set_byte(h, id, index, value)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.set_byte(h, id, index, value)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.set_byte(h, id, index, value)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.set_byte(h, id, index, value)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.set_byte(h, id, index, value)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_get_word_ext(facade: Stage1XrtGcFacade, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.get_word(facade.gf_alloc_heap, id, index)
    }
    if code == 1 then {
        return stage1_xrt_zgc.get_word(facade.gf_zgc_heap, id, index)
    }
    if code == 2 then {
        return stage1_xrt_greentea.get_word(facade.gf_greentea_heap, id, index)
    }
    if code == 3 then {
        return stage1_xrt_lxr.get_word(facade.gf_lxr_heap, id, index)
    }
    if code == 4 then {
        return stage1_xrt_datas.get_word(facade.gf_datas_heap, id, index)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_set_word_ext(mutable facade: Stage1XrtGcFacade, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.set_word(h, id, index, value)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.set_word(h, id, index, value)
        facade.gf_zgc_heap = h
        return result
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.set_word(h, id, index, value)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.set_word(h, id, index, value)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.set_word(h, id, index, value)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

// ---------------------------------------------------------------- object observers

function stage1_xrt_gc_facade_is_live(facade: Stage1XrtGcFacade, id: integer) -> boolean {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.is_live(facade.gf_alloc_heap, id)
    }
    if code == 1 then {
        return stage1_xrt_zgc.is_live(facade.gf_zgc_heap, id)
    }
    if code == 2 then {
        return stage1_xrt_greentea.object_live(facade.gf_greentea_heap, id)
    }
    if code == 3 then {
        return stage1_xrt_lxr.is_live(facade.gf_lxr_heap, id)
    }
    if code == 4 then {
        return stage1_xrt_datas.is_live(facade.gf_datas_heap, id)
    }
    return false
}

function stage1_xrt_gc_facade_object_bytes(facade: Stage1XrtGcFacade, id: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.object_bytes(facade.gf_alloc_heap, id)
    }
    if code == 1 then {
        return stage1_xrt_zgc.object_bytes(facade.gf_zgc_heap, id)
    }
    if code == 2 then {
        when stage1_xrt_greentea.object_info(facade.gf_greentea_heap, id) is {
            Result.ok(value: info) => { return Result.ok(value: info.size_bytes) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
    }
    if code == 3 then {
        return stage1_xrt_lxr.object_bytes(facade.gf_lxr_heap, id)
    }
    if code == 4 then {
        return stage1_xrt_datas.object_bytes(facade.gf_datas_heap, id)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

// ---------------------------------------------------------------- roots

function stage1_xrt_gc_facade_root_add(mutable facade: Stage1XrtGcFacade, id: integer) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let result = stage1_xrt_alloc.root_add(h, id)
        facade.gf_alloc_heap = h
        return result
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let result = stage1_xrt_zgc.root_add(h, id)
        facade.gf_zgc_heap = h
        when result is {
            Result.ok(value: _) => { return Result.ok(value: ()) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_greentea.root_add(h, id)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_lxr.root_add(h, id)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let result = stage1_xrt_datas.root_add(h, id)
        facade.gf_datas_heap = h
        return result
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_root_remove(mutable facade: Stage1XrtGcFacade, id: integer) -> boolean {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let removed = stage1_xrt_alloc.root_remove(h, id)
        facade.gf_alloc_heap = h
        return removed
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        let removed = stage1_xrt_zgc.root_remove(h, id)
        facade.gf_zgc_heap = h
        return removed
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let removed = stage1_xrt_greentea.root_remove(h, id)
        facade.gf_greentea_heap = h
        return removed
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let removed = stage1_xrt_lxr.root_remove(h, id)
        facade.gf_lxr_heap = h
        return removed
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let removed = stage1_xrt_datas.root_remove(h, id)
        facade.gf_datas_heap = h
        return removed
    }
    return false
}

function stage1_xrt_gc_facade_root_clear(mutable facade: Stage1XrtGcFacade) {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        stage1_xrt_alloc.root_clear(h)
        facade.gf_alloc_heap = h
        return
    }
    if code == 1 then {
        let mutable h = facade.gf_zgc_heap
        stage1_xrt_zgc.root_clear(h)
        facade.gf_zgc_heap = h
        return
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        stage1_xrt_greentea.root_clear(h)
        facade.gf_greentea_heap = h
        return
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        stage1_xrt_lxr.root_clear(h)
        facade.gf_lxr_heap = h
        return
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        stage1_xrt_datas.root_clear(h)
        facade.gf_datas_heap = h
        return
    }
    return
}

function stage1_xrt_gc_facade_root_count(facade: Stage1XrtGcFacade) -> integer {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.root_count(facade.gf_alloc_heap)
    }
    if code == 1 then {
        return stage1_xrt_zgc.root_count(facade.gf_zgc_heap)
    }
    if code == 2 then {
        return stage1_xrt_greentea.root_count(facade.gf_greentea_heap)
    }
    if code == 3 then {
        return stage1_xrt_lxr.root_count(facade.gf_lxr_heap)
    }
    if code == 4 then {
        return stage1_xrt_datas.root_count(facade.gf_datas_heap)
    }
    return 0
}

function stage1_xrt_gc_facade_root_contains(facade: Stage1XrtGcFacade, id: integer) -> boolean {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        return stage1_xrt_alloc.root_contains(facade.gf_alloc_heap, id)
    }
    if code == 1 then {
        return stage1_xrt_zgc.root_contains(facade.gf_zgc_heap, id)
    }
    if code == 2 then {
        return stage1_xrt_greentea.root_contains(facade.gf_greentea_heap, id)
    }
    if code == 3 then {
        return stage1_xrt_lxr.root_contains(facade.gf_lxr_heap, id)
    }
    if code == 4 then {
        return stage1_xrt_datas.root_contains(facade.gf_datas_heap, id)
    }
    return false
}

// ---------------------------------------------------------------- stable handles

function stage1_xrt_gc_facade_handle_create(mutable facade: Stage1XrtGcFacade, id: integer) -> Result<integer, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    let mutable resolved_id = id
    let mutable tag = 0
    if code == 4 then {
        when stage1_xrt_datas.object_info(facade.gf_datas_heap, id) is {
            Result.ok(value: info) => { tag = info.tag }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if tag == 0 then {
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "datas object " + string(id) + " has no facade tag; handles require objects allocated through the facade"))
        }
    } else {
        when stage1_xrt_gc_facade_internal_resolve_live(facade, id) is {
            Result.ok(value: rid) => { resolved_id = rid }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let handle_index = facade.gf_handles.length()
    facade.gf_handles.push(Stage1XrtGcHandle(
        h_used: true,
        h_live: true,
        h_id: resolved_id,
        h_tag: tag))
    return Result.ok(value: handle_index)
}

function stage1_xrt_gc_facade_handle_get(mutable facade: Stage1XrtGcFacade, handle: integer) -> Result<integer, Stage1XrtError> {
    if handle < 0 or handle >= facade.gf_handles.length() then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " is out of range 0.." + string(facade.gf_handles.length())))
    }
    let mutable entry = facade.gf_handles[handle]
    if not entry.h_used then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " is not active"))
    }
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        if stage1_xrt_alloc.is_live(facade.gf_alloc_heap, entry.h_id) then {
            return Result.ok(value: entry.h_id)
        }
        entry.h_live = false
        facade.gf_handles[handle] = entry
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " refers to an object that is no longer live"))
    }
    if code == 1 then {
        if stage1_xrt_zgc.is_live(facade.gf_zgc_heap, entry.h_id) then {
            return Result.ok(value: entry.h_id)
        }
        entry.h_live = false
        facade.gf_handles[handle] = entry
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " refers to an object that is no longer live"))
    }
    if code == 2 then {
        if stage1_xrt_greentea.object_live(facade.gf_greentea_heap, entry.h_id) then {
            return Result.ok(value: entry.h_id)
        }
        entry.h_live = false
        facade.gf_handles[handle] = entry
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " refers to an object that is no longer live"))
    }
    if code == 3 then {
        let resolved = stage1_xrt_lxr.resolve(facade.gf_lxr_heap, entry.h_id)
        if resolved >= 0 and stage1_xrt_lxr.is_live(facade.gf_lxr_heap, resolved) then {
            entry.h_id = resolved
            entry.h_live = true
            facade.gf_handles[handle] = entry
            return Result.ok(value: resolved)
        }
        entry.h_live = false
        facade.gf_handles[handle] = entry
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " refers to an object that is no longer live"))
    }
    if code == 4 then {
        when stage1_xrt_datas.find_by_tag(facade.gf_datas_heap, entry.h_tag) is {
            Option.some(value: found) => {
                entry.h_id = found
                entry.h_live = true
                facade.gf_handles[handle] = entry
                return Result.ok(value: found)
            }
            Option.none => {
                entry.h_live = false
                facade.gf_handles[handle] = entry
                return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                    "handle " + string(handle) + " refers to an object that is no longer live"))
            }
        }
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_handle_update(mutable facade: Stage1XrtGcFacade, handle: integer, id: integer) -> Result<unit, Stage1XrtError> {
    if handle < 0 or handle >= facade.gf_handles.length() then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " is out of range 0.." + string(facade.gf_handles.length())))
    }
    let mutable entry = facade.gf_handles[handle]
    if not entry.h_used then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "handle " + string(handle) + " is not active"))
    }
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 4 then {
        let mutable tag = 0
        when stage1_xrt_datas.object_info(facade.gf_datas_heap, id) is {
            Result.ok(value: info) => { tag = info.tag }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if tag == 0 then {
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "datas object " + string(id) + " has no facade tag; handles require objects allocated through the facade"))
        }
        entry.h_id = id
        entry.h_tag = tag
        entry.h_live = true
        facade.gf_handles[handle] = entry
        return Result.ok(value: ())
    }
    let mutable resolved_id = id
    when stage1_xrt_gc_facade_internal_resolve_live(facade, id) is {
        Result.ok(value: rid) => { resolved_id = rid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    entry.h_id = resolved_id
    entry.h_tag = 0
    entry.h_live = true
    facade.gf_handles[handle] = entry
    return Result.ok(value: ())
}

function stage1_xrt_gc_facade_handle_release(mutable facade: Stage1XrtGcFacade, handle: integer) -> boolean {
    if handle < 0 or handle >= facade.gf_handles.length() then {
        return false
    }
    let mutable entry = facade.gf_handles[handle]
    if not entry.h_used then {
        return false
    }
    entry.h_used = false
    entry.h_live = false
    entry.h_id = -1
    entry.h_tag = 0
    facade.gf_handles[handle] = entry
    return true
}

function stage1_xrt_gc_facade_handle_count(facade: Stage1XrtGcFacade) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < facade.gf_handles.length() {
        if facade.gf_handles[i].h_used then {
            count += 1
        }
        i += 1
    }
    return count
}

function stage1_xrt_gc_facade_handle_contains(facade: Stage1XrtGcFacade, handle: integer) -> boolean {
    if handle < 0 or handle >= facade.gf_handles.length() then {
        return false
    }
    return facade.gf_handles[handle].h_used
}

// ---------------------------------------------------------------- stack-map root scanning

function stage1_xrt_gc_facade_root_frame(slot_count: integer, slots: [integer]) -> Result<Stage1XrtGcRootFrame, Stage1XrtError> {
    if slot_count < 0 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "root frame: negative slot count " + string(slot_count)))
    }
    if slots.length() > slot_count then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "root frame: slot value count " + string(slots.length())
                + " exceeds slot count " + string(slot_count)))
    }
    return Result.ok(value: Stage1XrtGcRootFrame(
        rf_slot_count: slot_count,
        rf_slots: stage1_xrt_gc_facade_internal_copy_ints(slots)))
}

function stage1_xrt_gc_facade_internal_validate_frame(frame: Stage1XrtGcRootFrame) -> Option<Stage1XrtError> {
    if frame.rf_slot_count < 0 then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root frame: negative slot count " + string(frame.rf_slot_count)))
    }
    if frame.rf_slots.length() > frame.rf_slot_count then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root frame: slot value count " + string(frame.rf_slots.length())
                + " exceeds slot count " + string(frame.rf_slot_count)))
    }
    return Option.none
}

function stage1_xrt_gc_facade_internal_validate_root(root: Stage1XrtStackRoot, frame: Stage1XrtGcRootFrame) -> Option<Stage1XrtError> {
    let slot = root.sr_slot
    if slot < 0 then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root slot " + string(slot) + " is negative"))
    }
    if slot >= frame.rf_slot_count then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root slot " + string(slot) + " is out of range (frame slot count "
                + string(frame.rf_slot_count) + ")"))
    }
    let expected = stage1_xrt_stackmaps.slot_offset(slot)
    if root.sr_offset != expected then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root slot " + string(slot) + " offset " + string(root.sr_offset)
                + " does not match expected offset " + string(expected)))
    }
    if not stage1_xrt_stackmaps.kind_is_root_eligible(root.sr_kind) then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "root slot " + string(slot) + " kind "
                + stage1_xrt_stackmaps.kind_name(root.sr_kind) + " is not root-eligible"))
    }
    return Option.none
}

function stage1_xrt_gc_facade_scan_roots(mutable facade: Stage1XrtGcFacade, roots: [Stage1XrtStackRoot], frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    when stage1_xrt_gc_facade_internal_validate_frame(frame) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    // Validate every root descriptor before mutating backend roots.
    let mutable validate_index = 0
    while validate_index < roots.length() {
        when stage1_xrt_gc_facade_internal_validate_root(roots[validate_index], frame) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
        validate_index += 1
    }
    let root_count_before = stage1_xrt_gc_facade_root_count(facade)
    let mutable seen_slots: [integer] = []
    let mutable applied_ids: [integer] = []
    let mutable entries: [Stage1XrtGcRootEntry] = []
    let map_slots = roots.length()
    let mutable unique_slots = 0
    let mutable null_slots = 0
    let mutable missing_slots = 0
    let mutable invalid_values = 0
    let mutable duplicate_slots = 0
    let mutable duplicate_values = 0
    let mutable applied_roots = 0
    let mutable i = 0
    while i < roots.length() {
        let root = roots[i]
        let slot = root.sr_slot
        if stage1_xrt_gc_facade_internal_list_contains(seen_slots, slot) then {
            duplicate_slots += 1
        } else {
            seen_slots.push(slot)
            unique_slots += 1
            if slot >= frame.rf_slots.length() then {
                missing_slots += 1
            } else {
                let value = frame.rf_slots[slot]
                if value == STAGE1_XRT_GC_FACADE_NULL_REF then {
                    null_slots += 1
                } else {
                    if value < 0 then {
                        invalid_values += 1
                    } else {
                        if not stage1_xrt_gc_facade_is_live(facade, value) then {
                            invalid_values += 1
                        } else {
                            if stage1_xrt_gc_facade_internal_list_contains(applied_ids, value) then {
                                duplicate_values += 1
                            } else {
                                let result = stage1_xrt_gc_facade_root_add(facade, value)
                                when result is {
                                    Result.ok(value: _) => {
                                        applied_ids.push(value)
                                        applied_roots += 1
                                        entries.push(Stage1XrtGcRootEntry(
                                            re_offset: root.sr_offset,
                                            re_slot: slot,
                                            re_value: value))
                                    }
                                    Result.error(problem: e) => {
                                        // Roll back roots added by this scan so a
                                        // failed scan leaves the facade unchanged.
                                        let mutable rollback_index = 0
                                        while rollback_index < applied_ids.length() {
                                            let ignored = stage1_xrt_gc_facade_root_remove(facade, applied_ids[rollback_index])
                                            rollback_index += 1
                                        }
                                        return Result.error(problem: e)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        i += 1
    }
    let root_count_after = stage1_xrt_gc_facade_root_count(facade)
    let scan = Stage1XrtGcRootScan(
        rs_kind: facade.gf_kind,
        rs_map_slots: map_slots,
        rs_unique_slots: unique_slots,
        rs_applied_roots: applied_roots,
        rs_null_slots: null_slots,
        rs_missing_slots: missing_slots,
        rs_invalid_values: invalid_values,
        rs_duplicate_slots: duplicate_slots,
        rs_duplicate_values: duplicate_values,
        rs_root_count_before: root_count_before,
        rs_root_count_after: root_count_after,
        rs_slots: entries)
    let counters = facade.gf_root_counters
    facade.gf_root_counters = Stage1XrtGcRootCounters(
        grc_scans: counters.grc_scans + 1,
        grc_map_slots: counters.grc_map_slots + map_slots,
        grc_unique_slots: counters.grc_unique_slots + unique_slots,
        grc_applied_roots: counters.grc_applied_roots + applied_roots,
        grc_null_slots: counters.grc_null_slots + null_slots,
        grc_missing_slots: counters.grc_missing_slots + missing_slots,
        grc_invalid_values: counters.grc_invalid_values + invalid_values,
        grc_duplicate_slots: counters.grc_duplicate_slots + duplicate_slots,
        grc_duplicate_values: counters.grc_duplicate_values + duplicate_values)
    return Result.ok(value: scan)
}

function stage1_xrt_gc_facade_scan_entry_roots(mutable facade: Stage1XrtGcFacade, map: Stage1XrtStackFunctionMap, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    return stage1_xrt_gc_facade_scan_roots(facade, map.sm_entry_roots, frame)
}

function stage1_xrt_gc_facade_scan_all_roots(mutable facade: Stage1XrtGcFacade, map: Stage1XrtStackFunctionMap, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    return stage1_xrt_gc_facade_scan_roots(facade, map.sm_all_roots, frame)
}

function stage1_xrt_gc_facade_scan_safepoint(mutable facade: Stage1XrtGcFacade, sp: Stage1XrtStackSafepoint, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    return stage1_xrt_gc_facade_scan_roots(facade, sp.sp_roots, frame)
}

function stage1_xrt_gc_facade_scan_safepoint_roots(mutable facade: Stage1XrtGcFacade, map: Stage1XrtStackFunctionMap, instruction_index: integer, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    when stage1_xrt_stackmaps.lookup_safepoint(map, instruction_index) is {
        Option.some(value: sp) => { return stage1_xrt_gc_facade_scan_safepoint(facade, sp, frame) }
        Option.none => {
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "safepoint instruction " + string(instruction_index)
                    + " not found in function `" + map.sm_name + "`"))
        }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

function stage1_xrt_gc_facade_scan_map_roots(mutable facade: Stage1XrtGcFacade, map: Stage1XrtStackFunctionMap, scope: Stage1XrtGcRootScope, safepoint_index: integer, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    when scope is {
        Stage1XrtGcRootScope.rscope_entry => {
            return stage1_xrt_gc_facade_scan_entry_roots(facade, map, frame)
        }
        Stage1XrtGcRootScope.rscope_all => {
            return stage1_xrt_gc_facade_scan_all_roots(facade, map, frame)
        }
        Stage1XrtGcRootScope.rscope_safepoint => {
            return stage1_xrt_gc_facade_scan_safepoint_roots(facade, map, safepoint_index, frame)
        }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown root scope"))
}

function stage1_xrt_gc_facade_scan_desc_roots(mutable facade: Stage1XrtGcFacade, desc: Stage1XrtStackDesc, scope: Stage1XrtGcRootScope, safepoint_index: integer, frame: Stage1XrtGcRootFrame) -> Result<Stage1XrtGcRootScan, Stage1XrtError> {
    when stage1_xrt_stackmaps.analyze_desc(desc) is {
        Result.ok(value: map) => {
            return stage1_xrt_gc_facade_scan_map_roots(facade, map, scope, safepoint_index, frame)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

function stage1_xrt_gc_facade_root_stats(facade: Stage1XrtGcFacade) -> Stage1XrtGcFacadeRootStats {
    let counters = facade.gf_root_counters
    return Stage1XrtGcFacadeRootStats(
        grs_scans: counters.grc_scans,
        grs_map_slots: counters.grc_map_slots,
        grs_unique_slots: counters.grc_unique_slots,
        grs_applied_roots: counters.grc_applied_roots,
        grs_null_slots: counters.grc_null_slots,
        grs_missing_slots: counters.grc_missing_slots,
        grs_invalid_values: counters.grc_invalid_values,
        grs_duplicate_slots: counters.grc_duplicate_slots,
        grs_duplicate_values: counters.grc_duplicate_values,
        grs_current_roots: stage1_xrt_gc_facade_root_count(facade))
}

function stage1_xrt_gc_facade_root_scan_offsets(scan: Stage1XrtGcRootScan) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < scan.rs_slots.length() {
        out.push(scan.rs_slots[i].re_offset)
        i += 1
    }
    return out
}

function stage1_xrt_gc_facade_root_scan_values(scan: Stage1XrtGcRootScan) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < scan.rs_slots.length() {
        out.push(scan.rs_slots[i].re_value)
        i += 1
    }
    return out
}

function stage1_xrt_gc_facade_root_scan_value_at_offset(scan: Stage1XrtGcRootScan, offset: integer) -> Option<integer> {
    let mutable i = 0
    while i < scan.rs_slots.length() {
        if scan.rs_slots[i].re_offset == offset then {
            return Option.some(value: scan.rs_slots[i].re_value)
        }
        i += 1
    }
    return Option.none
}

function stage1_xrt_gc_facade_root_scan_value_at_slot(scan: Stage1XrtGcRootScan, slot: integer) -> Option<integer> {
    let mutable i = 0
    while i < scan.rs_slots.length() {
        if scan.rs_slots[i].re_slot == slot then {
            return Option.some(value: scan.rs_slots[i].re_value)
        }
        i += 1
    }
    return Option.none
}

function stage1_xrt_gc_facade_encode_root_entry(entry: Stage1XrtGcRootEntry) -> string {
    return string(entry.re_offset) + "(t" + string(entry.re_slot) + "=" + string(entry.re_value) + ")"
}

function stage1_xrt_gc_facade_encode_root_scan(scan: Stage1XrtGcRootScan) -> string {
    let mutable out = new_string_builder()
    out.append("root-scan kind=")
    out.append(stage1_xrt_gc.kind_name(scan.rs_kind))
    out.append(" map=")
    out.append(string(scan.rs_map_slots))
    out.append(" unique=")
    out.append(string(scan.rs_unique_slots))
    out.append(" applied=")
    out.append(string(scan.rs_applied_roots))
    out.append(" null=")
    out.append(string(scan.rs_null_slots))
    out.append(" missing=")
    out.append(string(scan.rs_missing_slots))
    out.append(" invalid=")
    out.append(string(scan.rs_invalid_values))
    out.append(" dup_slots=")
    out.append(string(scan.rs_duplicate_slots))
    out.append(" dup_values=")
    out.append(string(scan.rs_duplicate_values))
    out.append(" roots=")
    out.append(string(scan.rs_root_count_before))
    out.append("->")
    out.append(string(scan.rs_root_count_after))
    out.append(" slots=[")
    let mutable i = 0
    while i < scan.rs_slots.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(stage1_xrt_gc_facade_encode_root_entry(scan.rs_slots[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_xrt_gc_facade_encode_root_stats(stats: Stage1XrtGcFacadeRootStats) -> string {
    let mutable out = new_string_builder()
    out.append("root-stats scans=")
    out.append(string(stats.grs_scans))
    out.append(" map=")
    out.append(string(stats.grs_map_slots))
    out.append(" unique=")
    out.append(string(stats.grs_unique_slots))
    out.append(" applied=")
    out.append(string(stats.grs_applied_roots))
    out.append(" null=")
    out.append(string(stats.grs_null_slots))
    out.append(" missing=")
    out.append(string(stats.grs_missing_slots))
    out.append(" invalid=")
    out.append(string(stats.grs_invalid_values))
    out.append(" dup_slots=")
    out.append(string(stats.grs_duplicate_slots))
    out.append(" dup_values=")
    out.append(string(stats.grs_duplicate_values))
    out.append(" current=")
    out.append(string(stats.grs_current_roots))
    return out.to_string()
}

// ---------------------------------------------------------------- collection result mapping

function stage1_xrt_gc_facade_internal_from_alloc(kind: Stage1XrtGcKind, c: Stage1XrtAllocCollection) -> Stage1XrtGcFacadeCollection {
    return Stage1XrtGcFacadeCollection(
        col_kind: kind,
        col_reclaimed_objects: c.reclaimed_objects,
        col_reclaimed_bytes: c.reclaimed_bytes,
        col_live_objects: c.live_objects,
        col_live_bytes: c.live_bytes,
        col_collections: c.collections)
}

function stage1_xrt_gc_facade_internal_from_zgc(kind: Stage1XrtGcKind, c: Stage1XrtZgcCycleStats) -> Stage1XrtGcFacadeCollection {
    return Stage1XrtGcFacadeCollection(
        col_kind: kind,
        col_reclaimed_objects: c.swept_objects,
        col_reclaimed_bytes: c.swept_bytes,
        col_live_objects: c.live_objects,
        col_live_bytes: c.live_bytes,
        col_collections: c.cycles)
}

function stage1_xrt_gc_facade_internal_from_greentea(kind: Stage1XrtGcKind, c: Stage1XrtGreenteaSweepResult) -> Stage1XrtGcFacadeCollection {
    return Stage1XrtGcFacadeCollection(
        col_kind: kind,
        col_reclaimed_objects: c.reclaimed_objects,
        col_reclaimed_bytes: c.reclaimed_bytes,
        col_live_objects: c.live_objects,
        col_live_bytes: c.live_bytes,
        col_collections: c.collections)
}

function stage1_xrt_gc_facade_internal_from_datas(kind: Stage1XrtGcKind, c: Stage1XrtDatasCollection) -> Stage1XrtGcFacadeCollection {
    return Stage1XrtGcFacadeCollection(
        col_kind: kind,
        col_reclaimed_objects: c.reclaimed_objects,
        col_reclaimed_bytes: c.reclaimed_bytes,
        col_live_objects: c.live_objects,
        col_live_bytes: c.live_bytes,
        col_collections: c.total_collections)
}

function stage1_xrt_gc_facade_internal_collect_alloc(mutable h: Stage1XrtAllocHeap, kind: Stage1XrtGcKind) -> Stage1XrtGcFacadeCollection {
    let c = stage1_xrt_alloc.collect(h)
    return stage1_xrt_gc_facade_internal_from_alloc(kind, c)
}

// Runs the same step sequence as stage1_xrt_zgc.collect/collect_minor, but
// refreshes facade handles after remap completes and before finish_cycle frees
// forwarding stubs, so handles stay valid across relocating collections.
function stage1_xrt_gc_facade_internal_collect_zgc_handles(mutable facade: Stage1XrtGcFacade, minor: boolean) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let mutable h = facade.gf_zgc_heap
    when stage1_xrt_zgc.start_mark(h, minor) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
    }
    when stage1_xrt_zgc.end_mark(h) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
    }
    when stage1_xrt_zgc.select_relocation_set(h) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
    }
    when stage1_xrt_zgc.start_relocate(h) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
    }
    let mutable guard = 0
    while stage1_xrt_zgc.phase(h) == stage1_xrt_zgc.PHASE_RELOCATING {
        let mutable moved = 0
        when stage1_xrt_zgc.relocate_step(h, 1024) is {
            Result.ok(value: count) => { moved = count }
            Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
        }
        if moved == 0 and stage1_xrt_zgc.phase(h) == stage1_xrt_zgc.PHASE_RELOCATING then {
            facade.gf_zgc_heap = h
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "zgc collect: relocation made no progress"))
        }
        guard += 1
        if guard > 1000000 then {
            facade.gf_zgc_heap = h
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "zgc collect: relocation iteration guard exceeded"))
        }
    }
    guard = 0
    while not stage1_xrt_zgc.remap_done(h) {
        let mutable processed = 0
        when stage1_xrt_zgc.remap_step(h, 4096) is {
            Result.ok(value: count) => { processed = count }
            Result.error(problem: e) => { facade.gf_zgc_heap = h; return Result.error(problem: e) }
        }
        if processed == 0 and not stage1_xrt_zgc.remap_done(h) then {
            facade.gf_zgc_heap = h
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "zgc collect: remap made no progress"))
        }
        guard += 1
        if guard > 1000000 then {
            facade.gf_zgc_heap = h
            return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                "zgc collect: remap iteration guard exceeded"))
        }
    }
    let mutable hi = 0
    while hi < facade.gf_handles.length() {
        let mutable entry = facade.gf_handles[hi]
        if entry.h_used and entry.h_live then {
            when stage1_xrt_zgc.resolve(h, entry.h_id) is {
                Result.ok(value: resolved) => {
                    entry.h_id = resolved
                    facade.gf_handles[hi] = entry
                }
                Result.error(problem: _) => {
                    entry.h_live = false
                    facade.gf_handles[hi] = entry
                }
            }
        }
        hi += 1
    }
    when stage1_xrt_zgc.finish_cycle(h) is {
        Result.ok(value: stats) => {
            let mutable hj = 0
            while hj < facade.gf_handles.length() {
                let mutable entry = facade.gf_handles[hj]
                if entry.h_used and entry.h_live then {
                    if not stage1_xrt_zgc.is_live(h, entry.h_id) then {
                        entry.h_live = false
                        facade.gf_handles[hj] = entry
                    }
                }
                hj += 1
            }
            facade.gf_zgc_heap = h
            return Result.ok(value: stage1_xrt_gc_facade_internal_from_zgc(facade.gf_kind, stats))
        }
        Result.error(problem: e) => {
            facade.gf_zgc_heap = h
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

function stage1_xrt_gc_facade_internal_collect_greentea(mutable h: Stage1XrtGreenteaHeap, kind: Stage1XrtGcKind) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let result = stage1_xrt_greentea.collect(h)
    when result is {
        Result.ok(value: c) => { return Result.ok(value: stage1_xrt_gc_facade_internal_from_greentea(kind, c)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

// LXR collect returns nested pause/trace/evac stats and may also reclaim via
// post-pause lazy work, so reclaimed counts are taken as the delta of the
// backend's cumulative reclaimed counters across the real collect call.
function stage1_xrt_gc_facade_internal_collect_lxr(mutable h: Stage1XrtLxrHeap, kind: Stage1XrtGcKind) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let before = stage1_xrt_lxr.stats(h)
    let result = stage1_xrt_lxr.collect(h)
    when result is {
        Result.ok(value: _) => {
            let after = stage1_xrt_lxr.stats(h)
            let before_reclaimed = before.rc_reclaimed + before.trace_reclaimed
            let after_reclaimed = after.rc_reclaimed + after.trace_reclaimed
            let before_reclaimed_bytes = before.rc_reclaimed_bytes + before.trace_reclaimed_bytes
            let after_reclaimed_bytes = after.rc_reclaimed_bytes + after.trace_reclaimed_bytes
            return Result.ok(value: Stage1XrtGcFacadeCollection(
                col_kind: kind,
                col_reclaimed_objects: after_reclaimed - before_reclaimed,
                col_reclaimed_bytes: after_reclaimed_bytes - before_reclaimed_bytes,
                col_live_objects: after.live_objects,
                col_live_bytes: after.live_bytes,
                col_collections: after.collections))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

function stage1_xrt_gc_facade_internal_collect_datas_auto(mutable h: Stage1XrtDatasHeap, kind: Stage1XrtGcKind) -> Stage1XrtGcFacadeCollection {
    let c = stage1_xrt_datas.collect(h)
    return stage1_xrt_gc_facade_internal_from_datas(kind, c)
}

function stage1_xrt_gc_facade_internal_collect_datas_full(mutable h: Stage1XrtDatasHeap, kind: Stage1XrtGcKind) -> Stage1XrtGcFacadeCollection {
    let c = stage1_xrt_datas.collect_full(h, false)
    return stage1_xrt_gc_facade_internal_from_datas(kind, c)
}

function stage1_xrt_gc_facade_internal_collect_datas_minor(mutable h: Stage1XrtDatasHeap, kind: Stage1XrtGcKind) -> Stage1XrtGcFacadeCollection {
    let c = stage1_xrt_datas.collect_gen0(h)
    return stage1_xrt_gc_facade_internal_from_datas(kind, c)
}

// ---------------------------------------------------------------- collection dispatch

function stage1_xrt_gc_facade_collect(mutable facade: Stage1XrtGcFacade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let c = stage1_xrt_gc_facade_internal_collect_alloc(h, facade.gf_kind)
        facade.gf_alloc_heap = h
        return Result.ok(value: c)
    }
    if code == 1 then {
        return stage1_xrt_gc_facade_internal_collect_zgc_handles(facade, false)
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_gc_facade_internal_collect_greentea(h, facade.gf_kind)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_gc_facade_internal_collect_lxr(h, facade.gf_kind)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let c = stage1_xrt_gc_facade_internal_collect_datas_auto(h, facade.gf_kind)
        facade.gf_datas_heap = h
        return Result.ok(value: c)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_collect_full(mutable facade: Stage1XrtGcFacade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        let mutable h = facade.gf_alloc_heap
        let c = stage1_xrt_gc_facade_internal_collect_alloc(h, facade.gf_kind)
        facade.gf_alloc_heap = h
        return Result.ok(value: c)
    }
    if code == 1 then {
        return stage1_xrt_gc_facade_internal_collect_zgc_handles(facade, false)
    }
    if code == 2 then {
        let mutable h = facade.gf_greentea_heap
        let result = stage1_xrt_gc_facade_internal_collect_greentea(h, facade.gf_kind)
        facade.gf_greentea_heap = h
        return result
    }
    if code == 3 then {
        let mutable h = facade.gf_lxr_heap
        let result = stage1_xrt_gc_facade_internal_collect_lxr(h, facade.gf_kind)
        facade.gf_lxr_heap = h
        return result
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let c = stage1_xrt_gc_facade_internal_collect_datas_full(h, facade.gf_kind)
        facade.gf_datas_heap = h
        return Result.ok(value: c)
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_internal_minor_unsupported(kind: Stage1XrtGcKind) -> Option<Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(kind)
    if code == 0 or code == 2 or code == 3 then {
        return Option.some(value: stage1_xrt_gc_facade_internal_error(
            "minor collection is not supported by GC kind " + stage1_xrt_gc.kind_name(kind)
                + " (supported by zgc and datas)"))
    }
    return Option.none
}

function stage1_xrt_gc_facade_internal_mode_error(kind: Stage1XrtGcKind, mode: Stage1XrtGcCollectionMode) -> Option<Stage1XrtError> {
    when mode is {
        Stage1XrtGcCollectionMode.gcm_minor => {
            return stage1_xrt_gc_facade_internal_minor_unsupported(kind)
        }
        Stage1XrtGcCollectionMode.gcm_collect => { return Option.none }
        Stage1XrtGcCollectionMode.gcm_full => { return Option.none }
    }
    return Option.none
}

function stage1_xrt_gc_facade_collect_minor(mutable facade: Stage1XrtGcFacade) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 1 then {
        return stage1_xrt_gc_facade_internal_collect_zgc_handles(facade, true)
    }
    if code == 4 then {
        let mutable h = facade.gf_datas_heap
        let c = stage1_xrt_gc_facade_internal_collect_datas_minor(h, facade.gf_kind)
        facade.gf_datas_heap = h
        return Result.ok(value: c)
    }
    when stage1_xrt_gc_facade_internal_minor_unsupported(facade.gf_kind) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
}

function stage1_xrt_gc_facade_collect_with_mode(mutable facade: Stage1XrtGcFacade, mode: Stage1XrtGcCollectionMode) -> Result<Stage1XrtGcFacadeCollection, Stage1XrtError> {
    when mode is {
        Stage1XrtGcCollectionMode.gcm_collect => {
            return stage1_xrt_gc_facade_collect(facade)
        }
        Stage1XrtGcCollectionMode.gcm_full => {
            return stage1_xrt_gc_facade_collect_full(facade)
        }
        Stage1XrtGcCollectionMode.gcm_minor => {
            return stage1_xrt_gc_facade_collect_minor(facade)
        }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown collection mode"))
}

function stage1_xrt_gc_facade_internal_collect_after_scan(mutable facade: Stage1XrtGcFacade, scan: Stage1XrtGcRootScan, mode: Stage1XrtGcCollectionMode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError> {
    when stage1_xrt_gc_facade_collect_with_mode(facade, mode) is {
        Result.ok(value: c) => {
            return Result.ok(value: Stage1XrtGcRootCollection(
                rcol_scan: scan,
                rcol_collection: c))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

function stage1_xrt_gc_facade_collect_roots(mutable facade: Stage1XrtGcFacade, roots: [Stage1XrtStackRoot], frame: Stage1XrtGcRootFrame, mode: Stage1XrtGcCollectionMode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError> {
    when stage1_xrt_gc_facade_internal_mode_error(facade.gf_kind, mode) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable scan = stage1_xrt_gc_facade_internal_empty_scan(facade.gf_kind)
    when stage1_xrt_gc_facade_scan_roots(facade, roots, frame) is {
        Result.ok(value: s) => { scan = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_xrt_gc_facade_internal_collect_after_scan(facade, scan, mode)
}

function stage1_xrt_gc_facade_collect_map_roots(mutable facade: Stage1XrtGcFacade, map: Stage1XrtStackFunctionMap, scope: Stage1XrtGcRootScope, safepoint_index: integer, frame: Stage1XrtGcRootFrame, mode: Stage1XrtGcCollectionMode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError> {
    when stage1_xrt_gc_facade_internal_mode_error(facade.gf_kind, mode) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable scan = stage1_xrt_gc_facade_internal_empty_scan(facade.gf_kind)
    when stage1_xrt_gc_facade_scan_map_roots(facade, map, scope, safepoint_index, frame) is {
        Result.ok(value: s) => { scan = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_xrt_gc_facade_internal_collect_after_scan(facade, scan, mode)
}

function stage1_xrt_gc_facade_collect_desc_roots(mutable facade: Stage1XrtGcFacade, desc: Stage1XrtStackDesc, scope: Stage1XrtGcRootScope, safepoint_index: integer, frame: Stage1XrtGcRootFrame, mode: Stage1XrtGcCollectionMode) -> Result<Stage1XrtGcRootCollection, Stage1XrtError> {
    when stage1_xrt_stackmaps.analyze_desc(desc) is {
        Result.ok(value: map) => {
            return stage1_xrt_gc_facade_collect_map_roots(facade, map, scope, safepoint_index, frame, mode)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_gc_facade_internal_error("unreachable"))
}

// ---------------------------------------------------------------- statistics and verification

function stage1_xrt_gc_facade_stats(facade: Stage1XrtGcFacade) -> Stage1XrtGcFacadeStats {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    let handles = stage1_xrt_gc_facade_handle_count(facade)
    if code == 0 then {
        let h = facade.gf_alloc_heap
        let st = stage1_xrt_alloc.stats(h)
        return Stage1XrtGcFacadeStats(
            fs_kind: facade.gf_kind,
            fs_allocations: st.allocations,
            fs_collections: st.collections,
            fs_reclaimed_objects: st.reclaimed,
            fs_live_objects: st.live_objects,
            fs_live_bytes: st.live_bytes,
            fs_roots: stage1_xrt_alloc.root_count(h),
            fs_frees: st.frees,
            fs_handles: handles)
    }
    if code == 1 then {
        let h = facade.gf_zgc_heap
        let st = stage1_xrt_zgc.stats(h)
        return Stage1XrtGcFacadeStats(
            fs_kind: facade.gf_kind,
            fs_allocations: st.allocations,
            fs_collections: st.collections,
            fs_reclaimed_objects: st.swept_objects_total,
            fs_live_objects: st.live_objects,
            fs_live_bytes: st.live_bytes,
            fs_roots: stage1_xrt_zgc.root_count(h),
            fs_frees: 0,
            fs_handles: handles)
    }
    if code == 2 then {
        let h = facade.gf_greentea_heap
        let st = stage1_xrt_greentea.stats(h)
        return Stage1XrtGcFacadeStats(
            fs_kind: facade.gf_kind,
            fs_allocations: st.allocations,
            fs_collections: st.collections,
            fs_reclaimed_objects: st.reclaimed_objects,
            fs_live_objects: st.live_objects,
            fs_live_bytes: st.live_bytes,
            fs_roots: stage1_xrt_greentea.root_count(h),
            fs_frees: st.frees,
            fs_handles: handles)
    }
    if code == 3 then {
        let h = facade.gf_lxr_heap
        let st = stage1_xrt_lxr.stats(h)
        return Stage1XrtGcFacadeStats(
            fs_kind: facade.gf_kind,
            fs_allocations: st.allocations,
            fs_collections: st.collections,
            fs_reclaimed_objects: st.rc_reclaimed + st.trace_reclaimed,
            fs_live_objects: st.live_objects,
            fs_live_bytes: st.live_bytes,
            fs_roots: stage1_xrt_lxr.root_count(h),
            fs_frees: 0,
            fs_handles: handles)
    }
    if code == 4 then {
        let h = facade.gf_datas_heap
        let st = stage1_xrt_datas.stats(h)
        return Stage1XrtGcFacadeStats(
            fs_kind: facade.gf_kind,
            fs_allocations: st.allocations,
            fs_collections: st.total_collections,
            fs_reclaimed_objects: st.reclaimed_objects,
            fs_live_objects: st.live_objects,
            fs_live_bytes: st.live_bytes,
            fs_roots: stage1_xrt_datas.root_count(h),
            fs_frees: 0,
            fs_handles: handles)
    }
    return Stage1XrtGcFacadeStats(
        fs_kind: facade.gf_kind,
        fs_allocations: 0,
        fs_collections: 0,
        fs_reclaimed_objects: 0,
        fs_live_objects: 0,
        fs_live_bytes: 0,
        fs_roots: 0,
        fs_frees: 0,
        fs_handles: handles)
}

function stage1_xrt_gc_facade_verify(facade: Stage1XrtGcFacade) -> Result<unit, Stage1XrtError> {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        when stage1_xrt_alloc.verify(facade.gf_alloc_heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if code == 1 then {
        when stage1_xrt_zgc.verify(facade.gf_zgc_heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if code == 2 then {
        when stage1_xrt_greentea.verify(facade.gf_greentea_heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if code == 3 then {
        when stage1_xrt_lxr.verify(facade.gf_lxr_heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if code == 4 then {
        when stage1_xrt_datas.verify(facade.gf_datas_heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if code < 0 or code > 4 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error("unknown GC kind code " + string(code)))
    }
    if facade.gf_datas_next_tag < 0 then {
        return Result.error(problem: stage1_xrt_gc_facade_internal_error(
            "verify: negative datas tag counter " + string(facade.gf_datas_next_tag)))
    }
    let mutable i = 0
    while i < facade.gf_handles.length() {
        let entry = facade.gf_handles[i]
        if entry.h_used then {
            if code == 4 then {
                if entry.h_tag <= 0 then {
                    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                        "verify: active handle " + string(i) + " has no datas tag"))
                }
            } else {
                if entry.h_id < 0 then {
                    return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                        "verify: active handle " + string(i) + " has negative object id "
                            + string(entry.h_id)))
                }
            }
        } else {
            if entry.h_live or entry.h_id != -1 or entry.h_tag != 0 then {
                return Result.error(problem: stage1_xrt_gc_facade_internal_error(
                    "verify: released handle " + string(i) + " is not reset"))
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- batch handle resolution

// Resolves a list of facade handles to their current backend live object ids
// in one pass and reports -1 for unknown/released/dead handles.  For datas,
// which renumber ids on every collection, the tag table is rebuilt once so
// resolving k handles costs O(objects + k) instead of O(k * objects).
function stage1_xrt_gc_facade_resolve_handles(facade: Stage1XrtGcFacade, handles: [integer]) -> [integer] {
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    let mutable out: [integer] = []
    if code == 4 then {
        let h = facade.gf_datas_heap
        let mutable by_tag: {integer: integer} = {}
        let mutable i = 0
        while i < h.objects.length() {
            by_tag[h.objects[i].tag] = i
            i += 1
        }
        i = 0
        while i < handles.length() {
            let handle = handles[i]
            if handle < 0 or handle >= facade.gf_handles.length() then {
                out.push(-1)
            } else {
                let entry = facade.gf_handles[handle]
                if not entry.h_used or not entry.h_live or entry.h_tag <= 0 then {
                    out.push(-1)
                } else if entry.h_tag in by_tag then {
                    out.push(by_tag[entry.h_tag])
                } else {
                    out.push(-1)
                }
            }
            i += 1
        }
        return out
    }
    let mutable i = 0
    while i < handles.length() {
        let handle = handles[i]
        if handle < 0 or handle >= facade.gf_handles.length() then {
            out.push(-1)
        } else {
            let entry = facade.gf_handles[handle]
            if not entry.h_used or not entry.h_live then {
                out.push(-1)
            } else if code == 0 then {
                if stage1_xrt_alloc.is_live(facade.gf_alloc_heap, entry.h_id) then {
                    out.push(entry.h_id)
                } else {
                    out.push(-1)
                }
            } else if code == 1 then {
                let h = facade.gf_zgc_heap
                when stage1_xrt_zgc.resolve(h, entry.h_id) is {
                    Result.ok(value: resolved) => {
                        if stage1_xrt_zgc.is_live(h, resolved) then {
                            out.push(resolved)
                        } else {
                            out.push(-1)
                        }
                    }
                    Result.error(problem: _) => { out.push(-1) }
                }
            } else if code == 2 then {
                if stage1_xrt_greentea.object_live(facade.gf_greentea_heap, entry.h_id) then {
                    out.push(entry.h_id)
                } else {
                    out.push(-1)
                }
            } else if code == 3 then {
                let resolved = stage1_xrt_lxr.resolve(facade.gf_lxr_heap, entry.h_id)
                if resolved >= 0 and stage1_xrt_lxr.is_live(facade.gf_lxr_heap, resolved) then {
                    out.push(resolved)
                } else {
                    out.push(-1)
                }
            } else {
                out.push(-1)
            }
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- AOT flat-ABI support (Round 4)
//
// Helpers exposed for the pure-X compile-time AOT/LLVM four-GC runtime facade
// (`stage1_xrt_aot_runtime.x`).  Flat ABI slots store object handles (indexes
// into `gf_handles`) so relocating collectors (zgc, datas) can re-resolve them
// after a collection; these entry points resolve/update handles in place.

function stage1_xrt_gc_facade_handle_id(facade: Stage1XrtGcFacade, handle: integer) -> integer {
    if handle < 0 or handle >= facade.gf_handles.length() then {
        return -1
    }
    let entry = facade.gf_handles[handle]
    if not entry.h_used or not entry.h_live then {
        return -1
    }
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    if code == 0 then {
        if stage1_xrt_alloc.is_live(facade.gf_alloc_heap, entry.h_id) then { return entry.h_id }
        return -1
    }
    if code == 1 then {
        when stage1_xrt_zgc.resolve(facade.gf_zgc_heap, entry.h_id) is {
            Result.ok(value: resolved) => {
                if stage1_xrt_zgc.is_live(facade.gf_zgc_heap, resolved) then { return resolved }
            }
            Result.error(problem: _) => { }
        }
        return -1
    }
    if code == 2 then {
        if stage1_xrt_greentea.object_live(facade.gf_greentea_heap, entry.h_id) then { return entry.h_id }
        return -1
    }
    if code == 3 then {
        let resolved = stage1_xrt_lxr.resolve(facade.gf_lxr_heap, entry.h_id)
        if resolved >= 0 and stage1_xrt_lxr.is_live(facade.gf_lxr_heap, resolved) then { return resolved }
        return -1
    }
    if code == 4 then {
        when stage1_xrt_datas.find_by_tag(facade.gf_datas_heap, entry.h_tag) is {
            Option.some(value: found) => { return found }
            Option.none => { }
        }
        return -1
    }
    return -1
}

// Refreshes handle entries after a collection and returns the list of current
// live object ids (or -1 when the referent was reclaimed).
function stage1_xrt_gc_facade_handle_resolve_all(mutable facade: Stage1XrtGcFacade) -> [integer] {
    let mutable out: [integer] = []
    let code = stage1_xrt_gc.kind_code(facade.gf_kind)
    let mutable i = 0
    while i < facade.gf_handles.length() {
        let entry = facade.gf_handles[i]
        if entry.h_used then {
            let mutable resolved = -1
            if code == 0 then {
                if stage1_xrt_alloc.is_live(facade.gf_alloc_heap, entry.h_id) then { resolved = entry.h_id }
            } else if code == 1 then {
                when stage1_xrt_zgc.resolve(facade.gf_zgc_heap, entry.h_id) is {
                    Result.ok(value: rid) => {
                        if stage1_xrt_zgc.is_live(facade.gf_zgc_heap, rid) then { resolved = rid }
                    }
                    Result.error(problem: _) => { }
                }
            } else if code == 2 then {
                if stage1_xrt_greentea.object_live(facade.gf_greentea_heap, entry.h_id) then { resolved = entry.h_id }
            } else if code == 3 then {
                let rid = stage1_xrt_lxr.resolve(facade.gf_lxr_heap, entry.h_id)
                if rid >= 0 and stage1_xrt_lxr.is_live(facade.gf_lxr_heap, rid) then { resolved = rid }
            } else if code == 4 then {
                when stage1_xrt_datas.find_by_tag(facade.gf_datas_heap, entry.h_tag) is {
                    Option.some(value: found) => { resolved = found }
                    Option.none => { }
                }
            }
            let mutable fresh = entry
            if resolved >= 0 then {
                fresh.h_live = true
                if code != 4 then { fresh.h_id = resolved }
            } else {
                fresh.h_live = false
            }
            facade.gf_handles[i] = fresh
            out.push(resolved)
        } else {
            out.push(-1)
        }
        i += 1
    }
    return out
}

// Makes `id` the referent of handle `handle` (used after allocation to bind a
// flat slot handle to the newly allocated object and to mark it live).
function stage1_xrt_gc_facade_handle_bind(mutable facade: Stage1XrtGcFacade, handle: integer, id: integer) -> boolean {
    if handle < 0 or handle >= facade.gf_handles.length() then { return false }
    let mutable entry = facade.gf_handles[handle]
    if not entry.h_used then { return false }
    entry.h_id = id
    entry.h_live = true
    facade.gf_handles[handle] = entry
    return true
}
