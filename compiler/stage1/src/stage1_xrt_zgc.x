// X stage1 runtime-core pure-X ZGC-style garbage collector prototype
// (module stage1_xrt_zgc)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// simulation of a ZGC-style collector (region-based heap, colored pointers,
// load barriers, concurrent mark/relocate/remap phases, and a generational
// young/old extension modelled on JEP 439).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_zgc_smoke.x` and
// `compiler/stage1/tests/xrt_gc_wave8_smoke.x`.  It is deliberately separate from
// the simpler mark-sweep prototype in `stage1_xrt_alloc.x`.
//
// Design constraints:
//   - Pure X source only (no C changes, no third-party dependencies).  The
//     only import is `stage1_xrt`, used for the shared `Stage1XrtError` type.
//   - Deterministic: no threads, clocks, randomness, hash maps, locale, or
//     iteration-order dependence.  "Concurrent" phases are simulated as
//     explicit step functions whose progress is bounded by caller-supplied
//     work counts; worklist/scan orders are fixed (ascending ids, LIFO mark
//     worklist, root order, remembered-set insertion order).
//   - Modeled bytes vs real memory: every region capacity, object footprint,
//     used/live byte counter, and heap statistic is a *modeled* byte count
//     for the simulation.  The actual storage is ordinary X lists of records
//     and integers, which consume far more real memory than the modeled
//     numbers.  Default region sizes mirror ZGC page sizes (256 KiB small,
//     2 MiB medium, 2 MiB large-page alignment) purely as accounting units.
//   - No panics: invalid operations, refs, sizes, phases, and out-of-memory
//     conditions return `Result.error` with deterministic messages.  Memory
//     exhaustion of the backing X lists themselves is not recoverable.
//
// Public API (qualified as stage1_xrt_zgc.<name>; declarations carry the
// `stage1_xrt_zgc_` prefix):
//
//   Colored references (one signed 64-bit X integer; bit layout below):
//     NULL_REF = 0
//     COLOR_REMAPPED = 0, COLOR_MARKED0 = 1, COLOR_MARKED1 = 2,
//     COLOR_BAD = 3 (reserved / invalid), COLOR_MASK = 3,
//     FINALIZABLE_BIT = 4, REF_TAG_BITS = 3
//     MAX_OBJECT_ID = 1152921504606846974
//     encode(object_id, color = COLOR_REMAPPED, finalizable = false)
//       -> Result<integer, Stage1XrtError>
//     decode(ref) -> integer                  // object id, -1 for null/malformed
//     color(ref) -> integer                   // 0..2, 3 for bad/negative
//     good(ref, good_color) -> boolean        // null or valid ref with color
//     bad(ref, good_color) -> boolean         // not good
//     remap(ref, good_color = COLOR_REMAPPED) -> integer
//                                             // replace color bits, keep id +
//                                             // finalizable bit; invalid refs
//                                             // are returned unchanged
//     is_finalizable(ref) -> boolean
//     set_finalizable(ref, finalizable) -> integer
//     is_null(ref) -> boolean
//     same_object(a, b) -> boolean            // compares decoded object ids
//     color_name(color) -> string
//     phase_name(phase) -> string
//
//   Bit layout (simulation; real ZGC uses high address bits and multi-mapping):
//     bit 0..1  color: 0 remapped, 1 marked0, 2 marked1, 3 reserved/bad
//     bit 2     finalizable flag (preserved across remap/heal)
//     bit 3..62 (object_id + 1): 1..2^60-1, so the all-zero word is null
//     bit 63    always 0 (references are non-negative X integers)
//     Object ids are 0-based object-table indices; `encode` stores id + 1 so
//     that NULL_REF = 0 has the remapped color and decodes to -1.
//
//   Configuration and heap lifecycle:
//     record Stage1XrtZgcConfig {
//       small_region_bytes, medium_region_bytes, large_alignment_bytes,
//       max_regions, promotion_age, relocation_garbage_percent }
//     config_default() -> Stage1XrtZgcConfig
//       // small 262144, medium 2097152, large_alignment 2097152,
//       // max_regions 1024, promotion_age 2, relocation_garbage_percent 50
//     config_new(small_region_bytes, medium_region_bytes,
//                large_alignment_bytes, max_regions, promotion_age,
//                relocation_garbage_percent)
//       -> Result<Stage1XrtZgcConfig, Stage1XrtError>
//     heap_new() -> Stage1XrtZgcHeap           // default config
//     heap_new_with_config(config) -> Result<Stage1XrtZgcHeap, Stage1XrtError>
//     footprint_bytes(kind, size) -> Result<integer, Stage1XrtError>
//     size_class(heap, kind, size) -> Result<integer, Stage1XrtError>
//     region_capacity_for(heap, kind, size) -> Result<integer, Stage1XrtError>
//
//   Object kinds and size classes:
//     KIND_BYTES = 1 (payload size bytes, 1 modeled byte each),
//     KIND_WORDS = 2 (size 64-bit words, 8 modeled bytes each),
//     KIND_REFS = 3 (size colored reference fields, 8 modeled bytes each)
//     HEADER_BYTES = 16, WORD_BYTES = 8, MAX_OBJECT_BYTES = 1048576 (units)
//     REGION_SMALL = 1 (footprint <= small_region_bytes, shared region),
//     REGION_MEDIUM = 2 (footprint <= medium_region_bytes, shared region),
//     REGION_LARGE = 3 (footprint > medium_region_bytes, one dedicated
//       region per large object; capacity rounded up to large_alignment_bytes)
//     Generation constants: GEN_YOUNG = 1, GEN_OLD = 2
//     Region states: REGION_FREE = 0, REGION_ACTIVE = 1,
//       REGION_RELOCATION_SET = 2, REGION_EVACUATED = 3
//     Phases: PHASE_IDLE = 0, PHASE_MARKING = 1, PHASE_MARKED = 2,
//       PHASE_RELOCATION_SET = 3, PHASE_RELOCATING = 4, PHASE_REMAPPING = 5
//
//   Allocation (new objects are young by default; explicit GEN_OLD is a test
//   convenience, real ZGC allocates in young and promotes by age):
//     alloc_bytes(mutable heap, size, fill = 0, generation = GEN_YOUNG)
//       -> Result<integer, Stage1XrtZgcError>
//     alloc_words(mutable heap, size, fill = 0, generation = GEN_YOUNG)
//       -> Result<integer, Stage1XrtError>
//     alloc_refs(mutable heap, size, generation = GEN_YOUNG)
//       -> Result<integer, Stage1XrtError>     // fields start NULL_REF
//     ref_of(heap, object_id) -> Result<integer, Stage1XrtError>
//                                             // current good-colored ref
//
//   Object table / observers:
//     record Stage1XrtZgcObjectInfo { id, kind, size, region, generation,
//       age, birth_cycle, mark, forwarded, forward_ref, free }
//     object_info(heap, object_id) -> Result<Stage1XrtZgcObjectInfo, ...>
//     object_bytes(heap, object_id) -> Result<integer, Stage1XrtError>
//     is_allocated(heap, id) / is_live(heap, id) / is_forwarded(heap, id) /
//     is_free(heap, id) -> boolean
//       // is_live = resident object (not free, not a forwarding stub);
//       // unreachable objects remain resident until the cycle sweeps them.
//     resolve(heap, object_id) -> Result<integer, Stage1XrtError>
//       // follows forwarding chains to the current live id; errors for
//       // out-of-range or free slots (forwarding stubs are freed by finish_cycle)
//     get_byte / set_byte / get_word / set_word (kind- and bounds-checked)
//     peek_ref(heap, id, index) -> Result<integer, ...>   // no barrier
//     load_ref(mutable heap, id, index) -> Result<integer, ...>
//     set_ref(mutable heap, id, index, ref) -> Result<unit, ...>
//       // load_ref runs the load barrier and heals the field slot;
//       // set_ref runs the store barrier (forwarding resolution, marking,
//       // remembered-set update for old->young edges) and colors the ref.
//
//   Roots (colored reference slots):
//     root_add(mutable heap, object_id) -> Result<integer, Stage1XrtError>
//                                             // adds good-colored root, marks
//                                             // target if a cycle is active
//     root_add_ref(mutable heap, ref) -> Result<unit, Stage1XrtError>
//                                             // low-level: validates structure
//                                             // but does not mark or heal
//     root_load(mutable heap, index) -> Result<integer, Stage1XrtError>
//                                             // load barrier on root slot
//     root_store(mutable heap, index, ref) -> Result<unit, Stage1XrtError>
//                                             // store barrier on root slot
//     root_at(heap, index) -> Option<integer> // raw colored ref, no barrier
//     root_count(heap) -> integer
//     root_pop(mutable heap) -> Option<integer>
//     root_remove_at(mutable heap, index) -> Result<integer, ...>
//     root_remove(mutable heap, object_id) -> boolean  // last matching raw id
//     root_contains(heap, object_id) -> boolean
//     root_clear(mutable heap)
//
//   Regions, remembered set, phase observers:
//     record Stage1XrtZgcRegion { id, kind, capacity, used, live_bytes,
//       state, generation, cursor }
//     record Stage1XrtZgcRemembered { owner, field }
//     region_count(heap) -> integer
//     region_info(heap, region_id) -> Result<Stage1XrtZgcRegion, ...>
//     remembered_count(heap) -> integer
//     remembered_at(heap, index) -> Option<Stage1XrtZgcRemembered>
//     is_remembered(heap, owner, field) -> boolean
//     phase(heap) -> integer
//     good_color(heap) -> integer             // current good color
//     pending_mark(heap) -> integer           // mark worklist length
//     remap_done(heap) -> boolean
//     last_cycle(heap) -> Stage1XrtZgcCycleStats
//
//   Step-wise cycle API (all return Result<..., Stage1XrtError>):
//     start_mark(mutable heap, minor = false) -> Result<integer, ...>
//       // pause mark start: resets cycle state, flips/selects mark color,
//       // scans roots (+ remembered old->young refs for minor), seeds worklist
//     mark_step(mutable heap, max_objects = 1) -> Result<integer, ...>
//       // concurrent mark: pop and scan up to max_objects worklist entries
//     end_mark(mutable heap) -> Result<integer, ...>
//       // pause mark end: drains worklist, recomputes region live bytes
//     select_relocation_set(mutable heap) -> Result<integer, ...>
//       // deterministic relocation-set selection, returns region count
//     start_relocate(mutable heap) -> Result<integer, ...>
//       // pause relocate start (auto-selects if MARKED); heals roots to
//       // remapped; returns number of root slots updated
//     relocate_step(mutable heap, max_objects = 1) -> Result<integer, ...>
//       // concurrent relocate: evacuates marked objects in relocation-set
//       // regions and promotes aging young survivors; installs forwarding;
//       // transitions to PHASE_REMAPPING when all evacuation is complete
//     remap_step(mutable heap, max_refs = 1) -> Result<integer, ...>
//       // concurrent remap: heals roots then live object ref fields to
//       // remapped color and follows forwarding
//     finish_cycle(mutable heap) -> Result<Stage1XrtZgcCycleStats, ...>
//       // requires completed remap; sweeps dead objects, frees forwarding
//       // stubs and evacuated/empty regions, ages survivors, prunes the
//       // remembered set, flips the mark color, returns cycle statistics
//     collect(mutable heap) / collect_major(mutable heap)
//       -> Result<Stage1XrtZgcCycleStats, Stage1XrtError>  // full major cycle
//     collect_minor(mutable heap)
//       -> Result<Stage1XrtZgcCycleStats, Stage1XrtError>  // full minor cycle
//
//   Statistics and verification:
//     record Stage1XrtZgcCycleStats { minor, mark_color, pauses, marked_objects,
//       marked_bytes, relocation_set_regions, relocated_objects,
//       relocated_bytes, promoted_objects, promoted_bytes, remapped_refs,
//       barrier_fast, barrier_slow, freed_regions, swept_objects,
//       swept_bytes, live_objects, live_bytes, remembered_entries, cycles,
//       minor_cycles, major_cycles }
//     record Stage1XrtZgcStats { phase, allocations, collections,
//       minor_collections, major_collections, live_objects, forwarded_stubs,
//       free_slots, slots, live_bytes, marked_live_bytes, capacity_bytes,
//       regions, free_regions, active_regions, relocation_set_regions,
//       evacuated_regions, young_regions, old_regions, peak_live_objects,
//       peak_live_bytes, relocated_objects_total, relocated_bytes_total,
//       promoted_objects_total, promoted_bytes_total, remapped_refs_total,
//       barrier_fast_total, barrier_slow_total, freed_regions_total,
//       swept_objects_total, swept_bytes_total, remembered_entries,
//       cycle_mark_color, next_mark_color, cycle_serial, mark_pending,
//       remap_complete }
//     stats(heap) -> Stage1XrtZgcStats
//     verify(heap) -> Result<unit, Stage1XrtError>
//
// ZGC concepts modeled:
//   - Colored pointers: remapped, marked0, marked1, finalizable bit.  The
//     "good" color is remapped while idle / relocating / remapping and the
//     cycle mark color (alternating marked0/marked1) during marking and
//     relocation-set selection.  Null is all-zero (remapped, good).
//   - Region-based heap: small/medium shared regions and dedicated large
//     regions, region metadata (id, kind, capacity, used, live_bytes, state,
//     generation, allocation cursor), bump allocation with free-region reuse.
//     Dead objects are not compacted within a region; they leave holes and
//     the region is later selected for evacuation based on fragmentation.
//   - Load barrier: fast path checks the reference color is good (and during
//     relocation that the target is not forwarded / in a relocation-set or
//     evacuated region).  Slow path:
//       * marking: mark target if unmarked (push worklist) and heal slot;
//       * after mark end: rescue late references via transitive marking and
//         heal the slot to the mark color;
//       * relocating: follow forwarding, evacuate an unmoved target in a
//         relocation-set region, rescue dead targets transitively, heal slot
//         to remapped;
//       * remapping: follow forwarding, rescue late references (without
//         aging them this cycle), heal slot to remapped;
//       * idle: heal stale color to remapped.
//     `load_ref` and `root_load` heal their slots in place; `peek_ref` and
//     `root_at` observe raw stored refs.
//   - Store barrier: resolves forwarding, marks stored targets during an
//     active cycle (a deliberate strengthening over real ZGC, which relies on
//     load barriers at the source), colors the reference with the current
//     good color, and maintains the generational remembered set.
//   - Phases: pause mark start (root scan), concurrent mark (worklist),
//     pause mark end, relocation-set selection, pause relocate start (root
//     healing), concurrent relocate (evacuate + forwarding), remap scan,
//     sweep/free regions, mark-color flip.  Pauses are simulated counters
//     (three per cycle); no real stop-the-world or threads exist.
//   - Relocation set rule (deterministic, region id order): an ACTIVE region
//     of the collected generation(s) with used > 0 is selected when it has no
//     live bytes (pure garbage -> immediately EVACUATED) or when
//     `(cursor - live_bytes) * 100 >= capacity * relocation_garbage_percent`
//     (waste = dead bytes + holes left by previous sweeps/moves as a fraction
//     of region capacity).  Regions below the threshold are not evacuated;
//     their dead objects are swept in place, leaving holes.
//   - Forwarding: evacuation copies the object to a new object-table slot in
//     an ACTIVE destination region of the same size class and sets the old
//     slot to `forwarded` with `forward_ref` (remapped color) to the copy.
//     Object ids are never reused; old slots become free after the cycle.
//     Load barriers and `remap_step` follow forwarding and rewrite refs.
//   - Generational extension (JEP 439 inspired): objects are born young
//     (unless explicitly allocated old) in young regions; `collect_minor`
//     marks young objects from roots plus remembered old->young fields, does
//     not trace or touch old objects, relocates selected young regions, and
//     evacuates young survivors whose age reaches `promotion_age` into old
//     regions even if their region was not selected.  Surviving young objects
//     that stay in place are aged at finish_cycle; objects born during the
//     active cycle are not aged by that cycle.  `collect_major` collects both
//     generations.  Old objects are never moved by a minor cycle.
//   - Remembered set: `set_ref` records exact (owner, field) pairs whenever a
//     live OLD object stores a reference to a YOUNG object, removes the entry
//     when overwritten with null/old, adds entries when a young object with
//     young fields is promoted to old, follows relocated old owners, and
//     prunes stale entries at finish_cycle.  `verify` checks structural
//     consistency and, in IDLE, exact completeness of old->young entries.
//
// Honest simplifications and limits:
//   - Simulation only; wired into the pure-X runtime assembly (Round 3), not to the compiler/runtime.  There are no real
//     threads, safepoints, barriers in generated code, or concurrent
//     mutators.  "Concurrency" is interleaving explicit step calls and
//     barrier calls between them.
//   - No virtual-memory multi-mapping, load-barrier instruction tricks,
//     colored-pointer hardware, NUMA awareness, huge/large-page OS support,
//     or actual ZGC page layout.  Colors live in low integer tag bits; real
//     ZGC uses high address bits.
//   - Modeled bytes are accounting units, not real memory; object payloads
//     are X lists.  Object sizes are capped at MAX_OBJECT_BYTES (1 MiB of
//     payload units) and region count is capped by config.max_regions; OOM
//     returns a typed error (failed allocation leaves the heap unchanged, but
//     an OOM during relocation can leave a cycle partially relocated and
//     still verifiable in RELOCATING phase).
//   - The store barrier marks stored targets transitively after mark end and
//     rescues references stored during remapping (deferring their aging);
//     real ZGC relies on load barriers and has no such rescue path.  A store
//     or load referencing a dead unforwarded object in an EVACUATED region is
//     rejected with an error rather than resurrected.
//   - Finalizable bit is only stored/remapped/preserved on references; there
//     is no finalizer queue or finalization processing.
//   - Remembered set is a precise per-field list, not a card table; lookups
//     are linear.  Generational colors share the single mark color; there is
//     no separate young/old color bit or store-buffer/CardTable structure.
//   - Forwarding chains are followed up to 16 links (normally length 1);
//     object-table slots are monotonic and never reused, so a dangling
//     reference is detectable.  `verify` is O(objects + refs + remembered^2)
//     and intended for tests/debugging, not the allocation fast path.
//   - Single-threaded and not alias-safe: record fields are public for
//     inspection, but callers must mutate the heap only through this API.
//     Direct field mutation can break invariants and is detected by `verify`.

module stage1_xrt_zgc

import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_ZGC_NULL_REF = 0
constant STAGE1_XRT_ZGC_COLOR_REMAPPED = 0
constant STAGE1_XRT_ZGC_COLOR_MARKED0 = 1
constant STAGE1_XRT_ZGC_COLOR_MARKED1 = 2
constant STAGE1_XRT_ZGC_COLOR_BAD = 3
constant STAGE1_XRT_ZGC_COLOR_MASK = 3
constant STAGE1_XRT_ZGC_FINALIZABLE_BIT = 4
constant STAGE1_XRT_ZGC_REF_TAG_BITS = 3
// (id + 1) << 3 | 7 must fit in a signed 64-bit integer.
constant STAGE1_XRT_ZGC_MAX_OBJECT_ID = 1152921504606846974

constant STAGE1_XRT_ZGC_KIND_BYTES = 1
constant STAGE1_XRT_ZGC_KIND_WORDS = 2
constant STAGE1_XRT_ZGC_KIND_REFS = 3
constant STAGE1_XRT_ZGC_HEADER_BYTES = 16
constant STAGE1_XRT_ZGC_WORD_BYTES = 8
constant STAGE1_XRT_ZGC_MAX_OBJECT_BYTES = 1048576

constant STAGE1_XRT_ZGC_GEN_YOUNG = 1
constant STAGE1_XRT_ZGC_GEN_OLD = 2

constant STAGE1_XRT_ZGC_REGION_FREE = 0
constant STAGE1_XRT_ZGC_REGION_ACTIVE = 1
constant STAGE1_XRT_ZGC_REGION_RELOCATION_SET = 2
constant STAGE1_XRT_ZGC_REGION_EVACUATED = 3

constant STAGE1_XRT_ZGC_REGION_SMALL = 1
constant STAGE1_XRT_ZGC_REGION_MEDIUM = 2
constant STAGE1_XRT_ZGC_REGION_LARGE = 3

constant STAGE1_XRT_ZGC_PHASE_IDLE = 0
constant STAGE1_XRT_ZGC_PHASE_MARKING = 1
constant STAGE1_XRT_ZGC_PHASE_MARKED = 2
constant STAGE1_XRT_ZGC_PHASE_RELOCATION_SET = 3
constant STAGE1_XRT_ZGC_PHASE_RELOCATING = 4
constant STAGE1_XRT_ZGC_PHASE_REMAPPING = 5

constant STAGE1_XRT_ZGC_DEFAULT_SMALL_REGION_BYTES = 262144
constant STAGE1_XRT_ZGC_DEFAULT_MEDIUM_REGION_BYTES = 2097152
constant STAGE1_XRT_ZGC_DEFAULT_LARGE_ALIGNMENT_BYTES = 2097152
constant STAGE1_XRT_ZGC_DEFAULT_MAX_REGIONS = 1024
constant STAGE1_XRT_ZGC_DEFAULT_PROMOTION_AGE = 2
constant STAGE1_XRT_ZGC_DEFAULT_RELOCATION_GARBAGE_PERCENT = 50

constant STAGE1_XRT_ZGC_MAX_REGION_BYTES = 1099511627776
constant STAGE1_XRT_ZGC_MAX_REGION_LIMIT = 1048576

// ---------------------------------------------------------------- types

record Stage1XrtZgcConfig {
    small_region_bytes: integer,
    medium_region_bytes: integer,
    large_alignment_bytes: integer,
    max_regions: integer,
    promotion_age: integer,
    relocation_garbage_percent: integer,
}

record Stage1XrtZgcObject {
    kind: integer,
    size: integer,
    region: integer,
    generation: integer,
    age: integer,
    birth_cycle: integer,
    payload: [integer],
    mark: boolean,
    forwarded: boolean,
    forward_ref: integer,
    free: boolean,
}

record Stage1XrtZgcRegion {
    id: integer,
    kind: integer,
    capacity: integer,
    used: integer,
    live_bytes: integer,
    state: integer,
    generation: integer,
    cursor: integer,
}

record Stage1XrtZgcRemembered {
    owner: integer,
    field: integer,
}

record Stage1XrtZgcObjectInfo {
    id: integer,
    kind: integer,
    size: integer,
    region: integer,
    generation: integer,
    age: integer,
    birth_cycle: integer,
    mark: boolean,
    forwarded: boolean,
    forward_ref: integer,
    free: boolean,
}

record Stage1XrtZgcCycleStats {
    minor: boolean,
    mark_color: integer,
    pauses: integer,
    marked_objects: integer,
    marked_bytes: integer,
    relocation_set_regions: integer,
    relocated_objects: integer,
    relocated_bytes: integer,
    promoted_objects: integer,
    promoted_bytes: integer,
    remapped_refs: integer,
    barrier_fast: integer,
    barrier_slow: integer,
    freed_regions: integer,
    swept_objects: integer,
    swept_bytes: integer,
    live_objects: integer,
    live_bytes: integer,
    remembered_entries: integer,
    cycles: integer,
    minor_cycles: integer,
    major_cycles: integer,
}

record Stage1XrtZgcStats {
    phase: integer,
    allocations: integer,
    collections: integer,
    minor_collections: integer,
    major_collections: integer,
    live_objects: integer,
    forwarded_stubs: integer,
    free_slots: integer,
    slots: integer,
    live_bytes: integer,
    marked_live_bytes: integer,
    capacity_bytes: integer,
    regions: integer,
    free_regions: integer,
    active_regions: integer,
    relocation_set_regions: integer,
    evacuated_regions: integer,
    young_regions: integer,
    old_regions: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    relocated_objects_total: integer,
    relocated_bytes_total: integer,
    promoted_objects_total: integer,
    promoted_bytes_total: integer,
    remapped_refs_total: integer,
    barrier_fast_total: integer,
    barrier_slow_total: integer,
    freed_regions_total: integer,
    swept_objects_total: integer,
    swept_bytes_total: integer,
    remembered_entries: integer,
    cycle_mark_color: integer,
    next_mark_color: integer,
    cycle_serial: integer,
    mark_pending: integer,
    remap_complete: boolean,
}

record Stage1XrtZgcHeap {
    config: Stage1XrtZgcConfig,
    objects: [Stage1XrtZgcObject],
    regions: [Stage1XrtZgcRegion],
    roots: [integer],
    remembered: [Stage1XrtZgcRemembered],
    phase: integer,
    cycle_minor: boolean,
    cycle_serial: integer,
    cycle_mark_color: integer,
    next_mark_color: integer,
    mark_worklist: [integer],
    relocate_cursor: integer,
    remap_root_cursor: integer,
    remap_object_cursor: integer,
    remap_field_cursor: integer,
    remap_complete: boolean,
    last_cycle: Stage1XrtZgcCycleStats,
    allocations: integer,
    collections: integer,
    minor_collections: integer,
    major_collections: integer,
    live_objects: integer,
    live_bytes: integer,
    forwarded_objects: integer,
    free_slots: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    relocated_objects_total: integer,
    relocated_bytes_total: integer,
    promoted_objects_total: integer,
    promoted_bytes_total: integer,
    remapped_refs_total: integer,
    barrier_fast_total: integer,
    barrier_slow_total: integer,
    freed_regions_total: integer,
    swept_objects_total: integer,
    swept_bytes_total: integer,
    forwarded_freed_total: integer,
    cycle_marked_objects: integer,
    cycle_marked_bytes: integer,
    cycle_relocation_set_regions: integer,
    cycle_relocated_objects: integer,
    cycle_relocated_bytes: integer,
    cycle_promoted_objects: integer,
    cycle_promoted_bytes: integer,
    cycle_remapped_refs: integer,
    cycle_barrier_fast: integer,
    cycle_barrier_slow: integer,
    cycle_freed_regions: integer,
    cycle_swept_objects: integer,
    cycle_swept_bytes: integer,
    cycle_pauses: integer,
}

// ---------------------------------------------------------------- error / name helpers

function stage1_xrt_zgc_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_zgc: " + message)
}

function stage1_xrt_zgc_internal_kind_name(kind: integer) -> string {
    if kind == STAGE1_XRT_ZGC_KIND_BYTES then {
        return "bytes"
    }
    if kind == STAGE1_XRT_ZGC_KIND_WORDS then {
        return "words"
    }
    if kind == STAGE1_XRT_ZGC_KIND_REFS then {
        return "refs"
    }
    return "unknown"
}

function stage1_xrt_zgc_internal_region_state_name(state: integer) -> string {
    if state == STAGE1_XRT_ZGC_REGION_FREE then {
        return "free"
    }
    if state == STAGE1_XRT_ZGC_REGION_ACTIVE then {
        return "active"
    }
    if state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
        return "relocation_set"
    }
    if state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
        return "evacuated"
    }
    return "unknown"
}

function stage1_xrt_zgc_color_name(color: integer) -> string {
    if color == STAGE1_XRT_ZGC_COLOR_REMAPPED then {
        return "remapped"
    }
    if color == STAGE1_XRT_ZGC_COLOR_MARKED0 then {
        return "marked0"
    }
    if color == STAGE1_XRT_ZGC_COLOR_MARKED1 then {
        return "marked1"
    }
    if color == STAGE1_XRT_ZGC_COLOR_BAD then {
        return "bad"
    }
    return "unknown"
}

function stage1_xrt_zgc_phase_name(phase_value: integer) -> string {
    if phase_value == STAGE1_XRT_ZGC_PHASE_IDLE then {
        return "idle"
    }
    if phase_value == STAGE1_XRT_ZGC_PHASE_MARKING then {
        return "marking"
    }
    if phase_value == STAGE1_XRT_ZGC_PHASE_MARKED then {
        return "marked"
    }
    if phase_value == STAGE1_XRT_ZGC_PHASE_RELOCATION_SET then {
        return "relocation_set"
    }
    if phase_value == STAGE1_XRT_ZGC_PHASE_RELOCATING then {
        return "relocating"
    }
    if phase_value == STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        return "remapping"
    }
    return "unknown"
}

// ---------------------------------------------------------------- colored references

function stage1_xrt_zgc_internal_valid_color(color_value: integer) -> boolean {
    return color_value >= STAGE1_XRT_ZGC_COLOR_REMAPPED and color_value <= STAGE1_XRT_ZGC_COLOR_MARKED1
}

function stage1_xrt_zgc_encode(object_id: integer, color_value: integer = STAGE1_XRT_ZGC_COLOR_REMAPPED, finalizable: boolean = false) -> Result<integer, Stage1XrtError> {
    if object_id < 0 or object_id > STAGE1_XRT_ZGC_MAX_OBJECT_ID then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "encode: object id " + string(object_id) + " is out of range 0.." + string(STAGE1_XRT_ZGC_MAX_OBJECT_ID)))
    }
    if not stage1_xrt_zgc_internal_valid_color(color_value) then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "encode: color " + string(color_value) + " must be 0..2"))
    }
    let mutable bits = ((object_id + 1) << STAGE1_XRT_ZGC_REF_TAG_BITS) | color_value
    if finalizable then {
        bits = bits | STAGE1_XRT_ZGC_FINALIZABLE_BIT
    }
    return Result.ok(value: bits)
}

function stage1_xrt_zgc_decode(ref: integer) -> integer {
    if ref <= 0 then {
        return -1
    }
    if (ref & STAGE1_XRT_ZGC_COLOR_MASK) == STAGE1_XRT_ZGC_COLOR_BAD then {
        return -1
    }
    return (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
}

function stage1_xrt_zgc_color(ref: integer) -> integer {
    if ref == STAGE1_XRT_ZGC_NULL_REF then {
        return STAGE1_XRT_ZGC_COLOR_REMAPPED
    }
    if ref < 0 then {
        return STAGE1_XRT_ZGC_COLOR_BAD
    }
    return ref & STAGE1_XRT_ZGC_COLOR_MASK
}

function stage1_xrt_zgc_good(ref: integer, good_color: integer) -> boolean {
    if ref == STAGE1_XRT_ZGC_NULL_REF then {
        return true
    }
    if ref < 0 then {
        return false
    }
    let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
    if color_value == STAGE1_XRT_ZGC_COLOR_BAD then {
        return false
    }
    return color_value == good_color
}

function stage1_xrt_zgc_bad(ref: integer, good_color: integer) -> boolean {
    return not stage1_xrt_zgc_good(ref, good_color)
}

// Replaces the low color bits while preserving the object id and finalizable
// bit.  Null, negative, reserved-color, or invalid target-color inputs are
// returned unchanged.
function stage1_xrt_zgc_remap(ref: integer, good_color: integer = STAGE1_XRT_ZGC_COLOR_REMAPPED) -> integer {
    if ref <= 0 then {
        return ref
    }
    if (ref & STAGE1_XRT_ZGC_COLOR_MASK) == STAGE1_XRT_ZGC_COLOR_BAD then {
        return ref
    }
    if not stage1_xrt_zgc_internal_valid_color(good_color) then {
        return ref
    }
    return (ref - (ref & STAGE1_XRT_ZGC_COLOR_MASK)) + good_color
}

function stage1_xrt_zgc_is_finalizable(ref: integer) -> boolean {
    if ref <= 0 then {
        return false
    }
    return (ref & STAGE1_XRT_ZGC_FINALIZABLE_BIT) != 0
}

function stage1_xrt_zgc_set_finalizable(ref: integer, finalizable: boolean) -> integer {
    if ref <= 0 then {
        return ref
    }
    if finalizable then {
        return ref | STAGE1_XRT_ZGC_FINALIZABLE_BIT
    }
    return ref - (ref & STAGE1_XRT_ZGC_FINALIZABLE_BIT)
}

function stage1_xrt_zgc_is_null(ref: integer) -> boolean {
    return ref == STAGE1_XRT_ZGC_NULL_REF
}

function stage1_xrt_zgc_same_object(a: integer, b: integer) -> boolean {
    if a == 0 and b == 0 then {
        return true
    }
    if a <= 0 or b <= 0 then {
        return false
    }
    let da = stage1_xrt_zgc_decode(a)
    let db = stage1_xrt_zgc_decode(b)
    if da < 0 or db < 0 then {
        return false
    }
    return da == db
}

// ---------------------------------------------------------------- config / heap construction

function stage1_xrt_zgc_config_default() -> Stage1XrtZgcConfig {
    return Stage1XrtZgcConfig(
        small_region_bytes: STAGE1_XRT_ZGC_DEFAULT_SMALL_REGION_BYTES,
        medium_region_bytes: STAGE1_XRT_ZGC_DEFAULT_MEDIUM_REGION_BYTES,
        large_alignment_bytes: STAGE1_XRT_ZGC_DEFAULT_LARGE_ALIGNMENT_BYTES,
        max_regions: STAGE1_XRT_ZGC_DEFAULT_MAX_REGIONS,
        promotion_age: STAGE1_XRT_ZGC_DEFAULT_PROMOTION_AGE,
        relocation_garbage_percent: STAGE1_XRT_ZGC_DEFAULT_RELOCATION_GARBAGE_PERCENT)
}

function stage1_xrt_zgc_internal_validate_config(config: Stage1XrtZgcConfig) -> Option<Stage1XrtError> {
    if config.small_region_bytes < 1 or config.small_region_bytes > STAGE1_XRT_ZGC_MAX_REGION_BYTES then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: small_region_bytes " + string(config.small_region_bytes) + " is out of range"))
    }
    if config.medium_region_bytes < config.small_region_bytes or config.medium_region_bytes > STAGE1_XRT_ZGC_MAX_REGION_BYTES then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: medium_region_bytes " + string(config.medium_region_bytes)
                + " must be >= small_region_bytes and within range"))
    }
    if config.large_alignment_bytes < 1 or config.large_alignment_bytes > STAGE1_XRT_ZGC_MAX_REGION_BYTES then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: large_alignment_bytes " + string(config.large_alignment_bytes) + " is out of range"))
    }
    if config.max_regions < 1 or config.max_regions > STAGE1_XRT_ZGC_MAX_REGION_LIMIT then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: max_regions " + string(config.max_regions) + " is out of range 1.." + string(STAGE1_XRT_ZGC_MAX_REGION_LIMIT)))
    }
    if config.promotion_age < 1 then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: promotion_age " + string(config.promotion_age) + " must be at least 1"))
    }
    if config.relocation_garbage_percent < 1 or config.relocation_garbage_percent > 100 then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "config: relocation_garbage_percent " + string(config.relocation_garbage_percent) + " must be 1..100"))
    }
    return Option.none
}

function stage1_xrt_zgc_config_new(small_region_bytes: integer, medium_region_bytes: integer, large_alignment_bytes: integer, max_regions: integer, promotion_age: integer, relocation_garbage_percent: integer) -> Result<Stage1XrtZgcConfig, Stage1XrtError> {
    let config = Stage1XrtZgcConfig(
        small_region_bytes: small_region_bytes,
        medium_region_bytes: medium_region_bytes,
        large_alignment_bytes: large_alignment_bytes,
        max_regions: max_regions,
        promotion_age: promotion_age,
        relocation_garbage_percent: relocation_garbage_percent)
    when stage1_xrt_zgc_internal_validate_config(config) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: config)
}

function stage1_xrt_zgc_internal_empty_cycle() -> Stage1XrtZgcCycleStats {
    return Stage1XrtZgcCycleStats(
        minor: false,
        mark_color: STAGE1_XRT_ZGC_COLOR_MARKED1,
        pauses: 0,
        marked_objects: 0,
        marked_bytes: 0,
        relocation_set_regions: 0,
        relocated_objects: 0,
        relocated_bytes: 0,
        promoted_objects: 0,
        promoted_bytes: 0,
        remapped_refs: 0,
        barrier_fast: 0,
        barrier_slow: 0,
        freed_regions: 0,
        swept_objects: 0,
        swept_bytes: 0,
        live_objects: 0,
        live_bytes: 0,
        remembered_entries: 0,
        cycles: 0,
        minor_cycles: 0,
        major_cycles: 0)
}

function stage1_xrt_zgc_internal_heap_with_config(config: Stage1XrtZgcConfig) -> Stage1XrtZgcHeap {
    return Stage1XrtZgcHeap(
        config: config,
        objects: [],
        regions: [],
        roots: [],
        remembered: [],
        phase: STAGE1_XRT_ZGC_PHASE_IDLE,
        cycle_minor: false,
        cycle_serial: 0,
        cycle_mark_color: STAGE1_XRT_ZGC_COLOR_MARKED1,
        next_mark_color: STAGE1_XRT_ZGC_COLOR_MARKED0,
        mark_worklist: [],
        relocate_cursor: 0,
        remap_root_cursor: 0,
        remap_object_cursor: 0,
        remap_field_cursor: 0,
        remap_complete: false,
        last_cycle: stage1_xrt_zgc_internal_empty_cycle(),
        allocations: 0,
        collections: 0,
        minor_collections: 0,
        major_collections: 0,
        live_objects: 0,
        live_bytes: 0,
        forwarded_objects: 0,
        free_slots: 0,
        peak_live_objects: 0,
        peak_live_bytes: 0,
        relocated_objects_total: 0,
        relocated_bytes_total: 0,
        promoted_objects_total: 0,
        promoted_bytes_total: 0,
        remapped_refs_total: 0,
        barrier_fast_total: 0,
        barrier_slow_total: 0,
        freed_regions_total: 0,
        swept_objects_total: 0,
        swept_bytes_total: 0,
        forwarded_freed_total: 0,
        cycle_marked_objects: 0,
        cycle_marked_bytes: 0,
        cycle_relocation_set_regions: 0,
        cycle_relocated_objects: 0,
        cycle_relocated_bytes: 0,
        cycle_promoted_objects: 0,
        cycle_promoted_bytes: 0,
        cycle_remapped_refs: 0,
        cycle_barrier_fast: 0,
        cycle_barrier_slow: 0,
        cycle_freed_regions: 0,
        cycle_swept_objects: 0,
        cycle_swept_bytes: 0,
        cycle_pauses: 0)
}

function stage1_xrt_zgc_heap_new() -> Stage1XrtZgcHeap {
    return stage1_xrt_zgc_internal_heap_with_config(stage1_xrt_zgc_config_default())
}

function stage1_xrt_zgc_heap_new_with_config(config: Stage1XrtZgcConfig) -> Result<Stage1XrtZgcHeap, Stage1XrtError> {
    when stage1_xrt_zgc_internal_validate_config(config) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_zgc_internal_heap_with_config(config))
}

// ---------------------------------------------------------------- footprint / size classes

function stage1_xrt_zgc_internal_size_error(size: integer) -> Option<Stage1XrtError> {
    if size < 0 or size > STAGE1_XRT_ZGC_MAX_OBJECT_BYTES then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object size " + string(size) + " must be between 0 and " + string(STAGE1_XRT_ZGC_MAX_OBJECT_BYTES)))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_kind_error(kind: integer) -> Option<Stage1XrtError> {
    if kind < STAGE1_XRT_ZGC_KIND_BYTES or kind > STAGE1_XRT_ZGC_KIND_REFS then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object kind " + string(kind) + " must be 1..3"))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_footprint(kind: integer, size: integer) -> integer {
    if kind == STAGE1_XRT_ZGC_KIND_BYTES then {
        return STAGE1_XRT_ZGC_HEADER_BYTES + size
    }
    return STAGE1_XRT_ZGC_HEADER_BYTES + size * STAGE1_XRT_ZGC_WORD_BYTES
}

function stage1_xrt_zgc_footprint_bytes(kind: integer, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_kind_error(kind) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_zgc_internal_footprint(kind, size))
}

function stage1_xrt_zgc_internal_class_for_footprint(heap: Stage1XrtZgcHeap, footprint: integer) -> integer {
    if footprint <= heap.config.small_region_bytes then {
        return STAGE1_XRT_ZGC_REGION_SMALL
    }
    if footprint <= heap.config.medium_region_bytes then {
        return STAGE1_XRT_ZGC_REGION_MEDIUM
    }
    return STAGE1_XRT_ZGC_REGION_LARGE
}

function stage1_xrt_zgc_internal_round_up(value: integer, alignment: integer) -> integer {
    if value <= alignment then {
        return alignment
    }
    return ((value + alignment - 1) / alignment) * alignment
}

function stage1_xrt_zgc_internal_capacity_for_footprint(heap: Stage1XrtZgcHeap, footprint: integer) -> integer {
    let cls = stage1_xrt_zgc_internal_class_for_footprint(heap, footprint)
    if cls == STAGE1_XRT_ZGC_REGION_SMALL then {
        return heap.config.small_region_bytes
    }
    if cls == STAGE1_XRT_ZGC_REGION_MEDIUM then {
        return heap.config.medium_region_bytes
    }
    return stage1_xrt_zgc_internal_round_up(footprint, heap.config.large_alignment_bytes)
}

function stage1_xrt_zgc_size_class(heap: Stage1XrtZgcHeap, kind: integer, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_kind_error(kind) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let footprint = stage1_xrt_zgc_internal_footprint(kind, size)
    return Result.ok(value: stage1_xrt_zgc_internal_class_for_footprint(heap, footprint))
}

function stage1_xrt_zgc_region_capacity_for(heap: Stage1XrtZgcHeap, kind: integer, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_kind_error(kind) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let footprint = stage1_xrt_zgc_internal_footprint(kind, size)
    return Result.ok(value: stage1_xrt_zgc_internal_capacity_for_footprint(heap, footprint))
}

// ---------------------------------------------------------------- object-table helpers

function stage1_xrt_zgc_internal_object_id_error(heap: Stage1XrtZgcHeap, id: integer) -> Option<Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_resident_error(heap: Stage1XrtZgcHeap, id: integer) -> Option<Stage1XrtError> {
    when stage1_xrt_zgc_internal_object_id_error(heap, id) is {
        Option.some(value: e) => { return Option.some(value: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.free then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " is free"))
    }
    if obj.forwarded then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " is forwarded"))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_live_for_cycle(heap: Stage1XrtZgcHeap, obj: Stage1XrtZgcObject) -> boolean {
    if obj.free or obj.forwarded then {
        return false
    }
    if heap.phase == STAGE1_XRT_ZGC_PHASE_IDLE then {
        return true
    }
    if heap.cycle_minor and obj.generation == STAGE1_XRT_ZGC_GEN_OLD then {
        return true
    }
    return obj.mark
}

function stage1_xrt_zgc_internal_good_color(heap: Stage1XrtZgcHeap) -> integer {
    if heap.phase == STAGE1_XRT_ZGC_PHASE_IDLE then {
        return STAGE1_XRT_ZGC_COLOR_REMAPPED
    }
    if heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING or heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        return STAGE1_XRT_ZGC_COLOR_REMAPPED
    }
    return heap.cycle_mark_color
}

function stage1_xrt_zgc_good_color(heap: Stage1XrtZgcHeap) -> integer {
    return stage1_xrt_zgc_internal_good_color(heap)
}

function stage1_xrt_zgc_internal_other_mark_color(color_value: integer) -> integer {
    if color_value == STAGE1_XRT_ZGC_COLOR_MARKED0 then {
        return STAGE1_XRT_ZGC_COLOR_MARKED1
    }
    return STAGE1_XRT_ZGC_COLOR_MARKED0
}

function stage1_xrt_zgc_internal_collected_generation(heap: Stage1XrtZgcHeap, obj: Stage1XrtZgcObject) -> boolean {
    if heap.cycle_minor and obj.generation == STAGE1_XRT_ZGC_GEN_OLD then {
        return false
    }
    return true
}

// ---------------------------------------------------------------- region management

function stage1_xrt_zgc_internal_free_region_record(id: integer) -> Stage1XrtZgcRegion {
    return Stage1XrtZgcRegion(
        id: id,
        kind: 0,
        capacity: 0,
        used: 0,
        live_bytes: 0,
        state: STAGE1_XRT_ZGC_REGION_FREE,
        generation: 0,
        cursor: 0)
}

// Finds an ACTIVE region of the same kind/capacity/generation with room for
// `footprint` (large objects always get a dedicated region), otherwise
// activates the lowest-id FREE region, otherwise appends a new region.
function stage1_xrt_zgc_internal_reserve_region(mutable heap: Stage1XrtZgcHeap, kind: integer, capacity: integer, generation: integer, footprint: integer) -> Result<integer, Stage1XrtError> {
    let region_count = heap.regions.length()
    if kind != STAGE1_XRT_ZGC_REGION_LARGE then {
        let mutable index = 0
        while index < region_count {
            let region = heap.regions[index]
            if region.state == STAGE1_XRT_ZGC_REGION_ACTIVE and region.kind == kind and region.capacity == capacity and region.generation == generation and region.cursor + footprint <= region.capacity then {
                return Result.ok(value: index)
            }
            index += 1
        }
    }
    let mutable free_id = -1
    let mutable free_index = 0
    while free_index < region_count {
        if heap.regions[free_index].state == STAGE1_XRT_ZGC_REGION_FREE then {
            free_id = free_index
            break
        }
        free_index += 1
    }
    if free_id >= 0 then {
        heap.regions[free_id] = Stage1XrtZgcRegion(
            id: free_id,
            kind: kind,
            capacity: capacity,
            used: 0,
            live_bytes: 0,
            state: STAGE1_XRT_ZGC_REGION_ACTIVE,
            generation: generation,
            cursor: 0)
        return Result.ok(value: free_id)
    }
    if region_count >= heap.config.max_regions then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "out of memory: region limit " + string(heap.config.max_regions) + " reached"))
    }
    let new_id = region_count
    heap.regions.push(Stage1XrtZgcRegion(
        id: new_id,
        kind: kind,
        capacity: capacity,
        used: 0,
        live_bytes: 0,
        state: STAGE1_XRT_ZGC_REGION_ACTIVE,
        generation: generation,
        cursor: 0))
    return Result.ok(value: new_id)
}

// ---------------------------------------------------------------- allocation

function stage1_xrt_zgc_internal_generation_error(generation: integer) -> Option<Stage1XrtError> {
    if generation != STAGE1_XRT_ZGC_GEN_YOUNG and generation != STAGE1_XRT_ZGC_GEN_OLD then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "generation " + string(generation) + " must be 1 (young) or 2 (old)"))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_filled(count: integer, value: integer) -> [integer] {
    let mutable payload: [integer] = []
    let mutable index = 0
    while index < count {
        payload.push(value)
        index += 1
    }
    return payload
}

function stage1_xrt_zgc_internal_allocate(mutable heap: Stage1XrtZgcHeap, kind: integer, size: integer, payload: [integer], generation: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_generation_error(generation) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let footprint = stage1_xrt_zgc_internal_footprint(kind, size)
    let capacity = stage1_xrt_zgc_internal_capacity_for_footprint(heap, footprint)
    let cls = stage1_xrt_zgc_internal_class_for_footprint(heap, footprint)
    let mutable region_id = -1
    when stage1_xrt_zgc_internal_reserve_region(heap, cls, capacity, generation, footprint) is {
        Result.ok(value: rid) => { region_id = rid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable age = 0
    if generation == STAGE1_XRT_ZGC_GEN_OLD then {
        age = heap.config.promotion_age
    }
    let mutable marked = false
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        if heap.cycle_minor and generation == STAGE1_XRT_ZGC_GEN_OLD then {
            marked = false
        } else {
            marked = true
        }
    }
    let id = heap.objects.length()
    heap.objects.push(Stage1XrtZgcObject(
        kind: kind,
        size: size,
        region: region_id,
        generation: generation,
        age: age,
        birth_cycle: heap.cycle_serial,
        payload: payload,
        mark: marked,
        forwarded: false,
        forward_ref: 0,
        free: false))
    let mutable region = heap.regions[region_id]
    region.used += footprint
    region.live_bytes += footprint
    region.cursor += footprint
    heap.allocations += 1
    heap.live_objects += 1
    heap.live_bytes += footprint
    if heap.live_objects > heap.peak_live_objects then {
        heap.peak_live_objects = heap.live_objects
    }
    if heap.live_bytes > heap.peak_live_bytes then {
        heap.peak_live_bytes = heap.live_bytes
    }
    return Result.ok(value: id)
}

function stage1_xrt_zgc_alloc_bytes(mutable heap: Stage1XrtZgcHeap, size: integer, fill: integer = 0, generation: integer = STAGE1_XRT_ZGC_GEN_YOUNG) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if fill < 0 or fill > 255 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "byte fill value " + string(fill) + " must be between 0 and 255"))
    }
    when stage1_xrt_zgc_internal_generation_error(generation) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let payload = stage1_xrt_zgc_internal_filled(size, fill)
    return stage1_xrt_zgc_internal_allocate(heap, STAGE1_XRT_ZGC_KIND_BYTES, size, payload, generation)
}

function stage1_xrt_zgc_alloc_words(mutable heap: Stage1XrtZgcHeap, size: integer, fill: integer = 0, generation: integer = STAGE1_XRT_ZGC_GEN_YOUNG) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    when stage1_xrt_zgc_internal_generation_error(generation) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let payload = stage1_xrt_zgc_internal_filled(size, fill)
    return stage1_xrt_zgc_internal_allocate(heap, STAGE1_XRT_ZGC_KIND_WORDS, size, payload, generation)
}

function stage1_xrt_zgc_alloc_refs(mutable heap: Stage1XrtZgcHeap, size: integer, generation: integer = STAGE1_XRT_ZGC_GEN_YOUNG) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    when stage1_xrt_zgc_internal_generation_error(generation) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let payload = stage1_xrt_zgc_internal_filled(size, STAGE1_XRT_ZGC_NULL_REF)
    return stage1_xrt_zgc_internal_allocate(heap, STAGE1_XRT_ZGC_KIND_REFS, size, payload, generation)
}

function stage1_xrt_zgc_ref_of(heap: Stage1XrtZgcHeap, object_id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, object_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return stage1_xrt_zgc_encode(object_id, stage1_xrt_zgc_internal_good_color(heap), false)
}

// ---------------------------------------------------------------- observers / accessors

function stage1_xrt_zgc_object_info(heap: Stage1XrtZgcHeap, object_id: integer) -> Result<Stage1XrtZgcObjectInfo, Stage1XrtError> {
    when stage1_xrt_zgc_internal_object_id_error(heap, object_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[object_id]
    return Result.ok(value: Stage1XrtZgcObjectInfo(
        id: object_id,
        kind: obj.kind,
        size: obj.size,
        region: obj.region,
        generation: obj.generation,
        age: obj.age,
        birth_cycle: obj.birth_cycle,
        mark: obj.mark,
        forwarded: obj.forwarded,
        forward_ref: obj.forward_ref,
        free: obj.free))
}

function stage1_xrt_zgc_object_bytes(heap: Stage1XrtZgcHeap, object_id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_object_id_error(heap, object_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[object_id]
    if obj.free then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(object_id) + " is free"))
    }
    return Result.ok(value: stage1_xrt_zgc_internal_footprint(obj.kind, obj.size))
}

function stage1_xrt_zgc_is_allocated(heap: Stage1XrtZgcHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    return not heap.objects[id].free
}

function stage1_xrt_zgc_is_live(heap: Stage1XrtZgcHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return not obj.free and not obj.forwarded
}

function stage1_xrt_zgc_is_forwarded(heap: Stage1XrtZgcHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return not obj.free and obj.forwarded
}

// Follows forwarding from `object_id` to the current live object id.  Works for
// resident and forwarded slots while the forwarding stub exists (the stub is
// freed by finish_cycle); free/out-of-range slots and malformed chains error.
function stage1_xrt_zgc_resolve(heap: Stage1XrtZgcHeap, object_id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_object_id_error(heap, object_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[object_id]
    if obj.free then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(object_id) + " is free"))
    }
    return stage1_xrt_zgc_internal_follow_forwarding(heap, object_id)
}

function stage1_xrt_zgc_is_free(heap: Stage1XrtZgcHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    return heap.objects[id].free
}

function stage1_xrt_zgc_internal_kind_mismatch(heap: Stage1XrtZgcHeap, id: integer, expected: string) -> Option<Stage1XrtError> {
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_BYTES and obj.kind != STAGE1_XRT_ZGC_KIND_WORDS and obj.kind != STAGE1_XRT_ZGC_KIND_REFS then {
        return Option.some(value: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has invalid kind " + string(obj.kind)))
    }
    return Option.none
}

function stage1_xrt_zgc_internal_index_error(id: integer, unit: string, index: integer, size: integer) -> Stage1XrtError {
    return stage1_xrt_zgc_internal_error(
        unit + " index " + string(index) + " is out of range 0.." + string(size) + " for object " + string(id))
}

function stage1_xrt_zgc_get_byte(heap: Stage1XrtZgcHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_BYTES then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected bytes"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "byte", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

function stage1_xrt_zgc_set_byte(mutable heap: Stage1XrtZgcHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_BYTES then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected bytes"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "byte", index, obj.size))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "byte value " + string(value) + " must be between 0 and 255"))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

function stage1_xrt_zgc_get_word(heap: Stage1XrtZgcHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "word", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

function stage1_xrt_zgc_set_word(mutable heap: Stage1XrtZgcHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "word", index, obj.size))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

// Raw observer of a reference field without running the load barrier.
function stage1_xrt_zgc_peek_ref(heap: Stage1XrtZgcHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_REFS then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "reference", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

// ---------------------------------------------------------------- ref decoding / forwarding

// Decodes a non-null reference and validates that its target slot exists and
// is not free.  Forwarded targets are allowed (callers follow forwarding).
function stage1_xrt_zgc_internal_decode_ref(heap: Stage1XrtZgcHeap, ref: integer) -> Result<integer, Stage1XrtError> {
    if ref == STAGE1_XRT_ZGC_NULL_REF then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "reference is null where an object is required"))
    }
    if ref < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "reference " + string(ref) + " is negative"))
    }
    let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
    if color_value == STAGE1_XRT_ZGC_COLOR_BAD then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "reference " + string(ref) + " has reserved color 3"))
    }
    let id = (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "reference " + string(ref) + " target id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    if obj.free then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "reference " + string(ref) + " points to free object " + string(id)))
    }
    return Result.ok(value: id)
}

function stage1_xrt_zgc_internal_follow_forwarding(heap: Stage1XrtZgcHeap, object_id: integer) -> Result<integer, Stage1XrtError> {
    let mutable current = object_id
    let mutable steps = 0
    while steps < 16 {
        let obj = heap.objects[current]
        if obj.free then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "forwarding chain reached free object " + string(current)))
        }
        if not obj.forwarded then {
            return Result.ok(value: current)
        }
        let forward = obj.forward_ref
        if forward <= 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "forwarded object " + string(current) + " has no forwarding pointer"))
        }
        if (forward & STAGE1_XRT_ZGC_COLOR_MASK) == STAGE1_XRT_ZGC_COLOR_BAD then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "forwarded object " + string(current) + " has a bad forwarding pointer"))
        }
        let next = (forward >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
        if next < 0 or next >= heap.objects.length() then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "forwarded object " + string(current) + " points to out-of-range id " + string(next)))
        }
        if next == current then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "forwarded object " + string(current) + " points to itself"))
        }
        current = next
        steps += 1
    }
    return Result.error(problem: stage1_xrt_zgc_internal_error(
        "forwarding chain from object " + string(object_id) + " is too long"))
}

// ---------------------------------------------------------------- counters helpers

function stage1_xrt_zgc_internal_count_fast(mutable heap: Stage1XrtZgcHeap) {
    heap.barrier_fast_total += 1
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        heap.cycle_barrier_fast += 1
    }
    return
}

function stage1_xrt_zgc_internal_count_slow(mutable heap: Stage1XrtZgcHeap) {
    heap.barrier_slow_total += 1
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        heap.cycle_barrier_slow += 1
    }
    return
}

function stage1_xrt_zgc_internal_count_remapped(mutable heap: Stage1XrtZgcHeap, count: integer) {
    if count <= 0 then {
        return
    }
    heap.remapped_refs_total += count
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        heap.cycle_remapped_refs += count
    }
    return
}

// ---------------------------------------------------------------- remembered set

function stage1_xrt_zgc_remembered_count(heap: Stage1XrtZgcHeap) -> integer {
    return heap.remembered.length()
}

function stage1_xrt_zgc_remembered_at(heap: Stage1XrtZgcHeap, index: integer) -> Option<Stage1XrtZgcRemembered> {
    if index < 0 or index >= heap.remembered.length() then {
        return Option.none
    }
    let entry = heap.remembered[index]
    return Option.some(value: Stage1XrtZgcRemembered(owner: entry.owner, field: entry.field))
}

function stage1_xrt_zgc_is_remembered(heap: Stage1XrtZgcHeap, owner: integer, field: integer) -> boolean {
    let count = heap.remembered.length()
    let mutable index = 0
    while index < count {
        let entry = heap.remembered[index]
        if entry.owner == owner and entry.field == field then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_zgc_internal_remember_add(mutable heap: Stage1XrtZgcHeap, owner: integer, field: integer) {
    if stage1_xrt_zgc_is_remembered(heap, owner, field) then {
        return
    }
    heap.remembered.push(Stage1XrtZgcRemembered(owner: owner, field: field))
    return
}

function stage1_xrt_zgc_internal_remember_remove(mutable heap: Stage1XrtZgcHeap, owner: integer, field: integer) {
    let count = heap.remembered.length()
    let mutable found = -1
    let mutable index = 0
    while index < count {
        let entry = heap.remembered[index]
        if entry.owner == owner and entry.field == field then {
            found = index
            break
        }
        index += 1
    }
    if found < 0 then {
        return
    }
    let mutable write = found
    while write < count - 1 {
        let next = heap.remembered[write + 1]
        heap.remembered[write] = Stage1XrtZgcRemembered(owner: next.owner, field: next.field)
        write += 1
    }
    heap.remembered.pop()
    return
}

// ---------------------------------------------------------------- marking helpers

function stage1_xrt_zgc_internal_mark_once(mutable heap: Stage1XrtZgcHeap, id: integer) -> boolean {
    let mutable obj = heap.objects[id]
    if obj.free or obj.forwarded then {
        return false
    }
    if not stage1_xrt_zgc_internal_collected_generation(heap, obj) then {
        return false
    }
    if obj.mark then {
        return false
    }
    obj.mark = true
    let footprint = stage1_xrt_zgc_internal_footprint(obj.kind, obj.size)
    let mutable region = heap.regions[obj.region]
    region.live_bytes += footprint
    heap.cycle_marked_objects += 1
    heap.cycle_marked_bytes += footprint
    return true
}

// Marks `start_id` and everything transitively reachable through reference
// fields in the collected generation(s).  Used by the store barrier after
// mark end and by load barriers that encounter late references.  When
// `defer_age` is true (REMAPPING), newly marked objects get their
// birth_cycle set to the current cycle serial so finish_cycle does not age or
// promote them during this cycle.  Returns the smallest newly marked id, or
// -1 when nothing new was marked.
function stage1_xrt_zgc_internal_mark_transitive(mutable heap: Stage1XrtZgcHeap, start_id: integer, defer_age: boolean) -> Result<integer, Stage1XrtError> {
    let mutable min_new = -1
    let mutable stack: [integer] = []
    if stage1_xrt_zgc_internal_mark_once(heap, start_id) then {
        min_new = start_id
        if defer_age then {
            let mutable start_obj = heap.objects[start_id]
            start_obj.birth_cycle = heap.cycle_serial
        }
        stack.push(start_id)
    }
    while stack.length() > 0 {
        let id = stack.pop() as integer
        let obj = heap.objects[id]
        if obj.kind != STAGE1_XRT_ZGC_KIND_REFS then {
            continue
        }
        let mutable field = 0
        while field < obj.size {
            let ref = obj.payload[field]
            if ref != STAGE1_XRT_ZGC_NULL_REF then {
                let mutable target_id = -1
                when stage1_xrt_zgc_internal_decode_ref(heap, ref) is {
                    Result.ok(value: tid) => { target_id = tid }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                when stage1_xrt_zgc_internal_follow_forwarding(heap, target_id) is {
                    Result.ok(value: fid) => { target_id = fid }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let target_obj = heap.objects[target_id]
                if target_obj.free then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "mark_transitive: object " + string(target_id) + " is free"))
                }
                let target_region = heap.regions[target_obj.region]
                if target_region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "mark_transitive: cannot mark object " + string(target_id)
                            + " in an evacuated region"))
                }
                if stage1_xrt_zgc_internal_mark_once(heap, target_id) then {
                    if min_new < 0 or target_id < min_new then {
                        min_new = target_id
                    }
                    if defer_age then {
                        let mutable target_mut = heap.objects[target_id]
                        target_mut.birth_cycle = heap.cycle_serial
                    }
                    stack.push(target_id)
                }
            }
            field += 1
        }
    }
    return Result.ok(value: min_new)
}

// ---------------------------------------------------------------- load barrier

// Applies the ZGC load-barrier slow path to a non-null reference whose target
// is resident/forwarded.  Returns the healed reference.
function stage1_xrt_zgc_internal_slow_barrier(mutable heap: Stage1XrtZgcHeap, old_ref: integer, object_id: integer) -> Result<integer, Stage1XrtError> {
    let finalizable = stage1_xrt_zgc_is_finalizable(old_ref)
    let mutable current = object_id
    when stage1_xrt_zgc_internal_follow_forwarding(heap, current) is {
        Result.ok(value: fid) => { current = fid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let obj = heap.objects[current]
    if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKING then {
        if stage1_xrt_zgc_internal_collected_generation(heap, obj) and not obj.mark then {
            if stage1_xrt_zgc_internal_mark_once(heap, current) then {
                heap.mark_worklist.push(current)
            }
        }
        return stage1_xrt_zgc_encode(current, heap.cycle_mark_color, finalizable)
    }
    if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKED or heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATION_SET then {
        if stage1_xrt_zgc_internal_collected_generation(heap, obj) and not obj.mark then {
            let mutable min_new = -1
            when stage1_xrt_zgc_internal_mark_transitive(heap, current, false) is {
                Result.ok(value: min_id) => { min_new = min_id }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if min_new >= 0 and heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATION_SET then {
                // No relocation scan has started yet in this phase.
                heap.relocate_cursor = 0
            }
        }
        return stage1_xrt_zgc_encode(current, heap.cycle_mark_color, finalizable)
    }
    if heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING then {
        let region = heap.regions[obj.region]
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "load barrier: reference target " + string(current) + " is in an evacuated region"))
        }
        if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
            let mutable min_new = -1
            if stage1_xrt_zgc_internal_collected_generation(heap, obj) and not obj.mark then {
                when stage1_xrt_zgc_internal_mark_transitive(heap, current, false) is {
                    Result.ok(value: min_id) => { min_new = min_id }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            when stage1_xrt_zgc_internal_relocate_object(heap, current) is {
                Result.ok(value: new_id) => {
                    current = new_id
                    if min_new >= 0 and min_new < heap.relocate_cursor then {
                        heap.relocate_cursor = min_new
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            // A late reference to an unmarked object in an active region:
            // mark it transitively and rescan relocation if it needs moving.
            if stage1_xrt_zgc_internal_collected_generation(heap, obj) and not obj.mark then {
                let mutable min_new = -1
                when stage1_xrt_zgc_internal_mark_transitive(heap, current, false) is {
                    Result.ok(value: min_id) => { min_new = min_id }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if min_new >= 0 and min_new < heap.relocate_cursor then {
                    heap.relocate_cursor = min_new
                }
            }
        }
        return stage1_xrt_zgc_encode(current, STAGE1_XRT_ZGC_COLOR_REMAPPED, finalizable)
    }
    if heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        let region = heap.regions[obj.region]
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "load barrier: reference target " + string(current) + " is in an evacuated region"))
        }
        if stage1_xrt_zgc_internal_collected_generation(heap, obj) and not obj.mark then {
            when stage1_xrt_zgc_internal_mark_transitive(heap, current, true) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return stage1_xrt_zgc_encode(current, STAGE1_XRT_ZGC_COLOR_REMAPPED, finalizable)
    }
    // IDLE (or defensive fallback): heal to remapped.
    return stage1_xrt_zgc_encode(current, STAGE1_XRT_ZGC_COLOR_REMAPPED, finalizable)
}

// Shared load-barrier implementation for a reference slot (root or field).
// The caller writes the returned reference back into the slot when it changed.
function stage1_xrt_zgc_internal_load_barrier(mutable heap: Stage1XrtZgcHeap, old_ref: integer) -> Result<integer, Stage1XrtError> {
    if old_ref == STAGE1_XRT_ZGC_NULL_REF then {
        stage1_xrt_zgc_internal_count_fast(heap)
        return Result.ok(value: 0)
    }
    let mutable target_id = -1
    when stage1_xrt_zgc_internal_decode_ref(heap, old_ref) is {
        Result.ok(value: tid) => { target_id = tid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let target = heap.objects[target_id]
    let good = stage1_xrt_zgc_internal_good_color(heap)
    let color_value = old_ref & STAGE1_XRT_ZGC_COLOR_MASK
    let mutable fast = color_value == good
    if fast and target.forwarded then {
        fast = false
    }
    if fast and heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING then {
        let region = heap.regions[target.region]
        if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET or region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            fast = false
        }
    }
    if fast and heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        let region = heap.regions[target.region]
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            fast = false
        }
    }
    if fast and heap.phase == STAGE1_XRT_ZGC_PHASE_IDLE and target.forwarded then {
        fast = false
    }
    if fast then {
        stage1_xrt_zgc_internal_count_fast(heap)
        return Result.ok(value: old_ref)
    }
    stage1_xrt_zgc_internal_count_slow(heap)
    let mutable new_ref = 0
    when stage1_xrt_zgc_internal_slow_barrier(heap, old_ref, target_id) is {
        Result.ok(value: healed) => { new_ref = healed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if new_ref != old_ref then {
        stage1_xrt_zgc_internal_count_remapped(heap, 1)
    }
    return Result.ok(value: new_ref)
}

// Loads a reference field through the load barrier and heals the slot.
function stage1_xrt_zgc_load_ref(mutable heap: Stage1XrtZgcHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ZGC_KIND_REFS then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(obj.kind) + ", expected refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "reference", index, obj.size))
    }
    let old_ref = obj.payload[index]
    let mutable new_ref = 0
    when stage1_xrt_zgc_internal_load_barrier(heap, old_ref) is {
        Result.ok(value: healed) => { new_ref = healed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if new_ref != old_ref then {
        let mutable owner = heap.objects[id]
        owner.payload[index] = new_ref
    }
    return Result.ok(value: new_ref)
}

// ---------------------------------------------------------------- store barrier

// Applies the store barrier to a raw reference value: resolves forwarding,
// rejects dead objects in evacuated regions, marks the target during an
// active cycle, and returns the reference to store with the current good
// color (preserving the finalizable bit).
function stage1_xrt_zgc_internal_store_barrier_ref(mutable heap: Stage1XrtZgcHeap, raw_ref: integer) -> Result<integer, Stage1XrtError> {
    if raw_ref == STAGE1_XRT_ZGC_NULL_REF then {
        return Result.ok(value: 0)
    }
    let mutable target_id = -1
    when stage1_xrt_zgc_internal_decode_ref(heap, raw_ref) is {
        Result.ok(value: tid) => { target_id = tid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_zgc_internal_follow_forwarding(heap, target_id) is {
        Result.ok(value: fid) => { target_id = fid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let target = heap.objects[target_id]
    let region = heap.regions[target.region]
    if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "store barrier: reference target " + string(target_id) + " is in an evacuated region"))
    }
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        if stage1_xrt_zgc_internal_collected_generation(heap, target) and not target.mark then {
            if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKING then {
                if stage1_xrt_zgc_internal_mark_once(heap, target_id) then {
                    heap.mark_worklist.push(target_id)
                }
            } else {
                let defer_age = heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING
                let mutable min_new = -1
                when stage1_xrt_zgc_internal_mark_transitive(heap, target_id, defer_age) is {
                    Result.ok(value: min_id) => { min_new = min_id }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING and min_new >= 0 and min_new < heap.relocate_cursor then {
                    heap.relocate_cursor = min_new
                }
            }
        }
    }
    let finalizable = stage1_xrt_zgc_is_finalizable(raw_ref)
    return stage1_xrt_zgc_encode(target_id, stage1_xrt_zgc_internal_good_color(heap), finalizable)
}

function stage1_xrt_zgc_set_ref(mutable heap: Stage1XrtZgcHeap, id: integer, index: integer, ref: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable owner = heap.objects[id]
    if owner.kind != STAGE1_XRT_ZGC_KIND_REFS then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "object " + string(id) + " has kind " + stage1_xrt_zgc_internal_kind_name(owner.kind) + ", expected refs"))
    }
    if index < 0 or index >= owner.size then {
        return Result.error(problem: stage1_xrt_zgc_internal_index_error(id, "reference", index, owner.size))
    }
    let mutable new_ref = 0
    when stage1_xrt_zgc_internal_store_barrier_ref(heap, ref) is {
        Result.ok(value: stored) => { new_ref = stored }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if new_ref != ref and ref != STAGE1_XRT_ZGC_NULL_REF then {
        stage1_xrt_zgc_internal_count_remapped(heap, 1)
    }
    owner.payload[index] = new_ref
    if owner.generation == STAGE1_XRT_ZGC_GEN_OLD then {
        let mutable remember = false
        if new_ref != STAGE1_XRT_ZGC_NULL_REF then {
            let target_id = (new_ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
            if target_id >= 0 and target_id < heap.objects.length() then {
                if heap.objects[target_id].generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
                    remember = true
                }
            }
        }
        if remember then {
            stage1_xrt_zgc_internal_remember_add(heap, id, index)
        } else {
            stage1_xrt_zgc_internal_remember_remove(heap, id, index)
        }
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- roots

function stage1_xrt_zgc_root_add(mutable heap: Stage1XrtZgcHeap, object_id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_zgc_internal_resident_error(heap, object_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let raw = stage1_xrt_zgc_encode(object_id, stage1_xrt_zgc_internal_good_color(heap), false)
    let mutable raw_ref = 0
    when raw is {
        Result.ok(value: bits) => { raw_ref = bits }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable stored = 0
    when stage1_xrt_zgc_internal_store_barrier_ref(heap, raw_ref) is {
        Result.ok(value: bits) => { stored = bits }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    heap.roots.push(stored)
    return Result.ok(value: stored)
}

// Low-level raw root insertion used by tests to inject stale colors or
// forwarding references.  Validates structure but neither heals nor marks.
function stage1_xrt_zgc_root_add_ref(mutable heap: Stage1XrtZgcHeap, ref: integer) -> Result<unit, Stage1XrtError> {
    if ref == STAGE1_XRT_ZGC_NULL_REF then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "root_add_ref: null reference is not allowed"))
    }
    let mutable target_id = -1
    when stage1_xrt_zgc_internal_decode_ref(heap, ref) is {
        Result.ok(value: tid) => { target_id = tid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let target = heap.objects[target_id]
    if target.forwarded then {
        if heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATING and heap.phase != STAGE1_XRT_ZGC_PHASE_REMAPPING then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "root_add_ref: object " + string(target_id) + " is forwarded outside relocation"))
        }
    } else {
        let region = heap.regions[target.region]
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "root_add_ref: object " + string(target_id) + " is in an evacuated region"))
        }
    }
    heap.roots.push(ref)
    return Result.ok(value: ())
}

function stage1_xrt_zgc_root_load(mutable heap: Stage1XrtZgcHeap, index: integer) -> Result<integer, Stage1XrtError> {
    if index < 0 or index >= heap.roots.length() then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "root index " + string(index) + " is out of range 0.." + string(heap.roots.length())))
    }
    let old_ref = heap.roots[index]
    let mutable new_ref = 0
    when stage1_xrt_zgc_internal_load_barrier(heap, old_ref) is {
        Result.ok(value: healed) => { new_ref = healed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if new_ref != old_ref then {
        heap.roots[index] = new_ref
    }
    return Result.ok(value: new_ref)
}

function stage1_xrt_zgc_root_store(mutable heap: Stage1XrtZgcHeap, index: integer, ref: integer) -> Result<unit, Stage1XrtError> {
    if index < 0 or index >= heap.roots.length() then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "root index " + string(index) + " is out of range 0.." + string(heap.roots.length())))
    }
    let mutable new_ref = 0
    when stage1_xrt_zgc_internal_store_barrier_ref(heap, ref) is {
        Result.ok(value: stored) => { new_ref = stored }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if new_ref != ref and ref != STAGE1_XRT_ZGC_NULL_REF then {
        stage1_xrt_zgc_internal_count_remapped(heap, 1)
    }
    heap.roots[index] = new_ref
    return Result.ok(value: ())
}

function stage1_xrt_zgc_root_at(heap: Stage1XrtZgcHeap, index: integer) -> Option<integer> {
    if index < 0 or index >= heap.roots.length() then {
        return Option.none
    }
    return Option.some(value: heap.roots[index])
}

function stage1_xrt_zgc_root_count(heap: Stage1XrtZgcHeap) -> integer {
    return heap.roots.length()
}

function stage1_xrt_zgc_root_pop(mutable heap: Stage1XrtZgcHeap) -> Option<integer> {
    if heap.roots.length() == 0 then {
        return Option.none
    }
    let ref = heap.roots.pop() as integer
    return Option.some(value: ref)
}

function stage1_xrt_zgc_root_remove_at(mutable heap: Stage1XrtZgcHeap, index: integer) -> Result<integer, Stage1XrtError> {
    if index < 0 or index >= heap.roots.length() then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "root index " + string(index) + " is out of range 0.." + string(heap.roots.length())))
    }
    let removed = heap.roots[index]
    let count = heap.roots.length()
    let mutable write = index
    while write < count - 1 {
        heap.roots[write] = heap.roots[write + 1]
        write += 1
    }
    heap.roots.pop()
    return Result.ok(value: removed)
}

function stage1_xrt_zgc_root_remove(mutable heap: Stage1XrtZgcHeap, object_id: integer) -> boolean {
    let count = heap.roots.length()
    let mutable found = -1
    let mutable index = count - 1
    while index >= 0 {
        let ref = heap.roots[index]
        if ref > 0 and stage1_xrt_zgc_decode(ref) == object_id then {
            found = index
            break
        }
        index -= 1
    }
    if found < 0 then {
        return false
    }
    let mutable write = found
    while write < count - 1 {
        heap.roots[write] = heap.roots[write + 1]
        write += 1
    }
    heap.roots.pop()
    return true
}

function stage1_xrt_zgc_root_contains(heap: Stage1XrtZgcHeap, object_id: integer) -> boolean {
    let count = heap.roots.length()
    let mutable index = 0
    while index < count {
        let ref = heap.roots[index]
        if ref > 0 and stage1_xrt_zgc_decode(ref) == object_id then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_zgc_root_clear(mutable heap: Stage1XrtZgcHeap) {
    heap.roots.clear()
    return
}

// ---------------------------------------------------------------- region / remembered observers

function stage1_xrt_zgc_region_count(heap: Stage1XrtZgcHeap) -> integer {
    return heap.regions.length()
}

function stage1_xrt_zgc_region_info(heap: Stage1XrtZgcHeap, region_id: integer) -> Result<Stage1XrtZgcRegion, Stage1XrtError> {
    if region_id < 0 or region_id >= heap.regions.length() then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "region id " + string(region_id) + " is out of range 0.." + string(heap.regions.length())))
    }
    let region = heap.regions[region_id]
    return Result.ok(value: Stage1XrtZgcRegion(
        id: region.id,
        kind: region.kind,
        capacity: region.capacity,
        used: region.used,
        live_bytes: region.live_bytes,
        state: region.state,
        generation: region.generation,
        cursor: region.cursor))
}

// ---------------------------------------------------------------- relocation

function stage1_xrt_zgc_internal_remember_promoted_refs(mutable heap: Stage1XrtZgcHeap, owner_id: integer) -> Result<unit, Stage1XrtError> {
    let owner = heap.objects[owner_id]
    if owner.kind != STAGE1_XRT_ZGC_KIND_REFS then {
        return Result.ok(value: ())
    }
    let mutable field = 0
    while field < owner.size {
        let ref = owner.payload[field]
        if ref != STAGE1_XRT_ZGC_NULL_REF then {
            let mutable target_id = -1
            when stage1_xrt_zgc_internal_decode_ref(heap, ref) is {
                Result.ok(value: tid) => { target_id = tid }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_xrt_zgc_internal_follow_forwarding(heap, target_id) is {
                Result.ok(value: fid) => { target_id = fid }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let target = heap.objects[target_id]
            if not target.free and target.generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
                stage1_xrt_zgc_internal_remember_add(heap, owner_id, field)
            }
        }
        field += 1
    }
    return Result.ok(value: ())
}

// Evacuates a resident object to a fresh slot in an ACTIVE destination region
// of the same size class, installs a forwarding pointer, updates accounting,
// remembered-set owners, and promotion remembered entries.
function stage1_xrt_zgc_internal_relocate_object(mutable heap: Stage1XrtZgcHeap, id: integer) -> Result<integer, Stage1XrtError> {
    let obj = heap.objects[id]
    if obj.free then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "relocate: object " + string(id) + " is free"))
    }
    if obj.forwarded then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "relocate: object " + string(id) + " is already forwarded"))
    }
    let footprint = stage1_xrt_zgc_internal_footprint(obj.kind, obj.size)
    let cls = stage1_xrt_zgc_internal_class_for_footprint(heap, footprint)
    let capacity = stage1_xrt_zgc_internal_capacity_for_footprint(heap, footprint)
    let mutable dest_gen = obj.generation
    let mutable new_age = obj.age
    if obj.generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
        if obj.birth_cycle < heap.cycle_serial then {
            new_age = obj.age + 1
        }
        if new_age >= heap.config.promotion_age then {
            dest_gen = STAGE1_XRT_ZGC_GEN_OLD
        } else {
            dest_gen = STAGE1_XRT_ZGC_GEN_YOUNG
        }
    } else {
        dest_gen = STAGE1_XRT_ZGC_GEN_OLD
        new_age = obj.age
    }
    let mutable dest_region_id = -1
    when stage1_xrt_zgc_internal_reserve_region(heap, cls, capacity, dest_gen, footprint) is {
        Result.ok(value: rid) => { dest_region_id = rid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable payload_copy: [integer] = []
    let mutable field = 0
    while field < obj.payload.length() {
        payload_copy.push(obj.payload[field])
        field += 1
    }
    let new_id = heap.objects.length()
    heap.objects.push(Stage1XrtZgcObject(
        kind: obj.kind,
        size: obj.size,
        region: dest_region_id,
        generation: dest_gen,
        age: new_age,
        birth_cycle: heap.cycle_serial,
        payload: payload_copy,
        mark: true,
        forwarded: false,
        forward_ref: 0,
        free: false))
    let mutable dest_region = heap.regions[dest_region_id]
    dest_region.used += footprint
    dest_region.live_bytes += footprint
    dest_region.cursor += footprint
    let mutable forward_ref = 0
    when stage1_xrt_zgc_encode(new_id, STAGE1_XRT_ZGC_COLOR_REMAPPED, false) is {
        Result.ok(value: bits) => { forward_ref = bits }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable old_obj = heap.objects[id]
    old_obj.forwarded = true
    old_obj.forward_ref = forward_ref
    let mutable source_region = heap.regions[old_obj.region]
    source_region.used -= footprint
    source_region.live_bytes -= footprint
    if source_region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET and source_region.live_bytes == 0 then {
        source_region.state = STAGE1_XRT_ZGC_REGION_EVACUATED
    }
    // Forwarding stub replaces the resident object in the heap counters; the
    // destination copy becomes a new resident object.
    heap.forwarded_objects += 1
    heap.relocated_objects_total += 1
    heap.relocated_bytes_total += footprint
    heap.cycle_relocated_objects += 1
    heap.cycle_relocated_bytes += footprint
    let promoted = obj.generation == STAGE1_XRT_ZGC_GEN_YOUNG and dest_gen == STAGE1_XRT_ZGC_GEN_OLD
    if promoted then {
        heap.promoted_objects_total += 1
        heap.promoted_bytes_total += footprint
        heap.cycle_promoted_objects += 1
        heap.cycle_promoted_bytes += footprint
    }
    // Move remembered-set ownership from the old slot id to the new slot id.
    let remembered_count = heap.remembered.length()
    let mutable ri = 0
    while ri < remembered_count {
        let entry = heap.remembered[ri]
        if entry.owner == id then {
            heap.remembered[ri] = Stage1XrtZgcRemembered(owner: new_id, field: entry.field)
        }
        ri += 1
    }
    // A promoted object becomes an old owner: record its young references.
    if promoted then {
        when stage1_xrt_zgc_internal_remember_promoted_refs(heap, new_id) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: new_id)
}

function stage1_xrt_zgc_internal_relocation_pending(heap: Stage1XrtZgcHeap) -> boolean {
    let count = heap.regions.length()
    let mutable index = 0
    while index < count {
        let region = heap.regions[index]
        if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET and region.live_bytes > 0 then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_zgc_internal_finalize_relocation(mutable heap: Stage1XrtZgcHeap) -> Result<unit, Stage1XrtError> {
    let count = heap.regions.length()
    let mutable index = 0
    while index < count {
        let mutable region = heap.regions[index]
        if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
            if region.live_bytes != 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "relocation: region " + string(index) + " still has live bytes"))
            }
            region.state = STAGE1_XRT_ZGC_REGION_EVACUATED
        }
        index += 1
    }
    heap.phase = STAGE1_XRT_ZGC_PHASE_REMAPPING
    heap.remap_root_cursor = 0
    heap.remap_object_cursor = 0
    heap.remap_field_cursor = 0
    heap.remap_complete = false
    return Result.ok(value: ())
}

function stage1_xrt_zgc_relocate_step(mutable heap: Stage1XrtZgcHeap, max_objects: integer = 1) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "relocate_step requires phase relocating, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    if max_objects < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "relocate_step max_objects " + string(max_objects) + " must not be negative"))
    }
    if max_objects == 0 then {
        return Result.ok(value: 0)
    }
    let mutable moved = 0
    let mutable wraps = 0
    while moved < max_objects {
        if heap.relocate_cursor >= heap.objects.length() then {
            if not stage1_xrt_zgc_internal_relocation_pending(heap) then {
                when stage1_xrt_zgc_internal_finalize_relocation(heap) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                break
            }
            if wraps >= 2 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "relocate_step: relocation stalled with pending live objects"))
            }
            wraps += 1
            heap.relocate_cursor = 0
            continue
        }
        let id = heap.relocate_cursor
        heap.relocate_cursor += 1
        let obj = heap.objects[id]
        if obj.free or obj.forwarded then {
            continue
        }
        if not obj.mark then {
            continue
        }
        if heap.cycle_minor and obj.generation == STAGE1_XRT_ZGC_GEN_OLD then {
            continue
        }
        let region = heap.regions[obj.region]
        let in_relocation_set = region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET
        let mut_promotable = obj.generation == STAGE1_XRT_ZGC_GEN_YOUNG and obj.birth_cycle < heap.cycle_serial and obj.age + 1 >= heap.config.promotion_age
        if not in_relocation_set and not mut_promotable then {
            continue
        }
        when stage1_xrt_zgc_internal_relocate_object(heap, id) is {
            Result.ok(value: _) => { moved += 1 }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: moved)
}

// ---------------------------------------------------------------- phases: mark

function stage1_xrt_zgc_start_mark(mutable heap: Stage1XrtZgcHeap, minor: boolean = false) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "start_mark requires phase idle, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    heap.cycle_minor = minor
    heap.cycle_serial += 1
    heap.cycle_mark_color = heap.next_mark_color
    heap.cycle_marked_objects = 0
    heap.cycle_marked_bytes = 0
    heap.cycle_relocation_set_regions = 0
    heap.cycle_relocated_objects = 0
    heap.cycle_relocated_bytes = 0
    heap.cycle_promoted_objects = 0
    heap.cycle_promoted_bytes = 0
    heap.cycle_remapped_refs = 0
    heap.cycle_barrier_fast = 0
    heap.cycle_barrier_slow = 0
    heap.cycle_freed_regions = 0
    heap.cycle_swept_objects = 0
    heap.cycle_swept_bytes = 0
    heap.cycle_pauses = 1
    heap.mark_worklist.clear()
    heap.relocate_cursor = 0
    heap.remap_root_cursor = 0
    heap.remap_object_cursor = 0
    heap.remap_field_cursor = 0
    heap.remap_complete = false
    let region_count = heap.regions.length()
    let mutable ri = 0
    while ri < region_count {
        let mutable region = heap.regions[ri]
        if region.state != STAGE1_XRT_ZGC_REGION_FREE then {
            if minor and region.generation == STAGE1_XRT_ZGC_GEN_OLD then {
                region.live_bytes = region.used
            } else {
                region.live_bytes = 0
            }
        }
        ri += 1
    }
    let object_count = heap.objects.length()
    let mutable oi = 0
    while oi < object_count {
        let mutable obj = heap.objects[oi]
        if not obj.free then {
            obj.mark = false
        }
        oi += 1
    }
    // Pause mark start: scan roots.
    let mutable roots_scanned = 0
    let root_count = heap.roots.length()
    let mutable root_index = 0
    while root_index < root_count {
        let old_ref = heap.roots[root_index]
        let mutable target_id = -1
        when stage1_xrt_zgc_internal_decode_ref(heap, old_ref) is {
            Result.ok(value: tid) => { target_id = tid }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let target = heap.objects[target_id]
        if target.forwarded then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "start_mark: root " + string(root_index) + " points to a forwarded object"))
        }
        if stage1_xrt_zgc_internal_collected_generation(heap, target) and not target.mark then {
            if stage1_xrt_zgc_internal_mark_once(heap, target_id) then {
                heap.mark_worklist.push(target_id)
            }
        }
        let mutable healed = 0
        when stage1_xrt_zgc_encode(target_id, heap.cycle_mark_color, stage1_xrt_zgc_is_finalizable(old_ref)) is {
            Result.ok(value: bits) => { healed = bits }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if healed != old_ref then {
            heap.roots[root_index] = healed
            heap.remapped_refs_total += 1
            heap.cycle_remapped_refs += 1
        }
        roots_scanned += 1
        root_index += 1
    }
    // Minor collection: remembered old->young fields are roots for young.
    if minor then {
        let remembered_count = heap.remembered.length()
        let mutable ri2 = 0
        while ri2 < remembered_count {
            let entry = heap.remembered[ri2]
            if entry.owner < 0 or entry.owner >= heap.objects.length() then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "start_mark: remembered owner " + string(entry.owner) + " is out of range"))
            }
            let owner = heap.objects[entry.owner]
            if owner.free or owner.forwarded or owner.generation != STAGE1_XRT_ZGC_GEN_OLD or owner.kind != STAGE1_XRT_ZGC_KIND_REFS or entry.field < 0 or entry.field >= owner.size then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "start_mark: invalid remembered entry owner " + string(entry.owner)
                        + " field " + string(entry.field)))
            }
            let field_ref = owner.payload[entry.field]
            if field_ref != STAGE1_XRT_ZGC_NULL_REF then {
                let mutable target_id = -1
                when stage1_xrt_zgc_internal_decode_ref(heap, field_ref) is {
                    Result.ok(value: tid) => { target_id = tid }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let target = heap.objects[target_id]
                if target.forwarded then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "start_mark: remembered entry target " + string(target_id) + " is forwarded"))
                }
                if target.generation == STAGE1_XRT_ZGC_GEN_YOUNG and not target.mark then {
                    if stage1_xrt_zgc_internal_mark_once(heap, target_id) then {
                        heap.mark_worklist.push(target_id)
                    }
                }
                let mutable healed = 0
                when stage1_xrt_zgc_encode(target_id, heap.cycle_mark_color, stage1_xrt_zgc_is_finalizable(field_ref)) is {
                    Result.ok(value: bits) => { healed = bits }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if healed != field_ref then {
                    let mutable owner_mut = heap.objects[entry.owner]
                    owner_mut.payload[entry.field] = healed
                    heap.remapped_refs_total += 1
                    heap.cycle_remapped_refs += 1
                }
            }
            ri2 += 1
        }
    }
    heap.phase = STAGE1_XRT_ZGC_PHASE_MARKING
    return Result.ok(value: roots_scanned)
}

function stage1_xrt_zgc_mark_step(mutable heap: Stage1XrtZgcHeap, max_objects: integer = 1) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_MARKING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "mark_step requires phase marking, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    if max_objects < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "mark_step max_objects " + string(max_objects) + " must not be negative"))
    }
    let mutable processed = 0
    while processed < max_objects and heap.mark_worklist.length() > 0 {
        let id = heap.mark_worklist.pop() as integer
        processed += 1
        let obj = heap.objects[id]
        if obj.free or obj.forwarded then {
            continue
        }
        if not stage1_xrt_zgc_internal_collected_generation(heap, obj) then {
            continue
        }
        if obj.kind != STAGE1_XRT_ZGC_KIND_REFS then {
            continue
        }
        let mutable field = 0
        while field < obj.size {
            let old_ref = obj.payload[field]
            if old_ref != STAGE1_XRT_ZGC_NULL_REF then {
                let mutable target_id = -1
                when stage1_xrt_zgc_internal_decode_ref(heap, old_ref) is {
                    Result.ok(value: tid) => { target_id = tid }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let target = heap.objects[target_id]
                if target.forwarded then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "mark_step: reference target " + string(target_id) + " is forwarded during marking"))
                }
                if stage1_xrt_zgc_internal_collected_generation(heap, target) and not target.mark then {
                    if stage1_xrt_zgc_internal_mark_once(heap, target_id) then {
                        heap.mark_worklist.push(target_id)
                    }
                }
                let mutable healed = 0
                when stage1_xrt_zgc_encode(target_id, heap.cycle_mark_color, stage1_xrt_zgc_is_finalizable(old_ref)) is {
                    Result.ok(value: bits) => { healed = bits }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if healed != old_ref then {
                    let mutable owner_mut = heap.objects[id]
                    owner_mut.payload[field] = healed
                    stage1_xrt_zgc_internal_count_remapped(heap, 1)
                }
            }
            field += 1
        }
    }
    return Result.ok(value: processed)
}

function stage1_xrt_zgc_end_mark(mutable heap: Stage1XrtZgcHeap) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_MARKING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "end_mark requires phase marking, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    let mutable drained = 0
    while heap.mark_worklist.length() > 0 {
        let mutable processed = 0
        when stage1_xrt_zgc_mark_step(heap, 1048576) is {
            Result.ok(value: count) => { processed = count }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        drained += processed
        if processed == 0 then {
            break
        }
    }
    // Recompute region live bytes from mark bits (old regions stay fully live
    // in a minor cycle; young/major regions count marked resident objects).
    let region_count = heap.regions.length()
    let mutable expected: [integer] = []
    let mutable ri = 0
    while ri < region_count {
        expected.push(0)
        ri += 1
    }
    let object_count = heap.objects.length()
    let mutable oi = 0
    while oi < object_count {
        let obj = heap.objects[oi]
        if not obj.free and not obj.forwarded and obj.mark then {
            let footprint = stage1_xrt_zgc_internal_footprint(obj.kind, obj.size)
            expected[obj.region] += footprint
        }
        oi += 1
    }
    let mutable rj = 0
    while rj < region_count {
        let mutable region = heap.regions[rj]
        if region.state != STAGE1_XRT_ZGC_REGION_FREE then {
            if heap.cycle_minor and region.generation == STAGE1_XRT_ZGC_GEN_OLD then {
                region.live_bytes = region.used
            } else {
                region.live_bytes = expected[rj]
            }
        }
        rj += 1
    }
    heap.cycle_pauses += 1
    heap.phase = STAGE1_XRT_ZGC_PHASE_MARKED
    return Result.ok(value: drained)
}

// ---------------------------------------------------------------- phases: relocation set / relocate start

function stage1_xrt_zgc_select_relocation_set(mutable heap: Stage1XrtZgcHeap) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_MARKED then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "select_relocation_set requires phase marked, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    let mutable selected = 0
    let region_count = heap.regions.length()
    let mutable index = 0
    while index < region_count {
        let mutable region = heap.regions[index]
        if region.state == STAGE1_XRT_ZGC_REGION_ACTIVE and region.used > 0 then {
            let mutable eligible = true
            if heap.cycle_minor and region.generation != STAGE1_XRT_ZGC_GEN_YOUNG then {
                eligible = false
            }
            if eligible then {
                let waste = region.cursor - region.live_bytes
                let pure_garbage = region.live_bytes == 0
                let fragmented = waste * 100 >= region.capacity * heap.config.relocation_garbage_percent
                if pure_garbage or fragmented then {
                    selected += 1
                    if pure_garbage then {
                        region.state = STAGE1_XRT_ZGC_REGION_EVACUATED
                    } else {
                        region.state = STAGE1_XRT_ZGC_REGION_RELOCATION_SET
                    }
                }
            }
        }
        index += 1
    }
    heap.cycle_relocation_set_regions = selected
    heap.relocate_cursor = 0
    heap.phase = STAGE1_XRT_ZGC_PHASE_RELOCATION_SET
    return Result.ok(value: selected)
}

function stage1_xrt_zgc_start_relocate(mutable heap: Stage1XrtZgcHeap) -> Result<integer, Stage1XrtError> {
    if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKED then {
        when stage1_xrt_zgc_select_relocation_set(heap) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATION_SET then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "start_relocate requires phase marked or relocation_set, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    let mutable updated = 0
    let root_count = heap.roots.length()
    let mutable index = 0
    while index < root_count {
        let old_ref = heap.roots[index]
        let mutable target_id = -1
        when stage1_xrt_zgc_internal_decode_ref(heap, old_ref) is {
            Result.ok(value: tid) => { target_id = tid }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        when stage1_xrt_zgc_internal_follow_forwarding(heap, target_id) is {
            Result.ok(value: fid) => { target_id = fid }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let target = heap.objects[target_id]
        if target.free then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "start_relocate: root " + string(index) + " points to free object " + string(target_id)))
        }
        let region = heap.regions[target.region]
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "start_relocate: root " + string(index) + " points to object " + string(target_id)
                    + " in an evacuated region"))
        }
        if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "start_relocate: root " + string(index) + " points to unreachable object " + string(target_id)))
        }
        let mutable healed = 0
        when stage1_xrt_zgc_encode(target_id, STAGE1_XRT_ZGC_COLOR_REMAPPED, stage1_xrt_zgc_is_finalizable(old_ref)) is {
            Result.ok(value: bits) => { healed = bits }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if healed != old_ref then {
            heap.roots[index] = healed
            stage1_xrt_zgc_internal_count_remapped(heap, 1)
            updated += 1
        }
        index += 1
    }
    heap.cycle_pauses += 1
    heap.relocate_cursor = 0
    heap.phase = STAGE1_XRT_ZGC_PHASE_RELOCATING
    return Result.ok(value: updated)
}

// ---------------------------------------------------------------- phases: remap

function stage1_xrt_zgc_internal_remap_reference(heap: Stage1XrtZgcHeap, old_ref: integer) -> Result<integer, Stage1XrtError> {
    if old_ref == STAGE1_XRT_ZGC_NULL_REF then {
        return Result.ok(value: 0)
    }
    let mutable target_id = -1
    when stage1_xrt_zgc_internal_decode_ref(heap, old_ref) is {
        Result.ok(value: tid) => { target_id = tid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_zgc_internal_follow_forwarding(heap, target_id) is {
        Result.ok(value: fid) => { target_id = fid }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let target = heap.objects[target_id]
    if target.free then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "remap: reference target " + string(target_id) + " is free"))
    }
    let region = heap.regions[target.region]
    if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "remap: live reference target " + string(target_id) + " is in an evacuated region"))
    }
    if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "remap: live reference points to unreachable object " + string(target_id)))
    }
    return stage1_xrt_zgc_encode(target_id, STAGE1_XRT_ZGC_COLOR_REMAPPED, stage1_xrt_zgc_is_finalizable(old_ref))
}

function stage1_xrt_zgc_remap_step(mutable heap: Stage1XrtZgcHeap, max_refs: integer = 1) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "remap_step requires phase remapping, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    if max_refs < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "remap_step max_refs " + string(max_refs) + " must not be negative"))
    }
    if heap.remap_complete then {
        return Result.ok(value: 0)
    }
    let mutable processed = 0
    while processed < max_refs {
        if heap.remap_root_cursor < heap.roots.length() then {
            let index = heap.remap_root_cursor
            let old_ref = heap.roots[index]
            let mutable new_ref = 0
            when stage1_xrt_zgc_internal_remap_reference(heap, old_ref) is {
                Result.ok(value: healed) => { new_ref = healed }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            if new_ref != old_ref then {
                heap.roots[index] = new_ref
                stage1_xrt_zgc_internal_count_remapped(heap, 1)
            }
            heap.remap_root_cursor += 1
            processed += 1
        } else if heap.remap_object_cursor < heap.objects.length() then {
            let oid = heap.remap_object_cursor
            let obj = heap.objects[oid]
            if obj.free or obj.forwarded or obj.kind != STAGE1_XRT_ZGC_KIND_REFS or obj.size == 0 or not stage1_xrt_zgc_internal_live_for_cycle(heap, obj) then {
                heap.remap_object_cursor += 1
                heap.remap_field_cursor = 0
            } else {
                let field = heap.remap_field_cursor
                let old_ref = obj.payload[field]
                let mutable new_ref = 0
                when stage1_xrt_zgc_internal_remap_reference(heap, old_ref) is {
                    Result.ok(value: healed) => { new_ref = healed }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if new_ref != old_ref then {
                    let mutable owner = heap.objects[oid]
                    owner.payload[field] = new_ref
                    stage1_xrt_zgc_internal_count_remapped(heap, 1)
                }
                heap.remap_field_cursor += 1
                if heap.remap_field_cursor >= obj.size then {
                    heap.remap_object_cursor += 1
                    heap.remap_field_cursor = 0
                }
                processed += 1
            }
        } else {
            heap.remap_complete = true
            break
        }
    }
    return Result.ok(value: processed)
}

function stage1_xrt_zgc_remap_done(heap: Stage1XrtZgcHeap) -> boolean {
    return heap.remap_complete
}

// ---------------------------------------------------------------- phases: finish / sweep

// Checks that every root and every live resident reference is remapped and
// points at a live, non-forwarded object in an ACTIVE region.
function stage1_xrt_zgc_internal_check_remap_clean(heap: Stage1XrtZgcHeap) -> Option<Stage1XrtError> {
    let root_count = heap.roots.length()
    let mutable ri = 0
    while ri < root_count {
        let ref = heap.roots[ri]
        if ref == STAGE1_XRT_ZGC_NULL_REF then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " is null"))
        }
        let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
        if ref < 0 or color_value == STAGE1_XRT_ZGC_COLOR_BAD or color_value != STAGE1_XRT_ZGC_COLOR_REMAPPED then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " is not remapped"))
        }
        let tid = (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
        if tid < 0 or tid >= heap.objects.length() then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " target is out of range"))
        }
        let target = heap.objects[tid]
        if target.free or target.forwarded then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " points to a free or forwarded object"))
        }
        if heap.regions[target.region].state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " target region is not active"))
        }
        if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
            return Option.some(value: stage1_xrt_zgc_internal_error(
                "finish_cycle: root " + string(ri) + " points to an unreachable object"))
        }
        ri += 1
    }
    let object_count = heap.objects.length()
    let mutable oi = 0
    while oi < object_count {
        let obj = heap.objects[oi]
        if not obj.free and not obj.forwarded and stage1_xrt_zgc_internal_live_for_cycle(heap, obj) then {
            if obj.kind == STAGE1_XRT_ZGC_KIND_REFS then {
                let mutable field = 0
                while field < obj.size {
                    let ref = obj.payload[field]
                    if ref != STAGE1_XRT_ZGC_NULL_REF then {
                        let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
                        if ref < 0 or color_value == STAGE1_XRT_ZGC_COLOR_BAD or color_value != STAGE1_XRT_ZGC_COLOR_REMAPPED then {
                            return Option.some(value: stage1_xrt_zgc_internal_error(
                                "finish_cycle: object " + string(oi) + " field " + string(field) + " is not remapped"))
                        }
                        let tid = (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
                        if tid < 0 or tid >= heap.objects.length() then {
                            return Option.some(value: stage1_xrt_zgc_internal_error(
                                "finish_cycle: object " + string(oi) + " field " + string(field) + " target is out of range"))
                        }
                        let target = heap.objects[tid]
                        if target.free or target.forwarded then {
                            return Option.some(value: stage1_xrt_zgc_internal_error(
                                "finish_cycle: object " + string(oi) + " field " + string(field)
                                    + " points to a free or forwarded object"))
                        }
                        if heap.regions[target.region].state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
                            return Option.some(value: stage1_xrt_zgc_internal_error(
                                "finish_cycle: object " + string(oi) + " field " + string(field)
                                    + " target region is not active"))
                        }
                        if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
                            return Option.some(value: stage1_xrt_zgc_internal_error(
                                "finish_cycle: object " + string(oi) + " field " + string(field)
                                    + " points to an unreachable object"))
                        }
                    }
                    field += 1
                }
            }
        }
        oi += 1
    }
    return Option.none
}

function stage1_xrt_zgc_internal_free_slot_record() -> Stage1XrtZgcObject {
    return Stage1XrtZgcObject(
        kind: 0,
        size: 0,
        region: -1,
        generation: 0,
        age: 0,
        birth_cycle: 0,
        payload: [],
        mark: false,
        forwarded: false,
        forward_ref: 0,
        free: true)
}

function stage1_xrt_zgc_finish_cycle(mutable heap: Stage1XrtZgcHeap) -> Result<Stage1XrtZgcCycleStats, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "finish_cycle requires phase remapping, current phase is "
                + stage1_xrt_zgc_phase_name(heap.phase)))
    }
    if not heap.remap_complete then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "finish_cycle: remap is not complete"))
    }
    when stage1_xrt_zgc_internal_check_remap_clean(heap) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    // Sweep: free forwarding stubs and unreachable resident objects.
    let mutable swept_objects = 0
    let mutable swept_bytes = 0
    let mutable forwarded_freed = 0
    let object_count = heap.objects.length()
    let mutable oi = 0
    while oi < object_count {
        let mutable obj = heap.objects[oi]
        if obj.free then {
            oi += 1
            continue
        }
        if obj.forwarded then {
            heap.objects[oi] = stage1_xrt_zgc_internal_free_slot_record()
            heap.forwarded_objects -= 1
            heap.free_slots += 1
            heap.forwarded_freed_total += 1
            forwarded_freed += 1
            oi += 1
            continue
        }
        if not stage1_xrt_zgc_internal_live_for_cycle(heap, obj) then {
            let footprint = stage1_xrt_zgc_internal_footprint(obj.kind, obj.size)
            let mutable region = heap.regions[obj.region]
            region.used -= footprint
            heap.live_bytes -= footprint
            heap.live_objects -= 1
            heap.free_slots += 1
            heap.swept_objects_total += 1
            heap.swept_bytes_total += footprint
            heap.cycle_swept_objects += 1
            heap.cycle_swept_bytes += footprint
            swept_objects += 1
            swept_bytes += footprint
            heap.objects[oi] = stage1_xrt_zgc_internal_free_slot_record()
            oi += 1
            continue
        }
        // Live resident object: age young survivors that existed at mark start.
        if obj.generation == STAGE1_XRT_ZGC_GEN_YOUNG and obj.birth_cycle < heap.cycle_serial then {
            if obj.age + 1 >= heap.config.promotion_age then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "finish_cycle: promotable young object " + string(oi) + " was not evacuated"))
            }
            obj.age += 1
        }
        obj.mark = false
        obj.forwarded = false
        obj.forward_ref = 0
        oi += 1
    }
    // Region finalization: free evacuated and emptied active regions.
    let mutable freed_regions = 0
    let region_count = heap.regions.length()
    let mutable ri = 0
    while ri < region_count {
        let region = heap.regions[ri]
        if region.state == STAGE1_XRT_ZGC_REGION_FREE then {
            ri += 1
            continue
        }
        if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "finish_cycle: region " + string(ri) + " is still in the relocation set"))
        }
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
            if region.used != 0 or region.live_bytes != 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "finish_cycle: evacuated region " + string(ri) + " still has accounting"))
            }
            heap.regions[ri] = stage1_xrt_zgc_internal_free_region_record(ri)
            heap.freed_regions_total += 1
            heap.cycle_freed_regions += 1
            freed_regions += 1
            ri += 1
            continue
        }
        // ACTIVE region: all remaining resident objects are live.
        let mutable active_region = heap.regions[ri]
        active_region.live_bytes = active_region.used
        if active_region.used == 0 then {
            heap.regions[ri] = stage1_xrt_zgc_internal_free_region_record(ri)
            heap.freed_regions_total += 1
            heap.cycle_freed_regions += 1
            freed_regions += 1
        }
        ri += 1
    }
    // Prune the remembered set to exact live old->young field edges.
    let mutable kept: [Stage1XrtZgcRemembered] = []
    let old_count = heap.remembered.length()
    let mutable mi = 0
    while mi < old_count {
        let entry = heap.remembered[mi]
        let mutable keep = false
        if entry.owner >= 0 and entry.owner < heap.objects.length() then {
            let owner = heap.objects[entry.owner]
            if not owner.free and not owner.forwarded and owner.generation == STAGE1_XRT_ZGC_GEN_OLD and owner.kind == STAGE1_XRT_ZGC_KIND_REFS and entry.field >= 0 and entry.field < owner.size then {
                let ref = owner.payload[entry.field]
                if ref != STAGE1_XRT_ZGC_NULL_REF then {
                    let tid = stage1_xrt_zgc_decode(ref)
                    if tid >= 0 and tid < heap.objects.length() then {
                        let target = heap.objects[tid]
                        if not target.free and not target.forwarded and target.generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
                            let mutable duplicate = false
                            let mutable ki = 0
                            while ki < kept.length() {
                                let prev = kept[ki]
                                if prev.owner == entry.owner and prev.field == entry.field then {
                                    duplicate = true
                                    break
                                }
                                ki += 1
                            }
                            if not duplicate then {
                                keep = true
                            }
                        }
                    }
                }
            }
        }
        if keep then {
            kept.push(Stage1XrtZgcRemembered(owner: entry.owner, field: entry.field))
        }
        mi += 1
    }
    heap.remembered = kept
    heap.mark_worklist.clear()
    heap.relocate_cursor = 0
    heap.remap_root_cursor = 0
    heap.remap_object_cursor = 0
    heap.remap_field_cursor = 0
    heap.remap_complete = false
    heap.next_mark_color = stage1_xrt_zgc_internal_other_mark_color(heap.cycle_mark_color)
    heap.collections += 1
    if heap.cycle_minor then {
        heap.minor_collections += 1
    } else {
        heap.major_collections += 1
    }
    let stats = Stage1XrtZgcCycleStats(
        minor: heap.cycle_minor,
        mark_color: heap.cycle_mark_color,
        pauses: heap.cycle_pauses,
        marked_objects: heap.cycle_marked_objects,
        marked_bytes: heap.cycle_marked_bytes,
        relocation_set_regions: heap.cycle_relocation_set_regions,
        relocated_objects: heap.cycle_relocated_objects,
        relocated_bytes: heap.cycle_relocated_bytes,
        promoted_objects: heap.cycle_promoted_objects,
        promoted_bytes: heap.cycle_promoted_bytes,
        remapped_refs: heap.cycle_remapped_refs,
        barrier_fast: heap.cycle_barrier_fast,
        barrier_slow: heap.cycle_barrier_slow,
        freed_regions: heap.cycle_freed_regions,
        swept_objects: heap.cycle_swept_objects,
        swept_bytes: heap.cycle_swept_bytes,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        remembered_entries: heap.remembered.length(),
        cycles: heap.collections,
        minor_cycles: heap.minor_collections,
        major_cycles: heap.major_collections)
    heap.last_cycle = stats
    heap.phase = STAGE1_XRT_ZGC_PHASE_IDLE
    return Result.ok(value: stats)
}

// ---------------------------------------------------------------- collect conveniences

function stage1_xrt_zgc_internal_collect(mutable heap: Stage1XrtZgcHeap, minor: boolean) -> Result<Stage1XrtZgcCycleStats, Stage1XrtError> {
    when stage1_xrt_zgc_start_mark(heap, minor) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_zgc_end_mark(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_zgc_select_relocation_set(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_zgc_start_relocate(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable guard = 0
    while heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING {
        let mutable moved = 0
        when stage1_xrt_zgc_relocate_step(heap, 1024) is {
            Result.ok(value: count) => { moved = count }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if moved == 0 and heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "collect: relocation made no progress"))
        }
        guard += 1
        if guard > 1000000 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "collect: relocation iteration guard exceeded"))
        }
    }
    guard = 0
    while not heap.remap_complete {
        let mutable processed = 0
        when stage1_xrt_zgc_remap_step(heap, 4096) is {
            Result.ok(value: count) => { processed = count }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if processed == 0 and not heap.remap_complete then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "collect: remap made no progress"))
        }
        guard += 1
        if guard > 1000000 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "collect: remap iteration guard exceeded"))
        }
    }
    return stage1_xrt_zgc_finish_cycle(heap)
}

function stage1_xrt_zgc_collect(mutable heap: Stage1XrtZgcHeap) -> Result<Stage1XrtZgcCycleStats, Stage1XrtError> {
    return stage1_xrt_zgc_internal_collect(heap, false)
}

function stage1_xrt_zgc_collect_major(mutable heap: Stage1XrtZgcHeap) -> Result<Stage1XrtZgcCycleStats, Stage1XrtError> {
    return stage1_xrt_zgc_internal_collect(heap, false)
}

function stage1_xrt_zgc_collect_minor(mutable heap: Stage1XrtZgcHeap) -> Result<Stage1XrtZgcCycleStats, Stage1XrtError> {
    return stage1_xrt_zgc_internal_collect(heap, true)
}

// ---------------------------------------------------------------- observers / stats

function stage1_xrt_zgc_phase(heap: Stage1XrtZgcHeap) -> integer {
    return heap.phase
}

function stage1_xrt_zgc_pending_mark(heap: Stage1XrtZgcHeap) -> integer {
    return heap.mark_worklist.length()
}

function stage1_xrt_zgc_last_cycle(heap: Stage1XrtZgcHeap) -> Stage1XrtZgcCycleStats {
    let c = heap.last_cycle
    return Stage1XrtZgcCycleStats(
        minor: c.minor,
        mark_color: c.mark_color,
        pauses: c.pauses,
        marked_objects: c.marked_objects,
        marked_bytes: c.marked_bytes,
        relocation_set_regions: c.relocation_set_regions,
        relocated_objects: c.relocated_objects,
        relocated_bytes: c.relocated_bytes,
        promoted_objects: c.promoted_objects,
        promoted_bytes: c.promoted_bytes,
        remapped_refs: c.remapped_refs,
        barrier_fast: c.barrier_fast,
        barrier_slow: c.barrier_slow,
        freed_regions: c.freed_regions,
        swept_objects: c.swept_objects,
        swept_bytes: c.swept_bytes,
        live_objects: c.live_objects,
        live_bytes: c.live_bytes,
        remembered_entries: c.remembered_entries,
        cycles: c.cycles,
        minor_cycles: c.minor_cycles,
        major_cycles: c.major_cycles)
}

function stage1_xrt_zgc_stats(heap: Stage1XrtZgcHeap) -> Stage1XrtZgcStats {
    let mutable free_regions = 0
    let mutable active_regions = 0
    let mutable relocation_set_regions = 0
    let mutable evacuated_regions = 0
    let mutable young_regions = 0
    let mutable old_regions = 0
    let mutable capacity_bytes = 0
    let mutable marked_live_bytes = 0
    let region_count = heap.regions.length()
    let mutable ri = 0
    while ri < region_count {
        let region = heap.regions[ri]
        if region.state == STAGE1_XRT_ZGC_REGION_FREE then {
            free_regions += 1
        } else {
            capacity_bytes += region.capacity
            marked_live_bytes += region.live_bytes
            if region.state == STAGE1_XRT_ZGC_REGION_ACTIVE then {
                active_regions += 1
            } else if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
                relocation_set_regions += 1
            } else if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
                evacuated_regions += 1
            }
            if region.generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
                young_regions += 1
            } else if region.generation == STAGE1_XRT_ZGC_GEN_OLD then {
                old_regions += 1
            }
        }
        ri += 1
    }
    return Stage1XrtZgcStats(
        phase: heap.phase,
        allocations: heap.allocations,
        collections: heap.collections,
        minor_collections: heap.minor_collections,
        major_collections: heap.major_collections,
        live_objects: heap.live_objects,
        forwarded_stubs: heap.forwarded_objects,
        free_slots: heap.free_slots,
        slots: heap.objects.length(),
        live_bytes: heap.live_bytes,
        marked_live_bytes: marked_live_bytes,
        capacity_bytes: capacity_bytes,
        regions: region_count,
        free_regions: free_regions,
        active_regions: active_regions,
        relocation_set_regions: relocation_set_regions,
        evacuated_regions: evacuated_regions,
        young_regions: young_regions,
        old_regions: old_regions,
        peak_live_objects: heap.peak_live_objects,
        peak_live_bytes: heap.peak_live_bytes,
        relocated_objects_total: heap.relocated_objects_total,
        relocated_bytes_total: heap.relocated_bytes_total,
        promoted_objects_total: heap.promoted_objects_total,
        promoted_bytes_total: heap.promoted_bytes_total,
        remapped_refs_total: heap.remapped_refs_total,
        barrier_fast_total: heap.barrier_fast_total,
        barrier_slow_total: heap.barrier_slow_total,
        freed_regions_total: heap.freed_regions_total,
        swept_objects_total: heap.swept_objects_total,
        swept_bytes_total: heap.swept_bytes_total,
        remembered_entries: heap.remembered.length(),
        cycle_mark_color: heap.cycle_mark_color,
        next_mark_color: heap.next_mark_color,
        cycle_serial: heap.cycle_serial,
        mark_pending: heap.mark_worklist.length(),
        remap_complete: heap.remap_complete)
}

// ---------------------------------------------------------------- verify

function stage1_xrt_zgc_verify(heap: Stage1XrtZgcHeap) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_zgc_internal_validate_config(heap.config) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if heap.phase < STAGE1_XRT_ZGC_PHASE_IDLE or heap.phase > STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: invalid phase " + string(heap.phase)))
    }
    let active_cycle = heap.phase != STAGE1_XRT_ZGC_PHASE_IDLE
    let forwarded_allowed = heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING or heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING
    if not stage1_xrt_zgc_internal_valid_color(heap.cycle_mark_color) then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: invalid cycle_mark_color " + string(heap.cycle_mark_color)))
    }
    if not stage1_xrt_zgc_internal_valid_color(heap.next_mark_color) then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: invalid next_mark_color " + string(heap.next_mark_color)))
    }
    if active_cycle then {
        if heap.next_mark_color != heap.cycle_mark_color then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: next_mark_color differs from cycle_mark_color during active cycle"))
        }
        if heap.cycle_serial != heap.collections + 1 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: cycle_serial " + string(heap.cycle_serial) + " does not match collections + 1"))
        }
    } else {
        if heap.next_mark_color == heap.cycle_mark_color then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: mark color was not flipped after the cycle"))
        }
        if heap.cycle_serial != heap.collections then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: cycle_serial " + string(heap.cycle_serial) + " does not match collections " + string(heap.collections)))
        }
    }
    if heap.last_cycle.cycles != heap.collections then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: last_cycle.cycles " + string(heap.last_cycle.cycles)
                + " does not match collections " + string(heap.collections)))
    }
    let slot_count = heap.objects.length()
    if slot_count != heap.allocations + heap.relocated_objects_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: slots " + string(slot_count) + " does not match allocations + relocated_objects_total "
                + string(heap.allocations + heap.relocated_objects_total)))
    }
    let region_count = heap.regions.length()
    if region_count > heap.config.max_regions then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: region count " + string(region_count) + " exceeds max_regions " + string(heap.config.max_regions)))
    }
    // Region metadata checks and expected accounting arrays.
    let mutable expected_used: [integer] = []
    let mutable expected_live: [integer] = []
    let mutable large_counts: [integer] = []
    let mutable free_regions = 0
    let mutable ri = 0
    while ri < region_count {
        expected_used.push(0)
        expected_live.push(0)
        large_counts.push(0)
        let region = heap.regions[ri]
        if region.id != ri then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: region at index " + string(ri) + " has id " + string(region.id)))
        }
        if region.state == STAGE1_XRT_ZGC_REGION_FREE then {
            free_regions += 1
            if region.kind != 0 or region.capacity != 0 or region.used != 0 or region.live_bytes != 0 or region.generation != 0 or region.cursor != 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: free region " + string(ri) + " has non-zero metadata"))
            }
        } else {
            if region.state != STAGE1_XRT_ZGC_REGION_ACTIVE and region.state != STAGE1_XRT_ZGC_REGION_RELOCATION_SET and region.state != STAGE1_XRT_ZGC_REGION_EVACUATED then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " has invalid state " + string(region.state)))
            }
            if region.kind != STAGE1_XRT_ZGC_REGION_SMALL and region.kind != STAGE1_XRT_ZGC_REGION_MEDIUM and region.kind != STAGE1_XRT_ZGC_REGION_LARGE then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " has invalid kind " + string(region.kind)))
            }
            if region.generation != STAGE1_XRT_ZGC_GEN_YOUNG and region.generation != STAGE1_XRT_ZGC_GEN_OLD then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " has invalid generation " + string(region.generation)))
            }
            if region.capacity < 1 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " has non-positive capacity"))
            }
            if region.kind == STAGE1_XRT_ZGC_REGION_SMALL and region.capacity != heap.config.small_region_bytes then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: small region " + string(ri) + " capacity " + string(region.capacity) + " does not match config"))
            }
            if region.kind == STAGE1_XRT_ZGC_REGION_MEDIUM and region.capacity != heap.config.medium_region_bytes then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: medium region " + string(ri) + " capacity " + string(region.capacity) + " does not match config"))
            }
            if region.kind == STAGE1_XRT_ZGC_REGION_LARGE then {
                if region.capacity % heap.config.large_alignment_bytes != 0 or region.capacity < heap.config.large_alignment_bytes then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: large region " + string(ri) + " capacity " + string(region.capacity)
                            + " is not aligned to " + string(heap.config.large_alignment_bytes)))
                }
            }
            if region.used < 0 or region.live_bytes < 0 or region.cursor < 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " has negative accounting"))
            }
            if region.cursor > region.capacity then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " cursor " + string(region.cursor)
                        + " exceeds capacity " + string(region.capacity)))
            }
            if region.used > region.cursor then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " used " + string(region.used)
                        + " exceeds cursor " + string(region.cursor)))
            }
            if region.live_bytes > region.used then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " live_bytes " + string(region.live_bytes)
                        + " exceeds used " + string(region.used)))
            }
            if region.state == STAGE1_XRT_ZGC_REGION_RELOCATION_SET then {
                if heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATION_SET and heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATING then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: relocation-set region " + string(ri) + " outside relocation phase"))
                }
                if region.live_bytes <= 0 then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: relocation-set region " + string(ri) + " has no live bytes"))
                }
            }
            if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
                if heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATION_SET and heap.phase != STAGE1_XRT_ZGC_PHASE_RELOCATING and heap.phase != STAGE1_XRT_ZGC_PHASE_REMAPPING then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: evacuated region " + string(ri) + " outside relocation/remap phase"))
                }
                if region.live_bytes != 0 then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: evacuated region " + string(ri) + " has live bytes"))
                }
            }
            if active_cycle and heap.cycle_minor and region.generation == STAGE1_XRT_ZGC_GEN_OLD then {
                if region.state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: old region " + string(ri) + " was modified during a minor cycle"))
                }
            }
        }
        ri += 1
    }
    // Object-table checks.
    let mutable resident_count = 0
    let mutable forwarded_count = 0
    let mutable free_count = 0
    let mutable live_bytes_sum = 0
    let mutable oi = 0
    while oi < slot_count {
        let obj = heap.objects[oi]
        if obj.free then {
            free_count += 1
            if obj.kind != 0 or obj.size != 0 or obj.region != -1 or obj.generation != 0 or obj.age != 0 or obj.birth_cycle != 0 or obj.payload.length() != 0 or obj.mark or obj.forwarded or obj.forward_ref != 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: free object slot " + string(oi) + " has non-zero metadata"))
            }
            oi += 1
            continue
        }
        if obj.kind < STAGE1_XRT_ZGC_KIND_BYTES or obj.kind > STAGE1_XRT_ZGC_KIND_REFS then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has invalid kind " + string(obj.kind)))
        }
        if obj.size < 0 or obj.size > STAGE1_XRT_ZGC_MAX_OBJECT_BYTES then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has invalid size " + string(obj.size)))
        }
        if obj.payload.length() != obj.size then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " payload length " + string(obj.payload.length())
                    + " does not match size " + string(obj.size)))
        }
        if obj.region < 0 or obj.region >= region_count then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has out-of-range region " + string(obj.region)))
        }
        let region = heap.regions[obj.region]
        if region.state == STAGE1_XRT_ZGC_REGION_FREE then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " lives in free region " + string(obj.region)))
        }
        if obj.generation != STAGE1_XRT_ZGC_GEN_YOUNG and obj.generation != STAGE1_XRT_ZGC_GEN_OLD then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has invalid generation " + string(obj.generation)))
        }
        if region.generation != obj.generation then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " generation " + string(obj.generation)
                    + " does not match region " + string(obj.region) + " generation " + string(region.generation)))
        }
        if obj.age < 0 or obj.age > 1048576 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has invalid age " + string(obj.age)))
        }
        if obj.generation == STAGE1_XRT_ZGC_GEN_YOUNG and obj.age >= heap.config.promotion_age then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: young object " + string(oi) + " has age " + string(obj.age)
                    + " >= promotion_age " + string(heap.config.promotion_age)))
        }
        if obj.generation == STAGE1_XRT_ZGC_GEN_OLD and obj.age < heap.config.promotion_age then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: old object " + string(oi) + " has age " + string(obj.age)
                    + " < promotion_age " + string(heap.config.promotion_age)))
        }
        if obj.birth_cycle < 0 or obj.birth_cycle > heap.cycle_serial then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " has invalid birth_cycle " + string(obj.birth_cycle)))
        }
        let footprint = stage1_xrt_zgc_internal_footprint(obj.kind, obj.size)
        let cls = stage1_xrt_zgc_internal_class_for_footprint(heap, footprint)
        if cls != region.kind then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " size class " + string(cls)
                    + " does not match region " + string(obj.region) + " kind " + string(region.kind)))
        }
        if region.kind == STAGE1_XRT_ZGC_REGION_LARGE then {
            large_counts[obj.region] += 1
        }
        if obj.forwarded then {
            if not forwarded_allowed then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " exists outside relocation/remap"))
            }
            forwarded_count += 1
            if obj.forward_ref <= 0 or (obj.forward_ref & STAGE1_XRT_ZGC_COLOR_MASK) != STAGE1_XRT_ZGC_COLOR_REMAPPED then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " has invalid forward_ref"))
            }
            let fid = (obj.forward_ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
            if fid < 0 or fid >= slot_count then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " target id " + string(fid) + " is out of range"))
            }
            let target = heap.objects[fid]
            if target.free or target.forwarded then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " target " + string(fid) + " is free or forwarded"))
            }
            if target.region == obj.region then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " target " + string(fid) + " is in the same region"))
            }
            let target_region = heap.regions[target.region]
            if target_region.state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " target region " + string(target.region) + " is not active"))
            }
            if obj.generation == STAGE1_XRT_ZGC_GEN_OLD and target.generation != STAGE1_XRT_ZGC_GEN_OLD then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded old object " + string(oi) + " points to non-old target " + string(fid)))
            }
            if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: forwarded object " + string(oi) + " target " + string(fid) + " is not live"))
            }
            oi += 1
            continue
        }
        // Resident object.
        resident_count += 1
        live_bytes_sum += footprint
        expected_used[obj.region] += footprint
        let obj_live = stage1_xrt_zgc_internal_live_for_cycle(heap, obj)
        if obj_live then {
            expected_live[obj.region] += footprint
        }
        if not active_cycle and obj.mark then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: object " + string(oi) + " still has its mark bit set in idle phase"))
        }
        if active_cycle and heap.cycle_minor and obj.generation == STAGE1_XRT_ZGC_GEN_OLD and obj.mark then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: old object " + string(oi) + " is marked during a minor cycle"))
        }
        if region.state == STAGE1_XRT_ZGC_REGION_EVACUATED and obj_live then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: live object " + string(oi) + " is resident in evacuated region " + string(obj.region)))
        }
        if active_cycle and heap.cycle_minor and obj.generation == STAGE1_XRT_ZGC_GEN_OLD and region.state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: old object " + string(oi) + " is in a non-active region during a minor cycle"))
        }
        if obj.kind == STAGE1_XRT_ZGC_KIND_BYTES then {
            let mutable bi = 0
            while bi < obj.size {
                let bv = obj.payload[bi]
                if bv < 0 or bv > 255 then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: object " + string(oi) + " byte " + string(bi) + " is outside 0..255"))
                }
                bi += 1
            }
        }
        if obj.kind == STAGE1_XRT_ZGC_KIND_REFS then {
            let mutable field = 0
            while field < obj.size {
                let ref = obj.payload[field]
                if ref != STAGE1_XRT_ZGC_NULL_REF then {
                    let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
                    if ref < 0 or color_value == STAGE1_XRT_ZGC_COLOR_BAD then {
                        return Result.error(problem: stage1_xrt_zgc_internal_error(
                            "verify: object " + string(oi) + " field " + string(field)
                                + " has an invalid reference " + string(ref)))
                    }
                    let tid = (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
                    if tid < 0 or tid >= slot_count then {
                        return Result.error(problem: stage1_xrt_zgc_internal_error(
                            "verify: object " + string(oi) + " field " + string(field)
                                + " target id " + string(tid) + " is out of range"))
                    }
                    let target = heap.objects[tid]
                    if target.free then {
                        return Result.error(problem: stage1_xrt_zgc_internal_error(
                            "verify: object " + string(oi) + " field " + string(field)
                                + " points to free object " + string(tid)))
                    }
                    if target.forwarded then {
                        if not forwarded_allowed then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: object " + string(oi) + " field " + string(field)
                                    + " points to forwarded object " + string(tid) + " outside relocation"))
                        }
                        let fid = (target.forward_ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
                        if fid < 0 or fid >= slot_count then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: forwarded target " + string(tid) + " has out-of-range forward id"))
                        }
                        let fobj = heap.objects[fid]
                        if fobj.free or fobj.forwarded then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: forwarded target " + string(tid) + " does not resolve to a resident object"))
                        }
                        if obj_live and not stage1_xrt_zgc_internal_live_for_cycle(heap, fobj) then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: live object " + string(oi) + " field " + string(field)
                                    + " points to dead forwarded target " + string(tid)))
                        }
                    } else {
                        let target_region = heap.regions[target.region]
                        if target_region.state == STAGE1_XRT_ZGC_REGION_EVACUATED and obj_live then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: live object " + string(oi) + " field " + string(field)
                                    + " points to object " + string(tid) + " in an evacuated region"))
                        }
                        if obj_live then {
                            if not active_cycle then {
                                if target_region.state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
                                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                                        "verify: idle object " + string(oi) + " field " + string(field)
                                            + " target region is not active"))
                                }
                            } else if heap.phase != STAGE1_XRT_ZGC_PHASE_MARKING then {
                                if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
                                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                                        "verify: live object " + string(oi) + " field " + string(field)
                                            + " points to unreachable object " + string(tid)))
                                }
                            }
                        }
                        if not active_cycle and color_value != STAGE1_XRT_ZGC_COLOR_REMAPPED then {
                            return Result.error(problem: stage1_xrt_zgc_internal_error(
                                "verify: idle object " + string(oi) + " field " + string(field)
                                    + " is not remapped"))
                        }
                    }
                }
                field += 1
            }
        }
        oi += 1
    }
    // Compare region accounting with the object scan and check large-region exclusivity.
    ri = 0
    while ri < region_count {
        let region = heap.regions[ri]
        if large_counts[ri] > 1 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: large region " + string(ri) + " contains " + string(large_counts[ri]) + " objects"))
        }
        if region.state == STAGE1_XRT_ZGC_REGION_FREE then {
            if expected_used[ri] != 0 or expected_live[ri] != 0 then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: free region " + string(ri) + " has live objects"))
            }
        } else {
            if region.used != expected_used[ri] then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " used " + string(region.used)
                        + " does not match scanned " + string(expected_used[ri])))
            }
            if region.live_bytes != expected_live[ri] then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: region " + string(ri) + " live_bytes " + string(region.live_bytes)
                        + " does not match scanned " + string(expected_live[ri])))
            }
        }
        ri += 1
    }
    // Root checks.
    let root_count = heap.roots.length()
    let mutable root_index = 0
    while root_index < root_count {
        let ref = heap.roots[root_index]
        if ref == STAGE1_XRT_ZGC_NULL_REF then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: root " + string(root_index) + " is null"))
        }
        let color_value = ref & STAGE1_XRT_ZGC_COLOR_MASK
        if ref < 0 or color_value == STAGE1_XRT_ZGC_COLOR_BAD then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: root " + string(root_index) + " has an invalid reference"))
        }
        let tid = (ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
        if tid < 0 or tid >= slot_count then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: root " + string(root_index) + " target id " + string(tid) + " is out of range"))
        }
        let target = heap.objects[tid]
        if target.free then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: root " + string(root_index) + " points to free object " + string(tid)))
        }
        if target.forwarded then {
            if not forwarded_allowed then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: root " + string(root_index) + " points to forwarded object outside relocation"))
            }
            let fid = (target.forward_ref >> STAGE1_XRT_ZGC_REF_TAG_BITS) - 1
            if fid < 0 or fid >= slot_count then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: root " + string(root_index) + " forwarded target is out of range"))
            }
            let fobj = heap.objects[fid]
            if fobj.free or fobj.forwarded or not stage1_xrt_zgc_internal_live_for_cycle(heap, fobj) then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: root " + string(root_index) + " forwarded target is not live"))
            }
        } else {
            let target_region = heap.regions[target.region]
            if target_region.state == STAGE1_XRT_ZGC_REGION_EVACUATED then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: root " + string(root_index) + " points to object " + string(tid) + " in an evacuated region"))
            }
            if not active_cycle then {
                if color_value != STAGE1_XRT_ZGC_COLOR_REMAPPED then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: idle root " + string(root_index) + " is not remapped"))
                }
                if target_region.state != STAGE1_XRT_ZGC_REGION_ACTIVE then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: idle root " + string(root_index) + " target region is not active"))
                }
            } else if heap.phase != STAGE1_XRT_ZGC_PHASE_MARKING then {
                if not stage1_xrt_zgc_internal_live_for_cycle(heap, target) then {
                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                        "verify: root " + string(root_index) + " points to unreachable object " + string(tid)))
                }
            }
        }
        root_index += 1
    }
    // Remembered-set checks (structural always; exact old->young completeness in IDLE).
    let remembered_count = heap.remembered.length()
    let mutable mi = 0
    while mi < remembered_count {
        let entry = heap.remembered[mi]
        if entry.owner < 0 or entry.owner >= slot_count then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " owner " + string(entry.owner) + " is out of range"))
        }
        let owner = heap.objects[entry.owner]
        if owner.free or owner.forwarded or owner.generation != STAGE1_XRT_ZGC_GEN_OLD then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " owner " + string(entry.owner) + " is not a live old object"))
        }
        if owner.kind != STAGE1_XRT_ZGC_KIND_REFS or entry.field < 0 or entry.field >= owner.size then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " field " + string(entry.field) + " is out of range"))
        }
        let ref = owner.payload[entry.field]
        if ref == STAGE1_XRT_ZGC_NULL_REF then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " field is null"))
        }
        let tid = stage1_xrt_zgc_decode(ref)
        if tid < 0 or tid >= slot_count then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " target id is out of range"))
        }
        let target = heap.objects[tid]
        if target.free then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remembered entry " + string(mi) + " points to free object " + string(tid)))
        }
        if target.forwarded then {
            if not forwarded_allowed then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: remembered entry " + string(mi) + " points to forwarded object outside relocation"))
            }
        } else if not active_cycle then {
            if target.generation != STAGE1_XRT_ZGC_GEN_YOUNG then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: idle remembered entry " + string(mi) + " does not point to a young object"))
            }
        }
        let mutable prev = 0
        while prev < mi {
            let other = heap.remembered[prev]
            if other.owner == entry.owner and other.field == entry.field then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: duplicate remembered entry owner " + string(entry.owner) + " field " + string(entry.field)))
            }
            prev += 1
        }
        mi += 1
    }
    if not active_cycle then {
        let mutable owner_id = 0
        while owner_id < slot_count {
            let owner = heap.objects[owner_id]
            if not owner.free and not owner.forwarded and owner.generation == STAGE1_XRT_ZGC_GEN_OLD and owner.kind == STAGE1_XRT_ZGC_KIND_REFS then {
                let mutable field = 0
                while field < owner.size {
                    let ref = owner.payload[field]
                    if ref != STAGE1_XRT_ZGC_NULL_REF then {
                        let tid = stage1_xrt_zgc_decode(ref)
                        if tid >= 0 and tid < slot_count then {
                            let target = heap.objects[tid]
                            if not target.free and not target.forwarded and target.generation == STAGE1_XRT_ZGC_GEN_YOUNG then {
                                if not stage1_xrt_zgc_is_remembered(heap, owner_id, field) then {
                                    return Result.error(problem: stage1_xrt_zgc_internal_error(
                                        "verify: missing remembered entry owner " + string(owner_id)
                                            + " field " + string(field)))
                                }
                            }
                        }
                    }
                    field += 1
                }
            }
            owner_id += 1
        }
    }
    // Counter / statistics invariants.
    if heap.live_objects != resident_count then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: live_objects " + string(heap.live_objects) + " does not match scanned " + string(resident_count)))
    }
    if heap.live_bytes != live_bytes_sum then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: live_bytes " + string(heap.live_bytes) + " does not match scanned " + string(live_bytes_sum)))
    }
    if heap.forwarded_objects != forwarded_count then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: forwarded_objects " + string(heap.forwarded_objects) + " does not match scanned " + string(forwarded_count)))
    }
    if heap.free_slots != free_count then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: free_slots " + string(heap.free_slots) + " does not match scanned " + string(free_count)))
    }
    if resident_count + forwarded_count + free_count != slot_count then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: slot classification does not sum to slots"))
    }
    if heap.free_slots != heap.swept_objects_total + heap.forwarded_freed_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: free_slots " + string(heap.free_slots) + " does not match swept + forwarded_freed "
                + string(heap.swept_objects_total + heap.forwarded_freed_total)))
    }
    if heap.collections != heap.minor_collections + heap.major_collections then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: collections does not match minor + major collections"))
    }
    if heap.peak_live_objects < heap.live_objects then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: peak_live_objects is below live_objects"))
    }
    if heap.peak_live_bytes < heap.live_bytes then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: peak_live_bytes is below live_bytes"))
    }
    if heap.allocations < 0 or heap.collections < 0 or heap.minor_collections < 0 or heap.major_collections < 0 or heap.live_objects < 0 or heap.live_bytes < 0 or heap.forwarded_objects < 0 or heap.free_slots < 0 or heap.relocated_objects_total < 0 or heap.relocated_bytes_total < 0 or heap.promoted_objects_total < 0 or heap.promoted_bytes_total < 0 or heap.remapped_refs_total < 0 or heap.barrier_fast_total < 0 or heap.barrier_slow_total < 0 or heap.freed_regions_total < 0 or heap.swept_objects_total < 0 or heap.swept_bytes_total < 0 or heap.forwarded_freed_total < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: negative lifetime counter"))
    }
    if heap.promoted_objects_total > heap.relocated_objects_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: promoted_objects_total exceeds relocated_objects_total"))
    }
    if heap.promoted_bytes_total > heap.relocated_bytes_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: promoted_bytes_total exceeds relocated_bytes_total"))
    }
    if heap.cycle_barrier_fast > heap.barrier_fast_total or heap.cycle_barrier_slow > heap.barrier_slow_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle barrier counts exceed lifetime totals"))
    }
    if heap.cycle_remapped_refs > heap.remapped_refs_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle remapped_refs exceeds lifetime total"))
    }
    if heap.cycle_relocated_objects > heap.relocated_objects_total or heap.cycle_relocated_bytes > heap.relocated_bytes_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle relocation counts exceed lifetime totals"))
    }
    if heap.cycle_promoted_objects > heap.promoted_objects_total or heap.cycle_promoted_bytes > heap.promoted_bytes_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle promotion counts exceed lifetime totals"))
    }
    if heap.cycle_swept_objects > heap.swept_objects_total or heap.cycle_swept_bytes > heap.swept_bytes_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle sweep counts exceed lifetime totals"))
    }
    if heap.cycle_freed_regions > heap.freed_regions_total then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle freed_regions exceeds lifetime total"))
    }
    if heap.cycle_promoted_objects > heap.cycle_relocated_objects then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: cycle promoted_objects exceeds cycle relocated_objects"))
    }
    if heap.cycle_marked_objects < 0 or heap.cycle_marked_bytes < 0 or heap.cycle_pauses < 0 then {
        return Result.error(problem: stage1_xrt_zgc_internal_error(
            "verify: negative cycle counter"))
    }
    // Phase-specific checks.
    if heap.phase == STAGE1_XRT_ZGC_PHASE_IDLE then {
        if forwarded_count != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: idle heap contains forwarded stubs"))
        }
        if heap.mark_worklist.length() != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: idle heap has pending mark work"))
        }
        if heap.remap_complete then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: idle heap reports incomplete-cycle remap_complete"))
        }
    } else if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKING then {
        if forwarded_count != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: marking phase contains forwarded stubs"))
        }
        if heap.remap_complete then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: marking phase reports remap_complete"))
        }
        let pending = heap.mark_worklist.length()
        let mutable wi = 0
        while wi < pending {
            let id = heap.mark_worklist[wi]
            if id < 0 or id >= slot_count then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: mark worklist id " + string(id) + " is out of range"))
            }
            let obj = heap.objects[id]
            if obj.free or obj.forwarded or not obj.mark then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: mark worklist id " + string(id) + " is not a marked resident object"))
            }
            if not stage1_xrt_zgc_internal_collected_generation(heap, obj) then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: mark worklist id " + string(id) + " is not in the collected generation"))
            }
            wi += 1
        }
    } else if heap.phase == STAGE1_XRT_ZGC_PHASE_MARKED then {
        if forwarded_count != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: marked phase contains forwarded stubs"))
        }
        if heap.mark_worklist.length() != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: marked phase still has pending mark work"))
        }
        if heap.remap_complete then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: marked phase reports remap_complete"))
        }
    } else if heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATION_SET then {
        if forwarded_count != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: relocation-set phase contains forwarded stubs"))
        }
        if heap.mark_worklist.length() != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: relocation-set phase has pending mark work"))
        }
    } else if heap.phase == STAGE1_XRT_ZGC_PHASE_RELOCATING then {
        if heap.mark_worklist.length() != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: relocating phase has pending mark work"))
        }
        if heap.remap_complete then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: relocating phase reports remap_complete"))
        }
    } else if heap.phase == STAGE1_XRT_ZGC_PHASE_REMAPPING then {
        if heap.mark_worklist.length() != 0 then {
            return Result.error(problem: stage1_xrt_zgc_internal_error(
                "verify: remapping phase has pending mark work"))
        }
        if heap.remap_complete then {
            if heap.remap_root_cursor < heap.roots.length() or heap.remap_object_cursor < heap.objects.length() then {
                return Result.error(problem: stage1_xrt_zgc_internal_error(
                    "verify: remap_complete is set before cursors reached the end"))
            }
        }
    }
    return Result.ok(value: ())
}


