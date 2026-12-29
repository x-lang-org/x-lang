// X stage1 runtime-core pure-X LXR-style garbage collector prototype
// (module stage1_xrt_lxr)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// simulation of the LXR collector ("Low-Latency, High-Throughput Garbage
// Collection", Zhao, Blackburn, McKinley, PLDI 2022).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is
// only exercised by `compiler/stage1/tests/xrt_lxr_smoke.x`.  It is separate
// from the simple mark-sweep baseline (`stage1_xrt_alloc.x`) and the
// ZGC-style prototype (`stage1_xrt_zgc.x`).
//
// Design constraints:
//   - Pure X source only (no C changes, no third-party dependencies).  The
//     only import is `stage1_xrt`, used for the shared `Stage1XrtError` type.
//   - Deterministic: no threads, clocks, randomness, hash maps, locale, or
//     iteration-order dependence.  "Concurrent" phases are explicit step
//     functions whose progress is bounded by caller-supplied work counts;
//     work queues, allocation cursors, pool order, sweep order, and
//     coalescing order are fixed.
//   - Modeled bytes vs real memory: every block size, line size, object
//     footprint, and byte counter is a *modeled* byte count.  The real
//     storage is ordinary X lists of records and integers, which consume far
//     more real memory than the modeled numbers.  Heap growth is bounded by
//     the configured `max_blocks`; exhaustion returns a typed OOM error.
//   - No panics for API misuse: invalid operations, references, sizes,
//     kinds, indices, phases, and OOM return `Result.error` with
//     deterministic `Stage1XrtError` messages.  Memory exhaustion of the
//     backing X lists themselves is not recoverable.
//
// LXR concepts modeled:
//   - Hierarchical Immix heap: 32 KiB blocks (BLOCK_BYTES = 32768), each
//     divided into 128 lines of 256 bytes (LINES_PER_BLOCK = 128,
//     LINE_BYTES = 256).  Thread-local bump allocation is simulated by one
//     deterministic heap allocator with a current block cursor.  Objects
//     pack into lines and may straddle lines but never blocks.  Blocks have
//     per-line liveness counts (line_live; zero means the line is free) and
//     per-line reuse generation counters (line_gen).  Global free-block and
//     partially-free-block pools are maintained; allocation reuses partial
//     blocks by scanning for contiguous free lines and skipping live lines,
//     then free blocks, then fresh blocks up to `max_blocks`.
//   - Large objects: objects whose modeled footprint exceeds
//     LARGE_OBJECT_THRESHOLD (16 KiB, half a block, following the paper) use
//     a separate large-object path: they own dedicated blocks
//     (`block_span = ceil(footprint / BLOCK_BYTES)`), are not line-managed
//     (their blocks have state BLOCK_LARGE and zero line_live), and are
//     never defragmentation candidates.  Freed large blocks return to the
//     normal free-block pool.
//   - Object table / side metadata: object ids are table indices (never
//     reused).  Each object records kind (bytes/words/refs), payload size,
//     modeled footprint (16-byte header + payload bytes, no alignment
//     padding), payload words/bytes, placement (block, start line, start
//     offset, line span, block span, large block list), birth epoch, and
//     trace/forwarding flags.  Reference fields are the payload entries of
//     KIND_REFS objects (the modeled "pointer words / ref bitmap" is "all
//     fields are pointers" for REFS and none for BYTES/WORDS).  The 2-bit
//     reference count side metadata is modeled as a separate parallel list
//     `rc_meta` (0 = free/dead, 1, 2, 3 = stuck/overflow).  Mark and scanned
//     bits for the backup trace are modeled as object fields.  The real
//     paper packs 2-bit RC entries every 16 bytes of heap; this prototype
//     keeps one 2-bit count per object instead (see simplifications).
//   - Coalescing reference counting: a field-logging write barrier captures,
//     on the first store to a reference field in an epoch, the overwritten
//     referent (`old`) and remembers the field in the object's `log_slot`
//     side metadata; subsequent stores to the same field update the logged
//     entry's `new` value instead of adding entries.  Each field-log entry
//     is (owner, field, old at epoch start, new).  At an RC pause the log is
//     coalesced: only the boundary difference old -> new matters, so many
//     writes to one field produce at most one decrement and one increment
//     (and zero if old == new).  Increments are applied before decrements
//     so an object that merely moves a reference between fields is not
//     transiently queued for reclamation.  RC saturates at 3 = stuck; stuck
//     counts ignore further increments/decrements and are never RC-freed.
//   - Implicitly dead young objects: objects allocated since the previous
//     pause (birth_epoch == current epoch) cannot have a pre-epoch referent,
//     so boundary decrements targeting them are skipped (defensively counted
//     in young_decrements_skipped_total; in the coalescing log an
//     intermediate write to a young object never becomes the epoch-start old
//     value, so this defensive counter is normally zero).  At the pause,
//     after increments and decrements are applied, every live young object
//     with RC 0 is reclaimed immediately (its lines/blocks are freed) without
//     processing decrement chains in the pause; decrements of its children
//     are queued as lazy work.  Mature RC-0 objects are queued on the lazy
//     reclamation worklist.
//   - Lazy decrement work and priorities: the deterministic work model has
//     priority (1) lazy RC work (zero-RC reclamation worklist, then lazy
//     decrement queue), then (2) SATB trace work (SATB old-value log, then
//     mark worklist).  `work_step`/`satb_step` execute bounded units in that
//     order; `lazy_step`/`drain_lazy` run lazy work alone.  `collect_rc_pause`
//     finishes any pending lazy work first (as the paper does when the next
//     epoch begins), then processes the pause.  New lazy work produced by the
//     pause is left pending for the mutator/concurrent phase.
//   - Backup SATB concurrent trace: `backup_trace_start` selects target
//     defragmentation blocks (see below), snapshots roots (marking and
//     enqueueing them), and starts the trace.  A SATB deletion barrier logs
//     the old value of every overwritten reference field into `satb_log`
//     (and `satb_step` shades those old referents, skipping any that were
//     reclaimed meanwhile).  The store barrier also shades the newly stored
//     target and maintains the remembered set, so objects reachable at the
//     final pause are not missed.  `satb_step` incrementally processes work
//     packets.  Objects may be reclaimed by RC while the trace runs: when RC
//     determines a mature object is dead and the trace has not scanned it,
//     it is immediately marked and scanned (preserving snapshot
//     reachability of its children) before its memory is reclaimed; mark
//     worklist entries that were reclaimed are skipped safely.  A trace can
//     span multiple RC pauses.  `backup_trace_finish` is the final SATB
//     pause: it drains lazy/SATB/mark work, re-scans current roots, sweeps
//     unmarked objects (cycles and stuck-RC objects), clears mark bits, and
//     optionally evacuates selected defragmentation blocks.
//   - Remembered sets and opportunistic defragmentation: before a trace,
//     blocks with occupancy below `defrag_threshold_permille` (default 50%)
//     are selected, lowest occupancy first, up to `max_defrag_blocks`.
//     During the trace, scanning and the write barrier append
//     `Stage1XrtLxrRemembered` entries (owner, field, source line reuse
//     generation, target block) for every reference into a candidate block.
//     `evacuate_defrag` copies live objects out of candidate blocks into
//     free/partial blocks, leaves forwarding pointers (old ids remain as
//     forwarded stubs), updates roots, remembered-set fields, copied
//     objects' fields, pending field-log entries, and lazy queue ids through
//     forwarding, and releases the candidate blocks to the free pool.
//     Remembered entries whose source line generation changed are stale and
//     discarded.  Evacuation requires the remembered set produced by a
//     backup trace (remset_ready).
//   - Survival-rate trigger: each RC pause observes young survival
//     (surviving young objects / explicit allocations this epoch, permille).
//     An exponential-decay predictor biased toward higher survival updates
//     with 3/4 latest + 1/4 old when the observation is above prediction,
//     else 1/4 latest + 3/4 old (integer arithmetic, truncating).  The backup
//     trace trigger fires when no trace is active, the heap has live objects
//     and at least one block, and either available blocks (free pool plus
//     uncreated capacity) are at/below `trace_free_block_trigger` or the
//     predicted survival is at/above `survival_trigger_permille`.
//   - Root reference counts: root_add/root_remove/root_pop/root_clear update
//     RC eagerly (saturating at 3) instead of using the paper's deferred
//     root snapshot + next-epoch decrement (simplification).
//
// Public API (qualified as stage1_xrt_lxr.<name>; declarations carry the
// `stage1_xrt_lxr_` prefix):
//
//   Constants:
//     BLOCK_BYTES = 32768, LINE_BYTES = 256, LINES_PER_BLOCK = 128
//     LARGE_OBJECT_THRESHOLD = 16384
//     HEADER_BYTES = 16, WORD_BYTES = 8
//     MAX_OBJECT_SIZE = 1048576 (units), MAX_OBJECT_BYTES = 8388608
//     NULL_REF = -1
//     KIND_BYTES = 1, KIND_WORDS = 2, KIND_REFS = 3
//     RC_ZERO = 0, RC_STUCK = 3
//     BLOCK_FREE = 0, BLOCK_PARTIAL = 1, BLOCK_FULL = 2,
//     BLOCK_LARGE = 3, BLOCK_DEFRAG = 4
//     DEFAULT_MAX_BLOCKS = 64, MAX_BLOCKS_LIMIT = 65536
//     DEFAULT_SURVIVAL_TRIGGER_PERMILLE = 600
//     DEFAULT_TRACE_FREE_BLOCK_TRIGGER = 2
//     DEFAULT_DEFRAG_THRESHOLD_PERMILLE = 500
//     DEFAULT_MAX_DEFRAG_BLOCKS = 4
//     DEFAULT_SURVIVAL_PREDICTION_PERMILLE = 500
//
//   Config and heap:
//     config_default() -> Stage1XrtLxrConfig
//     config_new(max_blocks, survival_trigger_permille,
//                trace_free_block_trigger, defrag_threshold_permille,
//                max_defrag_blocks, initial_survival_prediction_permille)
//       -> Result<Stage1XrtLxrConfig, Stage1XrtError>
//     heap_new() -> Stage1XrtLxrHeap
//     heap_new_with_config(config) -> Result<Stage1XrtLxrHeap, Stage1XrtError>
//
//   Allocation:
//     alloc_bytes(mutable heap, size, fill = 0) -> Result<integer, ...>
//     alloc_words(mutable heap, size, fill = 0) -> Result<integer, ...>
//     alloc_refs(mutable heap, size) -> Result<integer, ...>
//       // bytes fill must be 0..255; words fill is any integer word; refs
//       // start at NULL_REF; footprint > 16384 uses the large-object path
//
//   Observers / payload access:
//     object_info(heap, id) -> Result<Stage1XrtLxrObjectInfo, ...>
//     object_bytes(heap, id) -> Result<integer, ...>        // modeled footprint
//     block_count(heap) -> integer
//     block_info(heap, block_id) -> Result<Stage1XrtLxrBlock, ...>
//     field_log_count(heap) -> integer
//     field_log_at(heap, index) -> Option<Stage1XrtLxrFieldLog>
//     remembered_count(heap) -> integer
//     remembered_at(heap, index) -> Option<Stage1XrtLxrRemembered>
//     rc_of(heap, id) -> Result<integer, ...>               // side metadata 0..3
//     is_stuck(heap, id) -> boolean
//     is_live / is_forwarded / is_free / is_large(heap, id) -> boolean
//     resolve(heap, id) -> integer        // follow forwarding; -1 if invalid/loop; check is_live on the result
//     get_byte / set_byte / get_word / set_word (kind- and bounds-checked)
//     get_ref(heap, id, index) -> Result<integer, ...>      // no barrier
//     set_ref(mutable heap, id, index, target) -> Result<unit, ...>
//       // write barrier: field log + SATB log/shade + remembered set
//
//   Roots:
//     root_add(mutable heap, id) -> Result<unit, ...>
//     root_pop(mutable heap) -> Option<integer>
//     root_remove(mutable heap, id) -> boolean              // last matching
//     root_clear(mutable heap)
//     root_count(heap) / root_at(heap, index) / root_contains(heap, id)
//
//   RC pause, lazy work, backup trace, defrag:
//     collect_rc_pause(mutable heap)
//       -> Result<Stage1XrtLxrPauseStats, Stage1XrtError>
//     lazy_step(mutable heap, max_items = 1) -> Result<integer, ...>
//     drain_lazy(mutable heap) -> Result<integer, ...>
//     work_step(mutable heap, max_work = 1) -> Result<integer, ...>
//     satb_step(mutable heap, max_work = 1) -> Result<integer, ...>
//     select_defrag_candidates(mutable heap, max_blocks)
//       -> Result<integer, Stage1XrtError>
//     clear_defrag_candidates(mutable heap) -> Result<unit, ...>
//     backup_trace_start(mutable heap) -> Result<integer, ...>
//     backup_trace_finish(mutable heap, evacuate = true)
//       -> Result<Stage1XrtLxrTraceStats, Stage1XrtError>
//     evacuate_defrag(mutable heap) -> Result<Stage1XrtLxrEvacStats, ...>
//     backup_trace(mutable heap) -> Result<Stage1XrtLxrTraceStats, ...>
//     should_start_backup_trace(heap) -> boolean
//     maybe_backup_trace(mutable heap) -> Result<boolean, ...>
//     collect(mutable heap) -> Result<Stage1XrtLxrCollectStats, ...>
//       // full: pause, lazy drain, conditional/active backup trace
//
//   Statistics, invariants, determinism:
//     stats(heap) -> Stage1XrtLxrStats
//     verify(heap) -> Result<unit, Stage1XrtError>
//     fingerprint(heap) -> integer          // deterministic 32-bit hash
//
// Statistics equations checked by verify:
//   allocations + copies == objects.length()
//   live_objects + forwarded_stubs + rc_reclaimed + trace_reclaimed
//     == objects.length()
//   sum(footprint of all object slots) == total_allocated_bytes
//     + bytes_copied_total
//   sum(footprint of reclaimed non-forwarded slots) == rc_reclaimed_bytes
//     + trace_reclaimed_bytes
//   live_objects/live_bytes/forwarded_stubs/rc_reclaimed/trace_reclaimed and
//   large-object counts match a full table scan; block state counts match
//   block state; pools/current/defrag sets are disjoint and exhaustive; line
//   liveness matches recomputation from live objects; all live references
//   target live (non-forwarded) objects; field-log entries match current
//   field values; no live object is marked/scanned when no trace is active;
//   when field log and lazy queues are empty and no trace is active, every
//   live object's RC metadata equals min(3, incoming roots + live reference
//   fields) unless it is stuck at 3.  Stage1XrtLxrStats exposes both derived
//   snapshots (blocks/lines/live/fragmentation/stuck) and cumulative counters
//   (allocations/copies, reclaimed objects/bytes, lines/blocks freed, barriers,
//   lazy work, SATB, remembered sets, evacuation updates, survival prediction).
//   A forwarded stub may outlive the copy
//   it points to: once that copy is reclaimed the stub remains as historical
//   metadata and `resolve` returns the reclaimed slot id (check `is_live`);
//   only live references and roots are required to target live objects.
//
// Simplifications (honest scope):
//   - Sequential deterministic simulation, not real threads/atomics; no
//     concurrency races, no real concurrent mutator, no timings.  Work
//     packet priorities are modeled by deterministic queue order and
//     caller-supplied work bounds.
//   - Modeled bytes and one RC side-metadata entry per object (not 2 bits per
//     16 bytes of heap); no alignment padding, no raw addresses; object ids
//     are table indices and are never reused.  Payload lists are ordinary X
//     lists.
//   - Root RC updates are eager (not deferred root snapshots); root SATB
//     shading is eager on root_remove/pop/clear and root_add.
//   - The store barrier logs every first field write per epoch using a
//     per-field log slot (models the paper's unlogged bit); intermediate
//     writes update the entry's `new` in place instead of growing the log.
//   - SATB marks all reachable live objects (the paper's zero-RC young skip
//     is approximated by RC reclaiming zero-RC young objects at pauses and
//     RC-dead mature objects being marked+scanned before reclamation).  New
//     values written during a trace are shaded eagerly (hybrid deletion +
//     insertion barrier) in addition to the old-value SATB log, and final
//     roots are re-scanned at the final pause.
//   - Defragmentation selects normal partial blocks below the occupancy
//     threshold (current block may be selected and is deactivated); large
//     objects are never moved.  Evacuation pre-checks destination capacity
//     conservatively using free/new block capacity (worst-case line-tail
//     margin of one extra line per object) and does not partially evacuate.
//     Remembered-set source generations are per-line reuse counters; stale
//     entries are discarded.  Copied objects inherit birth_epoch and RC.
//   - No finalizers, weak references, explicit free, object resurrection,
//     class unloading, or generational promotion beyond the young/mature
//     birth-epoch distinction.  A live object queued for reclamation cannot
//     receive new references (set_ref/root_add reject it).
//   - Explicitly freed/forwarded object slots remain in the table as
//     metadata tombstones (payload cleared), so ids are never reused and
//     double-free is prevented by the live flag rather than id recycling.

module stage1_xrt_lxr

import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_LXR_BLOCK_BYTES = 32768
constant STAGE1_XRT_LXR_LINE_BYTES = 256
constant STAGE1_XRT_LXR_LINES_PER_BLOCK = 128
constant STAGE1_XRT_LXR_LARGE_OBJECT_THRESHOLD = 16384
constant STAGE1_XRT_LXR_HEADER_BYTES = 16
constant STAGE1_XRT_LXR_WORD_BYTES = 8
constant STAGE1_XRT_LXR_MAX_OBJECT_SIZE = 1048576
constant STAGE1_XRT_LXR_MAX_OBJECT_BYTES = 8388608
constant STAGE1_XRT_LXR_NULL_REF = -1

constant STAGE1_XRT_LXR_KIND_BYTES = 1
constant STAGE1_XRT_LXR_KIND_WORDS = 2
constant STAGE1_XRT_LXR_KIND_REFS = 3

constant STAGE1_XRT_LXR_RC_ZERO = 0
constant STAGE1_XRT_LXR_RC_STUCK = 3

constant STAGE1_XRT_LXR_BLOCK_FREE = 0
constant STAGE1_XRT_LXR_BLOCK_PARTIAL = 1
constant STAGE1_XRT_LXR_BLOCK_FULL = 2
constant STAGE1_XRT_LXR_BLOCK_LARGE = 3
constant STAGE1_XRT_LXR_BLOCK_DEFRAG = 4

constant STAGE1_XRT_LXR_DEFAULT_MAX_BLOCKS = 64
constant STAGE1_XRT_LXR_MAX_BLOCKS_LIMIT = 65536
constant STAGE1_XRT_LXR_DEFAULT_SURVIVAL_TRIGGER_PERMILLE = 600
constant STAGE1_XRT_LXR_DEFAULT_TRACE_FREE_BLOCK_TRIGGER = 2
constant STAGE1_XRT_LXR_DEFAULT_DEFRAG_THRESHOLD_PERMILLE = 500
constant STAGE1_XRT_LXR_DEFAULT_MAX_DEFRAG_BLOCKS = 4
constant STAGE1_XRT_LXR_DEFAULT_SURVIVAL_PREDICTION_PERMILLE = 500

// ---------------------------------------------------------------- types

record Stage1XrtLxrConfig {
    max_blocks: integer,
    survival_trigger_permille: integer,
    trace_free_block_trigger: integer,
    defrag_threshold_permille: integer,
    max_defrag_blocks: integer,
    initial_survival_prediction_permille: integer,
}

record Stage1XrtLxrObject {
    kind: integer,
    size: integer,
    footprint: integer,
    payload: [integer],
    live: boolean,
    large: boolean,
    block: integer,
    start_line: integer,
    span_lines: integer,
    start_offset: integer,
    block_span: integer,
    large_blocks: [integer],
    birth_epoch: integer,
    mark: boolean,
    scanned: boolean,
    queued: boolean,
    forwarded: boolean,
    forward_to: integer,
    trace_freed: boolean,
    log_slot: [integer],
}

record Stage1XrtLxrBlock {
    state: integer,
    line_live: [integer],
    line_gen: [integer],
    live_lines: integer,
    cursor_line: integer,
    cursor_offset: integer,
    large_object: integer,
}

record Stage1XrtLxrFieldLog {
    owner: integer,
    field: integer,
    old: integer,
    new: integer,
}

record Stage1XrtLxrSatbEntry {
    owner: integer,
    field: integer,
    old: integer,
}

record Stage1XrtLxrRemembered {
    owner: integer,
    field: integer,
    source_gen: integer,
    target_block: integer,
}

record Stage1XrtLxrPlacement {
    block: integer,
    start_line: integer,
    start_offset: integer,
    span_lines: integer,
}

record Stage1XrtLxrLargePlacement {
    blocks: [integer],
    span_blocks: integer,
}

record Stage1XrtLxrObjectInfo {
    id: integer,
    kind: integer,
    size: integer,
    footprint: integer,
    live: boolean,
    large: boolean,
    block: integer,
    start_line: integer,
    span_lines: integer,
    start_offset: integer,
    block_span: integer,
    birth_epoch: integer,
    mark: boolean,
    scanned: boolean,
    queued: boolean,
    forwarded: boolean,
    forward_to: integer,
    rc: integer,
}

record Stage1XrtLxrPauseStats {
    epoch_before: integer,
    epoch_after: integer,
    log_entries: integer,
    coalesced_fields: integer,
    coalesced_noops: integer,
    rc_increments: integer,
    rc_decrements: integer,
    young_decrements_skipped: integer,
    young_reclaimed: integer,
    young_reclaimed_bytes: integer,
    mature_queued: integer,
    lazy_processed_before: integer,
    lazy_reclaimed_before: integer,
    lazy_reclaimed_bytes_before: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    lines_freed: integer,
    blocks_freed: integer,
    live_objects: integer,
    live_bytes: integer,
    stuck_objects: integer,
    survival_observed_permille: integer,
    survival_prediction_permille: integer,
}

record Stage1XrtLxrTraceStats {
    trace_serial: integer,
    start_epoch: integer,
    end_epoch: integer,
    snapshot_roots: integer,
    satb_log_entries: integer,
    satb_log_shaded: integer,
    satb_log_skipped: integer,
    marked_objects: integer,
    scanned_objects: integer,
    mark_skipped_freed: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    reclaimed_stuck: integer,
    remembered_added: integer,
    remembered_entries: integer,
    candidates: integer,
    evacuated: boolean,
    evacuated_objects: integer,
    evacuated_bytes: integer,
    evac_blocks_freed: integer,
    evac_refs_updated: integer,
    live_objects: integer,
    live_bytes: integer,
}

record Stage1XrtLxrEvacStats {
    candidates: integer,
    objects_copied: integer,
    bytes_copied: integer,
    blocks_freed: integer,
    lines_freed: integer,
    roots_updated: integer,
    remembered_processed: integer,
    remembered_stale: integer,
    refs_updated_remset: integer,
    refs_updated_copied: integer,
    refs_updated_log: integer,
    refs_updated_roots: integer,
    live_objects: integer,
    live_bytes: integer,
}

record Stage1XrtLxrCollectStats {
    pause: Stage1XrtLxrPauseStats,
    trace_ran: boolean,
    trace: Stage1XrtLxrTraceStats,
    evac: Stage1XrtLxrEvacStats,
    lazy_processed_after: integer,
}

record Stage1XrtLxrStats {
    epoch: integer,
    collections: integer,
    traces_started: integer,
    traces_completed: integer,
    trace_active: boolean,
    allocations: integer,
    copies: integer,
    slots: integer,
    live_objects: integer,
    forwarded_stubs: integer,
    rc_reclaimed: integer,
    trace_reclaimed: integer,
    live_bytes: integer,
    rc_reclaimed_bytes: integer,
    trace_reclaimed_bytes: integer,
    total_allocated_bytes: integer,
    bytes_copied_total: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    live_large_objects: integer,
    live_large_bytes: integer,
    blocks_total: integer,
    blocks_free: integer,
    blocks_partial: integer,
    blocks_full: integer,
    blocks_large: integer,
    blocks_defrag: integer,
    free_block_pool: integer,
    partial_block_pool: integer,
    current_block: integer,
    peak_blocks: integer,
    blocks_created_total: integer,
    partial_reuses: integer,
    free_block_reuses: integer,
    normal_lines_total: integer,
    live_lines: integer,
    free_lines: integer,
    fragmentation_permille: integer,
    stuck_objects: integer,
    field_log_entries: integer,
    lazy_decrement_pending: integer,
    lazy_reclaim_pending: integer,
    remembered_entries: integer,
    defrag_candidates: integer,
    satb_log_pending: integer,
    mark_queue_pending: integer,
    roots: integer,
    rc_increments_total: integer,
    rc_decrements_total: integer,
    rc_stuck_transitions_total: integer,
    barrier_writes: integer,
    barrier_coalesced_writes: integer,
    barrier_noops: integer,
    coalesced_noops_total: integer,
    young_decrements_skipped_total: integer,
    young_reclaimed_total: integer,
    lazy_items_processed_total: integer,
    lazy_reclaimed_total: integer,
    satb_marked_total: integer,
    satb_scanned_total: integer,
    satb_log_shaded_total: integer,
    satb_log_skipped_total: integer,
    mark_skipped_freed_total: integer,
    remembered_added_total: integer,
    objects_copied_total: integer,
    evacuations: integer,
    survival_prediction_permille: integer,
    last_survival_permille: integer,
    blocks_freed_total: integer,
    lines_freed_total: integer,
    trace_reclaimed_stuck_total: integer,
    young_reclaimed_bytes_total: integer,
    lazy_reclaimed_bytes_total: integer,
    field_log_processed_total: integer,
    satb_log_appended_total: integer,
    satb_log_processed_total: integer,
    satb_marked_on_reclaim_total: integer,
    satb_scanned_on_reclaim_total: integer,
    remembered_stale_total: integer,
    refs_updated_roots_total: integer,
    refs_updated_remset_total: integer,
    refs_updated_copied_total: integer,
    refs_updated_log_total: integer,
    evac_blocks_freed_total: integer,
    evac_remembered_processed_total: integer,
    evac_remembered_stale_total: integer,
    evac_lines_freed_total: integer,
}

record Stage1XrtLxrHeap {
    config: Stage1XrtLxrConfig,
    epoch: integer,
    objects: [Stage1XrtLxrObject],
    rc_meta: [integer],
    blocks: [Stage1XrtLxrBlock],
    free_blocks: [integer],
    partial_blocks: [integer],
    current_block: integer,
    roots: [integer],
    field_log: [Stage1XrtLxrFieldLog],
    lazy_decrements: [integer],
    lazy_reclaim: [integer],
    remembered: [Stage1XrtLxrRemembered],
    defrag_blocks: [integer],
    remset_ready: boolean,
    satb_log: [Stage1XrtLxrSatbEntry],
    satb_log_cursor: integer,
    mark_queue: [integer],
    trace_active: boolean,
    trace_serial: integer,
    trace_start_epoch: integer,
    trace_cur_snapshot_roots: integer,
    trace_cur_marked_objects: integer,
    trace_cur_scanned_objects: integer,
    trace_cur_satb_entries: integer,
    trace_cur_satb_shaded: integer,
    trace_cur_satb_skipped: integer,
    trace_cur_mark_skipped_freed: integer,
    trace_cur_reclaimed_objects: integer,
    trace_cur_reclaimed_bytes: integer,
    trace_cur_reclaimed_stuck: integer,
    trace_cur_remembered_added: integer,
    survival_prediction_permille: integer,
    last_survival_permille: integer,
    epoch_allocations: integer,
    last_pause: Stage1XrtLxrPauseStats,
    last_trace: Stage1XrtLxrTraceStats,
    last_evac: Stage1XrtLxrEvacStats,
    allocations: integer,
    copies: integer,
    live_objects: integer,
    live_bytes: integer,
    live_large_objects: integer,
    live_large_bytes: integer,
    rc_reclaimed: integer,
    rc_reclaimed_bytes: integer,
    trace_reclaimed: integer,
    trace_reclaimed_bytes: integer,
    trace_reclaimed_stuck_total: integer,
    forwarded_stubs: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    total_allocated_bytes: integer,
    bytes_copied_total: integer,
    peak_blocks: integer,
    blocks_created_total: integer,
    partial_reuses: integer,
    free_block_reuses: integer,
    lines_freed_total: integer,
    blocks_freed_total: integer,
    barrier_writes: integer,
    barrier_coalesced_writes: integer,
    barrier_noops: integer,
    field_log_processed_total: integer,
    coalesced_noops_total: integer,
    rc_increments_total: integer,
    rc_decrements_total: integer,
    rc_stuck_transitions_total: integer,
    young_decrements_skipped_total: integer,
    young_reclaimed_total: integer,
    young_reclaimed_bytes_total: integer,
    lazy_items_processed_total: integer,
    lazy_reclaimed_total: integer,
    lazy_reclaimed_bytes_total: integer,
    collections: integer,
    traces_started: integer,
    traces_completed: integer,
    satb_log_appended_total: integer,
    satb_log_processed_total: integer,
    satb_log_shaded_total: integer,
    satb_log_skipped_total: integer,
    satb_marked_total: integer,
    satb_scanned_total: integer,
    satb_marked_on_reclaim_total: integer,
    satb_scanned_on_reclaim_total: integer,
    mark_skipped_freed_total: integer,
    remembered_added_total: integer,
    remembered_stale_total: integer,
    refs_updated_roots_total: integer,
    refs_updated_remset_total: integer,
    refs_updated_copied_total: integer,
    refs_updated_log_total: integer,
    evacuations: integer,
    objects_copied_total: integer,
    evac_blocks_freed_total: integer,
    evac_remembered_processed_total: integer,
    evac_remembered_stale_total: integer,
    evac_lines_freed_total: integer,
}

// ---------------------------------------------------------------- error / name helpers

function stage1_xrt_lxr_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_lxr: " + message)
}

function stage1_xrt_lxr_internal_kind_name(kind: integer) -> string {
    if kind == STAGE1_XRT_LXR_KIND_BYTES then {
        return "bytes"
    }
    if kind == STAGE1_XRT_LXR_KIND_WORDS then {
        return "words"
    }
    if kind == STAGE1_XRT_LXR_KIND_REFS then {
        return "refs"
    }
    return "unknown"
}

function stage1_xrt_lxr_internal_block_state_name(state: integer) -> string {
    if state == STAGE1_XRT_LXR_BLOCK_FREE then {
        return "free"
    }
    if state == STAGE1_XRT_LXR_BLOCK_PARTIAL then {
        return "partial"
    }
    if state == STAGE1_XRT_LXR_BLOCK_FULL then {
        return "full"
    }
    if state == STAGE1_XRT_LXR_BLOCK_LARGE then {
        return "large"
    }
    if state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
        return "defrag"
    }
    return "unknown"
}

// ---------------------------------------------------------------- empty stat records

function stage1_xrt_lxr_internal_empty_pause(epoch_value: integer) -> Stage1XrtLxrPauseStats {
    return Stage1XrtLxrPauseStats(
        epoch_before: epoch_value,
        epoch_after: epoch_value,
        log_entries: 0,
        coalesced_fields: 0,
        coalesced_noops: 0,
        rc_increments: 0,
        rc_decrements: 0,
        young_decrements_skipped: 0,
        young_reclaimed: 0,
        young_reclaimed_bytes: 0,
        mature_queued: 0,
        lazy_processed_before: 0,
        lazy_reclaimed_before: 0,
        lazy_reclaimed_bytes_before: 0,
        reclaimed_objects: 0,
        reclaimed_bytes: 0,
        lines_freed: 0,
        blocks_freed: 0,
        live_objects: 0,
        live_bytes: 0,
        stuck_objects: 0,
        survival_observed_permille: 0,
        survival_prediction_permille: 0)
}

function stage1_xrt_lxr_internal_empty_trace() -> Stage1XrtLxrTraceStats {
    return Stage1XrtLxrTraceStats(
        trace_serial: 0,
        start_epoch: 0,
        end_epoch: 0,
        snapshot_roots: 0,
        satb_log_entries: 0,
        satb_log_shaded: 0,
        satb_log_skipped: 0,
        marked_objects: 0,
        scanned_objects: 0,
        mark_skipped_freed: 0,
        reclaimed_objects: 0,
        reclaimed_bytes: 0,
        reclaimed_stuck: 0,
        remembered_added: 0,
        remembered_entries: 0,
        candidates: 0,
        evacuated: false,
        evacuated_objects: 0,
        evacuated_bytes: 0,
        evac_blocks_freed: 0,
        evac_refs_updated: 0,
        live_objects: 0,
        live_bytes: 0)
}

function stage1_xrt_lxr_internal_empty_evac() -> Stage1XrtLxrEvacStats {
    return Stage1XrtLxrEvacStats(
        candidates: 0,
        objects_copied: 0,
        bytes_copied: 0,
        blocks_freed: 0,
        lines_freed: 0,
        roots_updated: 0,
        remembered_processed: 0,
        remembered_stale: 0,
        refs_updated_remset: 0,
        refs_updated_copied: 0,
        refs_updated_log: 0,
        refs_updated_roots: 0,
        live_objects: 0,
        live_bytes: 0)
}

// ---------------------------------------------------------------- config and heap

function stage1_xrt_lxr_config_default() -> Stage1XrtLxrConfig {
    return Stage1XrtLxrConfig(
        max_blocks: STAGE1_XRT_LXR_DEFAULT_MAX_BLOCKS,
        survival_trigger_permille: STAGE1_XRT_LXR_DEFAULT_SURVIVAL_TRIGGER_PERMILLE,
        trace_free_block_trigger: STAGE1_XRT_LXR_DEFAULT_TRACE_FREE_BLOCK_TRIGGER,
        defrag_threshold_permille: STAGE1_XRT_LXR_DEFAULT_DEFRAG_THRESHOLD_PERMILLE,
        max_defrag_blocks: STAGE1_XRT_LXR_DEFAULT_MAX_DEFRAG_BLOCKS,
        initial_survival_prediction_permille: STAGE1_XRT_LXR_DEFAULT_SURVIVAL_PREDICTION_PERMILLE)
}

function stage1_xrt_lxr_internal_config_error(config: Stage1XrtLxrConfig) -> Option<Stage1XrtError> {
    if config.max_blocks < 1 or config.max_blocks > STAGE1_XRT_LXR_MAX_BLOCKS_LIMIT then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: max_blocks " + string(config.max_blocks) + " must be between 1 and "
                + string(STAGE1_XRT_LXR_MAX_BLOCKS_LIMIT)))
    }
    if config.survival_trigger_permille < 0 or config.survival_trigger_permille > 1000 then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: survival_trigger_permille " + string(config.survival_trigger_permille)
                + " must be between 0 and 1000"))
    }
    if config.trace_free_block_trigger < 0 or config.trace_free_block_trigger > config.max_blocks then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: trace_free_block_trigger " + string(config.trace_free_block_trigger)
                + " must be between 0 and max_blocks " + string(config.max_blocks)))
    }
    if config.defrag_threshold_permille < 0 or config.defrag_threshold_permille > 1000 then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: defrag_threshold_permille " + string(config.defrag_threshold_permille)
                + " must be between 0 and 1000"))
    }
    if config.max_defrag_blocks < 0 or config.max_defrag_blocks > config.max_blocks then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: max_defrag_blocks " + string(config.max_defrag_blocks)
                + " must be between 0 and max_blocks " + string(config.max_blocks)))
    }
    if config.initial_survival_prediction_permille < 0 or config.initial_survival_prediction_permille > 1000 then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "config: initial_survival_prediction_permille "
                + string(config.initial_survival_prediction_permille) + " must be between 0 and 1000"))
    }
    return Option.none
}

function stage1_xrt_lxr_config_new(max_blocks: integer, survival_trigger_permille: integer, trace_free_block_trigger: integer, defrag_threshold_permille: integer, max_defrag_blocks: integer, initial_survival_prediction_permille: integer) -> Result<Stage1XrtLxrConfig, Stage1XrtError> {
    let config = Stage1XrtLxrConfig(
        max_blocks: max_blocks,
        survival_trigger_permille: survival_trigger_permille,
        trace_free_block_trigger: trace_free_block_trigger,
        defrag_threshold_permille: defrag_threshold_permille,
        max_defrag_blocks: max_defrag_blocks,
        initial_survival_prediction_permille: initial_survival_prediction_permille)
    when stage1_xrt_lxr_internal_config_error(config) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    return Result.ok(value: config)
}

function stage1_xrt_lxr_internal_empty_heap(config: Stage1XrtLxrConfig) -> Stage1XrtLxrHeap {
    return Stage1XrtLxrHeap(
        config: config,
        epoch: 0,
        objects: [],
        rc_meta: [],
        blocks: [],
        free_blocks: [],
        partial_blocks: [],
        current_block: -1,
        roots: [],
        field_log: [],
        lazy_decrements: [],
        lazy_reclaim: [],
        remembered: [],
        defrag_blocks: [],
        remset_ready: false,
        satb_log: [],
        satb_log_cursor: 0,
        mark_queue: [],
        trace_active: false,
        trace_serial: 0,
        trace_start_epoch: 0,
        trace_cur_snapshot_roots: 0,
        trace_cur_marked_objects: 0,
        trace_cur_scanned_objects: 0,
        trace_cur_satb_entries: 0,
        trace_cur_satb_shaded: 0,
        trace_cur_satb_skipped: 0,
        trace_cur_mark_skipped_freed: 0,
        trace_cur_reclaimed_objects: 0,
        trace_cur_reclaimed_bytes: 0,
        trace_cur_reclaimed_stuck: 0,
        trace_cur_remembered_added: 0,
        survival_prediction_permille: config.initial_survival_prediction_permille,
        last_survival_permille: config.initial_survival_prediction_permille,
        epoch_allocations: 0,
        last_pause: stage1_xrt_lxr_internal_empty_pause(0),
        last_trace: stage1_xrt_lxr_internal_empty_trace(),
        last_evac: stage1_xrt_lxr_internal_empty_evac(),
        allocations: 0,
        copies: 0,
        live_objects: 0,
        live_bytes: 0,
        live_large_objects: 0,
        live_large_bytes: 0,
        rc_reclaimed: 0,
        rc_reclaimed_bytes: 0,
        trace_reclaimed: 0,
        trace_reclaimed_bytes: 0,
        trace_reclaimed_stuck_total: 0,
        forwarded_stubs: 0,
        peak_live_objects: 0,
        peak_live_bytes: 0,
        total_allocated_bytes: 0,
        bytes_copied_total: 0,
        peak_blocks: 0,
        blocks_created_total: 0,
        partial_reuses: 0,
        free_block_reuses: 0,
        lines_freed_total: 0,
        blocks_freed_total: 0,
        barrier_writes: 0,
        barrier_coalesced_writes: 0,
        barrier_noops: 0,
        field_log_processed_total: 0,
        coalesced_noops_total: 0,
        rc_increments_total: 0,
        rc_decrements_total: 0,
        rc_stuck_transitions_total: 0,
        young_decrements_skipped_total: 0,
        young_reclaimed_total: 0,
        young_reclaimed_bytes_total: 0,
        lazy_items_processed_total: 0,
        lazy_reclaimed_total: 0,
        lazy_reclaimed_bytes_total: 0,
        collections: 0,
        traces_started: 0,
        traces_completed: 0,
        satb_log_appended_total: 0,
        satb_log_processed_total: 0,
        satb_log_shaded_total: 0,
        satb_log_skipped_total: 0,
        satb_marked_total: 0,
        satb_scanned_total: 0,
        satb_marked_on_reclaim_total: 0,
        satb_scanned_on_reclaim_total: 0,
        mark_skipped_freed_total: 0,
        remembered_added_total: 0,
        remembered_stale_total: 0,
        refs_updated_roots_total: 0,
        refs_updated_remset_total: 0,
        refs_updated_copied_total: 0,
        refs_updated_log_total: 0,
        evacuations: 0,
        objects_copied_total: 0,
        evac_blocks_freed_total: 0,
        evac_remembered_processed_total: 0,
        evac_remembered_stale_total: 0,
        evac_lines_freed_total: 0)
}

function stage1_xrt_lxr_heap_new() -> Stage1XrtLxrHeap {
    return stage1_xrt_lxr_internal_empty_heap(stage1_xrt_lxr_config_default())
}

function stage1_xrt_lxr_heap_new_with_config(config: Stage1XrtLxrConfig) -> Result<Stage1XrtLxrHeap, Stage1XrtError> {
    when stage1_xrt_lxr_internal_config_error(config) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_lxr_internal_empty_heap(config))
}

// ---------------------------------------------------------------- size / object helpers

function stage1_xrt_lxr_internal_payload_bytes(kind: integer, size: integer) -> integer {
    if kind == STAGE1_XRT_LXR_KIND_BYTES then {
        return size
    }
    if kind == STAGE1_XRT_LXR_KIND_WORDS or kind == STAGE1_XRT_LXR_KIND_REFS then {
        return size * STAGE1_XRT_LXR_WORD_BYTES
    }
    return 0
}

function stage1_xrt_lxr_internal_footprint(kind: integer, size: integer) -> integer {
    return STAGE1_XRT_LXR_HEADER_BYTES + stage1_xrt_lxr_internal_payload_bytes(kind, size)
}

function stage1_xrt_lxr_internal_size_error(kind: integer, size: integer) -> Option<Stage1XrtError> {
    if size < 0 or size > STAGE1_XRT_LXR_MAX_OBJECT_SIZE then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "object size " + string(size) + " must be between 0 and "
                + string(STAGE1_XRT_LXR_MAX_OBJECT_SIZE)))
    }
    let footprint = stage1_xrt_lxr_internal_footprint(kind, size)
    if footprint > STAGE1_XRT_LXR_MAX_OBJECT_BYTES then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "object footprint " + string(footprint) + " exceeds maximum "
                + string(STAGE1_XRT_LXR_MAX_OBJECT_BYTES)))
    }
    return Option.none
}

function stage1_xrt_lxr_internal_id_error(heap: Stage1XrtLxrHeap, id: integer) -> Option<Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    return Option.none
}

function stage1_xrt_lxr_internal_live_error(heap: Stage1XrtLxrHeap, id: integer) -> Option<Stage1XrtError> {
    when stage1_xrt_lxr_internal_id_error(heap, id) is {
        Option.some(value: problem) => { return Option.some(value: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if not obj.live then {
        if obj.forwarded then {
            return Option.some(value: stage1_xrt_lxr_internal_error(
                "object " + string(id) + " is forwarded"))
        }
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "object " + string(id) + " is free"))
    }
    return Option.none
}

function stage1_xrt_lxr_internal_mutable_error(heap: Stage1XrtLxrHeap, id: integer) -> Option<Stage1XrtError> {
    when stage1_xrt_lxr_internal_live_error(heap, id) is {
        Option.some(value: problem) => { return Option.some(value: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.queued then {
        return Option.some(value: stage1_xrt_lxr_internal_error(
            "object " + string(id) + " is pending reclamation"))
    }
    return Option.none
}

function stage1_xrt_lxr_internal_kind_error(id: integer, actual: integer, expected: string) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        "object " + string(id) + " has kind " + stage1_xrt_lxr_internal_kind_name(actual)
            + ", expected " + expected)
}

function stage1_xrt_lxr_internal_index_error(id: integer, unit: string, index: integer, size: integer) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        unit + " index " + string(index) + " is out of range 0.." + string(size)
            + " for object " + string(id))
}

function stage1_xrt_lxr_internal_byte_value_error(value: integer) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        "byte value " + string(value) + " must be between 0 and 255")
}

function stage1_xrt_lxr_internal_fill_value_error(value: integer) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        "byte fill value " + string(value) + " must be between 0 and 255")
}

function stage1_xrt_lxr_internal_ref_target_error(target: integer) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        "reference target " + string(target) + " is not a live object")
}

function stage1_xrt_lxr_internal_ref_target_queued_error(target: integer) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error(
        "reference target " + string(target) + " is pending reclamation")
}

function stage1_xrt_lxr_internal_filled(count: integer, value: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(value)
        index += 1
    }
    return out
}

function stage1_xrt_lxr_internal_list_remove_first(mutable items: [integer], value: integer) -> boolean {
    let count = items.length()
    let mutable index = 0
    while index < count {
        if items[index] == value then {
            let mutable position = index
            while position < count - 1 {
                items[position] = items[position + 1]
                position += 1
            }
            items.pop()
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_lxr_internal_list_contains(items: [integer], value: integer) -> boolean {
    let count = items.length()
    let mutable index = 0
    while index < count {
        if items[index] == value then {
            return true
        }
        index += 1
    }
    return false
}

// ---------------------------------------------------------------- block helpers

function stage1_xrt_lxr_internal_block_new() -> Stage1XrtLxrBlock {
    return Stage1XrtLxrBlock(
        state: STAGE1_XRT_LXR_BLOCK_FREE,
        line_live: stage1_xrt_lxr_internal_filled(STAGE1_XRT_LXR_LINES_PER_BLOCK, 0),
        line_gen: stage1_xrt_lxr_internal_filled(STAGE1_XRT_LXR_LINES_PER_BLOCK, 0),
        live_lines: 0,
        cursor_line: 0,
        cursor_offset: 0,
        large_object: -1)
}

// First line >= start_line where `span` consecutive lines are free, or -1.
function stage1_xrt_lxr_internal_block_find_run(heap: Stage1XrtLxrHeap, block_id: integer, span: integer, start_line: integer) -> integer {
    if span <= 0 or start_line < 0 then {
        return -1
    }
    let block = heap.blocks[block_id]
    let mutable line = start_line
    while line + span <= STAGE1_XRT_LXR_LINES_PER_BLOCK {
        let mutable run = 0
        while run < span and block.line_live[line + run] == 0 {
            run += 1
        }
        if run == span then {
            return line
        }
        line += 1
    }
    return -1
}

// Refreshes a non-current, non-defrag, non-large normal block: state and pools.
function stage1_xrt_lxr_internal_block_refresh(mutable heap: Stage1XrtLxrHeap, block_id: integer) {
    let mutable block = heap.blocks[block_id]
    stage1_xrt_lxr_internal_list_remove_first(heap.free_blocks, block_id)
    stage1_xrt_lxr_internal_list_remove_first(heap.partial_blocks, block_id)
    if block.live_lines <= 0 then {
        block.state = STAGE1_XRT_LXR_BLOCK_FREE
        block.cursor_line = 0
        block.cursor_offset = 0
        heap.free_blocks.push(block_id)
    } else if block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        block.state = STAGE1_XRT_LXR_BLOCK_FULL
    } else {
        block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
        heap.partial_blocks.push(block_id)
    }
    return
}

// Moves the current block (if any) out of the active slot into the right pool.
function stage1_xrt_lxr_internal_finalize_current(mutable heap: Stage1XrtLxrHeap) {
    let block_id = heap.current_block
    if block_id < 0 then {
        return
    }
    heap.current_block = -1
    let mutable block = heap.blocks[block_id]
    if block.state == STAGE1_XRT_LXR_BLOCK_DEFRAG or block.state == STAGE1_XRT_LXR_BLOCK_LARGE then {
        return
    }
    if block.live_lines <= 0 then {
        block.state = STAGE1_XRT_LXR_BLOCK_FREE
        block.cursor_line = 0
        block.cursor_offset = 0
        heap.free_blocks.push(block_id)
    } else if block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        block.state = STAGE1_XRT_LXR_BLOCK_FULL
    } else {
        block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
        heap.partial_blocks.push(block_id)
    }
    return
}

// Applies a normal placement in `block_id` starting at (line, offset) spanning
// `span` lines and updates line metadata, cursor, and block state.  For
// offset > 0, span is 1.  For offset == 0, span = ceil(footprint / 256).
function stage1_xrt_lxr_internal_apply_placement(mutable heap: Stage1XrtLxrHeap, block_id: integer, line: integer, offset: integer, span: integer, footprint: integer) -> Stage1XrtLxrPlacement {
    let mutable block = heap.blocks[block_id]
    let mutable index = 0
    while index < span {
        let line_index = line + index
        if block.line_live[line_index] == 0 then {
            block.line_gen[line_index] += 1
            block.live_lines += 1
        }
        block.line_live[line_index] += 1
        index += 1
    }
    let last_line_offset = offset + footprint - (span - 1) * STAGE1_XRT_LXR_LINE_BYTES
    if last_line_offset >= STAGE1_XRT_LXR_LINE_BYTES then {
        block.cursor_line = line + span
        block.cursor_offset = 0
    } else {
        block.cursor_line = line + span - 1
        block.cursor_offset = last_line_offset
    }
    if block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        block.state = STAGE1_XRT_LXR_BLOCK_FULL
        if heap.current_block == block_id then {
            heap.current_block = -1
        }
    } else if heap.current_block == block_id then {
        block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
    } else if block.state == STAGE1_XRT_LXR_BLOCK_FREE then {
        block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
    }
    return Stage1XrtLxrPlacement(
        block: block_id,
        start_line: line,
        start_offset: offset,
        span_lines: span)
}

function stage1_xrt_lxr_internal_place_in_current(mutable heap: Stage1XrtLxrHeap, footprint: integer, span: integer) -> Option<Stage1XrtLxrPlacement> {
    let block_id = heap.current_block
    if block_id < 0 then {
        return Option.none
    }
    let mutable block = heap.blocks[block_id]
    if block.state == STAGE1_XRT_LXR_BLOCK_DEFRAG or block.state == STAGE1_XRT_LXR_BLOCK_LARGE then {
        heap.current_block = -1
        return Option.none
    }
    let mutable line = block.cursor_line
    let mutable offset = block.cursor_offset
    if line < 0 then {
        line = 0
    }
    if line >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        line = STAGE1_XRT_LXR_LINES_PER_BLOCK
        offset = 0
    }
    // A cursor offset in a line that has become completely free resets to the
    // line start, reclaiming the whole line for bump allocation.
    if line < STAGE1_XRT_LXR_LINES_PER_BLOCK and offset > 0 and block.line_live[line] == 0 then {
        offset = 0
        block.cursor_offset = 0
    }
    if line < STAGE1_XRT_LXR_LINES_PER_BLOCK and offset > 0 and block.line_live[line] > 0 then {
        let remaining = STAGE1_XRT_LXR_LINE_BYTES - offset
        if footprint <= remaining then {
            let placement = stage1_xrt_lxr_internal_apply_placement(heap, block_id, line, offset, 1, footprint)
            return Option.some(value: placement)
        }
        line += 1
        offset = 0
    }
    if line < STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        let run = stage1_xrt_lxr_internal_block_find_run(heap, block_id, span, line)
        if run >= 0 then {
            let placement = stage1_xrt_lxr_internal_apply_placement(heap, block_id, run, 0, span, footprint)
            return Option.some(value: placement)
        }
    } else {
        // Cursor reached the end; recycle holes earlier in the block.
        let run = stage1_xrt_lxr_internal_block_find_run(heap, block_id, span, 0)
        if run >= 0 then {
            let placement = stage1_xrt_lxr_internal_apply_placement(heap, block_id, run, 0, span, footprint)
            return Option.some(value: placement)
        }
    }
    return Option.none
}

// Finds/creates a block for a normal object and applies the placement.
function stage1_xrt_lxr_internal_allocate_normal_slot(mutable heap: Stage1XrtLxrHeap, footprint: integer) -> Result<Stage1XrtLxrPlacement, Stage1XrtError> {
    let span = (footprint + STAGE1_XRT_LXR_LINE_BYTES - 1) / STAGE1_XRT_LXR_LINE_BYTES
    if span <= 0 or span > STAGE1_XRT_LXR_LINES_PER_BLOCK then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "normal object footprint " + string(footprint) + " cannot span " + string(span) + " lines"))
    }
    // 1. Current block.
    when stage1_xrt_lxr_internal_place_in_current(heap, footprint, span) is {
        Option.some(value: placement) => { return Result.ok(value: placement) }
        Option.none => { }
    }
    // The current block could not fit this object; finalize it and try pools.
    if heap.current_block >= 0 then {
        stage1_xrt_lxr_internal_finalize_current(heap)
    }
    // 2. Partially free block pool: scan for a block with a fitting free run.
    let mutable partial_index = 0
    let mutable chosen = -1
    while partial_index < heap.partial_blocks.length() and chosen < 0 {
        let block_id = heap.partial_blocks[partial_index]
        let run = stage1_xrt_lxr_internal_block_find_run(heap, block_id, span, 0)
        if run >= 0 then {
            chosen = block_id
        }
        partial_index += 1
    }
    if chosen >= 0 then {
        stage1_xrt_lxr_internal_list_remove_first(heap.partial_blocks, chosen)
        let run = stage1_xrt_lxr_internal_block_find_run(heap, chosen, span, 0)
        let mutable block = heap.blocks[chosen]
        block.cursor_line = run
        block.cursor_offset = 0
        heap.current_block = chosen
        heap.partial_reuses += 1
        let placement = stage1_xrt_lxr_internal_apply_placement(heap, chosen, run, 0, span, footprint)
        return Result.ok(value: placement)
    }
    // 3. Free block pool (LIFO).
    if heap.free_blocks.length() > 0 then {
        let block_id = heap.free_blocks.pop() as integer as integer
        let mutable block = heap.blocks[block_id]
        block.cursor_line = 0
        block.cursor_offset = 0
        heap.current_block = block_id
        heap.free_block_reuses += 1
        let run = stage1_xrt_lxr_internal_block_find_run(heap, block_id, span, 0)
        if run < 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_error(
                "internal: free block " + string(block_id) + " has no run for span " + string(span)))
        }
        let placement = stage1_xrt_lxr_internal_apply_placement(heap, block_id, run, 0, span, footprint)
        return Result.ok(value: placement)
    }
    // 4. Fresh block.
    if heap.blocks.length() >= heap.config.max_blocks then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "out of memory: no free block for object footprint " + string(footprint)
                + " (max_blocks " + string(heap.config.max_blocks) + ")"))
    }
    let new_id = heap.blocks.length()
    heap.blocks.push(stage1_xrt_lxr_internal_block_new())
    heap.blocks_created_total += 1
    if heap.blocks.length() > heap.peak_blocks then {
        heap.peak_blocks = heap.blocks.length()
    }
    heap.current_block = new_id
    let placement = stage1_xrt_lxr_internal_apply_placement(heap, new_id, 0, 0, span, footprint)
    return Result.ok(value: placement)
}

function stage1_xrt_lxr_internal_allocate_large_slot(mutable heap: Stage1XrtLxrHeap, object_id: integer, footprint: integer) -> Result<Stage1XrtLxrLargePlacement, Stage1XrtError> {
    let span_blocks = (footprint + STAGE1_XRT_LXR_BLOCK_BYTES - 1) / STAGE1_XRT_LXR_BLOCK_BYTES
    let available = heap.free_blocks.length() + (heap.config.max_blocks - heap.blocks.length())
    if span_blocks > available then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "out of memory: large object footprint " + string(footprint) + " needs "
                + string(span_blocks) + " blocks, only " + string(available) + " available"))
    }
    let mutable blocks: [integer] = []
    let mutable index = 0
    while index < span_blocks {
        let mutable block_id = -1
        if heap.free_blocks.length() > 0 then {
            block_id = heap.free_blocks.pop() as integer
            heap.free_block_reuses += 1
        } else {
            block_id = heap.blocks.length()
            heap.blocks.push(stage1_xrt_lxr_internal_block_new())
            heap.blocks_created_total += 1
            if heap.blocks.length() > heap.peak_blocks then {
                heap.peak_blocks = heap.blocks.length()
            }
        }
        let mutable block = heap.blocks[block_id]
        block.state = STAGE1_XRT_LXR_BLOCK_LARGE
        block.live_lines = 0
        block.cursor_line = 0
        block.cursor_offset = 0
        block.large_object = object_id
        blocks.push(block_id)
        index += 1
    }
    return Result.ok(value: Stage1XrtLxrLargePlacement(blocks: blocks, span_blocks: span_blocks))
}

function stage1_xrt_lxr_internal_free_large_storage(mutable heap: Stage1XrtLxrHeap, large_blocks: [integer]) {
    let count = large_blocks.length()
    let mutable index = 0
    while index < count {
        let block_id = large_blocks[index]
        if block_id >= 0 and block_id < heap.blocks.length() then {
            let mutable block = heap.blocks[block_id]
            block.state = STAGE1_XRT_LXR_BLOCK_FREE
            block.live_lines = 0
            block.cursor_line = 0
            block.cursor_offset = 0
            block.large_object = -1
            heap.free_blocks.push(block_id)
            heap.blocks_freed_total += 1
        }
        index += 1
    }
    return
}

function stage1_xrt_lxr_internal_free_normal_storage(mutable heap: Stage1XrtLxrHeap, block_id: integer, start_line: integer, span_lines: integer) -> integer {
    if block_id < 0 or block_id >= heap.blocks.length() then {
        return 0
    }
    let mutable block = heap.blocks[block_id]
    let old_live_lines = block.live_lines
    let mutable lines_freed = 0
    let mutable index = 0
    while index < span_lines {
        let line_index = start_line + index
        if line_index >= 0 and line_index < STAGE1_XRT_LXR_LINES_PER_BLOCK then {
            if block.line_live[line_index] > 0 then {
                block.line_live[line_index] -= 1
                if block.line_live[line_index] == 0 then {
                    block.live_lines -= 1
                    lines_freed += 1
                    heap.lines_freed_total += 1
                }
            }
        }
        index += 1
    }
    if old_live_lines > 0 and block.live_lines <= 0 then {
        heap.blocks_freed_total += 1
    }
    if block.state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
        return lines_freed
    }
    if heap.current_block == block_id then {
        if block.live_lines <= 0 then {
            block.state = STAGE1_XRT_LXR_BLOCK_FREE
            block.cursor_line = 0
            block.cursor_offset = 0
        } else {
            block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
        }
    } else {
        stage1_xrt_lxr_internal_block_refresh(heap, block_id)
    }
    return lines_freed
}

// ---------------------------------------------------------------- RC side metadata

function stage1_xrt_lxr_internal_rc_increment(mutable heap: Stage1XrtLxrHeap, id: integer) -> integer {
    if id < 0 or id >= heap.objects.length() then {
        return -1
    }
    let mutable obj = heap.objects[id]
    if not obj.live then {
        return -1
    }
    let current = heap.rc_meta[id]
    if current >= STAGE1_XRT_LXR_RC_STUCK then {
        return STAGE1_XRT_LXR_RC_STUCK
    }
    let next = current + 1
    heap.rc_meta[id] = next
    heap.rc_increments_total += 1
    if next == STAGE1_XRT_LXR_RC_STUCK then {
        heap.rc_stuck_transitions_total += 1
    }
    if obj.queued then {
        obj.queued = false
    }
    return next
}

function stage1_xrt_lxr_internal_rc_decrement(mutable heap: Stage1XrtLxrHeap, id: integer, queue_zero: boolean) -> integer {
    if id < 0 or id >= heap.objects.length() then {
        return -1
    }
    let mutable obj = heap.objects[id]
    if not obj.live then {
        return -1
    }
    let current = heap.rc_meta[id]
    if current >= STAGE1_XRT_LXR_RC_STUCK then {
        return STAGE1_XRT_LXR_RC_STUCK
    }
    if current <= 0 then {
        return 0
    }
    let next = current - 1
    heap.rc_meta[id] = next
    heap.rc_decrements_total += 1
    if next == 0 and queue_zero and not obj.queued then {
        obj.queued = true
        heap.lazy_reclaim.push(id)
    }
    return next
}

function stage1_xrt_lxr_internal_queue_reclaim(mutable heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let mutable obj = heap.objects[id]
    if not obj.live then {
        return false
    }
    if obj.queued then {
        return false
    }
    obj.queued = true
    heap.lazy_reclaim.push(id)
    return true
}

// ---------------------------------------------------------------- resolve

function stage1_xrt_lxr_internal_resolve(heap: Stage1XrtLxrHeap, id: integer) -> integer {
    if id < 0 or id >= heap.objects.length() then {
        return -1
    }
    let mutable current = id
    let mutable steps = 0
    let limit = heap.objects.length() + 1
    while steps < limit {
        let obj = heap.objects[current]
        if not obj.forwarded then {
            return current
        }
        let next = obj.forward_to
        if next < 0 or next >= heap.objects.length() or next == current then {
            return -1
        }
        current = next
        steps += 1
    }
    return -1
}

// ---------------------------------------------------------------- SATB / mark / remset helpers

function stage1_xrt_lxr_internal_remember_add(mutable heap: Stage1XrtLxrHeap, owner_id: integer, field: integer, target_block: integer) -> boolean {
    if owner_id < 0 or owner_id >= heap.objects.length() then {
        return false
    }
    if target_block < 0 or target_block >= heap.blocks.length() then {
        return false
    }
    if heap.blocks[target_block].state != STAGE1_XRT_LXR_BLOCK_DEFRAG then {
        return false
    }
    let owner = heap.objects[owner_id]
    if not owner.live or owner.large then {
        if not owner.live then {
            return false
        }
    }
    let mutable source_gen = -1
    if not owner.large then {
        if owner.block < 0 or owner.block >= heap.blocks.length() then {
            return false
        }
        source_gen = heap.blocks[owner.block].line_gen[owner.start_line]
    }
    // Deduplicate identical entries to keep the remembered set compact.
    let count = heap.remembered.length()
    let mutable index = 0
    while index < count {
        let entry = heap.remembered[index]
        if entry.owner == owner_id and entry.field == field and entry.source_gen == source_gen and entry.target_block == target_block then {
            return false
        }
        index += 1
    }
    heap.remembered.push(Stage1XrtLxrRemembered(
        owner: owner_id,
        field: field,
        source_gen: source_gen,
        target_block: target_block))
    heap.remembered_added_total += 1
    if heap.trace_active then {
        heap.trace_cur_remembered_added += 1
    }
    return true
}

function stage1_xrt_lxr_internal_satb_enqueue(mutable heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let mutable obj = heap.objects[id]
    if not obj.live or obj.forwarded then {
        return false
    }
    if obj.mark then {
        return false
    }
    obj.mark = true
    heap.mark_queue.push(id)
    heap.satb_marked_total += 1
    if heap.trace_active then {
        heap.trace_cur_marked_objects += 1
    }
    return true
}

function stage1_xrt_lxr_internal_scan_fields(mutable heap: Stage1XrtLxrHeap, id: integer) {
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_REFS then {
        return
    }
    let mutable field = 0
    while field < obj.size {
        let target = obj.payload[field]
        if target != STAGE1_XRT_LXR_NULL_REF then {
            if target >= 0 and target < heap.objects.length() then {
                let target_obj = heap.objects[target]
                if target_obj.live then {
                    if not target_obj.large and target_obj.block >= 0 and target_obj.block < heap.blocks.length() then {
                        if heap.blocks[target_obj.block].state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
                            stage1_xrt_lxr_internal_remember_add(heap, id, field, target_obj.block)
                        }
                    }
                    stage1_xrt_lxr_internal_satb_enqueue(heap, target)
                }
            }
        }
        field += 1
    }
    return
}

function stage1_xrt_lxr_internal_satb_scan(mutable heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let mutable obj = heap.objects[id]
    if not obj.live or obj.forwarded or obj.scanned then {
        return false
    }
    obj.scanned = true
    heap.satb_scanned_total += 1
    if heap.trace_active then {
        heap.trace_cur_scanned_objects += 1
    }
    stage1_xrt_lxr_internal_scan_fields(heap, id)
    return true
}

function stage1_xrt_lxr_internal_satb_process_log_one(mutable heap: Stage1XrtLxrHeap) -> boolean {
    if heap.satb_log_cursor >= heap.satb_log.length() then {
        heap.satb_log.clear()
        heap.satb_log_cursor = 0
        return false
    }
    let entry = heap.satb_log[heap.satb_log_cursor]
    heap.satb_log_cursor += 1
    heap.satb_log_processed_total += 1
    if entry.old != STAGE1_XRT_LXR_NULL_REF then {
        if entry.old >= 0 and entry.old < heap.objects.length() and heap.objects[entry.old].live then {
            stage1_xrt_lxr_internal_satb_enqueue(heap, entry.old)
            heap.satb_log_shaded_total += 1
            if heap.trace_active then {
                heap.trace_cur_satb_shaded += 1
            }
        } else {
            heap.satb_log_skipped_total += 1
            if heap.trace_active then {
                heap.trace_cur_satb_skipped += 1
            }
        }
    }
    if heap.satb_log_cursor >= heap.satb_log.length() then {
        heap.satb_log.clear()
        heap.satb_log_cursor = 0
    }
    return true
}

function stage1_xrt_lxr_internal_mark_queue_one(mutable heap: Stage1XrtLxrHeap) -> boolean {
    if heap.mark_queue.length() == 0 then {
        return false
    }
    let id = heap.mark_queue.pop() as integer
    if id < 0 or id >= heap.objects.length() then {
        heap.mark_skipped_freed_total += 1
        if heap.trace_active then {
            heap.trace_cur_mark_skipped_freed += 1
        }
        return true
    }
    let obj = heap.objects[id]
    if not obj.live or obj.forwarded then {
        heap.mark_skipped_freed_total += 1
        if heap.trace_active then {
            heap.trace_cur_mark_skipped_freed += 1
        }
        return true
    }
    if not obj.scanned then {
        stage1_xrt_lxr_internal_satb_scan(heap, id)
    }
    return true
}

// ---------------------------------------------------------------- reclamation and lazy work

// Reclaims one live object: optionally marks+scans a mature object during an
// active SATB trace, queues lazy decrements for its reference children,
// invalidates its field-log entries, frees its lines/blocks, and clears the
// slot.  Returns the reclaimed footprint (0 when the id was not live).
function stage1_xrt_lxr_internal_reclaim_object(mutable heap: Stage1XrtLxrHeap, id: integer, by_trace: boolean) -> integer {
    if id < 0 or id >= heap.objects.length() then {
        return 0
    }
    let mutable obj = heap.objects[id]
    if not obj.live then {
        return 0
    }
    let footprint = obj.footprint
    let was_large = obj.large
    let was_stuck = heap.rc_meta[id] >= STAGE1_XRT_LXR_RC_STUCK
    let was_mature = obj.birth_epoch < heap.epoch
    if not by_trace and heap.trace_active and was_mature and not obj.scanned then {
        if not obj.mark then {
            obj.mark = true
            heap.satb_marked_total += 1
            heap.trace_cur_marked_objects += 1
            heap.satb_marked_on_reclaim_total += 1
        }
        obj.scanned = true
        heap.satb_scanned_total += 1
        heap.trace_cur_scanned_objects += 1
        heap.satb_scanned_on_reclaim_total += 1
        stage1_xrt_lxr_internal_scan_fields(heap, id)
    }
    if obj.kind == STAGE1_XRT_LXR_KIND_REFS then {
        let mutable field = 0
        while field < obj.size {
            let target = obj.payload[field]
            if target != STAGE1_XRT_LXR_NULL_REF then {
                heap.lazy_decrements.push(target)
            }
            field += 1
        }
    }
    let log_slots = obj.log_slot
    let mutable log_index = 0
    while log_index < log_slots.length() {
        let slot = log_slots[log_index]
        if slot >= 0 and slot < heap.field_log.length() then {
            let mutable entry = heap.field_log[slot]
            if entry.owner == id then {
                entry.owner = -1
                entry.field = -1
                entry.old = STAGE1_XRT_LXR_NULL_REF
                entry.new = STAGE1_XRT_LXR_NULL_REF
            }
        }
        log_index += 1
    }
    if was_large then {
        stage1_xrt_lxr_internal_free_large_storage(heap, obj.large_blocks)
    } else {
        if obj.block >= 0 and obj.block < heap.blocks.length() then {
            stage1_xrt_lxr_internal_free_normal_storage(heap, obj.block, obj.start_line, obj.span_lines)
        }
    }
    obj.live = false
    obj.large = false
    obj.block = -1
    obj.start_line = 0
    obj.span_lines = 0
    obj.start_offset = 0
    obj.block_span = 0
    obj.large_blocks = []
    obj.payload = []
    obj.log_slot = []
    obj.mark = false
    obj.scanned = false
    obj.queued = false
    obj.forwarded = false
    obj.forward_to = -1
    obj.trace_freed = by_trace
    heap.rc_meta[id] = 0
    heap.live_objects -= 1
    heap.live_bytes -= footprint
    if was_large then {
        heap.live_large_objects -= 1
        heap.live_large_bytes -= footprint
    }
    if by_trace then {
        heap.trace_reclaimed += 1
        heap.trace_reclaimed_bytes += footprint
        heap.trace_cur_reclaimed_objects += 1
        heap.trace_cur_reclaimed_bytes += footprint
        if was_stuck then {
            heap.trace_reclaimed_stuck_total += 1
            heap.trace_cur_reclaimed_stuck += 1
        }
    } else {
        heap.rc_reclaimed += 1
        heap.rc_reclaimed_bytes += footprint
    }
    return footprint
}

function stage1_xrt_lxr_internal_lazy_reclaim_one(mutable heap: Stage1XrtLxrHeap) -> boolean {
    if heap.lazy_reclaim.length() == 0 then {
        return false
    }
    let id = heap.lazy_reclaim.pop() as integer
    heap.lazy_items_processed_total += 1
    if id < 0 or id >= heap.objects.length() then {
        return true
    }
    let mutable obj = heap.objects[id]
    if not obj.live then {
        return true
    }
    if obj.queued and heap.rc_meta[id] == STAGE1_XRT_LXR_RC_ZERO then {
        obj.queued = false
        let bytes = stage1_xrt_lxr_internal_reclaim_object(heap, id, false)
        heap.lazy_reclaimed_total += 1
        heap.lazy_reclaimed_bytes_total += bytes
    } else if obj.queued then {
        obj.queued = false
    }
    return true
}

function stage1_xrt_lxr_internal_lazy_decrement_one(mutable heap: Stage1XrtLxrHeap) -> boolean {
    if heap.lazy_decrements.length() == 0 then {
        return false
    }
    let id = heap.lazy_decrements.pop() as integer
    heap.lazy_items_processed_total += 1
    if id < 0 or id >= heap.objects.length() then {
        return true
    }
    let obj = heap.objects[id]
    if not obj.live then {
        return true
    }
    stage1_xrt_lxr_internal_rc_decrement(heap, id, true)
    return true
}

function stage1_xrt_lxr_internal_lazy_any(heap: Stage1XrtLxrHeap) -> boolean {
    return heap.lazy_reclaim.length() > 0 or heap.lazy_decrements.length() > 0
}

function stage1_xrt_lxr_internal_lazy_one(mutable heap: Stage1XrtLxrHeap) -> boolean {
    if heap.lazy_reclaim.length() > 0 then {
        return stage1_xrt_lxr_internal_lazy_reclaim_one(heap)
    }
    if heap.lazy_decrements.length() > 0 then {
        return stage1_xrt_lxr_internal_lazy_decrement_one(heap)
    }
    return false
}

function stage1_xrt_lxr_internal_drain_lazy(mutable heap: Stage1XrtLxrHeap) -> integer {
    let mutable units = 0
    while stage1_xrt_lxr_internal_lazy_one(heap) {
        units += 1
    }
    return units
}

// One prioritized work unit: lazy RC first, then SATB log, then mark queue.
function stage1_xrt_lxr_internal_work_step(mutable heap: Stage1XrtLxrHeap, max_work: integer) -> integer {
    if max_work <= 0 then {
        return 0
    }
    let mutable units = 0
    while units < max_work {
        let mutable progressed = false
        if stage1_xrt_lxr_internal_lazy_any(heap) then {
            if stage1_xrt_lxr_internal_lazy_one(heap) then {
                units += 1
                progressed = true
            }
        } else if heap.trace_active and heap.satb_log_cursor < heap.satb_log.length() then {
            if stage1_xrt_lxr_internal_satb_process_log_one(heap) then {
                units += 1
                progressed = true
            }
        } else if heap.trace_active and heap.mark_queue.length() > 0 then {
            if stage1_xrt_lxr_internal_mark_queue_one(heap) then {
                units += 1
                progressed = true
            }
        }
        if not progressed then {
            break
        }
    }
    return units
}

// ---------------------------------------------------------------- allocation

function stage1_xrt_lxr_internal_alloc(mutable heap: Stage1XrtLxrHeap, kind: integer, size: integer, payload: [integer]) -> Result<integer, Stage1XrtError> {
    let footprint = stage1_xrt_lxr_internal_footprint(kind, size)
    let object_id = heap.objects.length()
    let mutable placement = Stage1XrtLxrPlacement(block: -1, start_line: 0, start_offset: 0, span_lines: 0)
    let mutable large = false
    let mutable large_blocks: [integer] = []
    let mutable block_span = 1
    let mutable span_lines = 1
    if footprint > STAGE1_XRT_LXR_LARGE_OBJECT_THRESHOLD then {
        large = true
        when stage1_xrt_lxr_internal_allocate_large_slot(heap, object_id, footprint) is {
            Result.ok(value: large_placement) => {
                large_blocks = large_placement.blocks
                block_span = large_placement.span_blocks
                span_lines = block_span * STAGE1_XRT_LXR_LINES_PER_BLOCK
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        when stage1_xrt_lxr_internal_allocate_normal_slot(heap, footprint) is {
            Result.ok(value: normal_placement) => {
                placement = normal_placement
                span_lines = normal_placement.span_lines
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable log_slot: [integer] = []
    if kind == STAGE1_XRT_LXR_KIND_REFS then {
        log_slot = stage1_xrt_lxr_internal_filled(size, -1)
    }
    let mutable block_id = placement.block
    let mutable start_line = placement.start_line
    let mutable start_offset = placement.start_offset
    if large then {
        block_id = large_blocks[0]
        start_line = 0
        start_offset = 0
    }
    heap.objects.push(Stage1XrtLxrObject(
        kind: kind,
        size: size,
        footprint: footprint,
        payload: payload,
        live: true,
        large: large,
        block: block_id,
        start_line: start_line,
        span_lines: span_lines,
        start_offset: start_offset,
        block_span: block_span,
        large_blocks: large_blocks,
        birth_epoch: heap.epoch,
        mark: false,
        scanned: false,
        queued: false,
        forwarded: false,
        forward_to: -1,
        trace_freed: false,
        log_slot: log_slot))
    heap.rc_meta.push(0)
    heap.allocations += 1
    heap.epoch_allocations += 1
    heap.total_allocated_bytes += footprint
    heap.live_objects += 1
    heap.live_bytes += footprint
    if large then {
        heap.live_large_objects += 1
        heap.live_large_bytes += footprint
    }
    if heap.live_objects > heap.peak_live_objects then {
        heap.peak_live_objects = heap.live_objects
    }
    if heap.live_bytes > heap.peak_live_bytes then {
        heap.peak_live_bytes = heap.live_bytes
    }
    return Result.ok(value: object_id)
}

function stage1_xrt_lxr_alloc_bytes(mutable heap: Stage1XrtLxrHeap, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_size_error(STAGE1_XRT_LXR_KIND_BYTES, size) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if fill < 0 or fill > 255 then {
        return Result.error(problem: stage1_xrt_lxr_internal_fill_value_error(fill))
    }
    let payload = stage1_xrt_lxr_internal_filled(size, fill)
    return stage1_xrt_lxr_internal_alloc(heap, STAGE1_XRT_LXR_KIND_BYTES, size, payload)
}

function stage1_xrt_lxr_alloc_words(mutable heap: Stage1XrtLxrHeap, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_size_error(STAGE1_XRT_LXR_KIND_WORDS, size) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let payload = stage1_xrt_lxr_internal_filled(size, fill)
    return stage1_xrt_lxr_internal_alloc(heap, STAGE1_XRT_LXR_KIND_WORDS, size, payload)
}

function stage1_xrt_lxr_alloc_refs(mutable heap: Stage1XrtLxrHeap, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_size_error(STAGE1_XRT_LXR_KIND_REFS, size) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let payload = stage1_xrt_lxr_internal_filled(size, STAGE1_XRT_LXR_NULL_REF)
    return stage1_xrt_lxr_internal_alloc(heap, STAGE1_XRT_LXR_KIND_REFS, size, payload)
}

// ---------------------------------------------------------------- observers

function stage1_xrt_lxr_object_info(heap: Stage1XrtLxrHeap, id: integer) -> Result<Stage1XrtLxrObjectInfo, Stage1XrtError> {
    when stage1_xrt_lxr_internal_id_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    return Result.ok(value: Stage1XrtLxrObjectInfo(
        id: id,
        kind: obj.kind,
        size: obj.size,
        footprint: obj.footprint,
        live: obj.live,
        large: obj.large,
        block: obj.block,
        start_line: obj.start_line,
        span_lines: obj.span_lines,
        start_offset: obj.start_offset,
        block_span: obj.block_span,
        birth_epoch: obj.birth_epoch,
        mark: obj.mark,
        scanned: obj.scanned,
        queued: obj.queued,
        forwarded: obj.forwarded,
        forward_to: obj.forward_to,
        rc: heap.rc_meta[id]))
}

function stage1_xrt_lxr_object_bytes(heap: Stage1XrtLxrHeap, id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_id_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    return Result.ok(value: heap.objects[id].footprint)
}

function stage1_xrt_lxr_block_count(heap: Stage1XrtLxrHeap) -> integer {
    return heap.blocks.length()
}

function stage1_xrt_lxr_block_info(heap: Stage1XrtLxrHeap, block_id: integer) -> Result<Stage1XrtLxrBlock, Stage1XrtError> {
    if block_id < 0 or block_id >= heap.blocks.length() then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "block id " + string(block_id) + " is out of range 0.." + string(heap.blocks.length())))
    }
    let block = heap.blocks[block_id]
    let mutable line_live: [integer] = []
    let mutable line_gen: [integer] = []
    let mutable index = 0
    while index < STAGE1_XRT_LXR_LINES_PER_BLOCK {
        line_live.push(block.line_live[index])
        line_gen.push(block.line_gen[index])
        index += 1
    }
    return Result.ok(value: Stage1XrtLxrBlock(
        state: block.state,
        line_live: line_live,
        line_gen: line_gen,
        live_lines: block.live_lines,
        cursor_line: block.cursor_line,
        cursor_offset: block.cursor_offset,
        large_object: block.large_object))
}

function stage1_xrt_lxr_field_log_count(heap: Stage1XrtLxrHeap) -> integer {
    return heap.field_log.length()
}

function stage1_xrt_lxr_field_log_at(heap: Stage1XrtLxrHeap, index: integer) -> Option<Stage1XrtLxrFieldLog> {
    if index < 0 or index >= heap.field_log.length() then {
        return Option.none
    }
    let entry = heap.field_log[index]
    return Option.some(value: Stage1XrtLxrFieldLog(
        owner: entry.owner,
        field: entry.field,
        old: entry.old,
        new: entry.new))
}

function stage1_xrt_lxr_remembered_count(heap: Stage1XrtLxrHeap) -> integer {
    return heap.remembered.length()
}

function stage1_xrt_lxr_remembered_at(heap: Stage1XrtLxrHeap, index: integer) -> Option<Stage1XrtLxrRemembered> {
    if index < 0 or index >= heap.remembered.length() then {
        return Option.none
    }
    let entry = heap.remembered[index]
    return Option.some(value: Stage1XrtLxrRemembered(
        owner: entry.owner,
        field: entry.field,
        source_gen: entry.source_gen,
        target_block: entry.target_block))
}

function stage1_xrt_lxr_rc_of(heap: Stage1XrtLxrHeap, id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_id_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    return Result.ok(value: heap.rc_meta[id])
}

function stage1_xrt_lxr_is_stuck(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return obj.live and heap.rc_meta[id] >= STAGE1_XRT_LXR_RC_STUCK
}

function stage1_xrt_lxr_is_live(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    return heap.objects[id].live
}

function stage1_xrt_lxr_is_forwarded(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    return heap.objects[id].forwarded
}

function stage1_xrt_lxr_is_free(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return not obj.live and not obj.forwarded
}

function stage1_xrt_lxr_is_large(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return obj.live and obj.large
}

function stage1_xrt_lxr_resolve(heap: Stage1XrtLxrHeap, id: integer) -> integer {
    return stage1_xrt_lxr_internal_resolve(heap, id)
}

// ---------------------------------------------------------------- payload access

function stage1_xrt_lxr_get_byte(heap: Stage1XrtLxrHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_live_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_BYTES then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "bytes"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "byte", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

function stage1_xrt_lxr_set_byte(mutable heap: Stage1XrtLxrHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_lxr_internal_mutable_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_BYTES then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "bytes"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "byte", index, obj.size))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_lxr_internal_byte_value_error(value))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

function stage1_xrt_lxr_get_word(heap: Stage1XrtLxrHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_live_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "word", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

function stage1_xrt_lxr_set_word(mutable heap: Stage1XrtLxrHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_lxr_internal_mutable_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "word", index, obj.size))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

function stage1_xrt_lxr_get_ref(heap: Stage1XrtLxrHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_lxr_internal_live_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_REFS then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "reference", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

// Store barrier: validates, coalesces the field-log entry, and when a backup
// trace is active logs the overwritten referent for SATB, shades the new
// referent, and records a remembered-set entry when the target lies in a
// defragmentation candidate block.
function stage1_xrt_lxr_set_ref(mutable heap: Stage1XrtLxrHeap, id: integer, index: integer, target: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_lxr_internal_mutable_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_LXR_KIND_REFS then {
        return Result.error(problem: stage1_xrt_lxr_internal_kind_error(id, obj.kind, "refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_lxr_internal_index_error(id, "reference", index, obj.size))
    }
    if target != STAGE1_XRT_LXR_NULL_REF then {
        if target < 0 or target >= heap.objects.length() then {
            return Result.error(problem: stage1_xrt_lxr_internal_ref_target_error(target))
        }
        let target_obj = heap.objects[target]
        if not target_obj.live or target_obj.forwarded then {
            return Result.error(problem: stage1_xrt_lxr_internal_ref_target_error(target))
        }
        if target_obj.queued then {
            return Result.error(problem: stage1_xrt_lxr_internal_ref_target_queued_error(target))
        }
    }
    let old = obj.payload[index]
    heap.barrier_writes += 1
    if old == target then {
        heap.barrier_noops += 1
        return Result.ok(value: ())
    }
    let slot = obj.log_slot[index]
    if slot < 0 then {
        let new_slot = heap.field_log.length()
        obj.log_slot[index] = new_slot
        heap.field_log.push(Stage1XrtLxrFieldLog(owner: id, field: index, old: old, new: target))
    } else {
        heap.field_log[slot].new = target
        heap.barrier_coalesced_writes += 1
    }
    if heap.trace_active then {
        if old != STAGE1_XRT_LXR_NULL_REF then {
            heap.satb_log.push(Stage1XrtLxrSatbEntry(owner: id, field: index, old: old))
            heap.satb_log_appended_total += 1
            heap.trace_cur_satb_entries += 1
        }
        if target != STAGE1_XRT_LXR_NULL_REF then {
            stage1_xrt_lxr_internal_satb_enqueue(heap, target)
            let target_obj = heap.objects[target]
            if not target_obj.large and target_obj.block >= 0 and target_obj.block < heap.blocks.length() then {
                if heap.blocks[target_obj.block].state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
                    stage1_xrt_lxr_internal_remember_add(heap, id, index, target_obj.block)
                }
            }
        }
    }
    obj.payload[index] = target
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- roots

function stage1_xrt_lxr_root_add(mutable heap: Stage1XrtLxrHeap, id: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_lxr_internal_mutable_error(heap, id) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    heap.roots.push(id)
    stage1_xrt_lxr_internal_rc_increment(heap, id)
    if heap.trace_active then {
        stage1_xrt_lxr_internal_satb_enqueue(heap, id)
    }
    return Result.ok(value: ())
}

function stage1_xrt_lxr_root_pop(mutable heap: Stage1XrtLxrHeap) -> Option<integer> {
    if heap.roots.length() == 0 then {
        return Option.none
    }
    let id = heap.roots.pop() as integer
    if id >= 0 and id < heap.objects.length() then {
        let obj = heap.objects[id]
        if obj.live then {
            if heap.trace_active then {
                stage1_xrt_lxr_internal_satb_enqueue(heap, id)
            }
            stage1_xrt_lxr_internal_rc_decrement(heap, id, false)
        }
    }
    return Option.some(value: id)
}

function stage1_xrt_lxr_root_remove(mutable heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let count = heap.roots.length()
    let mutable found = -1
    let mutable index = count - 1
    while index >= 0 {
        if heap.roots[index] == id then {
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
    let obj = heap.objects[id]
    if obj.live then {
        if heap.trace_active then {
            stage1_xrt_lxr_internal_satb_enqueue(heap, id)
        }
        stage1_xrt_lxr_internal_rc_decrement(heap, id, false)
    }
    return true
}

function stage1_xrt_lxr_root_clear(mutable heap: Stage1XrtLxrHeap) {
    let count = heap.roots.length()
    let mutable index = 0
    while index < count {
        let id = heap.roots[index]
        if id >= 0 and id < heap.objects.length() then {
            let obj = heap.objects[id]
            if obj.live then {
                if heap.trace_active then {
                    stage1_xrt_lxr_internal_satb_enqueue(heap, id)
                }
                stage1_xrt_lxr_internal_rc_decrement(heap, id, false)
            }
        }
        index += 1
    }
    heap.roots.clear()
    return
}

function stage1_xrt_lxr_root_count(heap: Stage1XrtLxrHeap) -> integer {
    return heap.roots.length()
}

function stage1_xrt_lxr_root_at(heap: Stage1XrtLxrHeap, index: integer) -> Option<integer> {
    if index < 0 or index >= heap.roots.length() then {
        return Option.none
    }
    return Option.some(value: heap.roots[index])
}

function stage1_xrt_lxr_root_contains(heap: Stage1XrtLxrHeap, id: integer) -> boolean {
    return stage1_xrt_lxr_internal_list_contains(heap.roots, id)
}

// ---------------------------------------------------------------- RC pause

function stage1_xrt_lxr_internal_count_stuck(heap: Stage1XrtLxrHeap) -> integer {
    let mutable stuck = 0
    let count = heap.objects.length()
    let mutable index = 0
    while index < count {
        if heap.objects[index].live and heap.rc_meta[index] >= STAGE1_XRT_LXR_RC_STUCK then {
            stuck += 1
        }
        index += 1
    }
    return stuck
}

function stage1_xrt_lxr_collect_rc_pause(mutable heap: Stage1XrtLxrHeap) -> Result<Stage1XrtLxrPauseStats, Stage1XrtError> {
    let epoch_before = heap.epoch
    let lines_start = heap.lines_freed_total
    let blocks_start = heap.blocks_freed_total
    let reclaimed_objects_start = heap.rc_reclaimed + heap.trace_reclaimed
    let reclaimed_bytes_start = heap.rc_reclaimed_bytes + heap.trace_reclaimed_bytes
    // If the next epoch starts with decrements pending, finish them first.
    let lazy_reclaim_start = heap.lazy_reclaimed_total
    let lazy_bytes_start = heap.lazy_reclaimed_bytes_total
    let lazy_processed_before = stage1_xrt_lxr_internal_drain_lazy(heap)
    let lazy_reclaimed_before = heap.lazy_reclaimed_total - lazy_reclaim_start
    let lazy_reclaimed_bytes_before = heap.lazy_reclaimed_bytes_total - lazy_bytes_start

    let log_count = heap.field_log.length()
    let mutable coalesced_fields = 0
    let mutable coalesced_noops = 0
    let mutable rc_increments = 0
    let mutable rc_decrements = 0
    let mutable young_decrements_skipped = 0

    // Pass A: increments for boundary new referents.
    let mutable index = 0
    while index < log_count {
        let entry = heap.field_log[index]
        if entry.owner >= 0 and entry.owner < heap.objects.length() and heap.objects[entry.owner].live then {
            coalesced_fields += 1
            if entry.old == entry.new then {
                coalesced_noops += 1
            } else if entry.new != STAGE1_XRT_LXR_NULL_REF then {
                if entry.new >= 0 and entry.new < heap.objects.length() and heap.objects[entry.new].live then {
                    let before = heap.rc_meta[entry.new]
                    let after = stage1_xrt_lxr_internal_rc_increment(heap, entry.new)
                    if before < STAGE1_XRT_LXR_RC_STUCK and after > before then {
                        rc_increments += 1
                    }
                }
            }
        }
        index += 1
    }
    // Pass B: decrements for boundary old referents.
    index = 0
    while index < log_count {
        let entry = heap.field_log[index]
        if entry.owner >= 0 and entry.owner < heap.objects.length() and heap.objects[entry.owner].live then {
            if entry.old != entry.new and entry.old != STAGE1_XRT_LXR_NULL_REF then {
                if entry.old >= 0 and entry.old < heap.objects.length() and heap.objects[entry.old].live then {
                    let target = heap.objects[entry.old]
                    if target.birth_epoch == heap.epoch then {
                        young_decrements_skipped += 1
                        heap.young_decrements_skipped_total += 1
                    } else {
                        let before = heap.rc_meta[entry.old]
                        let after = stage1_xrt_lxr_internal_rc_decrement(heap, entry.old, true)
                        if before > 0 and before < STAGE1_XRT_LXR_RC_STUCK and after == before - 1 then {
                            rc_decrements += 1
                        }
                    }
                }
            }
        }
        index += 1
    }
    // Clear per-field log slots and the log itself.
    index = 0
    while index < log_count {
        let entry = heap.field_log[index]
        if entry.owner >= 0 and entry.owner < heap.objects.length() then {
            let mutable obj = heap.objects[entry.owner]
            if obj.live and obj.kind == STAGE1_XRT_LXR_KIND_REFS and entry.field >= 0 and entry.field < obj.log_slot.length() then {
                if obj.log_slot[entry.field] == index then {
                    obj.log_slot[entry.field] = -1
                }
            }
        }
        index += 1
    }
    heap.field_log.clear()
    heap.field_log_processed_total += coalesced_fields
    heap.coalesced_noops_total += coalesced_noops

    // Reclaim implicitly dead young objects (RC 0 after increments).
    let young_objects_start = heap.young_reclaimed_total
    let young_bytes_start = heap.young_reclaimed_bytes_total
    let object_count = heap.objects.length()
    let mutable object_index = 0
    while object_index < object_count {
        let obj = heap.objects[object_index]
        if obj.live and obj.birth_epoch == heap.epoch and heap.rc_meta[object_index] == STAGE1_XRT_LXR_RC_ZERO and not obj.queued then {
            let bytes = stage1_xrt_lxr_internal_reclaim_object(heap, object_index, false)
            heap.young_reclaimed_total += 1
            heap.young_reclaimed_bytes_total += bytes
        }
        object_index += 1
    }
    let young_reclaimed = heap.young_reclaimed_total - young_objects_start
    let young_reclaimed_bytes = heap.young_reclaimed_bytes_total - young_bytes_start

    // Queue mature zero-RC objects for lazy reclamation.
    let mutable mature_queued = 0
    let object_count2 = heap.objects.length()
    object_index = 0
    while object_index < object_count2 {
        let obj = heap.objects[object_index]
        if obj.live and obj.birth_epoch < heap.epoch and heap.rc_meta[object_index] == STAGE1_XRT_LXR_RC_ZERO and not obj.queued then {
            if stage1_xrt_lxr_internal_queue_reclaim(heap, object_index) then {
                mature_queued += 1
            }
        }
        object_index += 1
    }

    // Survival observation and exponential-decay prediction.
    let allocations = heap.epoch_allocations
    let mutable young_survivors = 0
    let object_count3 = heap.objects.length()
    object_index = 0
    while object_index < object_count3 {
        let obj = heap.objects[object_index]
        if obj.live and obj.birth_epoch == heap.epoch then {
            young_survivors += 1
        }
        object_index += 1
    }
    let mutable observed = heap.last_survival_permille
    if allocations > 0 then {
        observed = (young_survivors * 1000) / allocations
        if observed > 1000 then {
            observed = 1000
        }
        let predicted = heap.survival_prediction_permille
        let mutable next = predicted
        if observed > predicted then {
            next = (observed * 3 + predicted) / 4
        } else {
            next = (observed + predicted * 3) / 4
        }
        if next < 0 then {
            next = 0
        }
        if next > 1000 then {
            next = 1000
        }
        heap.survival_prediction_permille = next
        heap.last_survival_permille = observed
    }

    let stuck = stage1_xrt_lxr_internal_count_stuck(heap)
    heap.epoch += 1
    heap.collections += 1
    heap.epoch_allocations = 0
    let reclaimed_objects = (heap.rc_reclaimed + heap.trace_reclaimed) - reclaimed_objects_start
    let reclaimed_bytes = (heap.rc_reclaimed_bytes + heap.trace_reclaimed_bytes) - reclaimed_bytes_start
    let stats = Stage1XrtLxrPauseStats(
        epoch_before: epoch_before,
        epoch_after: heap.epoch,
        log_entries: log_count,
        coalesced_fields: coalesced_fields,
        coalesced_noops: coalesced_noops,
        rc_increments: rc_increments,
        rc_decrements: rc_decrements,
        young_decrements_skipped: young_decrements_skipped,
        young_reclaimed: young_reclaimed,
        young_reclaimed_bytes: young_reclaimed_bytes,
        mature_queued: mature_queued,
        lazy_processed_before: lazy_processed_before,
        lazy_reclaimed_before: lazy_reclaimed_before,
        lazy_reclaimed_bytes_before: lazy_reclaimed_bytes_before,
        reclaimed_objects: reclaimed_objects,
        reclaimed_bytes: reclaimed_bytes,
        lines_freed: heap.lines_freed_total - lines_start,
        blocks_freed: heap.blocks_freed_total - blocks_start,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        stuck_objects: stuck,
        survival_observed_permille: observed,
        survival_prediction_permille: heap.survival_prediction_permille)
    heap.last_pause = stats
    return Result.ok(value: stats)
}

// ---------------------------------------------------------------- lazy / work step APIs

function stage1_xrt_lxr_lazy_step(mutable heap: Stage1XrtLxrHeap, max_items: integer = 1) -> Result<integer, Stage1XrtError> {
    if max_items < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "lazy_step: max_items " + string(max_items) + " must not be negative"))
    }
    let mutable units = 0
    while units < max_items {
        if stage1_xrt_lxr_internal_lazy_one(heap) then {
            units += 1
        } else {
            break
        }
    }
    return Result.ok(value: units)
}

function stage1_xrt_lxr_drain_lazy(mutable heap: Stage1XrtLxrHeap) -> Result<integer, Stage1XrtError> {
    return Result.ok(value: stage1_xrt_lxr_internal_drain_lazy(heap))
}

function stage1_xrt_lxr_work_step(mutable heap: Stage1XrtLxrHeap, max_work: integer = 1) -> Result<integer, Stage1XrtError> {
    if max_work < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "work_step: max_work " + string(max_work) + " must not be negative"))
    }
    return Result.ok(value: stage1_xrt_lxr_internal_work_step(heap, max_work))
}

function stage1_xrt_lxr_satb_step(mutable heap: Stage1XrtLxrHeap, max_work: integer = 1) -> Result<integer, Stage1XrtError> {
    if not heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "satb_step: no active backup trace"))
    }
    if max_work < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "satb_step: max_work " + string(max_work) + " must not be negative"))
    }
    return Result.ok(value: stage1_xrt_lxr_internal_work_step(heap, max_work))
}

// ---------------------------------------------------------------- defrag selection / evacuation

function stage1_xrt_lxr_select_defrag_candidates(mutable heap: Stage1XrtLxrHeap, max_blocks: integer) -> Result<integer, Stage1XrtError> {
    if heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "select_defrag_candidates: cannot select during an active backup trace"))
    }
    if heap.defrag_blocks.length() > 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "select_defrag_candidates: defrag candidates are already selected"))
    }
    if max_blocks < 0 or max_blocks > heap.config.max_defrag_blocks then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "select_defrag_candidates: max_blocks " + string(max_blocks)
                + " must be between 0 and " + string(heap.config.max_defrag_blocks)))
    }
    if max_blocks == 0 then {
        return Result.ok(value: 0)
    }
    // Collect eligible blocks: normal, non-free, non-defrag, occupancy below
    // the threshold (live_lines * 1000 < threshold_permille * 128).
    let mutable eligible: [integer] = []
    let block_count = heap.blocks.length()
    let mutable block_id = 0
    while block_id < block_count {
        let block = heap.blocks[block_id]
        if block.state != STAGE1_XRT_LXR_BLOCK_LARGE and block.state != STAGE1_XRT_LXR_BLOCK_DEFRAG and block.state != STAGE1_XRT_LXR_BLOCK_FREE and block.live_lines > 0 then {
            if block.live_lines * 1000 < heap.config.defrag_threshold_permille * STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                eligible.push(block_id)
            }
        }
        block_id += 1
    }
    // Insertion sort by (live_lines ascending, block id ascending).
    let mutable cursor = 1
    while cursor < eligible.length() {
        let key_id = eligible[cursor]
        let key_lines = heap.blocks[key_id].live_lines
        let mutable left = cursor - 1
        while left >= 0 {
            let other_id = eligible[left]
            let other_lines = heap.blocks[other_id].live_lines
            let swap = other_lines > key_lines or (other_lines == key_lines and other_id > key_id)
            if swap then {
                eligible[left + 1] = other_id
                left -= 1
            } else {
                break
            }
        }
        eligible[left + 1] = key_id
        cursor += 1
    }
    let mutable selected = 0
    let mutable index = 0
    while index < eligible.length() and selected < max_blocks {
        let chosen = eligible[index]
        let mutable block = heap.blocks[chosen]
        if heap.current_block == chosen then {
            heap.current_block = -1
        }
        stage1_xrt_lxr_internal_list_remove_first(heap.partial_blocks, chosen)
        stage1_xrt_lxr_internal_list_remove_first(heap.free_blocks, chosen)
        block.state = STAGE1_XRT_LXR_BLOCK_DEFRAG
        block.cursor_line = 0
        block.cursor_offset = 0
        heap.defrag_blocks.push(chosen)
        selected += 1
        index += 1
    }
    return Result.ok(value: selected)
}

function stage1_xrt_lxr_clear_defrag_candidates(mutable heap: Stage1XrtLxrHeap) -> Result<unit, Stage1XrtError> {
    if heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "clear_defrag_candidates: cannot clear during an active backup trace"))
    }
    let count = heap.defrag_blocks.length()
    let mutable index = 0
    while index < count {
        let block_id = heap.defrag_blocks[index]
        if block_id >= 0 and block_id < heap.blocks.length() then {
            let mutable block = heap.blocks[block_id]
            block.cursor_line = 0
            block.cursor_offset = 0
            if block.live_lines <= 0 then {
                block.state = STAGE1_XRT_LXR_BLOCK_FREE
                heap.free_blocks.push(block_id)
            } else if block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                block.state = STAGE1_XRT_LXR_BLOCK_FULL
            } else {
                block.state = STAGE1_XRT_LXR_BLOCK_PARTIAL
                heap.partial_blocks.push(block_id)
            }
        }
        index += 1
    }
    heap.defrag_blocks.clear()
    heap.remembered.clear()
    heap.remset_ready = false
    return Result.ok(value: ())
}

// Copies one live normal object from a candidate block to a new object id,
// leaving a forwarding stub at old_id.  The copy inherits kind, size, payload,
// birth epoch, queued flag, RC metadata, and field-log slots; references are
// rewritten later by evacuate_defrag.
function stage1_xrt_lxr_internal_copy_object(mutable heap: Stage1XrtLxrHeap, old_id: integer) -> Result<integer, Stage1XrtError> {
    let old = heap.objects[old_id]
    let footprint = old.footprint
    let mutable payload: [integer] = []
    let mutable field_index = 0
    while field_index < old.payload.length() {
        payload.push(old.payload[field_index])
        field_index += 1
    }
    let mutable log_slot: [integer] = []
    field_index = 0
    while field_index < old.log_slot.length() {
        log_slot.push(old.log_slot[field_index])
        field_index += 1
    }
    when stage1_xrt_lxr_internal_allocate_normal_slot(heap, footprint) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: placement) => {
            let new_id = heap.objects.length()
            let old_rc = heap.rc_meta[old_id]
            let old_queued = old.queued
            // Release the old object's lines in the candidate block.
            stage1_xrt_lxr_internal_free_normal_storage(heap, old.block, old.start_line, old.span_lines)
            heap.objects.push(Stage1XrtLxrObject(
                kind: old.kind,
                size: old.size,
                footprint: footprint,
                payload: payload,
                live: true,
                large: false,
                block: placement.block,
                start_line: placement.start_line,
                span_lines: placement.span_lines,
                start_offset: placement.start_offset,
                block_span: 1,
                large_blocks: [],
                birth_epoch: old.birth_epoch,
                mark: false,
                scanned: false,
                queued: old_queued,
                forwarded: false,
                forward_to: -1,
                trace_freed: false,
                log_slot: log_slot))
            heap.rc_meta.push(old_rc)
            heap.copies += 1
            heap.bytes_copied_total += footprint
            heap.forwarded_stubs += 1
            heap.objects_copied_total += 1
            // Turn the old slot into a forwarding stub.
            let mutable old_obj = heap.objects[old_id]
            old_obj.live = false
            old_obj.large = false
            old_obj.block = -1
            old_obj.start_line = 0
            old_obj.span_lines = 0
            old_obj.start_offset = 0
            old_obj.block_span = 0
            old_obj.large_blocks = []
            old_obj.payload = []
            old_obj.log_slot = []
            old_obj.mark = false
            old_obj.scanned = false
            old_obj.queued = false
            old_obj.forwarded = true
            old_obj.forward_to = new_id
            old_obj.trace_freed = false
            heap.rc_meta[old_id] = 0
            return Result.ok(value: new_id)
        }
    }
    return Result.error(problem: stage1_xrt_lxr_internal_error("internal: copy placement failed"))
}

function stage1_xrt_lxr_evacuate_defrag(mutable heap: Stage1XrtLxrHeap) -> Result<Stage1XrtLxrEvacStats, Stage1XrtError> {
    if heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "evacuate_defrag: cannot evacuate during an active backup trace"))
    }
    let candidate_count = heap.defrag_blocks.length()
    if candidate_count == 0 then {
        heap.remembered.clear()
        heap.remset_ready = false
        let empty = stage1_xrt_lxr_internal_empty_evac()
        heap.last_evac = empty
        return Result.ok(value: empty)
    }
    if not heap.remset_ready then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "evacuate_defrag: remembered set is not ready; run a backup trace first"))
    }
    // Conservative capacity pre-check: each copied object may consume up to
    // span_lines + 1 lines (one line-tail margin), and we require that much
    // capacity in completely free / new blocks so partial-block fragmentation
    // cannot make copying fail midway.
    let mutable objects_to_copy = 0
    let mutable bytes_to_copy = 0
    let mutable needed_lines = 0
    let object_count = heap.objects.length()
    let mutable object_id = 0
    while object_id < object_count {
        let obj = heap.objects[object_id]
        if obj.live and not obj.large and obj.block >= 0 and obj.block < heap.blocks.length() then {
            if heap.blocks[obj.block].state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
                objects_to_copy += 1
                bytes_to_copy += obj.footprint
                needed_lines += obj.span_lines + 1
            }
        }
        object_id += 1
    }
    let free_block_capacity = (heap.free_blocks.length() + (heap.config.max_blocks - heap.blocks.length())) * STAGE1_XRT_LXR_LINES_PER_BLOCK
    if needed_lines > free_block_capacity then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "evacuate_defrag: insufficient destination space (need " + string(needed_lines)
                + " lines, free-block capacity " + string(free_block_capacity) + ")"))
    }
    let lines_start = heap.lines_freed_total
    let mutable copied_new: [integer] = []
    let mutable objects_copied = 0
    let mutable bytes_copied = 0
    object_id = 0
    while object_id < object_count {
        let obj = heap.objects[object_id]
        if obj.live and not obj.large and obj.block >= 0 and obj.block < heap.blocks.length() then {
            if heap.blocks[obj.block].state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
                let footprint = obj.footprint
                when stage1_xrt_lxr_internal_copy_object(heap, object_id) is {
                    Result.ok(value: new_id) => {
                        copied_new.push(new_id)
                        objects_copied += 1
                        bytes_copied += footprint
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
        object_id += 1
    }
    // Update roots through forwarding.
    let mutable roots_updated = 0
    let mutable roots_index = 0
    while roots_index < heap.roots.length() {
        let root_id = heap.roots[roots_index]
        if root_id >= 0 and root_id < heap.objects.length() then {
            let resolved = stage1_xrt_lxr_internal_resolve(heap, root_id)
            if resolved >= 0 and resolved != root_id then {
                heap.roots[roots_index] = resolved
                roots_updated += 1
            }
        }
        roots_index += 1
    }
    // Update remembered-set fields (and validate source line generations).
    let mutable remembered_processed = 0
    let mutable remembered_stale = 0
    let mutable refs_remset = 0
    let remembered_count = heap.remembered.length()
    let mutable remembered_index = 0
    while remembered_index < remembered_count {
        let entry = heap.remembered[remembered_index]
        let mutable src = -1
        if entry.owner >= 0 and entry.owner < heap.objects.length() then {
            let orig = heap.objects[entry.owner]
            if orig.live then {
                if orig.large then {
                    src = entry.owner
                } else if orig.block >= 0 and orig.block < heap.blocks.length() then {
                    let gen = heap.blocks[orig.block].line_gen[orig.start_line]
                    if gen == entry.source_gen then {
                        src = entry.owner
                    } else {
                        remembered_stale += 1
                    }
                } else {
                    remembered_stale += 1
                }
            } else if orig.forwarded then {
                let resolved_owner = stage1_xrt_lxr_internal_resolve(heap, entry.owner)
                if resolved_owner >= 0 and resolved_owner < heap.objects.length() and heap.objects[resolved_owner].live then {
                    src = resolved_owner
                } else {
                    remembered_stale += 1
                }
            } else {
                remembered_stale += 1
            }
        } else {
            remembered_stale += 1
        }
        if src >= 0 then {
            remembered_processed += 1
            let mutable src_obj = heap.objects[src]
            if src_obj.kind == STAGE1_XRT_LXR_KIND_REFS and entry.field >= 0 and entry.field < src_obj.size then {
                let current = src_obj.payload[entry.field]
                if current != STAGE1_XRT_LXR_NULL_REF then {
                    let resolved = stage1_xrt_lxr_internal_resolve(heap, current)
                    if resolved >= 0 and resolved != current then {
                        src_obj.payload[entry.field] = resolved
                        refs_remset += 1
                    }
                }
            }
        }
        remembered_index += 1
    }
    // Update copied objects' fields.
    let mutable refs_copied = 0
    let mutable copy_index = 0
    while copy_index < copied_new.length() {
        let new_id = copied_new[copy_index]
        let mutable obj = heap.objects[new_id]
        if obj.kind == STAGE1_XRT_LXR_KIND_REFS then {
            let mutable field = 0
            while field < obj.size {
                let target = obj.payload[field]
                if target != STAGE1_XRT_LXR_NULL_REF then {
                    let resolved = stage1_xrt_lxr_internal_resolve(heap, target)
                    if resolved >= 0 and resolved != target then {
                        obj.payload[field] = resolved
                        refs_copied += 1
                    }
                }
                field += 1
            }
        }
        copy_index += 1
    }
    // Update pending field-log entries (owners and old/new referents) and
    // resync new with the current field value.
    let mutable refs_log = 0
    let log_count = heap.field_log.length()
    let mutable log_index = 0
    while log_index < log_count {
        let mutable entry = heap.field_log[log_index]
        if entry.owner >= 0 then {
            let resolved_owner = stage1_xrt_lxr_internal_resolve(heap, entry.owner)
            if resolved_owner >= 0 and resolved_owner != entry.owner then {
                entry.owner = resolved_owner
                refs_log += 1
            }
            if entry.old != STAGE1_XRT_LXR_NULL_REF then {
                let resolved_old = stage1_xrt_lxr_internal_resolve(heap, entry.old)
                if resolved_old >= 0 and resolved_old != entry.old then {
                    entry.old = resolved_old
                    refs_log += 1
                }
            }
            if entry.new != STAGE1_XRT_LXR_NULL_REF then {
                let resolved_new = stage1_xrt_lxr_internal_resolve(heap, entry.new)
                if resolved_new >= 0 and resolved_new != entry.new then {
                    entry.new = resolved_new
                    refs_log += 1
                }
            }
            if entry.owner >= 0 and entry.owner < heap.objects.length() then {
                let owner_obj = heap.objects[entry.owner]
                if owner_obj.live and owner_obj.kind == STAGE1_XRT_LXR_KIND_REFS and entry.field >= 0 and entry.field < owner_obj.size then {
                    let current = owner_obj.payload[entry.field]
                    if entry.new != current then {
                        entry.new = current
                        refs_log += 1
                    }
                }
            }
        }
        log_index += 1
    }
    // Update lazy queue ids through forwarding.
    let mutable lazy_index = 0
    while lazy_index < heap.lazy_reclaim.length() {
        let id = heap.lazy_reclaim[lazy_index]
        let resolved = stage1_xrt_lxr_internal_resolve(heap, id)
        if resolved >= 0 and resolved != id then {
            heap.lazy_reclaim[lazy_index] = resolved
        }
        lazy_index += 1
    }
    lazy_index = 0
    while lazy_index < heap.lazy_decrements.length() {
        let id = heap.lazy_decrements[lazy_index]
        let resolved = stage1_xrt_lxr_internal_resolve(heap, id)
        if resolved >= 0 and resolved != id then {
            heap.lazy_decrements[lazy_index] = resolved
        }
        lazy_index += 1
    }
    // Map any lingering SATB log old values (normally empty: trace is inactive).
    let mutable satb_index = 0
    while satb_index < heap.satb_log.length() {
        let entry = heap.satb_log[satb_index]
        if entry.old != STAGE1_XRT_LXR_NULL_REF then {
            let resolved = stage1_xrt_lxr_internal_resolve(heap, entry.old)
            if resolved >= 0 and resolved != entry.old then {
                heap.satb_log[satb_index].old = resolved
            }
        }
        satb_index += 1
    }
    // Release candidate blocks to the free pool.
    let mutable blocks_freed = 0
    let mutable block_index = 0
    while block_index < heap.defrag_blocks.length() {
        let block_id = heap.defrag_blocks[block_index]
        if block_id >= 0 and block_id < heap.blocks.length() then {
            let mutable block = heap.blocks[block_id]
            if block.live_lines != 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_error(
                    "evacuate_defrag: candidate block " + string(block_id) + " still has "
                        + string(block.live_lines) + " live lines"))
            }
            block.state = STAGE1_XRT_LXR_BLOCK_FREE
            block.live_lines = 0
            block.cursor_line = 0
            block.cursor_offset = 0
            block.large_object = -1
            let mutable line = 0
            while line < STAGE1_XRT_LXR_LINES_PER_BLOCK {
                block.line_live[line] = 0
                line += 1
            }
            heap.free_blocks.push(block_id)
            blocks_freed += 1
        }
        block_index += 1
    }
    heap.defrag_blocks.clear()
    heap.remembered.clear()
    heap.remset_ready = false
    heap.remembered_stale_total += remembered_stale
    heap.evac_remembered_processed_total += remembered_processed
    heap.evac_remembered_stale_total += remembered_stale
    heap.refs_updated_roots_total += roots_updated
    heap.refs_updated_remset_total += refs_remset
    heap.refs_updated_copied_total += refs_copied
    heap.refs_updated_log_total += refs_log
    heap.evac_blocks_freed_total += blocks_freed
    let lines_freed = heap.lines_freed_total - lines_start
    heap.evac_lines_freed_total += lines_freed
    heap.evacuations += 1
    let stats = Stage1XrtLxrEvacStats(
        candidates: candidate_count,
        objects_copied: objects_copied,
        bytes_copied: bytes_copied,
        blocks_freed: blocks_freed,
        lines_freed: lines_freed,
        roots_updated: roots_updated,
        remembered_processed: remembered_processed,
        remembered_stale: remembered_stale,
        refs_updated_remset: refs_remset,
        refs_updated_copied: refs_copied,
        refs_updated_log: refs_log,
        refs_updated_roots: roots_updated,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes)
    heap.last_evac = stats
    return Result.ok(value: stats)
}

// ---------------------------------------------------------------- backup trace

function stage1_xrt_lxr_backup_trace_start(mutable heap: Stage1XrtLxrHeap) -> Result<integer, Stage1XrtError> {
    if heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "backup_trace_start: backup trace already active"))
    }
    if heap.defrag_blocks.length() == 0 and heap.config.max_defrag_blocks > 0 then {
        when stage1_xrt_lxr_select_defrag_candidates(heap, heap.config.max_defrag_blocks) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    heap.remembered.clear()
    heap.remset_ready = heap.defrag_blocks.length() > 0
    heap.trace_active = true
    heap.trace_serial += 1
    heap.traces_started += 1
    heap.trace_start_epoch = heap.epoch
    heap.trace_cur_snapshot_roots = 0
    heap.trace_cur_marked_objects = 0
    heap.trace_cur_scanned_objects = 0
    heap.trace_cur_satb_entries = 0
    heap.trace_cur_satb_shaded = 0
    heap.trace_cur_satb_skipped = 0
    heap.trace_cur_mark_skipped_freed = 0
    heap.trace_cur_reclaimed_objects = 0
    heap.trace_cur_reclaimed_bytes = 0
    heap.trace_cur_reclaimed_stuck = 0
    heap.trace_cur_remembered_added = 0
    heap.satb_log.clear()
    heap.satb_log_cursor = 0
    heap.mark_queue.clear()
    let object_count = heap.objects.length()
    let mutable object_index = 0
    while object_index < object_count {
        let mutable obj = heap.objects[object_index]
        obj.mark = false
        obj.scanned = false
        object_index += 1
    }
    let mutable snapshot_roots = 0
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id >= 0 and root_id < heap.objects.length() then {
            if heap.objects[root_id].live then {
                snapshot_roots += 1
                stage1_xrt_lxr_internal_satb_enqueue(heap, root_id)
            }
        }
        root_index += 1
    }
    heap.trace_cur_snapshot_roots = snapshot_roots
    return Result.ok(value: snapshot_roots)
}

function stage1_xrt_lxr_backup_trace_finish(mutable heap: Stage1XrtLxrHeap, evacuate: boolean = true) -> Result<Stage1XrtLxrTraceStats, Stage1XrtError> {
    if not heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_error(
            "backup_trace_finish: no active backup trace"))
    }
    // Final SATB pause: drain lazy work, SATB old-value log, and mark queue.
    let mutable guard = 0
    let mutable progressed = true
    while progressed and guard < 100000000 {
        let units = stage1_xrt_lxr_internal_work_step(heap, 1000000)
        progressed = units > 0
        guard += 1
    }
    // Re-scan current roots (covers roots and edges added during the trace).
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id >= 0 and root_id < heap.objects.length() then {
            if heap.objects[root_id].live then {
                stage1_xrt_lxr_internal_satb_enqueue(heap, root_id)
            }
        }
        root_index += 1
    }
    guard = 0
    progressed = true
    while progressed and guard < 100000000 {
        let units = stage1_xrt_lxr_internal_work_step(heap, 1000000)
        progressed = units > 0
        guard += 1
    }
    heap.trace_active = false
    heap.satb_log.clear()
    heap.satb_log_cursor = 0
    heap.mark_queue.clear()
    let remembered_entries_before = heap.remembered.length()
    let candidates = heap.defrag_blocks.length()
    // Sweep unmarked objects (cyclic garbage and stuck-RC objects).
    let object_count = heap.objects.length()
    let mutable object_index = 0
    while object_index < object_count {
        let obj = heap.objects[object_index]
        if obj.live then {
            if obj.mark then {
                let mutable survivor = heap.objects[object_index]
                survivor.mark = false
                survivor.scanned = false
            } else {
                stage1_xrt_lxr_internal_reclaim_object(heap, object_index, true)
            }
        } else {
            let mutable dead = heap.objects[object_index]
            dead.mark = false
            dead.scanned = false
        }
        object_index += 1
    }
    // Opportunistic evacuation of selected fragmented blocks.
    let mutable evac_stats = stage1_xrt_lxr_internal_empty_evac()
    let mutable evacuated = false
    if evacuate and candidates > 0 then {
        when stage1_xrt_lxr_evacuate_defrag(heap) is {
            Result.ok(value: evac_result) => {
                evac_stats = evac_result
                evacuated = evac_result.objects_copied > 0 or evac_result.blocks_freed > 0
            }
            Result.error(problem: e) => {
                let failed = Stage1XrtLxrTraceStats(
                    trace_serial: heap.trace_serial,
                    start_epoch: heap.trace_start_epoch,
                    end_epoch: heap.epoch,
                    snapshot_roots: heap.trace_cur_snapshot_roots,
                    satb_log_entries: heap.trace_cur_satb_entries,
                    satb_log_shaded: heap.trace_cur_satb_shaded,
                    satb_log_skipped: heap.trace_cur_satb_skipped,
                    marked_objects: heap.trace_cur_marked_objects,
                    scanned_objects: heap.trace_cur_scanned_objects,
                    mark_skipped_freed: heap.trace_cur_mark_skipped_freed,
                    reclaimed_objects: heap.trace_cur_reclaimed_objects,
                    reclaimed_bytes: heap.trace_cur_reclaimed_bytes,
                    reclaimed_stuck: heap.trace_cur_reclaimed_stuck,
                    remembered_added: heap.trace_cur_remembered_added,
                    remembered_entries: remembered_entries_before,
                    candidates: candidates,
                    evacuated: false,
                    evacuated_objects: 0,
                    evacuated_bytes: 0,
                    evac_blocks_freed: 0,
                    evac_refs_updated: 0,
                    live_objects: heap.live_objects,
                    live_bytes: heap.live_bytes)
                heap.last_trace = failed
                heap.traces_completed += 1
                return Result.error(problem: e)
            }
        }
    } else if candidates > 0 then {
        // Trace finished without evacuation; candidates/remset remain ready.
    } else {
        heap.remembered.clear()
        heap.remset_ready = false
    }
    heap.traces_completed += 1
    let evac_refs_updated = evac_stats.refs_updated_roots + evac_stats.refs_updated_remset + evac_stats.refs_updated_copied + evac_stats.refs_updated_log
    let stats = Stage1XrtLxrTraceStats(
        trace_serial: heap.trace_serial,
        start_epoch: heap.trace_start_epoch,
        end_epoch: heap.epoch,
        snapshot_roots: heap.trace_cur_snapshot_roots,
        satb_log_entries: heap.trace_cur_satb_entries,
        satb_log_shaded: heap.trace_cur_satb_shaded,
        satb_log_skipped: heap.trace_cur_satb_skipped,
        marked_objects: heap.trace_cur_marked_objects,
        scanned_objects: heap.trace_cur_scanned_objects,
        mark_skipped_freed: heap.trace_cur_mark_skipped_freed,
        reclaimed_objects: heap.trace_cur_reclaimed_objects,
        reclaimed_bytes: heap.trace_cur_reclaimed_bytes,
        reclaimed_stuck: heap.trace_cur_reclaimed_stuck,
        remembered_added: heap.trace_cur_remembered_added,
        remembered_entries: remembered_entries_before,
        candidates: candidates,
        evacuated: evacuated,
        evacuated_objects: evac_stats.objects_copied,
        evacuated_bytes: evac_stats.bytes_copied,
        evac_blocks_freed: evac_stats.blocks_freed,
        evac_refs_updated: evac_refs_updated,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes)
    heap.last_trace = stats
    return Result.ok(value: stats)
}

function stage1_xrt_lxr_backup_trace(mutable heap: Stage1XrtLxrHeap) -> Result<Stage1XrtLxrTraceStats, Stage1XrtError> {
    when stage1_xrt_lxr_backup_trace_start(heap) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return stage1_xrt_lxr_backup_trace_finish(heap, true)
}

function stage1_xrt_lxr_should_start_backup_trace(heap: Stage1XrtLxrHeap) -> boolean {
    if heap.trace_active then {
        return false
    }
    if heap.blocks.length() == 0 or heap.live_objects == 0 then {
        return false
    }
    let available_blocks = heap.free_blocks.length() + (heap.config.max_blocks - heap.blocks.length())
    if available_blocks <= heap.config.trace_free_block_trigger then {
        return true
    }
    if heap.survival_prediction_permille >= heap.config.survival_trigger_permille then {
        return true
    }
    return false
}

function stage1_xrt_lxr_maybe_backup_trace(mutable heap: Stage1XrtLxrHeap) -> Result<boolean, Stage1XrtError> {
    if not stage1_xrt_lxr_should_start_backup_trace(heap) then {
        return Result.ok(value: false)
    }
    when stage1_xrt_lxr_backup_trace(heap) is {
        Result.ok(value: _) => { return Result.ok(value: true) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: false)
}

function stage1_xrt_lxr_collect(mutable heap: Stage1XrtLxrHeap) -> Result<Stage1XrtLxrCollectStats, Stage1XrtError> {
    let mutable pause_stats = stage1_xrt_lxr_internal_empty_pause(heap.epoch)
    when stage1_xrt_lxr_collect_rc_pause(heap) is {
        Result.ok(value: pause_result) => { pause_stats = pause_result }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let lazy_after = stage1_xrt_lxr_internal_drain_lazy(heap)
    let mutable trace_ran = false
    let mutable trace_stats = stage1_xrt_lxr_internal_empty_trace()
    let mutable evac_stats = stage1_xrt_lxr_internal_empty_evac()
    if heap.trace_active then {
        when stage1_xrt_lxr_backup_trace_finish(heap, true) is {
            Result.ok(value: finished) => {
                trace_ran = true
                trace_stats = finished
                evac_stats = heap.last_evac
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if stage1_xrt_lxr_should_start_backup_trace(heap) then {
        when stage1_xrt_lxr_backup_trace(heap) is {
            Result.ok(value: finished) => {
                trace_ran = true
                trace_stats = finished
                evac_stats = heap.last_evac
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let stats = Stage1XrtLxrCollectStats(
        pause: pause_stats,
        trace_ran: trace_ran,
        trace: trace_stats,
        evac: evac_stats,
        lazy_processed_after: lazy_after)
    return Result.ok(value: stats)
}

// ---------------------------------------------------------------- statistics

function stage1_xrt_lxr_stats(heap: Stage1XrtLxrHeap) -> Stage1XrtLxrStats {
    let mutable blocks_free = 0
    let mutable blocks_partial = 0
    let mutable blocks_full = 0
    let mutable blocks_large = 0
    let mutable blocks_defrag = 0
    let mutable normal_lines_total = 0
    let mutable live_lines = 0
    let block_count = heap.blocks.length()
    let mutable block_id = 0
    while block_id < block_count {
        let block = heap.blocks[block_id]
        if block.state == STAGE1_XRT_LXR_BLOCK_FREE then {
            blocks_free += 1
        } else if block.state == STAGE1_XRT_LXR_BLOCK_PARTIAL then {
            blocks_partial += 1
        } else if block.state == STAGE1_XRT_LXR_BLOCK_FULL then {
            blocks_full += 1
        } else if block.state == STAGE1_XRT_LXR_BLOCK_LARGE then {
            blocks_large += 1
        } else if block.state == STAGE1_XRT_LXR_BLOCK_DEFRAG then {
            blocks_defrag += 1
        }
        if block.state != STAGE1_XRT_LXR_BLOCK_LARGE then {
            normal_lines_total += STAGE1_XRT_LXR_LINES_PER_BLOCK
            live_lines += block.live_lines
        }
        block_id += 1
    }
    let free_lines = normal_lines_total - live_lines
    let mutable fragmentation = 0
    if normal_lines_total > 0 then {
        fragmentation = (free_lines * 1000) / normal_lines_total
    }
    let stuck = stage1_xrt_lxr_internal_count_stuck(heap)
    return Stage1XrtLxrStats(
        epoch: heap.epoch,
        collections: heap.collections,
        traces_started: heap.traces_started,
        traces_completed: heap.traces_completed,
        trace_active: heap.trace_active,
        allocations: heap.allocations,
        copies: heap.copies,
        slots: heap.objects.length(),
        live_objects: heap.live_objects,
        forwarded_stubs: heap.forwarded_stubs,
        rc_reclaimed: heap.rc_reclaimed,
        trace_reclaimed: heap.trace_reclaimed,
        live_bytes: heap.live_bytes,
        rc_reclaimed_bytes: heap.rc_reclaimed_bytes,
        trace_reclaimed_bytes: heap.trace_reclaimed_bytes,
        total_allocated_bytes: heap.total_allocated_bytes,
        bytes_copied_total: heap.bytes_copied_total,
        peak_live_objects: heap.peak_live_objects,
        peak_live_bytes: heap.peak_live_bytes,
        live_large_objects: heap.live_large_objects,
        live_large_bytes: heap.live_large_bytes,
        blocks_total: block_count,
        blocks_free: blocks_free,
        blocks_partial: blocks_partial,
        blocks_full: blocks_full,
        blocks_large: blocks_large,
        blocks_defrag: blocks_defrag,
        free_block_pool: heap.free_blocks.length(),
        partial_block_pool: heap.partial_blocks.length(),
        current_block: heap.current_block,
        peak_blocks: heap.peak_blocks,
        blocks_created_total: heap.blocks_created_total,
        partial_reuses: heap.partial_reuses,
        free_block_reuses: heap.free_block_reuses,
        normal_lines_total: normal_lines_total,
        live_lines: live_lines,
        free_lines: free_lines,
        fragmentation_permille: fragmentation,
        stuck_objects: stuck,
        field_log_entries: heap.field_log.length(),
        lazy_decrement_pending: heap.lazy_decrements.length(),
        lazy_reclaim_pending: heap.lazy_reclaim.length(),
        remembered_entries: heap.remembered.length(),
        defrag_candidates: heap.defrag_blocks.length(),
        satb_log_pending: heap.satb_log.length() - heap.satb_log_cursor,
        mark_queue_pending: heap.mark_queue.length(),
        roots: heap.roots.length(),
        rc_increments_total: heap.rc_increments_total,
        rc_decrements_total: heap.rc_decrements_total,
        rc_stuck_transitions_total: heap.rc_stuck_transitions_total,
        barrier_writes: heap.barrier_writes,
        barrier_coalesced_writes: heap.barrier_coalesced_writes,
        barrier_noops: heap.barrier_noops,
        coalesced_noops_total: heap.coalesced_noops_total,
        young_decrements_skipped_total: heap.young_decrements_skipped_total,
        young_reclaimed_total: heap.young_reclaimed_total,
        lazy_items_processed_total: heap.lazy_items_processed_total,
        lazy_reclaimed_total: heap.lazy_reclaimed_total,
        satb_marked_total: heap.satb_marked_total,
        satb_scanned_total: heap.satb_scanned_total,
        satb_log_shaded_total: heap.satb_log_shaded_total,
        satb_log_skipped_total: heap.satb_log_skipped_total,
        mark_skipped_freed_total: heap.mark_skipped_freed_total,
        remembered_added_total: heap.remembered_added_total,
        objects_copied_total: heap.objects_copied_total,
        evacuations: heap.evacuations,
        survival_prediction_permille: heap.survival_prediction_permille,
        last_survival_permille: heap.last_survival_permille,
        blocks_freed_total: heap.blocks_freed_total,
        lines_freed_total: heap.lines_freed_total,
        trace_reclaimed_stuck_total: heap.trace_reclaimed_stuck_total,
        young_reclaimed_bytes_total: heap.young_reclaimed_bytes_total,
        lazy_reclaimed_bytes_total: heap.lazy_reclaimed_bytes_total,
        field_log_processed_total: heap.field_log_processed_total,
        satb_log_appended_total: heap.satb_log_appended_total,
        satb_log_processed_total: heap.satb_log_processed_total,
        satb_marked_on_reclaim_total: heap.satb_marked_on_reclaim_total,
        satb_scanned_on_reclaim_total: heap.satb_scanned_on_reclaim_total,
        remembered_stale_total: heap.remembered_stale_total,
        refs_updated_roots_total: heap.refs_updated_roots_total,
        refs_updated_remset_total: heap.refs_updated_remset_total,
        refs_updated_copied_total: heap.refs_updated_copied_total,
        refs_updated_log_total: heap.refs_updated_log_total,
        evac_blocks_freed_total: heap.evac_blocks_freed_total,
        evac_remembered_processed_total: heap.evac_remembered_processed_total,
        evac_remembered_stale_total: heap.evac_remembered_stale_total,
        evac_lines_freed_total: heap.evac_lines_freed_total)
}

// ---------------------------------------------------------------- fingerprint

function stage1_xrt_lxr_internal_mix(state: integer, value: integer) -> integer {
    let mutable hash = state & 4294967295
    let mutable word = value
    let mutable byte_index = 0
    while byte_index < 8 {
        hash = (hash * 16777619) ^ (word & 255)
        hash = hash & 4294967295
        word = word >> 8
        byte_index += 1
    }
    return hash
}

function stage1_xrt_lxr_internal_mix_flag(state: integer, flag: boolean) -> integer {
    if flag then {
        return stage1_xrt_lxr_internal_mix(state, 1)
    }
    return stage1_xrt_lxr_internal_mix(state, 0)
}

// Deterministic 32-bit FNV-like fingerprint over the entire observable heap
// state (objects, side metadata, blocks/lines, pools, logs, queues, remset,
// trace state, and statistics).
function stage1_xrt_lxr_fingerprint(heap: Stage1XrtLxrHeap) -> integer {
    let mutable hash = 2166136261
    hash = stage1_xrt_lxr_internal_mix(hash, heap.epoch)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.current_block)
    hash = stage1_xrt_lxr_internal_mix_flag(hash, heap.trace_active)
    hash = stage1_xrt_lxr_internal_mix_flag(hash, heap.remset_ready)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_serial)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_start_epoch)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_snapshot_roots)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_marked_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_scanned_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_satb_entries)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_satb_shaded)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_satb_skipped)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_mark_skipped_freed)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_reclaimed_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_reclaimed_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_reclaimed_stuck)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_cur_remembered_added)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.survival_prediction_permille)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.last_survival_permille)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.epoch_allocations)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.allocations)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.copies)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.live_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.live_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.live_large_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.live_large_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_reclaimed)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_reclaimed_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_reclaimed)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_reclaimed_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.trace_reclaimed_stuck_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.forwarded_stubs)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.peak_live_objects)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.peak_live_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.total_allocated_bytes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.bytes_copied_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.peak_blocks)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.blocks_created_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.partial_reuses)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.free_block_reuses)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.lines_freed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.blocks_freed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.barrier_writes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.barrier_coalesced_writes)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.barrier_noops)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.field_log_processed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.coalesced_noops_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_increments_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_decrements_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_stuck_transitions_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.young_decrements_skipped_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.young_reclaimed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.young_reclaimed_bytes_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.lazy_items_processed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.lazy_reclaimed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.lazy_reclaimed_bytes_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.collections)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.traces_started)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.traces_completed)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_log_appended_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_log_processed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_log_shaded_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_log_skipped_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_marked_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_scanned_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_marked_on_reclaim_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_scanned_on_reclaim_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.mark_skipped_freed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.remembered_added_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.remembered_stale_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.refs_updated_roots_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.refs_updated_remset_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.refs_updated_copied_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.refs_updated_log_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.evacuations)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.objects_copied_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.evac_blocks_freed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.evac_remembered_processed_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.evac_remembered_stale_total)
    hash = stage1_xrt_lxr_internal_mix(hash, heap.evac_lines_freed_total)
    // Roots.
    let mutable index = 0
    while index < heap.roots.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.roots[index])
        index += 1
    }
    // Objects and RC side metadata.
    index = 0
    while index < heap.objects.length() {
        let obj = heap.objects[index]
        hash = stage1_xrt_lxr_internal_mix(hash, obj.kind)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.size)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.footprint)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.live)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.large)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.block)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.start_line)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.span_lines)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.start_offset)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.block_span)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.birth_epoch)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.mark)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.scanned)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.queued)
        hash = stage1_xrt_lxr_internal_mix_flag(hash, obj.forwarded)
        hash = stage1_xrt_lxr_internal_mix(hash, obj.forward_to)
        hash = stage1_xrt_lxr_internal_mix(hash, heap.rc_meta[index])
        let mutable item = 0
        while item < obj.payload.length() {
            hash = stage1_xrt_lxr_internal_mix(hash, obj.payload[item])
            item += 1
        }
        item = 0
        while item < obj.log_slot.length() {
            hash = stage1_xrt_lxr_internal_mix(hash, obj.log_slot[item])
            item += 1
        }
        item = 0
        while item < obj.large_blocks.length() {
            hash = stage1_xrt_lxr_internal_mix(hash, obj.large_blocks[item])
            item += 1
        }
        index += 1
    }
    // Blocks and line metadata.
    index = 0
    while index < heap.blocks.length() {
        let block = heap.blocks[index]
        hash = stage1_xrt_lxr_internal_mix(hash, block.state)
        hash = stage1_xrt_lxr_internal_mix(hash, block.live_lines)
        hash = stage1_xrt_lxr_internal_mix(hash, block.cursor_line)
        hash = stage1_xrt_lxr_internal_mix(hash, block.cursor_offset)
        hash = stage1_xrt_lxr_internal_mix(hash, block.large_object)
        let mutable line = 0
        while line < STAGE1_XRT_LXR_LINES_PER_BLOCK {
            hash = stage1_xrt_lxr_internal_mix(hash, block.line_live[line])
            hash = stage1_xrt_lxr_internal_mix(hash, block.line_gen[line])
            line += 1
        }
        index += 1
    }
    index = 0
    while index < heap.free_blocks.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.free_blocks[index])
        index += 1
    }
    index = 0
    while index < heap.partial_blocks.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.partial_blocks[index])
        index += 1
    }
    index = 0
    while index < heap.defrag_blocks.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.defrag_blocks[index])
        index += 1
    }
    // Field log, lazy queues, remembered set, SATB log, mark queue.
    index = 0
    while index < heap.field_log.length() {
        let entry = heap.field_log[index]
        hash = stage1_xrt_lxr_internal_mix(hash, entry.owner)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.field)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.old)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.new)
        index += 1
    }
    index = 0
    while index < heap.lazy_decrements.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.lazy_decrements[index])
        index += 1
    }
    index = 0
    while index < heap.lazy_reclaim.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.lazy_reclaim[index])
        index += 1
    }
    index = 0
    while index < heap.remembered.length() {
        let entry = heap.remembered[index]
        hash = stage1_xrt_lxr_internal_mix(hash, entry.owner)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.field)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.source_gen)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.target_block)
        index += 1
    }
    index = 0
    while index < heap.satb_log.length() {
        let entry = heap.satb_log[index]
        hash = stage1_xrt_lxr_internal_mix(hash, entry.owner)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.field)
        hash = stage1_xrt_lxr_internal_mix(hash, entry.old)
        index += 1
    }
    hash = stage1_xrt_lxr_internal_mix(hash, heap.satb_log_cursor)
    index = 0
    while index < heap.mark_queue.length() {
        hash = stage1_xrt_lxr_internal_mix(hash, heap.mark_queue[index])
        index += 1
    }
    return hash
}

// ---------------------------------------------------------------- verify

function stage1_xrt_lxr_internal_verify_error(message: string) -> Stage1XrtError {
    return stage1_xrt_lxr_internal_error("verify: " + message)
}

function stage1_xrt_lxr_verify(heap: Stage1XrtLxrHeap) -> Result<unit, Stage1XrtError> {
    let object_count = heap.objects.length()
    if heap.rc_meta.length() != object_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "rc_meta length " + string(heap.rc_meta.length()) + " does not match object table length " + string(object_count)))
    }
    if heap.epoch < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "epoch " + string(heap.epoch) + " is negative"))
    }
    let block_count = heap.blocks.length()
    if block_count > heap.config.max_blocks then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "block count " + string(block_count) + " exceeds max_blocks " + string(heap.config.max_blocks)))
    }
    if heap.blocks_created_total != block_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "blocks_created_total " + string(heap.blocks_created_total) + " does not match block count " + string(block_count)))
    }
    if heap.peak_blocks < block_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "peak_blocks " + string(heap.peak_blocks) + " is below block count " + string(block_count)))
    }
    // Object table scan.
    let mutable live_objects = 0
    let mutable live_bytes = 0
    let mutable live_large_objects = 0
    let mutable live_large_bytes = 0
    let mutable forwarded_count = 0
    let mutable rc_reclaimed_count = 0
    let mutable rc_reclaimed_bytes = 0
    let mutable trace_reclaimed_count = 0
    let mutable trace_reclaimed_bytes = 0
    let mutable footprint_sum = 0
    let mutable stuck_count = 0
    let mutable incoming: [integer] = []
    let mutable expected_lines: [integer] = []
    let mutable expected_large_owner: [integer] = []
    let mutable block_index = 0
    while block_index < block_count {
        let block = heap.blocks[block_index]
        let mutable line = 0
        while line < STAGE1_XRT_LXR_LINES_PER_BLOCK {
            expected_lines.push(0)
            line += 1
        }
        expected_large_owner.push(-1)
        block_index += 1
    }
    let mutable object_index = 0
    while object_index < object_count {
        incoming.push(0)
        object_index += 1
    }
    object_index = 0
    while object_index < object_count {
        let obj = heap.objects[object_index]
        let rc = heap.rc_meta[object_index]
        if rc < 0 or rc > STAGE1_XRT_LXR_RC_STUCK then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " rc_meta " + string(rc) + " is outside 0..3"))
        }
        if obj.kind < STAGE1_XRT_LXR_KIND_BYTES or obj.kind > STAGE1_XRT_LXR_KIND_REFS then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " has invalid kind " + string(obj.kind)))
        }
        if obj.size < 0 or obj.size > STAGE1_XRT_LXR_MAX_OBJECT_SIZE then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " has invalid size " + string(obj.size)))
        }
        let expected_footprint = stage1_xrt_lxr_internal_footprint(obj.kind, obj.size)
        if obj.footprint != expected_footprint then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " footprint " + string(obj.footprint)
                    + " does not match computed " + string(expected_footprint)))
        }
        if obj.footprint <= 0 or obj.footprint > STAGE1_XRT_LXR_MAX_OBJECT_BYTES then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " has invalid footprint " + string(obj.footprint)))
        }
        if obj.birth_epoch < 0 or obj.birth_epoch > heap.epoch then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "object " + string(object_index) + " birth_epoch " + string(obj.birth_epoch)
                    + " is outside 0.." + string(heap.epoch)))
        }
        footprint_sum += obj.footprint
        if obj.live then {
            live_objects += 1
            live_bytes += obj.footprint
            if obj.forwarded then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "object " + string(object_index) + " is live and forwarded"))
            }
            if obj.forward_to != -1 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "live object " + string(object_index) + " has forward_to " + string(obj.forward_to)))
            }
            if obj.payload.length() != obj.size then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "object " + string(object_index) + " payload length " + string(obj.payload.length())
                        + " does not match size " + string(obj.size)))
            }
            if obj.kind == STAGE1_XRT_LXR_KIND_BYTES then {
                let mutable byte_index = 0
                while byte_index < obj.size {
                    let byte_value = obj.payload[byte_index]
                    if byte_value < 0 or byte_value > 255 then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "object " + string(object_index) + " byte " + string(byte_index)
                                + " has value " + string(byte_value) + " outside 0..255"))
                    }
                    byte_index += 1
                }
            }
            if rc >= STAGE1_XRT_LXR_RC_STUCK then {
                stuck_count += 1
            }
            if obj.large then {
                live_large_objects += 1
                live_large_bytes += obj.footprint
                let expected_span_blocks = (obj.footprint + STAGE1_XRT_LXR_BLOCK_BYTES - 1) / STAGE1_XRT_LXR_BLOCK_BYTES
                if obj.block_span != expected_span_blocks then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "large object " + string(object_index) + " block_span " + string(obj.block_span)
                            + " does not match expected " + string(expected_span_blocks)))
                }
                if obj.large_blocks.length() != obj.block_span then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "large object " + string(object_index) + " large_blocks length "
                            + string(obj.large_blocks.length()) + " does not match block_span " + string(obj.block_span)))
                }
                if obj.start_line != 0 or obj.start_offset != 0 then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "large object " + string(object_index) + " has non-zero start line/offset"))
                }
                if obj.span_lines != obj.block_span * STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "large object " + string(object_index) + " span_lines " + string(obj.span_lines)
                            + " does not match block_span * 128"))
                }
                if obj.block != obj.large_blocks[0] then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "large object " + string(object_index) + " block " + string(obj.block)
                            + " is not the first large block"))
                }
                let mutable large_index = 0
                while large_index < obj.large_blocks.length() {
                    let large_block_id = obj.large_blocks[large_index]
                    if large_block_id < 0 or large_block_id >= block_count then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "large object " + string(object_index) + " block id " + string(large_block_id) + " is out of range"))
                    }
                    if expected_large_owner[large_block_id] != -1 then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "block " + string(large_block_id) + " is owned by two large objects"))
                    }
                    expected_large_owner[large_block_id] = object_index
                    let large_block = heap.blocks[large_block_id]
                    if large_block.state != STAGE1_XRT_LXR_BLOCK_LARGE then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "large object " + string(object_index) + " block " + string(large_block_id)
                                + " has state " + stage1_xrt_lxr_internal_block_state_name(large_block.state) + ", expected large"))
                    }
                    if large_block.large_object != object_index then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "large block " + string(large_block_id) + " large_object " + string(large_block.large_object)
                                + " does not match object " + string(object_index)))
                    }
                    let mutable line = 0
                    while line < STAGE1_XRT_LXR_LINES_PER_BLOCK {
                        if large_block.line_live[line] != 0 then {
                            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                                "large block " + string(large_block_id) + " line " + string(line) + " has non-zero line_live"))
                        }
                        line += 1
                    }
                    large_index += 1
                }
            } else {
                if obj.block < 0 or obj.block >= block_count then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "normal object " + string(object_index) + " block " + string(obj.block) + " is out of range"))
                }
                let owning_block = heap.blocks[obj.block]
                if owning_block.state == STAGE1_XRT_LXR_BLOCK_LARGE then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "normal object " + string(object_index) + " lies in large block " + string(obj.block)))
                }
                if obj.block_span != 1 or obj.large_blocks.length() != 0 then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "normal object " + string(object_index) + " has invalid block_span/large_blocks"))
                }
                let expected_span = (obj.footprint + STAGE1_XRT_LXR_LINE_BYTES - 1) / STAGE1_XRT_LXR_LINE_BYTES
                if obj.span_lines != expected_span then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " span_lines " + string(obj.span_lines)
                            + " does not match expected " + string(expected_span)))
                }
                if obj.start_line < 0 or obj.span_lines < 1 or obj.start_line + obj.span_lines > STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " start_line " + string(obj.start_line)
                            + " span_lines " + string(obj.span_lines) + " exceeds block bounds"))
                }
                if obj.start_offset < 0 or obj.start_offset >= STAGE1_XRT_LXR_LINE_BYTES then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " start_offset " + string(obj.start_offset) + " is out of range"))
                }
                if obj.span_lines > 1 and obj.start_offset != 0 then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " spans lines with non-zero start_offset " + string(obj.start_offset)))
                }
                if obj.start_offset + obj.footprint > obj.span_lines * STAGE1_XRT_LXR_LINE_BYTES then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " start_offset + footprint exceeds its line span"))
                }
                let mutable line_offset = 0
                while line_offset < obj.span_lines {
                    let line_index = obj.block * STAGE1_XRT_LXR_LINES_PER_BLOCK + obj.start_line + line_offset
                    expected_lines[line_index] += 1
                    line_offset += 1
                }
            }
            if obj.kind == STAGE1_XRT_LXR_KIND_REFS then {
                if obj.log_slot.length() != obj.size then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " log_slot length " + string(obj.log_slot.length())
                            + " does not match size " + string(obj.size)))
                }
                let mutable field = 0
                while field < obj.size {
                    let target = obj.payload[field]
                    if target != STAGE1_XRT_LXR_NULL_REF then {
                        if target < 0 or target >= object_count then {
                            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                                "object " + string(object_index) + " reference " + string(field)
                                    + " target " + string(target) + " is out of range"))
                        }
                        let target_obj = heap.objects[target]
                        if not target_obj.live or target_obj.forwarded then {
                            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                                "object " + string(object_index) + " reference " + string(field)
                                    + " is dangling: target " + string(target) + " is not live"))
                        }
                        incoming[target] += 1
                    }
                    field += 1
                }
            } else {
                if obj.log_slot.length() != 0 then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "non-ref object " + string(object_index) + " has non-empty log_slot"))
                }
            }
            if not heap.trace_active then {
                if obj.mark or obj.scanned then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " has mark/scanned bit set while no trace is active"))
                }
            } else {
                if obj.scanned and not obj.mark then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "object " + string(object_index) + " is scanned but not marked during trace"))
                }
            }
            if obj.queued then {
                if rc != STAGE1_XRT_LXR_RC_ZERO then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "queued object " + string(object_index) + " has rc " + string(rc) + ", expected 0"))
                }
                if not stage1_xrt_lxr_internal_list_contains(heap.lazy_reclaim, object_index) then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "queued object " + string(object_index) + " is missing from lazy_reclaim"))
                }
            }
        } else {
            if rc != 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "dead/forwarded object " + string(object_index) + " has rc_meta " + string(rc) + ", expected 0"))
            }
            if obj.payload.length() != 0 or obj.log_slot.length() != 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "dead/forwarded object " + string(object_index) + " retains payload/log_slot"))
            }
            if obj.block != -1 or obj.start_line != 0 or obj.span_lines != 0 or obj.start_offset != 0 or obj.block_span != 0 or obj.large_blocks.length() != 0 or obj.large then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "dead/forwarded object " + string(object_index) + " retains placement metadata"))
            }
            if obj.mark or obj.scanned or obj.queued then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "dead/forwarded object " + string(object_index) + " retains flags"))
            }
            if obj.forwarded then {
                forwarded_count += 1
                if obj.forward_to < 0 or obj.forward_to >= object_count or obj.forward_to == object_index then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "forwarded object " + string(object_index) + " has invalid forward_to " + string(obj.forward_to)))
                }
                let resolved = stage1_xrt_lxr_internal_resolve(heap, object_index)
                if resolved < 0 or resolved >= object_count then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "forwarded object " + string(object_index) + " does not resolve to a valid slot"))
                }
                if heap.objects[resolved].forwarded then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "forwarded object " + string(object_index) + " resolves to another forwarded object"))
                }
            } else {
                if obj.forward_to != -1 then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "dead object " + string(object_index) + " has forward_to " + string(obj.forward_to)))
                }
                if obj.trace_freed then {
                    trace_reclaimed_count += 1
                    trace_reclaimed_bytes += obj.footprint
                } else {
                    rc_reclaimed_count += 1
                    rc_reclaimed_bytes += obj.footprint
                }
            }
        }
        object_index += 1
    }
    // Block metadata, pools, line liveness, defrag candidates.
    let mutable expected_live_lines = 0
    let mutable expected_normal_lines = 0
    block_index = 0
    while block_index < block_count {
        let block = heap.blocks[block_index]
        if block.line_live.length() != STAGE1_XRT_LXR_LINES_PER_BLOCK then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " line_live length " + string(block.line_live.length()) + " does not match 128"))
        }
        if block.line_gen.length() != STAGE1_XRT_LXR_LINES_PER_BLOCK then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " line_gen length " + string(block.line_gen.length()) + " does not match 128"))
        }
        if block.state < STAGE1_XRT_LXR_BLOCK_FREE or block.state > STAGE1_XRT_LXR_BLOCK_DEFRAG then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " has invalid state " + string(block.state)))
        }
        if block.cursor_line < 0 or block.cursor_line > STAGE1_XRT_LXR_LINES_PER_BLOCK then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " cursor_line " + string(block.cursor_line) + " is out of range"))
        }
        if block.cursor_offset < 0 or block.cursor_offset >= STAGE1_XRT_LXR_LINE_BYTES then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " cursor_offset " + string(block.cursor_offset) + " is out of range"))
        }
        if block.cursor_line == STAGE1_XRT_LXR_LINES_PER_BLOCK and block.cursor_offset != 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " has cursor_offset at end of block"))
        }
        let mutable counted_live_lines = 0
        let mutable line = 0
        while line < STAGE1_XRT_LXR_LINES_PER_BLOCK {
            if block.line_live[line] < 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "block " + string(block_index) + " line " + string(line) + " has negative line_live"))
            }
            if block.line_gen[line] < 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "block " + string(block_index) + " line " + string(line) + " has negative line_gen"))
            }
            if block.line_live[line] > 0 then {
                counted_live_lines += 1
            }
            let expected = expected_lines[block_index * STAGE1_XRT_LXR_LINES_PER_BLOCK + line]
            if block.line_live[line] != expected then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "block " + string(block_index) + " line " + string(line) + " line_live "
                        + string(block.line_live[line]) + " does not match live objects " + string(expected)))
            }
            line += 1
        }
        if block.live_lines != counted_live_lines then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(block_index) + " live_lines " + string(block.live_lines)
                    + " does not match counted " + string(counted_live_lines)))
        }
        if block.state == STAGE1_XRT_LXR_BLOCK_LARGE then {
            if block.large_object < 0 or block.large_object >= object_count then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "large block " + string(block_index) + " has invalid large_object " + string(block.large_object)))
            }
            if expected_large_owner[block_index] != block.large_object then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "large block " + string(block_index) + " owner " + string(block.large_object)
                        + " does not match live large object " + string(expected_large_owner[block_index])))
            }
            if block.live_lines != 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "large block " + string(block_index) + " has non-zero live_lines " + string(block.live_lines)))
            }
        } else {
            if block.large_object != -1 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "non-large block " + string(block_index) + " has large_object " + string(block.large_object)))
            }
            expected_live_lines += counted_live_lines
            expected_normal_lines += STAGE1_XRT_LXR_LINES_PER_BLOCK
            if block.state == STAGE1_XRT_LXR_BLOCK_FREE and block.live_lines != 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "free block " + string(block_index) + " has live_lines " + string(block.live_lines)))
            }
            if block.state == STAGE1_XRT_LXR_BLOCK_PARTIAL and (block.live_lines <= 0 or block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK) then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "partial block " + string(block_index) + " has invalid live_lines " + string(block.live_lines)))
            }
            if block.state == STAGE1_XRT_LXR_BLOCK_FULL and block.live_lines != STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "full block " + string(block_index) + " has live_lines " + string(block.live_lines)))
            }
            if block.state == STAGE1_XRT_LXR_BLOCK_DEFRAG and block.live_lines >= STAGE1_XRT_LXR_LINES_PER_BLOCK then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "defrag block " + string(block_index) + " is full"))
            }
        }
        if block.state == STAGE1_XRT_LXR_BLOCK_FREE and (block.cursor_line != 0 or block.cursor_offset != 0) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "free block " + string(block_index) + " has non-zero cursor"))
        }
        block_index += 1
    }
    // Pools, current block, defrag set, disjointness and exhaustiveness.
    let mutable seen_free = 0
    let mutable free_index = 0
    while free_index < heap.free_blocks.length() {
        let id = heap.free_blocks[free_index]
        if id < 0 or id >= block_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "free_blocks contains out-of-range block " + string(id)))
        }
        if heap.blocks[id].state != STAGE1_XRT_LXR_BLOCK_FREE then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "free_blocks contains non-free block " + string(id)))
        }
        if id == heap.current_block then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "free_blocks contains current block " + string(id)))
        }
        let mutable dup = 0
        let mutable scan = 0
        while scan < free_index {
            if heap.free_blocks[scan] == id then {
                dup += 1
            }
            scan += 1
        }
        if dup > 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "free_blocks contains duplicate block " + string(id)))
        }
        seen_free += 1
        free_index += 1
    }
    let mutable seen_partial = 0
    let mutable partial_index = 0
    while partial_index < heap.partial_blocks.length() {
        let id = heap.partial_blocks[partial_index]
        if id < 0 or id >= block_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "partial_blocks contains out-of-range block " + string(id)))
        }
        if heap.blocks[id].state != STAGE1_XRT_LXR_BLOCK_PARTIAL then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "partial_blocks contains non-partial block " + string(id)))
        }
        if id == heap.current_block then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "partial_blocks contains current block " + string(id)))
        }
        if stage1_xrt_lxr_internal_list_contains(heap.free_blocks, id) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "block " + string(id) + " appears in both free_blocks and partial_blocks"))
        }
        let mutable dup = 0
        let mutable scan = 0
        while scan < partial_index {
            if heap.partial_blocks[scan] == id then {
                dup += 1
            }
            scan += 1
        }
        if dup > 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "partial_blocks contains duplicate block " + string(id)))
        }
        seen_partial += 1
        partial_index += 1
    }
    let mutable seen_defrag = 0
    let mutable defrag_index = 0
    while defrag_index < heap.defrag_blocks.length() {
        let id = heap.defrag_blocks[defrag_index]
        if id < 0 or id >= block_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag_blocks contains out-of-range block " + string(id)))
        }
        if heap.blocks[id].state != STAGE1_XRT_LXR_BLOCK_DEFRAG then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag_blocks contains non-defrag block " + string(id)))
        }
        if id == heap.current_block then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag_blocks contains current block " + string(id)))
        }
        if stage1_xrt_lxr_internal_list_contains(heap.free_blocks, id) or stage1_xrt_lxr_internal_list_contains(heap.partial_blocks, id) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag block " + string(id) + " also appears in a free/partial pool"))
        }
        let mutable dup = 0
        let mutable scan = 0
        while scan < defrag_index {
            if heap.defrag_blocks[scan] == id then {
                dup += 1
            }
            scan += 1
        }
        if dup > 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag_blocks contains duplicate block " + string(id)))
        }
        seen_defrag += 1
        defrag_index += 1
    }
    if heap.current_block != -1 then {
        if heap.current_block < 0 or heap.current_block >= block_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "current_block " + string(heap.current_block) + " is out of range"))
        }
        let current = heap.blocks[heap.current_block]
        if current.state != STAGE1_XRT_LXR_BLOCK_FREE and current.state != STAGE1_XRT_LXR_BLOCK_PARTIAL then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "current_block " + string(heap.current_block) + " has state "
                    + stage1_xrt_lxr_internal_block_state_name(current.state)))
        }
        if stage1_xrt_lxr_internal_list_contains(heap.free_blocks, heap.current_block) or stage1_xrt_lxr_internal_list_contains(heap.partial_blocks, heap.current_block) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "current_block " + string(heap.current_block) + " appears in a pool"))
        }
    }
    let mutable scan_block = 0
    while scan_block < block_count {
        let state = heap.blocks[scan_block].state
        if state == STAGE1_XRT_LXR_BLOCK_FREE and scan_block != heap.current_block then {
            if not stage1_xrt_lxr_internal_list_contains(heap.free_blocks, scan_block) then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "free block " + string(scan_block) + " is missing from free_blocks"))
            }
        }
        if state == STAGE1_XRT_LXR_BLOCK_PARTIAL and scan_block != heap.current_block then {
            if not stage1_xrt_lxr_internal_list_contains(heap.partial_blocks, scan_block) then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "partial block " + string(scan_block) + " is missing from partial_blocks"))
            }
        }
        if state == STAGE1_XRT_LXR_BLOCK_DEFRAG and not stage1_xrt_lxr_internal_list_contains(heap.defrag_blocks, scan_block) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "defrag block " + string(scan_block) + " is missing from defrag_blocks"))
        }
        if state == STAGE1_XRT_LXR_BLOCK_FULL and (stage1_xrt_lxr_internal_list_contains(heap.free_blocks, scan_block) or stage1_xrt_lxr_internal_list_contains(heap.partial_blocks, scan_block)) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "full block " + string(scan_block) + " appears in a pool"))
        }
        if state == STAGE1_XRT_LXR_BLOCK_LARGE and (stage1_xrt_lxr_internal_list_contains(heap.free_blocks, scan_block) or stage1_xrt_lxr_internal_list_contains(heap.partial_blocks, scan_block)) then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "large block " + string(scan_block) + " appears in a pool"))
        }
        scan_block += 1
    }
    if seen_free != heap.free_blocks.length() or seen_partial != heap.partial_blocks.length() or seen_defrag != heap.defrag_blocks.length() then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "pool count mismatch"))
    }
    // Roots.
    let mutable root_counts: [integer] = []
    object_index = 0
    while object_index < object_count {
        root_counts.push(0)
        object_index += 1
    }
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id < 0 or root_id >= object_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "root " + string(root_index) + " id " + string(root_id) + " is out of range"))
        }
        let root_obj = heap.objects[root_id]
        if not root_obj.live or root_obj.forwarded then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "root " + string(root_index) + " points to non-live object " + string(root_id)))
        }
        root_counts[root_id] += 1
        root_index += 1
    }
    // Field log entries.
    let mutable log_index = 0
    while log_index < heap.field_log.length() {
        let entry = heap.field_log[log_index]
        if entry.owner >= 0 then {
            if entry.owner >= object_count then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "field_log entry " + string(log_index) + " owner " + string(entry.owner) + " is out of range"))
            }
            let owner_obj = heap.objects[entry.owner]
            if not owner_obj.live or owner_obj.kind != STAGE1_XRT_LXR_KIND_REFS then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "field_log entry " + string(log_index) + " owner " + string(entry.owner) + " is not a live refs object"))
            }
            if entry.field < 0 or entry.field >= owner_obj.size then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "field_log entry " + string(log_index) + " field " + string(entry.field) + " is out of range"))
            }
            if owner_obj.log_slot[entry.field] != log_index then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "field_log entry " + string(log_index) + " is not referenced by owner log_slot"))
            }
            if entry.new != owner_obj.payload[entry.field] then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "field_log entry " + string(log_index) + " new " + string(entry.new)
                        + " does not match current field value " + string(owner_obj.payload[entry.field])))
            }
            if entry.old != STAGE1_XRT_LXR_NULL_REF then {
                if entry.old < 0 or entry.old >= object_count then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "field_log entry " + string(log_index) + " old " + string(entry.old) + " is out of range"))
                }
                if heap.objects[entry.old].forwarded then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "field_log entry " + string(log_index) + " old " + string(entry.old) + " is a forwarded id"))
                }
            }
        }
        log_index += 1
    }
    // Per-object log_slot consistency.
    object_index = 0
    while object_index < object_count {
        let obj = heap.objects[object_index]
        if obj.live and obj.kind == STAGE1_XRT_LXR_KIND_REFS then {
            let mutable field = 0
            while field < obj.log_slot.length() {
                let slot = obj.log_slot[field]
                if slot != -1 then {
                    if slot < 0 or slot >= heap.field_log.length() then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "object " + string(object_index) + " field " + string(field)
                                + " log_slot " + string(slot) + " is out of range"))
                    }
                    let entry = heap.field_log[slot]
                    if entry.owner != object_index or entry.field != field then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "object " + string(object_index) + " field " + string(field)
                                + " log_slot " + string(slot) + " does not point back to the field"))
                    }
                }
                field += 1
            }
        }
        object_index += 1
    }
    // Lazy queues.
    let mutable lazy_index = 0
    while lazy_index < heap.lazy_decrements.length() {
        let id = heap.lazy_decrements[lazy_index]
        if id < 0 or id >= object_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "lazy_decrements entry " + string(lazy_index) + " id " + string(id) + " is out of range"))
        }
        if heap.objects[id].forwarded then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "lazy_decrements contains forwarded id " + string(id)))
        }
        lazy_index += 1
    }
    lazy_index = 0
    while lazy_index < heap.lazy_reclaim.length() {
        let id = heap.lazy_reclaim[lazy_index]
        if id < 0 or id >= object_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "lazy_reclaim entry " + string(lazy_index) + " id " + string(id) + " is out of range"))
        }
        if heap.objects[id].forwarded then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "lazy_reclaim contains forwarded id " + string(id)))
        }
        let mutable scan = 0
        while scan < lazy_index {
            if heap.lazy_reclaim[scan] == id then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "lazy_reclaim contains duplicate id " + string(id)))
            }
            scan += 1
        }
        lazy_index += 1
    }
    // Remembered set and remset_ready.
    let mutable rem_index = 0
    while rem_index < heap.remembered.length() {
        let entry = heap.remembered[rem_index]
        if entry.owner < 0 or entry.owner >= object_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "remembered entry " + string(rem_index) + " owner " + string(entry.owner) + " is out of range"))
        }
        if entry.field < 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "remembered entry " + string(rem_index) + " has negative field"))
        }
        if entry.source_gen < -1 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "remembered entry " + string(rem_index) + " has invalid source_gen " + string(entry.source_gen)))
        }
        if entry.target_block < 0 or entry.target_block >= block_count then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "remembered entry " + string(rem_index) + " target_block " + string(entry.target_block) + " is out of range"))
        }
        if heap.objects[entry.owner].live and heap.objects[entry.owner].kind == STAGE1_XRT_LXR_KIND_REFS then {
            if entry.field >= heap.objects[entry.owner].size then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "remembered entry " + string(rem_index) + " field " + string(entry.field) + " is out of range for live owner"))
            }
        }
        rem_index += 1
    }
    if heap.remembered.length() > 0 and heap.defrag_blocks.length() == 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "remembered set is non-empty without defrag candidates"))
    }
    if not heap.remset_ready and heap.remembered.length() > 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "remembered set is non-empty while remset_ready is false"))
    }
    // Trace state.
    if not heap.trace_active then {
        if heap.satb_log.length() != 0 or heap.satb_log_cursor != 0 or heap.mark_queue.length() != 0 then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "trace queues are non-empty while no trace is active"))
        }
    } else {
        if heap.satb_log_cursor < 0 or heap.satb_log_cursor > heap.satb_log.length() then {
            return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                "satb_log_cursor " + string(heap.satb_log_cursor) + " is out of range"))
        }
        let mutable satb_index = 0
        while satb_index < heap.satb_log.length() {
            let entry = heap.satb_log[satb_index]
            if entry.old != STAGE1_XRT_LXR_NULL_REF then {
                if entry.old < 0 or entry.old >= object_count then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "satb_log entry " + string(satb_index) + " old " + string(entry.old) + " is out of range"))
                }
            }
            if entry.field < 0 then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "satb_log entry " + string(satb_index) + " has negative field"))
            }
            satb_index += 1
        }
        let mutable queue_index = 0
        while queue_index < heap.mark_queue.length() {
            let id = heap.mark_queue[queue_index]
            if id < 0 or id >= object_count then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "mark_queue entry " + string(queue_index) + " id " + string(id) + " is out of range"))
            }
            if heap.objects[id].live and not heap.objects[id].mark then {
                return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                    "mark_queue live id " + string(id) + " is not marked"))
            }
            let mutable scan = 0
            while scan < queue_index {
                if heap.mark_queue[scan] == id then {
                    return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                        "mark_queue contains duplicate id " + string(id)))
                }
                scan += 1
            }
            queue_index += 1
        }
    }
    // Counter and equation checks.
    if heap.allocations + heap.copies != object_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "allocations " + string(heap.allocations) + " + copies " + string(heap.copies)
                + " does not match object table length " + string(object_count)))
    }
    if live_objects + forwarded_count + rc_reclaimed_count + trace_reclaimed_count != object_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "live + forwarded + rc_reclaimed + trace_reclaimed does not match object table length"))
    }
    if heap.live_objects != live_objects then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "live_objects " + string(heap.live_objects) + " does not match scanned " + string(live_objects)))
    }
    if heap.live_bytes != live_bytes then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "live_bytes " + string(heap.live_bytes) + " does not match scanned " + string(live_bytes)))
    }
    if heap.live_large_objects != live_large_objects or heap.live_large_bytes != live_large_bytes then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "live large-object counters do not match scanned large objects"))
    }
    if heap.forwarded_stubs != forwarded_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "forwarded_stubs " + string(heap.forwarded_stubs) + " does not match scanned " + string(forwarded_count)))
    }
    if heap.rc_reclaimed != rc_reclaimed_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "rc_reclaimed " + string(heap.rc_reclaimed) + " does not match scanned " + string(rc_reclaimed_count)))
    }
    if heap.rc_reclaimed_bytes != rc_reclaimed_bytes then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "rc_reclaimed_bytes " + string(heap.rc_reclaimed_bytes) + " does not match scanned " + string(rc_reclaimed_bytes)))
    }
    if heap.trace_reclaimed != trace_reclaimed_count then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "trace_reclaimed " + string(heap.trace_reclaimed) + " does not match scanned " + string(trace_reclaimed_count)))
    }
    if heap.trace_reclaimed_bytes != trace_reclaimed_bytes then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "trace_reclaimed_bytes " + string(heap.trace_reclaimed_bytes) + " does not match scanned " + string(trace_reclaimed_bytes)))
    }
    if footprint_sum != heap.total_allocated_bytes + heap.bytes_copied_total then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "total object footprint " + string(footprint_sum) + " does not match total_allocated_bytes "
                + string(heap.total_allocated_bytes) + " + bytes_copied_total " + string(heap.bytes_copied_total)))
    }
    if heap.peak_live_objects < heap.live_objects then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "peak_live_objects " + string(heap.peak_live_objects) + " is below live_objects " + string(heap.live_objects)))
    }
    if heap.peak_live_bytes < heap.live_bytes then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "peak_live_bytes " + string(heap.peak_live_bytes) + " is below live_bytes " + string(heap.live_bytes)))
    }
    // Non-negative lifetime counters.
    if heap.allocations < 0 or heap.copies < 0 or heap.collections < 0 or heap.traces_started < 0 or heap.traces_completed < 0 or heap.evacuations < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error("negative lifetime counter"))
    }
    if heap.rc_increments_total < 0 or heap.rc_decrements_total < 0 or heap.barrier_writes < 0 or heap.barrier_noops < 0 then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error("negative RC/barrier counter"))
    }
    if heap.remembered.length() > 0 and not heap.remset_ready and not heap.trace_active then {
        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
            "remembered set is not ready"))
    }
    // Exact RC invariant at clean boundaries: no pending field log, no lazy
    // work, no active trace.  Stuck objects (rc == 3) are exempt; all other
    // live objects must have rc == roots + live incoming references (which
    // must be < 3, otherwise saturation would have made them stuck).
    let clean = heap.field_log.length() == 0 and heap.lazy_decrements.length() == 0 and heap.lazy_reclaim.length() == 0 and not heap.trace_active
    if clean then {
        object_index = 0
        while object_index < object_count {
            let obj = heap.objects[object_index]
            if obj.live then {
                let rc = heap.rc_meta[object_index]
                if rc != STAGE1_XRT_LXR_RC_STUCK then {
                    let actual = root_counts[object_index] + incoming[object_index]
                    if actual >= STAGE1_XRT_LXR_RC_STUCK then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "live object " + string(object_index) + " has " + string(actual)
                                + " incoming references but rc " + string(rc) + " is not stuck"))
                    }
                    if rc != actual then {
                        return Result.error(problem: stage1_xrt_lxr_internal_verify_error(
                            "live object " + string(object_index) + " rc " + string(rc)
                                + " does not match incoming references " + string(actual)))
                    }
                }
            }
            object_index += 1
        }
    }
    return Result.ok(value: ())
}
