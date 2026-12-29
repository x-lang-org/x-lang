// X stage1 runtime-core pure-X DATAS-style generational GC prototype
// (module stage1_xrt_datas)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// simulation of a generational garbage collector modelled on .NET's GC with
// DATAS (Dynamic Adaptation To Application Sizes; opt-in in .NET 8, default
// for Server GC in .NET 9+).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_datas_smoke.x` and
// `compiler/stage1/tests/xrt_gc_wave8_smoke.x`.  It is deliberately separate
// from the simple stop-the-world mark-sweep baseline in `stage1_xrt_alloc.x`
// and the ZGC-style prototype in `stage1_xrt_zgc.x`.
//
// .NET GC / DATAS concepts modelled:
//   - Generations: objects are born in gen0, survive into gen1, then promote
//     into gen2 (old generation).  Ephemeral collections are gen0-only or
//     gen0+gen1; gen2 is collected only by full GCs.
//   - Large Object Heap (LOH): objects whose modeled footprint is at least
//     `loh_threshold_bytes` (default 85000, the .NET LOH threshold) are
//     allocated directly into the LOH.  LOH objects are never moved or aged
//     by ephemeral collections; they are collected only by full GCs.
//   - Card table write barrier: each old (gen2/LOH) object has a modeled
//     address; cards cover `card_bytes` modeled bytes (default 256).  Storing
//     a young reference into an old object marks the card containing the
//     owner's base address dirty.  Ephemeral GCs scan every old object that
//     overlaps a dirty card as an additional root source for young objects.
//     Cards are cleared and recomputed after each ephemeral collection so the
//     remembered set remains complete for the remaining young generation.
//   - Background vs compacting full GC: a background full GC marks from
//     roots and sweeps dead objects without moving survivors (leaving holes,
//     i.e. fragmentation).  A blocking compacting full GC relocates live gen2
//     objects densely (and, in this prototype, LOH objects too; see
//     simplifications), rewrites every reference and root, and eliminates
//     fragmentation.
//   - LDS (Live Data Size): estimated as old-generation live bytes =
//     (gen2 committed bytes - gen2 fragmentation) + (LOH committed bytes -
//     LOH fragmentation), which equals live gen2 + live LOH bytes.  This
//     mirrors the .NET approximation "total old-generation size minus
//     fragmentation" (or promoted bytes after a full GC).
//   - BCD (Budget Computed via DATAS): an upper bound on the total gen0
//     budget as a function of application size.  The multiplier is
//     m = clamp((20 - conserve_memory) * 1000 / sqrt(LDS_bytes), min_m, max_m)
//     using .NET defaults conserve_memory = 5, min_m = 0.1, max_m = 10.0
//     (stored in thousandths: 100 and 10000).  The formula is written with
//     LDS in MB in .NET docs: m = (20 - C) / sqrt(LDS_MB); multiplying by
//     sqrt(1000*1000) gives (20 - C) * 1000 / sqrt(LDS_bytes).  BCD =
//     LDS * m * (gen0_growth_percent / 100), with gen0_growth_percent default
//     100 (factor 1.0).  The simulated BCD is floored at
//     min_gen0_budget_bytes so an empty heap still makes progress.
//   - TCP (Throughput Cost Percentage): modeled as
//     (GC pause time + allocation wait time) / (mutator time + wait time +
//     pause time) in basis points (200 = 2%).  Default target is 2%.  The
//     actual gen0 budget starts at BCD and is adjusted after collecting
//     `tcp_window` (default 3) TCP samples: the median sample is compared
//     with the target, the budget shrinks when TCP is above target and
//     doubles (capped by BCD) when below target.  Actual budget is always
//     <= BCD.
//   - Dynamic heap count: with DATAS enabled and no explicit heap count the
//     collector starts with 1 heap (workstation-like) and adapts between 1
//     and the effective maximum (max_heaps or cores).  At each median-of-3
//     tuning point: median TCP > 10% grows aggressively toward a 5% goal
//     (adds at least half the remaining heap headroom, minimum 1); TCP in
//     5%-10% steps up by one heap; TCP <= target with more than one heap
//     steps down by one heap; 2%-5% keeps the count (tradeoff).  Each heap
//     owns an allocation context with its own remaining gen0 budget;
//     allocation requests are assigned to heap `thread % heap_count`.
//     Threads that hit an exhausted heap/budget pay a modeled wait cost and
//     trigger a policy-driven collection.
//   - Gen2 budget / conserve memory: with conserve_memory C (default 5),
//     gen2_budget = (10 / C - 1) * LDS * 0.5 = (10 - C) * LDS / (2 * C)
//     (C = 5 gives 0.5 * LDS), floored at min_gen2_budget_bytes.  Desired
//     old size = LDS + gen2_budget.  A compacting full GC is due when old
//     generation fragmentation is at/above `fragmentation_threshold_percent`,
//     when old committed bytes exceed the desired size, or when LDS has
//     dropped to at most `peak_drop_percent` of the peak LDS since the last
//     compacting GC (peak-to-low-load transition).  A background full GC is
//     due when bytes promoted/allocated into the old generation since the
//     last full GC reach the gen2 budget.
//   - Enable/disable: DATAS disabled models traditional server GC: fixed
//     heap count = cores (or explicit heap count), gen0 budget adapted from
//     the observed survival rate (low survival doubles, high survival halves,
//     bounded by min/max gen0 budget), and a simpler gen2 trigger
//     max(LDS, min_gen2_budget_bytes).  Explicit heap count pins the heap
//     count and disables dynamic heap-count adaptation while keeping the
//     DATAS budget policy active (a documented divergence from .NET, where
//     specifying GCHeapCount disables DATAS entirely; see limits below).
//
// Model (deterministic sequential simulation on X data structures):
//   - No real threads, clocks, randomness, hash maps, or iteration-order
//     dependence.  Workload requests, thread ids, mutator cost, pause cost,
//     and wait cost are explicit deterministic numbers; "background" GC is
//     simulated as a non-compacting full collection with its own pause cost,
//     not as concurrent work.
//   - Modeled bytes: every object has a footprint
//     HEADER_BYTES(16) + payload_bytes + ref_fields * WORD_BYTES(8).  Payload
//     bytes are modeled as `payload_bytes / 8` signed 64-bit words plus up to
//     7 trailing bytes; the backing `words` list is stored lazily (empty means
//     all zero) and is materialized only when a word or byte is written.
//     Byte `i` (0..payload_bytes-1) is lane `i % 8` of word `i / 8`
//     (little-endian); word fill fills full words and leaves trailing partial
//     bytes zero.  Reference fields are X integer lists of object ids or
//     NULL_REF (-1).  Object ids
//     are dense object-table indices that change after every collection
//     (dead slots are removed and live objects are renumbered); roots and
//     reference fields are rewritten through an old-id -> new-id map.  Use
//     `find_by_tag` to locate an object after a collection.
//   - Addresses are modeled offsets: gen2 objects live in [0, gen2_committed),
//     LOH objects live in [LOH_ADDR_BASE, LOH_ADDR_BASE + loh_committed).
//     After each collection the table is rebuilt in canonical order:
//     gen2 (ascending address), LOH (ascending address), gen1, gen0.  New
//     gen0 allocations are appended; new LOH allocations are appended with
//     increasing addresses (relative LOH order stays ascending).
//   - Fragmentation is tracked per segment: committed bytes minus live bytes.
//     Background full GC sweeps dead objects (removed from the table) but
//     leaves committed bytes unchanged, creating holes.  Compacting full GC
//     relayouts gen2 and LOH densely from their segment bases, updates every
//     address/ref/root, and sets committed = live for both segments.
//   - Card table is a sparse sorted list of dirty card numbers rather than a
//     dense byte array; a store marks the card containing the owner's base
//     address (fields are not individually addressed).  A dirty card can
//     remain dirty conservatively after a reference is overwritten until the
//     next collection recomputes the set.
//
// Public API (qualified as stage1_xrt_datas.<name>; declarations carry the
// `stage1_xrt_datas_` prefix):
//
//   Constants:
//     GEN0 = 0, GEN1 = 1, GEN2 = 2, GEN_LOH = 3
//     NULL_REF = -1, HEADER_BYTES = 16, WORD_BYTES = 8
//     LOH_ADDR_BASE = 1099511627776, MAX_PAYLOAD_BYTES = 1048576,
//     MAX_REF_FIELDS = 1024, MAX_OBJECT_BYTES = 2097152,
//     GC_NONE = 0, GC_GEN0 = 1, GC_GEN1 = 2, GC_BACKGROUND_FULL = 3,
//     GC_COMPACTING_FULL = 4, EVENT_LIMIT = 4096
//
//   Config and heap lifecycle:
//     config_default() -> Stage1XrtDatasConfig
//       // enabled=true, cores=8, max_heaps=0 (=> cores), explicit_heap_count=0,
//       // conserve_memory=5, max_multiplier_milli=10000 (10.0),
//       // min_multiplier_milli=100 (0.1), gen0_growth_percent=100,
//       // target_tcp_bp=200 (2%), tcp_window=3, loh_threshold_bytes=85000,
//       // min_gen0_budget_bytes=4096, initial_gen0_budget_bytes=262144,
//       // max_gen0_budget_bytes=67108864, min_gen2_budget_bytes=4096,
//       // fragmentation_threshold_percent=25, peak_drop_percent=50,
//       // gen1_interval=4, card_bytes=256, alloc_base_cost_ns=100,
//       // alloc_bytes_per_cost_ns=64, wait_penalty_ns=1000,
//       // gc_base_pause_ns=50, gc_pause_per_object_ns=5,
//       // full_pause_base_ns=200, full_pause_per_object_ns=10,
//       // compact_pause_per_object_ns=20, max_objects=1048576,
//       // max_heap_bytes=0 (unlimited)
//     config_validate(config) -> Result<unit, Stage1XrtError>
//     heap_new() -> Stage1XrtDatasHeap          // default config
//     heap_new_with_config(config) -> Result<Stage1XrtDatasHeap, Stage1XrtError>
//     object_footprint(payload_bytes, ref_fields) -> Result<integer, ...>
//     effective_max_heaps(config) -> integer
//
//   DATAS formulas (pure, validated):
//     multiplier_milli(lds_bytes, conserve_memory, min_multiplier_milli,
//                      max_multiplier_milli) -> Result<integer, ...>
//     bcd_formula(lds_bytes, conserve_memory, min_multiplier_milli,
//                 max_multiplier_milli, gen0_growth_percent)
//       -> Result<integer, ...>                 // raw LDS * m * growth%
//     gen2_budget_formula(lds_bytes, conserve_memory)
//       -> Result<integer, ...>                 // (10-C)*LDS/(2*C)
//
//   Allocation and mutator API:
//     alloc(mutable heap, payload_bytes, ref_fields = 0, tag = 0)
//       -> Result<integer, Stage1XrtError>      // thread = allocation_requests
//     alloc_on(mutable heap, thread, payload_bytes, ref_fields = 0, tag = 0)
//       -> Result<integer, Stage1XrtError>      // heap = thread % heap_count
//     alloc_bytes(mutable heap, payload_bytes, fill = 0, tag = 0)
//       -> Result<integer, Stage1XrtError>      // fill 0..255 fills every byte
//     alloc_words(mutable heap, word_count, fill = 0, tag = 0)
//       -> Result<integer, Stage1XrtError>      // word_count*8 payload bytes
//     store_ref(mutable heap, owner, field, target) -> Result<unit, ...>
//     get_ref(heap, owner, field) -> Result<integer, ...>
//     get_word(heap, id, index) -> Result<integer, ...>
//     set_word(mutable heap, id, index, value) -> Result<unit, ...>
//     get_byte(heap, id, index) -> Result<integer, ...>
//     set_byte(mutable heap, id, index, value) -> Result<unit, ...>
//     object_info(heap, id) -> Result<Stage1XrtDatasObjectInfo, ...>
//     object_bytes(heap, id) -> Result<integer, ...>
//     is_live(heap, id) -> boolean
//     find_by_tag(heap, tag) -> Option<integer>
//
//   Roots:
//     root_add(mutable heap, id) -> Result<unit, Stage1XrtError>
//     root_pop(mutable heap) -> Option<integer>
//     root_remove(mutable heap, id) -> boolean
//     root_clear(mutable heap)
//     root_count(heap) -> integer
//     root_at(heap, index) -> Option<integer>
//     root_contains(heap, id) -> boolean
//
//   Collections and policy driver:
//     collect_gen0(mutable heap) -> Stage1XrtDatasCollection
//     collect_gen1(mutable heap) -> Stage1XrtDatasCollection
//     collect_full(mutable heap, compacting = false)
//       -> Stage1XrtDatasCollection
//     collect_background_full(mutable heap) -> Stage1XrtDatasCollection
//     collect_compacting_full(mutable heap) -> Stage1XrtDatasCollection
//     collect(mutable heap) -> Stage1XrtDatasCollection
//       // policy-driven auto collection: compacting full if due, else
//       // background full if due, else gen1 if interval reached, else gen0
//     compaction_due(heap) -> boolean
//     full_gc_due(heap) -> boolean
//     run_cycle(mutable heap, allocations, payload_bytes, ref_fields = 0,
//               tag_base = 0) -> Result<Stage1XrtDatasStats, Stage1XrtError>
//       // deterministic allocation burst; budget exhaustion auto-collects
//
//   Statistics, events, invariants, fingerprint:
//     stats(heap) -> Stage1XrtDatasStats
//     verify(heap) -> Result<unit, Stage1XrtError>
//     event_count(heap) -> integer
//     event_at(heap, index) -> Option<Stage1XrtDatasEvent>
//     fingerprint(heap) -> integer               // deterministic FNV-1a hash
//
//   Typed errors (Stage1XrtError with deterministic messages): invalid
//   config fields, invalid ids/fields/threads/sizes, out-of-memory against
//   config.max_objects or config.max_heap_bytes, and verify failures.
//
// Honest simplifications and limits:
//   - Simulation only; no real threads, concurrent/background marking,
//     safepoints, write-barrier code generation, or raw memory.  "Background"
//     GC is a sequential non-compacting full collection with modeled cost.
//   - Modeled bytes and nanoseconds are accounting units, not real storage or
//     time; payload bytes are stored as lazy 64-bit word lists for word/byte
//     access (empty list = all zero), so backing X records/lists are far
//     larger than modeled footprints.  Payload access is data-only: there is
//     no pointer bitmap, so payload words never hold traced references.
//   - LOH is simplified to a separate address segment.  Unlike .NET's
//     default (LOH is not compacted), our compacting full GC also compacts
//     LOH objects and updates references, so a single compacting pass
//     restores zero fragmentation; background full GC leaves LOH holes.
//   - Card table is sparse (sorted dirty card numbers) and marks the card of
//     an old object's base address rather than the exact field address; an
//     ephemeral GC scans the whole old object if its card overlaps a dirty
//     card.  Cards are cleared and recomputed after ephemeral collections
//     (conservative dirty cards may exist between collections).
//   - Object ids are table indices and are renumbered after every collection
//     (roots/refs rewritten); callers must use find_by_tag instead of holding
//     raw ids across a GC.  There are no finalizers, weak references, pinned
//     handles, explicit free, or object payload mutation beyond reference
//     slots and the data-only word/byte payload view.
//   - Policy thresholds and cost formulas are approximations of .NET DATAS:
//     TCP is pause+wait over mutator+wait+pause in steady-state windows; the
//     budget control law (proportional shrink, 2x grow capped by BCD), heap
//     count step rules (5%/10% thresholds, half-headroom aggressive growth,
//     shrink at <= target), BCD/gen2 floors, fragmentation threshold, and
//     traditional survival-rate budget rule (10%/50% thresholds) are
//     documented prototype choices, not exact CoreCLR constants.  Explicit
//     heap count pins heaps but keeps DATAS budget tuning active, whereas
//     .NET disables DATAS when GCHeapCount is specified.
//   - max_objects and max_heap_bytes are hard simulation caps checked on
//     allocation (after one auto collection attempt); OOM errors leave the
//     request uncounted except allocation_requests/allocation_failures.
//   - Single-threaded and not alias-safe: record fields are public for
//     inspection/tests, but callers must mutate the heap only through this
//     API.  Direct field mutation can violate invariants and is detected by
//     verify, not prevented.  Event history is capped at EVENT_LIMIT (4096)
//     entries; further events increment events_dropped.  verify is
//     O(objects + refs + dirty_cards * old_objects) and intended for tests.

module stage1_xrt_datas

import math
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_DATAS_GEN0 = 0
constant STAGE1_XRT_DATAS_GEN1 = 1
constant STAGE1_XRT_DATAS_GEN2 = 2
constant STAGE1_XRT_DATAS_GEN_LOH = 3

constant STAGE1_XRT_DATAS_NULL_REF = -1
constant STAGE1_XRT_DATAS_HEADER_BYTES = 16
constant STAGE1_XRT_DATAS_WORD_BYTES = 8
constant STAGE1_XRT_DATAS_LOH_ADDR_BASE = 1099511627776
constant STAGE1_XRT_DATAS_MAX_PAYLOAD_BYTES = 1048576
constant STAGE1_XRT_DATAS_MAX_REF_FIELDS = 1024
constant STAGE1_XRT_DATAS_MAX_OBJECT_BYTES = 2097152
constant STAGE1_XRT_DATAS_MAX_LDS_BYTES = 1099511627776
constant STAGE1_XRT_DATAS_EVENT_LIMIT = 4096

constant STAGE1_XRT_DATAS_GC_NONE = 0
constant STAGE1_XRT_DATAS_GC_GEN0 = 1
constant STAGE1_XRT_DATAS_GC_GEN1 = 2
constant STAGE1_XRT_DATAS_GC_BACKGROUND_FULL = 3
constant STAGE1_XRT_DATAS_GC_COMPACTING_FULL = 4

constant STAGE1_XRT_DATAS_DEFAULT_CORES = 8
constant STAGE1_XRT_DATAS_DEFAULT_CONSERVE_MEMORY = 5
constant STAGE1_XRT_DATAS_DEFAULT_MAX_MULTIPLIER_MILLI = 10000
constant STAGE1_XRT_DATAS_DEFAULT_MIN_MULTIPLIER_MILLI = 100
constant STAGE1_XRT_DATAS_DEFAULT_GEN0_GROWTH_PERCENT = 100
constant STAGE1_XRT_DATAS_DEFAULT_TARGET_TCP_BP = 200
constant STAGE1_XRT_DATAS_DEFAULT_TCP_WINDOW = 3
constant STAGE1_XRT_DATAS_DEFAULT_LOH_THRESHOLD = 85000
constant STAGE1_XRT_DATAS_DEFAULT_MIN_GEN0_BUDGET = 4096
constant STAGE1_XRT_DATAS_DEFAULT_INITIAL_GEN0_BUDGET = 262144
constant STAGE1_XRT_DATAS_DEFAULT_MAX_GEN0_BUDGET = 67108864
constant STAGE1_XRT_DATAS_DEFAULT_MIN_GEN2_BUDGET = 4096
constant STAGE1_XRT_DATAS_DEFAULT_FRAGMENTATION_PERCENT = 25
constant STAGE1_XRT_DATAS_DEFAULT_PEAK_DROP_PERCENT = 50
constant STAGE1_XRT_DATAS_DEFAULT_GEN1_INTERVAL = 4
constant STAGE1_XRT_DATAS_DEFAULT_CARD_BYTES = 256
constant STAGE1_XRT_DATAS_DEFAULT_ALLOC_BASE_COST_NS = 100
constant STAGE1_XRT_DATAS_DEFAULT_ALLOC_BYTES_PER_COST_NS = 64
constant STAGE1_XRT_DATAS_DEFAULT_WAIT_PENALTY_NS = 1000
constant STAGE1_XRT_DATAS_DEFAULT_GC_BASE_PAUSE_NS = 50
constant STAGE1_XRT_DATAS_DEFAULT_GC_PAUSE_PER_OBJECT_NS = 5
constant STAGE1_XRT_DATAS_DEFAULT_FULL_PAUSE_BASE_NS = 200
constant STAGE1_XRT_DATAS_DEFAULT_FULL_PAUSE_PER_OBJECT_NS = 10
constant STAGE1_XRT_DATAS_DEFAULT_COMPACT_PAUSE_PER_OBJECT_NS = 20
constant STAGE1_XRT_DATAS_DEFAULT_MAX_OBJECTS = 1048576

// ---------------------------------------------------------------- types

record Stage1XrtDatasConfig {
    enabled: boolean,
    cores: integer,
    max_heaps: integer,
    explicit_heap_count: integer,
    conserve_memory: integer,
    max_multiplier_milli: integer,
    min_multiplier_milli: integer,
    gen0_growth_percent: integer,
    target_tcp_bp: integer,
    tcp_window: integer,
    loh_threshold_bytes: integer,
    min_gen0_budget_bytes: integer,
    initial_gen0_budget_bytes: integer,
    max_gen0_budget_bytes: integer,
    min_gen2_budget_bytes: integer,
    fragmentation_threshold_percent: integer,
    peak_drop_percent: integer,
    gen1_interval: integer,
    card_bytes: integer,
    alloc_base_cost_ns: integer,
    alloc_bytes_per_cost_ns: integer,
    wait_penalty_ns: integer,
    gc_base_pause_ns: integer,
    gc_pause_per_object_ns: integer,
    full_pause_base_ns: integer,
    full_pause_per_object_ns: integer,
    compact_pause_per_object_ns: integer,
    max_objects: integer,
    max_heap_bytes: integer,
}

// One live object.  `size` is the modeled footprint
// HEADER_BYTES + payload_bytes + refs.length() * WORD_BYTES.  `addr` is -1
// for gen0/gen1 objects, a modeled offset in [0, gen2_committed) for gen2,
// and LOH_ADDR_BASE + offset for LOH.
record Stage1XrtDatasObject {
    gen: integer,
    age: integer,
    payload_bytes: integer,
    size: integer,
    refs: [integer],
    tag: integer,
    addr: integer,
    mark: boolean,
    words: [integer],
}

// Per-heap allocation context.  `remaining_budget` is the gen0 budget left
// for this heap in the current allocation window; `allocations` and
// `allocated_bytes` count allocations assigned to this heap since the last
// heap-count change (or heap creation).
record Stage1XrtDatasAllocContext {
    index: integer,
    remaining_budget: integer,
    allocations: integer,
    allocated_bytes: integer,
    waits: integer,
    wait_time_ns: integer,
}

record Stage1XrtDatasEvent {
    seq: integer,
    kind: string,
    gen: integer,
    lds_bytes: integer,
    bcd_bytes: integer,
    gen0_budget: integer,
    tcp_bp: integer,
    heap_count: integer,
    pause_ns: integer,
    wait_ns: integer,
    reclaimed_bytes: integer,
    promoted_bytes: integer,
    fragmentation_bytes: integer,
    heap_bytes: integer,
    detail: string,
}

record Stage1XrtDatasObjectInfo {
    id: integer,
    gen: integer,
    age: integer,
    payload_bytes: integer,
    size: integer,
    ref_fields: integer,
    tag: integer,
    addr: integer,
    mark: boolean,
}

record Stage1XrtDatasStats {
    enabled: boolean,
    lds_bytes: integer,
    bcd_bytes: integer,
    gen0_budget_bytes: integer,
    gen2_budget_bytes: integer,
    desired_old_bytes: integer,
    tcp_bp: integer,
    median_tcp_bp: integer,
    tcp_samples: integer,
    heap_count: integer,
    max_heaps: integer,
    cores: integer,
    heap_adaptation: boolean,
    gen0_collections: integer,
    gen1_collections: integer,
    background_full_collections: integer,
    compacting_collections: integer,
    full_collections: integer,
    total_collections: integer,
    gc_pauses_ns: integer,
    mutator_time_ns: integer,
    wait_events: integer,
    wait_time_ns: integer,
    promoted_objects: integer,
    promoted_bytes: integer,
    promoted_since_full_gc: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    compaction_moved_objects: integer,
    compaction_moved_bytes: integer,
    fragmentation_bytes: integer,
    gen2_fragmentation_bytes: integer,
    loh_fragmentation_bytes: integer,
    heap_bytes: integer,
    live_objects: integer,
    live_bytes: integer,
    gen0_objects: integer,
    gen1_objects: integer,
    gen2_objects: integer,
    loh_objects: integer,
    gen0_bytes: integer,
    gen1_bytes: integer,
    gen2_bytes: integer,
    loh_bytes: integer,
    gen2_committed_bytes: integer,
    loh_committed_bytes: integer,
    allocations: integer,
    allocation_requests: integer,
    allocation_failures: integer,
    total_allocated_bytes: integer,
    total_payload_bytes: integer,
    roots: integer,
    dirty_cards: integer,
    write_barrier_stores: integer,
    card_dirty_marks: integer,
    cards_scanned: integer,
    cards_cleared: integer,
    budget_adjustments: integer,
    budget_increases: integer,
    budget_decreases: integer,
    heap_count_changes: integer,
    heap_count_grows: integer,
    heap_count_shrinks: integer,
    last_gc_kind: integer,
    last_pause_ns: integer,
    peak_lds_bytes: integer,
    events: integer,
    events_dropped: integer,
}

record Stage1XrtDatasCollection {
    kind: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    promoted_objects: integer,
    promoted_bytes: integer,
    moved_objects: integer,
    moved_bytes: integer,
    pause_ns: integer,
    wait_ns: integer,
    tcp_bp: integer,
    lds_bytes: integer,
    bcd_bytes: integer,
    gen0_budget_bytes: integer,
    gen2_budget_bytes: integer,
    fragmentation_before: integer,
    fragmentation_after: integer,
    heap_bytes: integer,
    heap_count: integer,
    live_objects: integer,
    live_bytes: integer,
    total_collections: integer,
}

record Stage1XrtDatasHeap {
    config: Stage1XrtDatasConfig,
    objects: [Stage1XrtDatasObject],
    roots: [integer],
    dirty_cards: [integer],
    heaps: [Stage1XrtDatasAllocContext],
    heap_count: integer,
    heap_adaptation: boolean,
    lds_bytes: integer,
    bcd_bytes: integer,
    gen2_budget_bytes: integer,
    desired_old_bytes: integer,
    actual_gen0_budget: integer,
    peak_lds_bytes: integer,
    last_tcp_bp: integer,
    median_tcp_bp: integer,
    tcp_samples: [integer],
    window_mutator_ns: integer,
    window_wait_ns: integer,
    window_allocated_bytes: integer,
    allocation_requests: integer,
    allocations: integer,
    allocation_failures: integer,
    total_allocated_bytes: integer,
    total_payload_bytes: integer,
    live_objects: integer,
    live_bytes: integer,
    gen0_objects: integer,
    gen1_objects: integer,
    gen2_objects: integer,
    loh_objects: integer,
    gen0_bytes: integer,
    gen1_bytes: integer,
    gen2_bytes: integer,
    loh_bytes: integer,
    gen2_committed_bytes: integer,
    loh_committed_bytes: integer,
    old_fragmentation_bytes: integer,
    gen0_collections: integer,
    gen1_collections: integer,
    background_full_collections: integer,
    compacting_collections: integer,
    full_collections: integer,
    total_collections: integer,
    gc_pauses_ns: integer,
    mutator_time_ns: integer,
    wait_events: integer,
    wait_time_ns: integer,
    promoted_objects: integer,
    promoted_bytes: integer,
    promoted_since_full_gc: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    compaction_moved_objects: integer,
    compaction_moved_bytes: integer,
    card_dirty_marks: integer,
    write_barrier_stores: integer,
    cards_scanned: integer,
    cards_cleared: integer,
    budget_adjustments: integer,
    budget_increases: integer,
    budget_decreases: integer,
    heap_count_changes: integer,
    heap_count_grows: integer,
    heap_count_shrinks: integer,
    gen0_since_gen1: integer,
    last_gc_kind: integer,
    last_pause_ns: integer,
    last_gc_reclaimed_bytes: integer,
    last_gc_promoted_bytes: integer,
    last_gc_moved_bytes: integer,
    last_gc_fragmentation_before: integer,
    last_gc_fragmentation_after: integer,
    event_seq: integer,
    events_dropped: integer,
    events: [Stage1XrtDatasEvent],
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_datas_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_datas: " + message)
}

function stage1_xrt_datas_internal_gen_name(gen: integer) -> string {
    if gen == STAGE1_XRT_DATAS_GEN0 then {
        return "gen0"
    }
    if gen == STAGE1_XRT_DATAS_GEN1 then {
        return "gen1"
    }
    if gen == STAGE1_XRT_DATAS_GEN2 then {
        return "gen2"
    }
    if gen == STAGE1_XRT_DATAS_GEN_LOH then {
        return "loh"
    }
    return "unknown"
}

function stage1_xrt_datas_internal_gc_kind_name(kind: integer) -> string {
    if kind == STAGE1_XRT_DATAS_GC_NONE then {
        return "none"
    }
    if kind == STAGE1_XRT_DATAS_GC_GEN0 then {
        return "gen0"
    }
    if kind == STAGE1_XRT_DATAS_GC_GEN1 then {
        return "gen1"
    }
    if kind == STAGE1_XRT_DATAS_GC_BACKGROUND_FULL then {
        return "full_background"
    }
    if kind == STAGE1_XRT_DATAS_GC_COMPACTING_FULL then {
        return "full_compacting"
    }
    return "unknown"
}

function stage1_xrt_datas_internal_footprint(payload_bytes: integer, ref_fields: integer) -> integer {
    return STAGE1_XRT_DATAS_HEADER_BYTES + payload_bytes + ref_fields * STAGE1_XRT_DATAS_WORD_BYTES
}

function stage1_xrt_datas_internal_size_error(payload_bytes: integer, ref_fields: integer) -> Option<Stage1XrtError> {
    if payload_bytes < 0 or payload_bytes > STAGE1_XRT_DATAS_MAX_PAYLOAD_BYTES then {
        return Option.some(value: stage1_xrt_datas_internal_error(
            "payload size " + string(payload_bytes) + " must be between 0 and "
                + string(STAGE1_XRT_DATAS_MAX_PAYLOAD_BYTES)))
    }
    if ref_fields < 0 or ref_fields > STAGE1_XRT_DATAS_MAX_REF_FIELDS then {
        return Option.some(value: stage1_xrt_datas_internal_error(
            "reference field count " + string(ref_fields) + " must be between 0 and "
                + string(STAGE1_XRT_DATAS_MAX_REF_FIELDS)))
    }
    let footprint = stage1_xrt_datas_internal_footprint(payload_bytes, ref_fields)
    if footprint > STAGE1_XRT_DATAS_MAX_OBJECT_BYTES then {
        return Option.some(value: stage1_xrt_datas_internal_error(
            "object footprint " + string(footprint) + " exceeds maximum "
                + string(STAGE1_XRT_DATAS_MAX_OBJECT_BYTES)))
    }
    return Option.none
}

function stage1_xrt_datas_internal_copy_config(config: Stage1XrtDatasConfig) -> Stage1XrtDatasConfig {
    return Stage1XrtDatasConfig(
        enabled: config.enabled,
        cores: config.cores,
        max_heaps: config.max_heaps,
        explicit_heap_count: config.explicit_heap_count,
        conserve_memory: config.conserve_memory,
        max_multiplier_milli: config.max_multiplier_milli,
        min_multiplier_milli: config.min_multiplier_milli,
        gen0_growth_percent: config.gen0_growth_percent,
        target_tcp_bp: config.target_tcp_bp,
        tcp_window: config.tcp_window,
        loh_threshold_bytes: config.loh_threshold_bytes,
        min_gen0_budget_bytes: config.min_gen0_budget_bytes,
        initial_gen0_budget_bytes: config.initial_gen0_budget_bytes,
        max_gen0_budget_bytes: config.max_gen0_budget_bytes,
        min_gen2_budget_bytes: config.min_gen2_budget_bytes,
        fragmentation_threshold_percent: config.fragmentation_threshold_percent,
        peak_drop_percent: config.peak_drop_percent,
        gen1_interval: config.gen1_interval,
        card_bytes: config.card_bytes,
        alloc_base_cost_ns: config.alloc_base_cost_ns,
        alloc_bytes_per_cost_ns: config.alloc_bytes_per_cost_ns,
        wait_penalty_ns: config.wait_penalty_ns,
        gc_base_pause_ns: config.gc_base_pause_ns,
        gc_pause_per_object_ns: config.gc_pause_per_object_ns,
        full_pause_base_ns: config.full_pause_base_ns,
        full_pause_per_object_ns: config.full_pause_per_object_ns,
        compact_pause_per_object_ns: config.compact_pause_per_object_ns,
        max_objects: config.max_objects,
        max_heap_bytes: config.max_heap_bytes)
}

function stage1_xrt_datas_internal_config_error(field: string, value: integer, requirement: string) -> Option<Stage1XrtError> {
    return Option.some(value: stage1_xrt_datas_internal_error(
        "config " + field + " = " + string(value) + " " + requirement))
}

function stage1_xrt_datas_internal_validate_config(config: Stage1XrtDatasConfig) -> Option<Stage1XrtError> {
    if config.cores < 1 or config.cores > 256 then {
        return stage1_xrt_datas_internal_config_error("cores", config.cores, "must be between 1 and 256")
    }
    if config.max_heaps < 0 or config.max_heaps > config.cores then {
        return stage1_xrt_datas_internal_config_error("max_heaps", config.max_heaps, "must be 0..cores")
    }
    if config.explicit_heap_count < 0 or config.explicit_heap_count > config.cores then {
        return stage1_xrt_datas_internal_config_error("explicit_heap_count", config.explicit_heap_count, "must be 0..cores")
    }
    if config.conserve_memory < 1 or config.conserve_memory > 9 then {
        return stage1_xrt_datas_internal_config_error("conserve_memory", config.conserve_memory, "must be between 1 and 9")
    }
    if config.min_multiplier_milli < 1 then {
        return stage1_xrt_datas_internal_config_error("min_multiplier_milli", config.min_multiplier_milli, "must be positive")
    }
    if config.max_multiplier_milli < 1 then {
        return stage1_xrt_datas_internal_config_error("max_multiplier_milli", config.max_multiplier_milli, "must be positive")
    }
    if config.min_multiplier_milli > config.max_multiplier_milli then {
        return Option.some(value: stage1_xrt_datas_internal_error(
            "config min_multiplier_milli " + string(config.min_multiplier_milli)
                + " exceeds max_multiplier_milli " + string(config.max_multiplier_milli)))
    }
    if config.gen0_growth_percent < 1 or config.gen0_growth_percent > 1000 then {
        return stage1_xrt_datas_internal_config_error("gen0_growth_percent", config.gen0_growth_percent, "must be between 1 and 1000")
    }
    if config.target_tcp_bp < 1 or config.target_tcp_bp > 10000 then {
        return stage1_xrt_datas_internal_config_error("target_tcp_bp", config.target_tcp_bp, "must be between 1 and 10000")
    }
    if config.tcp_window < 1 or config.tcp_window > 64 then {
        return stage1_xrt_datas_internal_config_error("tcp_window", config.tcp_window, "must be between 1 and 64")
    }
    if config.loh_threshold_bytes < 1 then {
        return stage1_xrt_datas_internal_config_error("loh_threshold_bytes", config.loh_threshold_bytes, "must be positive")
    }
    if config.min_gen0_budget_bytes < 1 then {
        return stage1_xrt_datas_internal_config_error("min_gen0_budget_bytes", config.min_gen0_budget_bytes, "must be positive")
    }
    if config.initial_gen0_budget_bytes < config.min_gen0_budget_bytes then {
        return stage1_xrt_datas_internal_config_error("initial_gen0_budget_bytes", config.initial_gen0_budget_bytes,
            "must be at least min_gen0_budget_bytes")
    }
    if config.max_gen0_budget_bytes < config.min_gen0_budget_bytes then {
        return stage1_xrt_datas_internal_config_error("max_gen0_budget_bytes", config.max_gen0_budget_bytes,
            "must be at least min_gen0_budget_bytes")
    }
    if config.min_gen2_budget_bytes < 1 then {
        return stage1_xrt_datas_internal_config_error("min_gen2_budget_bytes", config.min_gen2_budget_bytes, "must be positive")
    }
    if config.fragmentation_threshold_percent < 1 or config.fragmentation_threshold_percent > 100 then {
        return stage1_xrt_datas_internal_config_error("fragmentation_threshold_percent",
            config.fragmentation_threshold_percent, "must be between 1 and 100")
    }
    if config.peak_drop_percent < 1 or config.peak_drop_percent > 100 then {
        return stage1_xrt_datas_internal_config_error("peak_drop_percent", config.peak_drop_percent, "must be between 1 and 100")
    }
    if config.gen1_interval < 1 then {
        return stage1_xrt_datas_internal_config_error("gen1_interval", config.gen1_interval, "must be positive")
    }
    if config.card_bytes < 1 then {
        return stage1_xrt_datas_internal_config_error("card_bytes", config.card_bytes, "must be positive")
    }
    if config.alloc_base_cost_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("alloc_base_cost_ns", config.alloc_base_cost_ns, "must be non-negative")
    }
    if config.alloc_bytes_per_cost_ns < 1 then {
        return stage1_xrt_datas_internal_config_error("alloc_bytes_per_cost_ns", config.alloc_bytes_per_cost_ns, "must be positive")
    }
    if config.wait_penalty_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("wait_penalty_ns", config.wait_penalty_ns, "must be non-negative")
    }
    if config.gc_base_pause_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("gc_base_pause_ns", config.gc_base_pause_ns, "must be non-negative")
    }
    if config.gc_pause_per_object_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("gc_pause_per_object_ns", config.gc_pause_per_object_ns, "must be non-negative")
    }
    if config.full_pause_base_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("full_pause_base_ns", config.full_pause_base_ns, "must be non-negative")
    }
    if config.full_pause_per_object_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("full_pause_per_object_ns", config.full_pause_per_object_ns, "must be non-negative")
    }
    if config.compact_pause_per_object_ns < 0 then {
        return stage1_xrt_datas_internal_config_error("compact_pause_per_object_ns", config.compact_pause_per_object_ns, "must be non-negative")
    }
    if config.max_objects < 1 then {
        return stage1_xrt_datas_internal_config_error("max_objects", config.max_objects, "must be positive")
    }
    if config.max_heap_bytes < 0 then {
        return stage1_xrt_datas_internal_config_error("max_heap_bytes", config.max_heap_bytes, "must be non-negative")
    }
    return Option.none
}

function stage1_xrt_datas_internal_effective_max_heaps(config: Stage1XrtDatasConfig) -> integer {
    if config.max_heaps > 0 then {
        return config.max_heaps
    }
    return config.cores
}

function stage1_xrt_datas_internal_initial_heap_count(config: Stage1XrtDatasConfig) -> integer {
    if config.explicit_heap_count > 0 then {
        return config.explicit_heap_count
    }
    if config.enabled then {
        return 1
    }
    return config.cores
}

function stage1_xrt_datas_internal_multiplier_milli(lds_bytes: integer, conserve_memory: integer,
        min_multiplier_milli: integer, max_multiplier_milli: integer) -> integer {
    if lds_bytes <= 0 then {
        return max_multiplier_milli
    }
    let root = math.sqrt(lds_bytes as float)
    let raw_float = ((20 - conserve_memory) as float) * 1000000.0 / root
    let mutable raw = math.floor(raw_float) as integer
    if raw < min_multiplier_milli then {
        raw = min_multiplier_milli
    }
    if raw > max_multiplier_milli then {
        raw = max_multiplier_milli
    }
    return raw
}

function stage1_xrt_datas_internal_bcd_formula(lds_bytes: integer, conserve_memory: integer,
        min_multiplier_milli: integer, max_multiplier_milli: integer, gen0_growth_percent: integer) -> integer {
    if lds_bytes <= 0 then {
        return 0
    }
    let m_milli = stage1_xrt_datas_internal_multiplier_milli(lds_bytes, conserve_memory,
        min_multiplier_milli, max_multiplier_milli)
    let raw_float = (lds_bytes as float) * (m_milli as float) * (gen0_growth_percent as float) / 100000.0
    return math.floor(raw_float) as integer
}

function stage1_xrt_datas_internal_gen2_budget_formula(lds_bytes: integer, conserve_memory: integer) -> integer {
    if lds_bytes <= 0 then {
        return 0
    }
    return ((10 - conserve_memory) * lds_bytes) / (2 * conserve_memory)
}

function stage1_xrt_datas_internal_bcd_floored(heap: Stage1XrtDatasHeap) -> integer {
    let raw = stage1_xrt_datas_internal_bcd_formula(heap.lds_bytes, heap.config.conserve_memory,
        heap.config.min_multiplier_milli, heap.config.max_multiplier_milli, heap.config.gen0_growth_percent)
    if raw < heap.config.min_gen0_budget_bytes then {
        return heap.config.min_gen0_budget_bytes
    }
    return raw
}

function stage1_xrt_datas_internal_gen2_budget_for(heap: Stage1XrtDatasHeap, lds_bytes: integer) -> integer {
    let mutable value = 0
    if heap.config.enabled then {
        value = stage1_xrt_datas_internal_gen2_budget_formula(lds_bytes, heap.config.conserve_memory)
    } else {
        // Traditional server GC approximation: allow old growth equal to LDS.
        value = lds_bytes
    }
    if value < heap.config.min_gen2_budget_bytes then {
        value = heap.config.min_gen2_budget_bytes
    }
    return value
}

function stage1_xrt_datas_internal_make_contexts(count: integer) -> [Stage1XrtDatasAllocContext] {
    let mutable contexts: [Stage1XrtDatasAllocContext] = []
    let mutable i = 0
    while i < count {
        contexts.push(Stage1XrtDatasAllocContext(
            index: i,
            remaining_budget: 0,
            allocations: 0,
            allocated_bytes: 0,
            waits: 0,
            wait_time_ns: 0))
        i += 1
    }
    return contexts
}

function stage1_xrt_datas_internal_reset_context_budgets(mutable heap: Stage1XrtDatasHeap) {
    if heap.heaps.length() != heap.heap_count then {
        heap.heaps = stage1_xrt_datas_internal_make_contexts(heap.heap_count)
    }
    let base = heap.actual_gen0_budget / heap.heap_count
    let remainder = heap.actual_gen0_budget % heap.heap_count
    let mutable i = 0
    while i < heap.heaps.length() {
        let mutable ctx = heap.heaps[i]
        ctx.index = i
        let mutable share = base
        if i < remainder then {
            share += 1
        }
        ctx.remaining_budget = share
        i += 1
    }
}

function stage1_xrt_datas_internal_recount_objects(mutable heap: Stage1XrtDatasHeap) {
    let mutable live_objects = 0
    let mutable live_bytes = 0
    let mutable g0o = 0
    let mutable g1o = 0
    let mutable g2o = 0
    let mutable lo = 0
    let mutable g0b = 0
    let mutable g1b = 0
    let mutable g2b = 0
    let mutable lb = 0
    let mutable i = 0
    while i < heap.objects.length() {
        let obj = heap.objects[i]
        live_objects += 1
        live_bytes += obj.size
        if obj.gen == STAGE1_XRT_DATAS_GEN0 then {
            g0o += 1
            g0b += obj.size
        } else if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
            g1o += 1
            g1b += obj.size
        } else if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
            g2o += 1
            g2b += obj.size
        } else if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
            lo += 1
            lb += obj.size
        }
        i += 1
    }
    heap.live_objects = live_objects
    heap.live_bytes = live_bytes
    heap.gen0_objects = g0o
    heap.gen1_objects = g1o
    heap.gen2_objects = g2o
    heap.loh_objects = lo
    heap.gen0_bytes = g0b
    heap.gen1_bytes = g1b
    heap.gen2_bytes = g2b
    heap.loh_bytes = lb
    let gen2_frag = heap.gen2_committed_bytes - g2b
    let loh_frag = heap.loh_committed_bytes - lb
    heap.old_fragmentation_bytes = gen2_frag + loh_frag
}

function stage1_xrt_datas_internal_refresh_metrics(mutable heap: Stage1XrtDatasHeap) {
    let lds = heap.gen2_bytes + heap.loh_bytes
    heap.lds_bytes = lds
    let bcd = stage1_xrt_datas_internal_bcd_floored(heap)
    heap.bcd_bytes = bcd
    let gen2_budget = stage1_xrt_datas_internal_gen2_budget_for(heap, lds)
    heap.gen2_budget_bytes = gen2_budget
    heap.desired_old_bytes = lds + gen2_budget
    if lds > heap.peak_lds_bytes then {
        heap.peak_lds_bytes = lds
    }
    if heap.config.enabled then {
        let mutable budget = heap.actual_gen0_budget
        let mutable cap = bcd
        if cap > heap.config.max_gen0_budget_bytes then {
            cap = heap.config.max_gen0_budget_bytes
        }
        if budget > cap then {
            budget = cap
        }
        if budget < heap.config.min_gen0_budget_bytes then {
            budget = heap.config.min_gen0_budget_bytes
        }
        heap.actual_gen0_budget = budget
    }
}

function stage1_xrt_datas_internal_emit_event(mutable heap: Stage1XrtDatasHeap, kind: string, detail: string,
        pause_ns: integer, wait_ns: integer, reclaimed_bytes: integer, promoted_bytes: integer, gen: integer) {
    let seq = heap.event_seq
    heap.event_seq += 1
    if heap.events.length() >= STAGE1_XRT_DATAS_EVENT_LIMIT then {
        heap.events_dropped += 1
        return
    }
    heap.events.push(Stage1XrtDatasEvent(
        seq: seq,
        kind: kind,
        gen: gen,
        lds_bytes: heap.lds_bytes,
        bcd_bytes: heap.bcd_bytes,
        gen0_budget: heap.actual_gen0_budget,
        tcp_bp: heap.last_tcp_bp,
        heap_count: heap.heap_count,
        pause_ns: pause_ns,
        wait_ns: wait_ns,
        reclaimed_bytes: reclaimed_bytes,
        promoted_bytes: promoted_bytes,
        fragmentation_bytes: heap.old_fragmentation_bytes,
        heap_bytes: heap.live_bytes + heap.old_fragmentation_bytes,
        detail: detail))
}

// ---------------------------------------------------------------- config and formula API

function stage1_xrt_datas_config_default() -> Stage1XrtDatasConfig {
    return Stage1XrtDatasConfig(
        enabled: true,
        cores: STAGE1_XRT_DATAS_DEFAULT_CORES,
        max_heaps: 0,
        explicit_heap_count: 0,
        conserve_memory: STAGE1_XRT_DATAS_DEFAULT_CONSERVE_MEMORY,
        max_multiplier_milli: STAGE1_XRT_DATAS_DEFAULT_MAX_MULTIPLIER_MILLI,
        min_multiplier_milli: STAGE1_XRT_DATAS_DEFAULT_MIN_MULTIPLIER_MILLI,
        gen0_growth_percent: STAGE1_XRT_DATAS_DEFAULT_GEN0_GROWTH_PERCENT,
        target_tcp_bp: STAGE1_XRT_DATAS_DEFAULT_TARGET_TCP_BP,
        tcp_window: STAGE1_XRT_DATAS_DEFAULT_TCP_WINDOW,
        loh_threshold_bytes: STAGE1_XRT_DATAS_DEFAULT_LOH_THRESHOLD,
        min_gen0_budget_bytes: STAGE1_XRT_DATAS_DEFAULT_MIN_GEN0_BUDGET,
        initial_gen0_budget_bytes: STAGE1_XRT_DATAS_DEFAULT_INITIAL_GEN0_BUDGET,
        max_gen0_budget_bytes: STAGE1_XRT_DATAS_DEFAULT_MAX_GEN0_BUDGET,
        min_gen2_budget_bytes: STAGE1_XRT_DATAS_DEFAULT_MIN_GEN2_BUDGET,
        fragmentation_threshold_percent: STAGE1_XRT_DATAS_DEFAULT_FRAGMENTATION_PERCENT,
        peak_drop_percent: STAGE1_XRT_DATAS_DEFAULT_PEAK_DROP_PERCENT,
        gen1_interval: STAGE1_XRT_DATAS_DEFAULT_GEN1_INTERVAL,
        card_bytes: STAGE1_XRT_DATAS_DEFAULT_CARD_BYTES,
        alloc_base_cost_ns: STAGE1_XRT_DATAS_DEFAULT_ALLOC_BASE_COST_NS,
        alloc_bytes_per_cost_ns: STAGE1_XRT_DATAS_DEFAULT_ALLOC_BYTES_PER_COST_NS,
        wait_penalty_ns: STAGE1_XRT_DATAS_DEFAULT_WAIT_PENALTY_NS,
        gc_base_pause_ns: STAGE1_XRT_DATAS_DEFAULT_GC_BASE_PAUSE_NS,
        gc_pause_per_object_ns: STAGE1_XRT_DATAS_DEFAULT_GC_PAUSE_PER_OBJECT_NS,
        full_pause_base_ns: STAGE1_XRT_DATAS_DEFAULT_FULL_PAUSE_BASE_NS,
        full_pause_per_object_ns: STAGE1_XRT_DATAS_DEFAULT_FULL_PAUSE_PER_OBJECT_NS,
        compact_pause_per_object_ns: STAGE1_XRT_DATAS_DEFAULT_COMPACT_PAUSE_PER_OBJECT_NS,
        max_objects: STAGE1_XRT_DATAS_DEFAULT_MAX_OBJECTS,
        max_heap_bytes: 0)
}

function stage1_xrt_datas_config_validate(config: Stage1XrtDatasConfig) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_datas_internal_validate_config(config) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: ())
}

function stage1_xrt_datas_object_footprint(payload_bytes: integer, ref_fields: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_datas_internal_size_error(payload_bytes, ref_fields) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_datas_internal_footprint(payload_bytes, ref_fields))
}

function stage1_xrt_datas_effective_max_heaps(config: Stage1XrtDatasConfig) -> integer {
    return stage1_xrt_datas_internal_effective_max_heaps(config)
}

function stage1_xrt_datas_multiplier_milli(lds_bytes: integer, conserve_memory: integer,
        min_multiplier_milli: integer, max_multiplier_milli: integer) -> Result<integer, Stage1XrtError> {
    if lds_bytes < 0 or lds_bytes > STAGE1_XRT_DATAS_MAX_LDS_BYTES then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "LDS " + string(lds_bytes) + " must be between 0 and " + string(STAGE1_XRT_DATAS_MAX_LDS_BYTES)))
    }
    if conserve_memory < 1 or conserve_memory > 9 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "conserve_memory " + string(conserve_memory) + " must be between 1 and 9"))
    }
    if min_multiplier_milli < 1 or max_multiplier_milli < 1 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "multiplier bounds must be positive"))
    }
    if min_multiplier_milli > max_multiplier_milli then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "min_multiplier_milli " + string(min_multiplier_milli) + " exceeds max_multiplier_milli "
                + string(max_multiplier_milli)))
    }
    return Result.ok(value: stage1_xrt_datas_internal_multiplier_milli(lds_bytes, conserve_memory,
        min_multiplier_milli, max_multiplier_milli))
}

function stage1_xrt_datas_bcd_formula(lds_bytes: integer, conserve_memory: integer,
        min_multiplier_milli: integer, max_multiplier_milli: integer,
        gen0_growth_percent: integer) -> Result<integer, Stage1XrtError> {
    if lds_bytes < 0 or lds_bytes > STAGE1_XRT_DATAS_MAX_LDS_BYTES then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "LDS " + string(lds_bytes) + " must be between 0 and " + string(STAGE1_XRT_DATAS_MAX_LDS_BYTES)))
    }
    if conserve_memory < 1 or conserve_memory > 9 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "conserve_memory " + string(conserve_memory) + " must be between 1 and 9"))
    }
    if min_multiplier_milli < 1 or max_multiplier_milli < 1 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "multiplier bounds must be positive"))
    }
    if min_multiplier_milli > max_multiplier_milli then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "min_multiplier_milli " + string(min_multiplier_milli) + " exceeds max_multiplier_milli "
                + string(max_multiplier_milli)))
    }
    if gen0_growth_percent < 1 or gen0_growth_percent > 1000 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "gen0_growth_percent " + string(gen0_growth_percent) + " must be between 1 and 1000"))
    }
    return Result.ok(value: stage1_xrt_datas_internal_bcd_formula(lds_bytes, conserve_memory,
        min_multiplier_milli, max_multiplier_milli, gen0_growth_percent))
}

function stage1_xrt_datas_gen2_budget_formula(lds_bytes: integer, conserve_memory: integer) -> Result<integer, Stage1XrtError> {
    if lds_bytes < 0 or lds_bytes > STAGE1_XRT_DATAS_MAX_LDS_BYTES then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "LDS " + string(lds_bytes) + " must be between 0 and " + string(STAGE1_XRT_DATAS_MAX_LDS_BYTES)))
    }
    if conserve_memory < 1 or conserve_memory > 9 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "conserve_memory " + string(conserve_memory) + " must be between 1 and 9"))
    }
    return Result.ok(value: stage1_xrt_datas_internal_gen2_budget_formula(lds_bytes, conserve_memory))
}

function stage1_xrt_datas_internal_heap_from_config(config: Stage1XrtDatasConfig) -> Stage1XrtDatasHeap {
    let mutable heap = Stage1XrtDatasHeap(
        config: stage1_xrt_datas_internal_copy_config(config),
        objects: [],
        roots: [],
        dirty_cards: [],
        heaps: [],
        heap_count: 0,
        heap_adaptation: false,
        lds_bytes: 0,
        bcd_bytes: 0,
        gen2_budget_bytes: 0,
        desired_old_bytes: 0,
        actual_gen0_budget: 0,
        peak_lds_bytes: 0,
        last_tcp_bp: 0,
        median_tcp_bp: 0,
        tcp_samples: [],
        window_mutator_ns: 0,
        window_wait_ns: 0,
        window_allocated_bytes: 0,
        allocation_requests: 0,
        allocations: 0,
        allocation_failures: 0,
        total_allocated_bytes: 0,
        total_payload_bytes: 0,
        live_objects: 0,
        live_bytes: 0,
        gen0_objects: 0,
        gen1_objects: 0,
        gen2_objects: 0,
        loh_objects: 0,
        gen0_bytes: 0,
        gen1_bytes: 0,
        gen2_bytes: 0,
        loh_bytes: 0,
        gen2_committed_bytes: 0,
        loh_committed_bytes: 0,
        old_fragmentation_bytes: 0,
        gen0_collections: 0,
        gen1_collections: 0,
        background_full_collections: 0,
        compacting_collections: 0,
        full_collections: 0,
        total_collections: 0,
        gc_pauses_ns: 0,
        mutator_time_ns: 0,
        wait_events: 0,
        wait_time_ns: 0,
        promoted_objects: 0,
        promoted_bytes: 0,
        promoted_since_full_gc: 0,
        reclaimed_objects: 0,
        reclaimed_bytes: 0,
        compaction_moved_objects: 0,
        compaction_moved_bytes: 0,
        card_dirty_marks: 0,
        write_barrier_stores: 0,
        cards_scanned: 0,
        cards_cleared: 0,
        budget_adjustments: 0,
        budget_increases: 0,
        budget_decreases: 0,
        heap_count_changes: 0,
        heap_count_grows: 0,
        heap_count_shrinks: 0,
        gen0_since_gen1: 0,
        last_gc_kind: STAGE1_XRT_DATAS_GC_NONE,
        last_pause_ns: 0,
        last_gc_reclaimed_bytes: 0,
        last_gc_promoted_bytes: 0,
        last_gc_moved_bytes: 0,
        last_gc_fragmentation_before: 0,
        last_gc_fragmentation_after: 0,
        event_seq: 0,
        events_dropped: 0,
        events: [])
    heap.heap_count = stage1_xrt_datas_internal_initial_heap_count(heap.config)
    heap.heap_adaptation = heap.config.enabled and heap.config.explicit_heap_count == 0
    heap.heaps = stage1_xrt_datas_internal_make_contexts(heap.heap_count)
    heap.lds_bytes = 0
    heap.bcd_bytes = stage1_xrt_datas_internal_bcd_floored(heap)
    heap.gen2_budget_bytes = stage1_xrt_datas_internal_gen2_budget_for(heap, 0)
    heap.desired_old_bytes = heap.gen2_budget_bytes
    if heap.config.enabled then {
        heap.actual_gen0_budget = heap.bcd_bytes
    } else {
        let mutable initial = heap.config.initial_gen0_budget_bytes
        if initial > heap.config.max_gen0_budget_bytes then {
            initial = heap.config.max_gen0_budget_bytes
        }
        if initial < heap.config.min_gen0_budget_bytes then {
            initial = heap.config.min_gen0_budget_bytes
        }
        heap.actual_gen0_budget = initial
    }
    stage1_xrt_datas_internal_reset_context_budgets(heap)
    let detail = "initialized"
    stage1_xrt_datas_internal_emit_event(heap, "init", detail, 0, 0, 0, 0, -1)
    return heap
}

function stage1_xrt_datas_heap_new() -> Stage1XrtDatasHeap {
    return stage1_xrt_datas_internal_heap_from_config(stage1_xrt_datas_config_default())
}

function stage1_xrt_datas_heap_new_with_config(config: Stage1XrtDatasConfig) -> Result<Stage1XrtDatasHeap, Stage1XrtError> {
    when stage1_xrt_datas_internal_validate_config(config) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_datas_internal_heap_from_config(config))
}

// ---------------------------------------------------------------- cards and refs

function stage1_xrt_datas_internal_card_insert(mutable heap: Stage1XrtDatasHeap, card: integer) -> boolean {
    let count = heap.dirty_cards.length()
    let mutable position = 0
    while position < count and heap.dirty_cards[position] < card {
        position += 1
    }
    if position < count and heap.dirty_cards[position] == card then {
        return false
    }
    heap.dirty_cards.push(card)
    let mutable i = count
    while i > position {
        heap.dirty_cards[i] = heap.dirty_cards[i - 1]
        i -= 1
    }
    heap.dirty_cards[position] = card
    return true
}

function stage1_xrt_datas_internal_card_present(heap: Stage1XrtDatasHeap, card: integer) -> boolean {
    let mutable i = 0
    while i < heap.dirty_cards.length() {
        if heap.dirty_cards[i] == card then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_xrt_datas_internal_card_overlaps(card: integer, card_bytes: integer, obj: Stage1XrtDatasObject) -> boolean {
    if obj.addr < 0 then {
        return false
    }
    let card_start = card * card_bytes
    let card_end = card_start + card_bytes
    let obj_start = obj.addr
    let obj_end = obj.addr + obj.size
    return obj_start < card_end and obj_end > card_start
}

function stage1_xrt_datas_internal_old_object_touches_dirty_card(heap: Stage1XrtDatasHeap, obj: Stage1XrtDatasObject) -> boolean {
    if obj.addr < 0 then {
        return false
    }
    let mutable i = 0
    while i < heap.dirty_cards.length() {
        if stage1_xrt_datas_internal_card_overlaps(heap.dirty_cards[i], heap.config.card_bytes, obj) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_xrt_datas_internal_owner_has_young_ref(heap: Stage1XrtDatasHeap, obj: Stage1XrtDatasObject) -> boolean {
    let mutable i = 0
    while i < obj.refs.length() {
        let target = obj.refs[i]
        if target >= 0 and target < heap.objects.length() then {
            let tgen = heap.objects[target].gen
            if tgen == STAGE1_XRT_DATAS_GEN0 or tgen == STAGE1_XRT_DATAS_GEN1 then {
                return true
            }
        }
        i += 1
    }
    return false
}

function stage1_xrt_datas_internal_mark_owner_card(mutable heap: Stage1XrtDatasHeap, obj: Stage1XrtDatasObject) -> boolean {
    if obj.addr < 0 then {
        return false
    }
    let card = obj.addr / heap.config.card_bytes
    return stage1_xrt_datas_internal_card_insert(heap, card)
}

function stage1_xrt_datas_internal_recompute_dirty_cards(mutable heap: Stage1XrtDatasHeap) {
    heap.dirty_cards.clear()
    let mutable i = 0
    while i < heap.objects.length() {
        let obj = heap.objects[i]
        if (obj.gen == STAGE1_XRT_DATAS_GEN2 or obj.gen == STAGE1_XRT_DATAS_GEN_LOH) and stage1_xrt_datas_internal_owner_has_young_ref(heap, obj) then {
            stage1_xrt_datas_internal_mark_owner_card(heap, obj)
        }
        i += 1
    }
}

function stage1_xrt_datas_store_ref(mutable heap: Stage1XrtDatasHeap, owner: integer, field: integer, target: integer) -> Result<unit, Stage1XrtError> {
    if owner < 0 or owner >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "store_ref owner " + string(owner) + " is out of range 0.." + string(heap.objects.length())))
    }
    let mutable obj = heap.objects[owner]
    if field < 0 or field >= obj.refs.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "store_ref field " + string(field) + " is out of range 0.." + string(obj.refs.length())
                + " for object " + string(owner)))
    }
    if target != STAGE1_XRT_DATAS_NULL_REF then {
        if target < 0 or target >= heap.objects.length() then {
            return Result.error(problem: stage1_xrt_datas_internal_error(
                "store_ref target " + string(target) + " is not a live object"))
        }
    }
    obj.refs[field] = target
    heap.write_barrier_stores += 1
    if target != STAGE1_XRT_DATAS_NULL_REF then {
        let owner_gen = obj.gen
        let target_gen = heap.objects[target].gen
        let owner_old = owner_gen == STAGE1_XRT_DATAS_GEN2 or owner_gen == STAGE1_XRT_DATAS_GEN_LOH
        let target_young = target_gen == STAGE1_XRT_DATAS_GEN0 or target_gen == STAGE1_XRT_DATAS_GEN1
        if owner_old and target_young then {
            if stage1_xrt_datas_internal_mark_owner_card(heap, obj) then {
                heap.card_dirty_marks += 1
            }
        }
    }
    return Result.ok(value: ())
}

function stage1_xrt_datas_get_ref(heap: Stage1XrtDatasHeap, owner: integer, field: integer) -> Result<integer, Stage1XrtError> {
    if owner < 0 or owner >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "get_ref owner " + string(owner) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[owner]
    if field < 0 or field >= obj.refs.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "get_ref field " + string(field) + " is out of range 0.." + string(obj.refs.length())
                + " for object " + string(owner)))
    }
    return Result.ok(value: obj.refs[field])
}

// ---------------------------------------------------------------- data payload access

function stage1_xrt_datas_internal_payload_word_count(payload_bytes: integer) -> integer {
    return payload_bytes / STAGE1_XRT_DATAS_WORD_BYTES
}

function stage1_xrt_datas_internal_payload_word_slots(payload_bytes: integer) -> integer {
    return (payload_bytes + STAGE1_XRT_DATAS_WORD_BYTES - 1) / STAGE1_XRT_DATAS_WORD_BYTES
}

function stage1_xrt_datas_internal_fill_bytes(mutable words: [integer], byte_count: integer, fill: integer) {
    let mutable word_index = 0
    while word_index * STAGE1_XRT_DATAS_WORD_BYTES < byte_count {
        let remaining = byte_count - word_index * STAGE1_XRT_DATAS_WORD_BYTES
        let mutable lanes = STAGE1_XRT_DATAS_WORD_BYTES
        if remaining < lanes then {
            lanes = remaining
        }
        let mutable word = 0
        let mutable lane = 0
        while lane < lanes {
            word = word | (fill << (lane * 8))
            lane += 1
        }
        words[word_index] = word
        word_index += 1
    }
    return
}

function stage1_xrt_datas_get_word(heap: Stage1XrtDatasHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    let word_count = stage1_xrt_datas_internal_payload_word_count(obj.payload_bytes)
    if index < 0 or index >= word_count then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "word index " + string(index) + " is out of range 0.." + string(word_count)
                + " for object " + string(id)))
    }
    if obj.words.length() == 0 then {
        return Result.ok(value: 0)
    }
    return Result.ok(value: obj.words[index])
}

function stage1_xrt_datas_set_word(mutable heap: Stage1XrtDatasHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let mutable obj = heap.objects[id]
    let word_count = stage1_xrt_datas_internal_payload_word_count(obj.payload_bytes)
    if index < 0 or index >= word_count then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "word index " + string(index) + " is out of range 0.." + string(word_count)
                + " for object " + string(id)))
    }
    let slots = stage1_xrt_datas_internal_payload_word_slots(obj.payload_bytes)
    if obj.words.length() == 0 then {
        let mutable slot = 0
        while slot < slots {
            obj.words.push(0)
            slot += 1
        }
    }
    obj.words[index] = value
    return Result.ok(value: ())
}

function stage1_xrt_datas_get_byte(heap: Stage1XrtDatasHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    if index < 0 or index >= obj.payload_bytes then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "byte index " + string(index) + " is out of range 0.." + string(obj.payload_bytes)
                + " for object " + string(id)))
    }
    if obj.words.length() == 0 then {
        return Result.ok(value: 0)
    }
    let word_index = index / STAGE1_XRT_DATAS_WORD_BYTES
    let lane = index % STAGE1_XRT_DATAS_WORD_BYTES
    return Result.ok(value: (obj.words[word_index] >> (lane * 8)) & 255)
}

function stage1_xrt_datas_set_byte(mutable heap: Stage1XrtDatasHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let mutable obj = heap.objects[id]
    if index < 0 or index >= obj.payload_bytes then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "byte index " + string(index) + " is out of range 0.." + string(obj.payload_bytes)
                + " for object " + string(id)))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "byte value " + string(value) + " must be between 0 and 255"))
    }
    let slots = stage1_xrt_datas_internal_payload_word_slots(obj.payload_bytes)
    if obj.words.length() == 0 then {
        let mutable slot = 0
        while slot < slots {
            obj.words.push(0)
            slot += 1
        }
    }
    let word_index = index / STAGE1_XRT_DATAS_WORD_BYTES
    let lane = index % STAGE1_XRT_DATAS_WORD_BYTES
    let shift = lane * 8
    let mask = 255 << shift
    obj.words[word_index] = (obj.words[word_index] & (mask ^ -1)) | (value << shift)
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- allocation

function stage1_xrt_datas_internal_add_alloc_cost(mutable heap: Stage1XrtDatasHeap, payload_bytes: integer) -> integer {
    let cost = heap.config.alloc_base_cost_ns + payload_bytes / heap.config.alloc_bytes_per_cost_ns
    heap.window_mutator_ns += cost
    heap.mutator_time_ns += cost
    return cost
}

function stage1_xrt_datas_internal_alloc(mutable heap: Stage1XrtDatasHeap, thread: integer,
        payload_bytes: integer, ref_fields: integer, tag: integer) -> Result<integer, Stage1XrtError> {
    if thread < 0 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "thread " + string(thread) + " must be non-negative"))
    }
    when stage1_xrt_datas_internal_size_error(payload_bytes, ref_fields) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let footprint = stage1_xrt_datas_internal_footprint(payload_bytes, ref_fields)
    let mutable over_limit = false
    if heap.live_objects + 1 > heap.config.max_objects then {
        over_limit = true
    }
    if heap.config.max_heap_bytes > 0 then {
        let committed = heap.live_bytes + heap.old_fragmentation_bytes
        if committed + footprint > heap.config.max_heap_bytes then {
            over_limit = true
        }
    }
    if over_limit then {
        // Try one policy-driven collection before reporting OOM.
        let mutable coll = stage1_xrt_datas_collect(heap)
        over_limit = false
        if heap.live_objects + 1 > heap.config.max_objects then {
            over_limit = true
        }
        if heap.config.max_heap_bytes > 0 then {
            let committed = heap.live_bytes + heap.old_fragmentation_bytes
            if committed + footprint > heap.config.max_heap_bytes then {
                over_limit = true
            }
        }
        if over_limit then {
            heap.allocation_requests += 1
            heap.allocation_failures += 1
            if heap.live_objects + 1 > heap.config.max_objects then {
                return Result.error(problem: stage1_xrt_datas_internal_error(
                    "out of memory: object limit " + string(heap.config.max_objects) + " reached"))
            }
            return Result.error(problem: stage1_xrt_datas_internal_error(
                "out of memory: heap limit " + string(heap.config.max_heap_bytes) + " reached"))
        }
    }
    let is_loh = footprint >= heap.config.loh_threshold_bytes
    let mutable heap_index = thread % heap.heap_count
    if not is_loh then {
        let mutable ctx = heap.heaps[heap_index]
        if ctx.remaining_budget < footprint then {
            let wait_cost = heap.config.wait_penalty_ns + footprint / heap.config.alloc_bytes_per_cost_ns
            heap.window_wait_ns += wait_cost
            heap.wait_time_ns += wait_cost
            heap.wait_events += 1
            ctx.waits += 1
            ctx.wait_time_ns += wait_cost
            let mutable ignored = stage1_xrt_datas_collect(heap)
            heap_index = thread % heap.heap_count
            ctx = heap.heaps[heap_index]
            if ctx.remaining_budget >= footprint then {
                ctx.remaining_budget -= footprint
            } else {
                ctx.remaining_budget = 0
            }
        } else {
            ctx.remaining_budget -= footprint
        }
    }
    let alloc_cost = stage1_xrt_datas_internal_add_alloc_cost(heap, payload_bytes)
    let mutable refs: [integer] = []
    let mutable r = 0
    while r < ref_fields {
        refs.push(STAGE1_XRT_DATAS_NULL_REF)
        r += 1
    }
    let mutable new_gen = STAGE1_XRT_DATAS_GEN0
    let mutable new_addr = -1
    if is_loh then {
        new_gen = STAGE1_XRT_DATAS_GEN_LOH
        new_addr = STAGE1_XRT_DATAS_LOH_ADDR_BASE + heap.loh_committed_bytes
        heap.loh_committed_bytes += footprint
    }
    let id = heap.objects.length()
    heap.objects.push(Stage1XrtDatasObject(
        gen: new_gen,
        age: 0,
        payload_bytes: payload_bytes,
        size: footprint,
        refs: refs,
        tag: tag,
        addr: new_addr,
        mark: false,
        words: []))
    heap.allocation_requests += 1
    heap.allocations += 1
    heap.total_allocated_bytes += footprint
    heap.total_payload_bytes += payload_bytes
    heap.window_allocated_bytes += footprint
    let mutable target_ctx = heap.heaps[heap_index]
    target_ctx.allocations += 1
    target_ctx.allocated_bytes += footprint
    if is_loh then {
        heap.promoted_since_full_gc += footprint
        stage1_xrt_datas_internal_recount_objects(heap)
        stage1_xrt_datas_internal_refresh_metrics(heap)
    } else {
        heap.gen0_objects += 1
        heap.gen0_bytes += footprint
        heap.live_objects += 1
        heap.live_bytes += footprint
    }
    return Result.ok(value: id)
}

function stage1_xrt_datas_alloc(mutable heap: Stage1XrtDatasHeap, payload_bytes: integer,
        ref_fields: integer = 0, tag: integer = 0) -> Result<integer, Stage1XrtError> {
    let thread = heap.allocation_requests
    return stage1_xrt_datas_internal_alloc(heap, thread, payload_bytes, ref_fields, tag)
}

function stage1_xrt_datas_alloc_on(mutable heap: Stage1XrtDatasHeap, thread: integer,
        payload_bytes: integer, ref_fields: integer = 0, tag: integer = 0) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_datas_internal_alloc(heap, thread, payload_bytes, ref_fields, tag)
}

// Allocates an object with `payload_bytes` data bytes filled with `fill`
// (0..255).  Bytes are stored little-endian in lazy 64-bit payload words.
function stage1_xrt_datas_alloc_bytes(mutable heap: Stage1XrtDatasHeap, payload_bytes: integer,
        fill: integer = 0, tag: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_datas_internal_size_error(payload_bytes, 0) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if fill < 0 or fill > 255 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "byte fill value " + string(fill) + " must be between 0 and 255"))
    }
    let thread = heap.allocation_requests
    let mutable id = -1
    when stage1_xrt_datas_internal_alloc(heap, thread, payload_bytes, 0, tag) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if fill != 0 and payload_bytes > 0 then {
        let mutable obj = heap.objects[id]
        let slots = stage1_xrt_datas_internal_payload_word_slots(payload_bytes)
        let mutable slot = 0
        while slot < slots {
            obj.words.push(0)
            slot += 1
        }
        let mutable words = obj.words
        stage1_xrt_datas_internal_fill_bytes(words, payload_bytes, fill)
    }
    return Result.ok(value: id)
}

// Allocates an object with `word_count` 64-bit data words (payload_bytes =
// word_count * 8), each filled with `fill`.
function stage1_xrt_datas_alloc_words(mutable heap: Stage1XrtDatasHeap, word_count: integer,
        fill: integer = 0, tag: integer = 0) -> Result<integer, Stage1XrtError> {
    let max_words = STAGE1_XRT_DATAS_MAX_PAYLOAD_BYTES / STAGE1_XRT_DATAS_WORD_BYTES
    if word_count < 0 or word_count > max_words then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "word count " + string(word_count) + " must be between 0 and " + string(max_words)))
    }
    let payload_bytes = word_count * STAGE1_XRT_DATAS_WORD_BYTES
    let thread = heap.allocation_requests
    let mutable id = -1
    when stage1_xrt_datas_internal_alloc(heap, thread, payload_bytes, 0, tag) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if fill != 0 and word_count > 0 then {
        let mutable obj = heap.objects[id]
        let mutable index = 0
        while index < word_count {
            obj.words.push(fill)
            index += 1
        }
    }
    return Result.ok(value: id)
}

// ---------------------------------------------------------------- observers and roots

function stage1_xrt_datas_is_live(heap: Stage1XrtDatasHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    return true
}

function stage1_xrt_datas_object_bytes(heap: Stage1XrtDatasHeap, id: integer) -> Result<integer, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    return Result.ok(value: heap.objects[id].size)
}

function stage1_xrt_datas_object_info(heap: Stage1XrtDatasHeap, id: integer) -> Result<Stage1XrtDatasObjectInfo, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    return Result.ok(value: Stage1XrtDatasObjectInfo(
        id: id,
        gen: obj.gen,
        age: obj.age,
        payload_bytes: obj.payload_bytes,
        size: obj.size,
        ref_fields: obj.refs.length(),
        tag: obj.tag,
        addr: obj.addr,
        mark: obj.mark))
}

function stage1_xrt_datas_find_by_tag(heap: Stage1XrtDatasHeap, tag: integer) -> Option<integer> {
    let mutable i = 0
    while i < heap.objects.length() {
        if heap.objects[i].tag == tag then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_xrt_datas_root_add(mutable heap: Stage1XrtDatasHeap, id: integer) -> Result<unit, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "root id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    heap.roots.push(id)
    return Result.ok(value: ())
}

function stage1_xrt_datas_root_pop(mutable heap: Stage1XrtDatasHeap) -> Option<integer> {
    if heap.roots.length() == 0 then {
        return Option.none
    }
    let id = heap.roots.pop() as integer
    return Option.some(value: id)
}

function stage1_xrt_datas_root_remove(mutable heap: Stage1XrtDatasHeap, id: integer) -> boolean {
    let count = heap.roots.length()
    let mutable found = -1
    let mutable i = count - 1
    while i >= 0 {
        if heap.roots[i] == id then {
            found = i
            break
        }
        i -= 1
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

function stage1_xrt_datas_root_clear(mutable heap: Stage1XrtDatasHeap) {
    heap.roots.clear()
}

function stage1_xrt_datas_root_count(heap: Stage1XrtDatasHeap) -> integer {
    return heap.roots.length()
}

function stage1_xrt_datas_root_at(heap: Stage1XrtDatasHeap, index: integer) -> Option<integer> {
    if index < 0 or index >= heap.roots.length() then {
        return Option.none
    }
    return Option.some(value: heap.roots[index])
}

function stage1_xrt_datas_root_contains(heap: Stage1XrtDatasHeap, id: integer) -> boolean {
    let mutable i = 0
    while i < heap.roots.length() {
        if heap.roots[i] == id then {
            return true
        }
        i += 1
    }
    return false
}

// ---------------------------------------------------------------- marking

function stage1_xrt_datas_internal_clear_marks(mutable heap: Stage1XrtDatasHeap) {
    let mutable i = 0
    while i < heap.objects.length() {
        let mutable obj = heap.objects[i]
        obj.mark = false
        i += 1
    }
}

function stage1_xrt_datas_internal_mark_full(mutable heap: Stage1XrtDatasHeap) -> integer {
    stage1_xrt_datas_internal_clear_marks(heap)
    let mutable marked = 0
    let mutable work: [integer] = []
    let mutable i = 0
    while i < heap.roots.length() {
        let rid = heap.roots[i]
        if rid >= 0 and rid < heap.objects.length() then {
            let mutable obj = heap.objects[rid]
            if not obj.mark then {
                obj.mark = true
                marked += 1
                work.push(rid)
            }
        }
        i += 1
    }
    while work.length() > 0 {
        let id = work.pop() as integer
        let obj = heap.objects[id]
        let refs = obj.refs
        let mutable j = 0
        while j < refs.length() {
            let t = refs[j]
            if t >= 0 and t < heap.objects.length() then {
                let mutable child = heap.objects[t]
                if not child.mark then {
                    child.mark = true
                    marked += 1
                    work.push(t)
                }
            }
            j += 1
        }
    }
    return marked
}

function stage1_xrt_datas_internal_ephemeral_target(gen: integer, gen0_only: boolean) -> boolean {
    if gen == STAGE1_XRT_DATAS_GEN0 then {
        return true
    }
    if not gen0_only and gen == STAGE1_XRT_DATAS_GEN1 then {
        return true
    }
    return false
}

function stage1_xrt_datas_internal_mark_young_target(mutable heap: Stage1XrtDatasHeap, mutable work: [integer],
        target: integer, gen0_only: boolean) -> integer {
    if target < 0 or target >= heap.objects.length() then {
        return 0
    }
    let mutable obj = heap.objects[target]
    if obj.mark then {
        return 0
    }
    if not stage1_xrt_datas_internal_ephemeral_target(obj.gen, gen0_only) then {
        return 0
    }
    obj.mark = true
    work.push(target)
    return 1
}

function stage1_xrt_datas_internal_mark_ephemeral(mutable heap: Stage1XrtDatasHeap, gen0_only: boolean) -> integer {
    stage1_xrt_datas_internal_clear_marks(heap)
    let mutable marked = 0
    let mutable work: [integer] = []
    let mutable i = 0
    while i < heap.roots.length() {
        marked += stage1_xrt_datas_internal_mark_young_target(heap, work, heap.roots[i], gen0_only)
        i += 1
    }
    if gen0_only then {
        // Every gen1 object is treated as a root for a gen0-only collection.
        i = 0
        while i < heap.objects.length() {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
                let refs = obj.refs
                let mutable j = 0
                while j < refs.length() {
                    marked += stage1_xrt_datas_internal_mark_young_target(heap, work, refs[j], gen0_only)
                    j += 1
                }
            }
            i += 1
        }
    }
    // Old objects overlapping a dirty card are root sources for young objects.
    i = 0
    while i < heap.objects.length() {
        let obj = heap.objects[i]
        if (obj.gen == STAGE1_XRT_DATAS_GEN2 or obj.gen == STAGE1_XRT_DATAS_GEN_LOH) and stage1_xrt_datas_internal_old_object_touches_dirty_card(heap, obj) then {
            let refs = obj.refs
            let mutable j = 0
            while j < refs.length() {
                marked += stage1_xrt_datas_internal_mark_young_target(heap, work, refs[j], gen0_only)
                j += 1
            }
        }
        i += 1
    }
    while work.length() > 0 {
        let id = work.pop() as integer
        let obj = heap.objects[id]
        let refs = obj.refs
        let mutable j = 0
        while j < refs.length() {
            marked += stage1_xrt_datas_internal_mark_young_target(heap, work, refs[j], gen0_only)
            j += 1
        }
    }
    return marked
}

// ---------------------------------------------------------------- relocation

function stage1_xrt_datas_internal_make_map(count: integer) -> [integer] {
    let mutable map: [integer] = []
    let mutable i = 0
    while i < count {
        map.push(-1)
        i += 1
    }
    return map
}

function stage1_xrt_datas_internal_copy_refs(refs: [integer]) -> [integer] {
    let mutable copy: [integer] = []
    let mutable i = 0
    while i < refs.length() {
        copy.push(refs[i])
        i += 1
    }
    return copy
}

function stage1_xrt_datas_internal_copy_words(words: [integer]) -> [integer] {
    let mutable copy: [integer] = []
    let mutable i = 0
    while i < words.length() {
        copy.push(words[i])
        i += 1
    }
    return copy
}

function stage1_xrt_datas_internal_make_survivor(obj: Stage1XrtDatasObject, new_gen: integer,
        new_age: integer, new_addr: integer) -> Stage1XrtDatasObject {
    return Stage1XrtDatasObject(
        gen: new_gen,
        age: new_age,
        payload_bytes: obj.payload_bytes,
        size: obj.size,
        refs: stage1_xrt_datas_internal_copy_refs(obj.refs),
        tag: obj.tag,
        addr: new_addr,
        mark: false,
        words: stage1_xrt_datas_internal_copy_words(obj.words))
}

function stage1_xrt_datas_internal_apply_relocation(mutable heap: Stage1XrtDatasHeap,
        new_objects: [Stage1XrtDatasObject], map: [integer]) {
    let mutable i = 0
    while i < new_objects.length() {
        let mutable obj = new_objects[i]
        let mutable j = 0
        while j < obj.refs.length() {
            let old_target = obj.refs[j]
            if old_target != STAGE1_XRT_DATAS_NULL_REF then {
                if old_target < 0 or old_target >= map.length() then {
                    obj.refs[j] = STAGE1_XRT_DATAS_NULL_REF
                } else {
                    let new_target = map[old_target]
                    if new_target >= 0 then {
                        obj.refs[j] = new_target
                    } else {
                        obj.refs[j] = STAGE1_XRT_DATAS_NULL_REF
                    }
                }
            }
            j += 1
        }
        i += 1
    }
    let mutable new_roots: [integer] = []
    i = 0
    while i < heap.roots.length() {
        let old_root = heap.roots[i]
        if old_root >= 0 and old_root < map.length() then {
            let new_root = map[old_root]
            if new_root >= 0 then {
                new_roots.push(new_root)
            }
        }
        i += 1
    }
    heap.objects = new_objects
    heap.roots = new_roots
    stage1_xrt_datas_internal_recount_objects(heap)
}

// ---------------------------------------------------------------- tuning helpers

function stage1_xrt_datas_internal_median(values: [integer]) -> integer {
    let n = values.length()
    if n == 0 then {
        return 0
    }
    let mutable sorted: [integer] = []
    let mutable i = 0
    while i < n {
        sorted.push(values[i])
        i += 1
    }
    i = 1
    while i < n {
        let key = sorted[i]
        let mutable j = i - 1
        while j >= 0 and sorted[j] > key {
            sorted[j + 1] = sorted[j]
            j -= 1
        }
        sorted[j + 1] = key
        i += 1
    }
    return sorted[n / 2]
}

function stage1_xrt_datas_internal_adjust_budget(mutable heap: Stage1XrtDatasHeap, median_tcp_bp: integer) {
    let target = heap.config.target_tcp_bp
    let current = heap.actual_gen0_budget
    let mutable next = current
    if median_tcp_bp > target then {
        next = (current * target) / median_tcp_bp
        if next >= current then {
            next = current - 1
        }
        if next < heap.config.min_gen0_budget_bytes then {
            next = heap.config.min_gen0_budget_bytes
        }
        if next < 1 then {
            next = 1
        }
    } else if median_tcp_bp < target then {
        let mutable cap = heap.bcd_bytes
        if cap > heap.config.max_gen0_budget_bytes then {
            cap = heap.config.max_gen0_budget_bytes
        }
        if cap < heap.config.min_gen0_budget_bytes then {
            cap = heap.config.min_gen0_budget_bytes
        }
        next = current * 2
        if next > cap then {
            next = cap
        }
    }
    if next != current then {
        heap.actual_gen0_budget = next
        heap.budget_adjustments += 1
        if next > current then {
            heap.budget_increases += 1
            stage1_xrt_datas_internal_emit_event(heap, "budget", "increase", 0, 0, 0, 0, -1)
        } else {
            heap.budget_decreases += 1
            stage1_xrt_datas_internal_emit_event(heap, "budget", "decrease", 0, 0, 0, 0, -1)
        }
    }
}

function stage1_xrt_datas_internal_adjust_heap_count(mutable heap: Stage1XrtDatasHeap, median_tcp_bp: integer) {
    if not heap.heap_adaptation then {
        return
    }
    let max_heaps = stage1_xrt_datas_internal_effective_max_heaps(heap.config)
    let count = heap.heap_count
    let mutable next = count
    if median_tcp_bp > 1000 then {
        let mutable delta = (max_heaps - count + 1) / 2
        if delta < 1 then {
            delta = 1
        }
        next = count + delta
        if next > max_heaps then {
            next = max_heaps
        }
    } else if median_tcp_bp >= 500 then {
        next = count + 1
        if next > max_heaps then {
            next = max_heaps
        }
    } else if median_tcp_bp <= heap.config.target_tcp_bp and count > 1 then {
        next = count - 1
    }
    if next != count then {
        heap.heap_count = next
        heap.heaps = stage1_xrt_datas_internal_make_contexts(next)
        heap.heap_count_changes += 1
        if next > count then {
            heap.heap_count_grows += 1
            stage1_xrt_datas_internal_emit_event(heap, "heap_count", "grow", 0, 0, 0, 0, -1)
        } else {
            heap.heap_count_shrinks += 1
            stage1_xrt_datas_internal_emit_event(heap, "heap_count", "shrink", 0, 0, 0, 0, -1)
        }
    }
}

function stage1_xrt_datas_internal_adjust_traditional_budget(mutable heap: Stage1XrtDatasHeap,
        window_allocated_bytes: integer, promoted_bytes: integer) {
    if window_allocated_bytes <= 0 then {
        return
    }
    let survival_bp = (promoted_bytes * 10000) / window_allocated_bytes
    let current = heap.actual_gen0_budget
    let mutable next = current
    if survival_bp < 1000 then {
        next = current * 2
        if next > heap.config.max_gen0_budget_bytes then {
            next = heap.config.max_gen0_budget_bytes
        }
    } else if survival_bp > 5000 then {
        next = current / 2
        if next < heap.config.min_gen0_budget_bytes then {
            next = heap.config.min_gen0_budget_bytes
        }
    }
    if next != current then {
        heap.actual_gen0_budget = next
        heap.budget_adjustments += 1
        if next > current then {
            heap.budget_increases += 1
            stage1_xrt_datas_internal_emit_event(heap, "budget", "traditional_up", 0, 0, 0, 0, -1)
        } else {
            heap.budget_decreases += 1
            stage1_xrt_datas_internal_emit_event(heap, "budget", "traditional_down", 0, 0, 0, 0, -1)
        }
    }
}

function stage1_xrt_datas_internal_finish_collection(mutable heap: Stage1XrtDatasHeap, kind: integer,
        reclaimed_objects: integer, reclaimed_bytes: integer, promoted_objects: integer, promoted_bytes: integer,
        moved_objects: integer, moved_bytes: integer, pause_ns: integer,
        frag_before: integer) -> Stage1XrtDatasCollection {
    stage1_xrt_datas_internal_refresh_metrics(heap)
    let frag_after = heap.old_fragmentation_bytes
    let wait_ns = heap.window_wait_ns
    let window_allocated = heap.window_allocated_bytes
    let activity = heap.window_mutator_ns + heap.window_wait_ns
    let mutable tcp_bp = 0
    if activity > 0 then {
        let total = activity + pause_ns
        if total > 0 then {
            tcp_bp = ((heap.window_wait_ns + pause_ns) * 10000) / total
        }
    }
    heap.last_tcp_bp = tcp_bp
    heap.window_mutator_ns = 0
    heap.window_wait_ns = 0
    heap.window_allocated_bytes = 0
    heap.last_gc_kind = kind
    heap.last_pause_ns = pause_ns
    heap.last_gc_reclaimed_bytes = reclaimed_bytes
    heap.last_gc_promoted_bytes = promoted_bytes
    heap.last_gc_moved_bytes = moved_bytes
    heap.last_gc_fragmentation_before = frag_before
    heap.last_gc_fragmentation_after = frag_after
    let mutable event_gen = -1
    if kind == STAGE1_XRT_DATAS_GC_GEN0 then {
        event_gen = STAGE1_XRT_DATAS_GEN0
    } else if kind == STAGE1_XRT_DATAS_GC_GEN1 then {
        event_gen = STAGE1_XRT_DATAS_GEN1
    } else if kind == STAGE1_XRT_DATAS_GC_BACKGROUND_FULL or kind == STAGE1_XRT_DATAS_GC_COMPACTING_FULL then {
        event_gen = STAGE1_XRT_DATAS_GEN2
    }
    stage1_xrt_datas_internal_emit_event(heap, stage1_xrt_datas_internal_gc_kind_name(kind), "collection",
        pause_ns, wait_ns, reclaimed_bytes, promoted_bytes, event_gen)
    if activity > 0 then {
        heap.tcp_samples.push(tcp_bp)
        if heap.tcp_samples.length() >= heap.config.tcp_window then {
            let median = stage1_xrt_datas_internal_median(heap.tcp_samples)
            heap.median_tcp_bp = median
            heap.tcp_samples.clear()
            if heap.config.enabled then {
                stage1_xrt_datas_internal_adjust_budget(heap, median)
                stage1_xrt_datas_internal_adjust_heap_count(heap, median)
            }
        }
    }
    if not heap.config.enabled then {
        if kind == STAGE1_XRT_DATAS_GC_GEN0 or kind == STAGE1_XRT_DATAS_GC_GEN1 then {
            stage1_xrt_datas_internal_adjust_traditional_budget(heap, window_allocated, promoted_bytes)
        }
    }
    stage1_xrt_datas_internal_reset_context_budgets(heap)
    return Stage1XrtDatasCollection(
        kind: kind,
        reclaimed_objects: reclaimed_objects,
        reclaimed_bytes: reclaimed_bytes,
        promoted_objects: promoted_objects,
        promoted_bytes: promoted_bytes,
        moved_objects: moved_objects,
        moved_bytes: moved_bytes,
        pause_ns: pause_ns,
        wait_ns: wait_ns,
        tcp_bp: tcp_bp,
        lds_bytes: heap.lds_bytes,
        bcd_bytes: heap.bcd_bytes,
        gen0_budget_bytes: heap.actual_gen0_budget,
        gen2_budget_bytes: heap.gen2_budget_bytes,
        fragmentation_before: frag_before,
        fragmentation_after: frag_after,
        heap_bytes: heap.live_bytes + heap.old_fragmentation_bytes,
        heap_count: heap.heap_count,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        total_collections: heap.total_collections)
}

// ---------------------------------------------------------------- collection implementations

function stage1_xrt_datas_internal_collect_gen0(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    let frag_before = heap.old_fragmentation_bytes
    let cards_before = heap.dirty_cards.length()
    let marked = stage1_xrt_datas_internal_mark_ephemeral(heap, true)
    let old_count = heap.objects.length()
    let mutable map = stage1_xrt_datas_internal_make_map(old_count)
    let mutable new_objects: [Stage1XrtDatasObject] = []
    let mutable reclaimed_objects = 0
    let mutable reclaimed_bytes = 0
    let mutable promoted_objects = 0
    let mutable promoted_bytes = 0
    let mutable i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
            map[i] = new_objects.length()
            new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age, obj.addr))
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
            map[i] = new_objects.length()
            new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN_LOH, obj.age, obj.addr))
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
            map[i] = new_objects.length()
            new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN1, obj.age, -1))
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN0 then {
            if obj.mark then {
                map[i] = new_objects.length()
                new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN1, obj.age + 1, -1))
                promoted_objects += 1
                promoted_bytes += obj.size
            } else {
                reclaimed_objects += 1
                reclaimed_bytes += obj.size
            }
        }
        i += 1
    }
    stage1_xrt_datas_internal_apply_relocation(heap, new_objects, map)
    heap.cards_scanned += cards_before
    heap.cards_cleared += cards_before
    stage1_xrt_datas_internal_recompute_dirty_cards(heap)
    let pause = heap.config.gc_base_pause_ns + (marked + reclaimed_objects) * heap.config.gc_pause_per_object_ns
    heap.gen0_collections += 1
    heap.total_collections += 1
    heap.gen0_since_gen1 += 1
    heap.gc_pauses_ns += pause
    heap.promoted_objects += promoted_objects
    heap.promoted_bytes += promoted_bytes
    heap.reclaimed_objects += reclaimed_objects
    heap.reclaimed_bytes += reclaimed_bytes
    return stage1_xrt_datas_internal_finish_collection(heap, STAGE1_XRT_DATAS_GC_GEN0,
        reclaimed_objects, reclaimed_bytes, promoted_objects, promoted_bytes, 0, 0, pause, frag_before)
}

function stage1_xrt_datas_internal_collect_gen1(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    let frag_before = heap.old_fragmentation_bytes
    let cards_before = heap.dirty_cards.length()
    let marked = stage1_xrt_datas_internal_mark_ephemeral(heap, false)
    let old_count = heap.objects.length()
    let mutable map = stage1_xrt_datas_internal_make_map(old_count)
    let mutable new_objects: [Stage1XrtDatasObject] = []
    let mutable reclaimed_objects = 0
    let mutable reclaimed_bytes = 0
    let mutable promoted_objects = 0
    let mutable promoted_bytes = 0
    let mutable promoted_to_gen2_bytes = 0
    let mutable next_committed = heap.gen2_committed_bytes
    let mutable i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
            map[i] = new_objects.length()
            new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age, obj.addr))
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
            if obj.mark then {
                let addr = next_committed
                next_committed += obj.size
                map[i] = new_objects.length()
                new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, addr))
                promoted_objects += 1
                promoted_bytes += obj.size
                promoted_to_gen2_bytes += obj.size
            } else {
                reclaimed_objects += 1
                reclaimed_bytes += obj.size
            }
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
            map[i] = new_objects.length()
            new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN_LOH, obj.age, obj.addr))
        }
        i += 1
    }
    i = 0
    while i < old_count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN0 then {
            if obj.mark then {
                map[i] = new_objects.length()
                new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN1, obj.age + 1, -1))
                promoted_objects += 1
                promoted_bytes += obj.size
            } else {
                reclaimed_objects += 1
                reclaimed_bytes += obj.size
            }
        }
        i += 1
    }
    heap.gen2_committed_bytes = next_committed
    stage1_xrt_datas_internal_apply_relocation(heap, new_objects, map)
    heap.cards_scanned += cards_before
    heap.cards_cleared += cards_before
    stage1_xrt_datas_internal_recompute_dirty_cards(heap)
    let pause = heap.config.gc_base_pause_ns + (marked + reclaimed_objects) * heap.config.gc_pause_per_object_ns
    heap.gen1_collections += 1
    heap.total_collections += 1
    heap.gen0_since_gen1 = 0
    heap.gc_pauses_ns += pause
    heap.promoted_objects += promoted_objects
    heap.promoted_bytes += promoted_bytes
    heap.promoted_since_full_gc += promoted_to_gen2_bytes
    heap.reclaimed_objects += reclaimed_objects
    heap.reclaimed_bytes += reclaimed_bytes
    return stage1_xrt_datas_internal_finish_collection(heap, STAGE1_XRT_DATAS_GC_GEN1,
        reclaimed_objects, reclaimed_bytes, promoted_objects, promoted_bytes, 0, 0, pause, frag_before)
}

function stage1_xrt_datas_internal_collect_full(mutable heap: Stage1XrtDatasHeap,
        compacting: boolean) -> Stage1XrtDatasCollection {
    let frag_before = heap.old_fragmentation_bytes
    let cards_before = heap.dirty_cards.length()
    let marked = stage1_xrt_datas_internal_mark_full(heap)
    let old_count = heap.objects.length()
    let mutable map = stage1_xrt_datas_internal_make_map(old_count)
    let mutable new_objects: [Stage1XrtDatasObject] = []
    let mutable reclaimed_objects = 0
    let mutable reclaimed_bytes = 0
    let mutable promoted_objects = 0
    let mutable promoted_bytes = 0
    let mutable moved_objects = 0
    let mutable moved_bytes = 0
    if not compacting then {
        let mutable next_committed = heap.gen2_committed_bytes
        let mutable i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
                if obj.mark then {
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, obj.addr))
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
                if obj.mark then {
                    let addr = next_committed
                    next_committed += obj.size
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, addr))
                    promoted_objects += 1
                    promoted_bytes += obj.size
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN0 then {
                if obj.mark then {
                    let addr = next_committed
                    next_committed += obj.size
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, addr))
                    promoted_objects += 1
                    promoted_bytes += obj.size
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
                if obj.mark then {
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN_LOH, obj.age, obj.addr))
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        heap.gen2_committed_bytes = next_committed
    } else {
        let mutable gen2_total = 0
        let mutable loh_total = 0
        let mutable i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
                if obj.mark then {
                    let new_addr = gen2_total
                    gen2_total += obj.size
                    if new_addr != obj.addr then {
                        moved_objects += 1
                        moved_bytes += obj.size
                    }
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, new_addr))
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
                if obj.mark then {
                    let new_addr = gen2_total
                    gen2_total += obj.size
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, new_addr))
                    promoted_objects += 1
                    promoted_bytes += obj.size
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN0 then {
                if obj.mark then {
                    let new_addr = gen2_total
                    gen2_total += obj.size
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN2, obj.age + 1, new_addr))
                    promoted_objects += 1
                    promoted_bytes += obj.size
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        i = 0
        while i < old_count {
            let obj = heap.objects[i]
            if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
                if obj.mark then {
                    let new_addr = STAGE1_XRT_DATAS_LOH_ADDR_BASE + loh_total
                    loh_total += obj.size
                    if new_addr != obj.addr then {
                        moved_objects += 1
                        moved_bytes += obj.size
                    }
                    map[i] = new_objects.length()
                    new_objects.push(stage1_xrt_datas_internal_make_survivor(obj, STAGE1_XRT_DATAS_GEN_LOH, obj.age, new_addr))
                } else {
                    reclaimed_objects += 1
                    reclaimed_bytes += obj.size
                }
            }
            i += 1
        }
        heap.gen2_committed_bytes = gen2_total
        heap.loh_committed_bytes = loh_total
    }
    stage1_xrt_datas_internal_apply_relocation(heap, new_objects, map)
    heap.dirty_cards.clear()
    heap.cards_cleared += cards_before
    let mut_pause = heap.config.full_pause_base_ns + (marked + reclaimed_objects) * heap.config.full_pause_per_object_ns
    let pause = mut_pause + moved_objects * heap.config.compact_pause_per_object_ns
    heap.full_collections += 1
    heap.total_collections += 1
    heap.gen0_since_gen1 = 0
    heap.gc_pauses_ns += pause
    heap.promoted_objects += promoted_objects
    heap.promoted_bytes += promoted_bytes
    heap.promoted_since_full_gc = 0
    heap.reclaimed_objects += reclaimed_objects
    heap.reclaimed_bytes += reclaimed_bytes
    if compacting then {
        heap.compacting_collections += 1
        heap.compaction_moved_objects += moved_objects
        heap.compaction_moved_bytes += moved_bytes
        heap.peak_lds_bytes = heap.gen2_bytes + heap.loh_bytes
    } else {
        heap.background_full_collections += 1
    }
    let mutable kind = STAGE1_XRT_DATAS_GC_BACKGROUND_FULL
    if compacting then {
        kind = STAGE1_XRT_DATAS_GC_COMPACTING_FULL
    }
    return stage1_xrt_datas_internal_finish_collection(heap, kind,
        reclaimed_objects, reclaimed_bytes, promoted_objects, promoted_bytes,
        moved_objects, moved_bytes, pause, frag_before)
}

// ---------------------------------------------------------------- public collection API

function stage1_xrt_datas_collect_gen0(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    return stage1_xrt_datas_internal_collect_gen0(heap)
}

function stage1_xrt_datas_collect_gen1(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    return stage1_xrt_datas_internal_collect_gen1(heap)
}

function stage1_xrt_datas_collect_full(mutable heap: Stage1XrtDatasHeap, compacting: boolean = false) -> Stage1XrtDatasCollection {
    return stage1_xrt_datas_internal_collect_full(heap, compacting)
}

function stage1_xrt_datas_collect_background_full(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    return stage1_xrt_datas_internal_collect_full(heap, false)
}

function stage1_xrt_datas_collect_compacting_full(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    return stage1_xrt_datas_internal_collect_full(heap, true)
}

function stage1_xrt_datas_compaction_due(heap: Stage1XrtDatasHeap) -> boolean {
    let gen2_frag = heap.gen2_committed_bytes - heap.gen2_bytes
    let loh_frag = heap.loh_committed_bytes - heap.loh_bytes
    let frag = gen2_frag + loh_frag
    let committed = heap.gen2_committed_bytes + heap.loh_committed_bytes
    if committed > 0 and frag * 100 >= committed * heap.config.fragmentation_threshold_percent then {
        return true
    }
    if frag > heap.gen2_budget_bytes then {
        return true
    }
    if heap.peak_lds_bytes > 0 and heap.lds_bytes < heap.peak_lds_bytes and heap.lds_bytes * 100 <= heap.peak_lds_bytes * heap.config.peak_drop_percent then {
        return true
    }
    return false
}

function stage1_xrt_datas_full_gc_due(heap: Stage1XrtDatasHeap) -> boolean {
    if stage1_xrt_datas_compaction_due(heap) then {
        return true
    }
    if heap.promoted_since_full_gc >= heap.gen2_budget_bytes then {
        return true
    }
    return false
}

function stage1_xrt_datas_collect(mutable heap: Stage1XrtDatasHeap) -> Stage1XrtDatasCollection {
    if stage1_xrt_datas_compaction_due(heap) then {
        return stage1_xrt_datas_internal_collect_full(heap, true)
    }
    if heap.promoted_since_full_gc >= heap.gen2_budget_bytes then {
        return stage1_xrt_datas_internal_collect_full(heap, false)
    }
    if heap.gen0_since_gen1 >= heap.config.gen1_interval then {
        return stage1_xrt_datas_internal_collect_gen1(heap)
    }
    return stage1_xrt_datas_internal_collect_gen0(heap)
}

function stage1_xrt_datas_run_cycle(mutable heap: Stage1XrtDatasHeap, allocations: integer,
        payload_bytes: integer, ref_fields: integer = 0, tag_base: integer = 0) -> Result<Stage1XrtDatasStats, Stage1XrtError> {
    if allocations < 0 then {
        return Result.error(problem: stage1_xrt_datas_internal_error(
            "run_cycle allocations " + string(allocations) + " must be non-negative"))
    }
    let mutable i = 0
    while i < allocations {
        when stage1_xrt_datas_alloc(heap, payload_bytes, ref_fields, tag_base + i) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: stage1_xrt_datas_stats(heap))
}

// ---------------------------------------------------------------- statistics and events

function stage1_xrt_datas_stats(heap: Stage1XrtDatasHeap) -> Stage1XrtDatasStats {
    let gen2_frag = heap.gen2_committed_bytes - heap.gen2_bytes
    let loh_frag = heap.loh_committed_bytes - heap.loh_bytes
    let frag = gen2_frag + loh_frag
    return Stage1XrtDatasStats(
        enabled: heap.config.enabled,
        lds_bytes: heap.lds_bytes,
        bcd_bytes: heap.bcd_bytes,
        gen0_budget_bytes: heap.actual_gen0_budget,
        gen2_budget_bytes: heap.gen2_budget_bytes,
        desired_old_bytes: heap.desired_old_bytes,
        tcp_bp: heap.last_tcp_bp,
        median_tcp_bp: heap.median_tcp_bp,
        tcp_samples: heap.tcp_samples.length(),
        heap_count: heap.heap_count,
        max_heaps: stage1_xrt_datas_internal_effective_max_heaps(heap.config),
        cores: heap.config.cores,
        heap_adaptation: heap.heap_adaptation,
        gen0_collections: heap.gen0_collections,
        gen1_collections: heap.gen1_collections,
        background_full_collections: heap.background_full_collections,
        compacting_collections: heap.compacting_collections,
        full_collections: heap.full_collections,
        total_collections: heap.total_collections,
        gc_pauses_ns: heap.gc_pauses_ns,
        mutator_time_ns: heap.mutator_time_ns,
        wait_events: heap.wait_events,
        wait_time_ns: heap.wait_time_ns,
        promoted_objects: heap.promoted_objects,
        promoted_bytes: heap.promoted_bytes,
        promoted_since_full_gc: heap.promoted_since_full_gc,
        reclaimed_objects: heap.reclaimed_objects,
        reclaimed_bytes: heap.reclaimed_bytes,
        compaction_moved_objects: heap.compaction_moved_objects,
        compaction_moved_bytes: heap.compaction_moved_bytes,
        fragmentation_bytes: frag,
        gen2_fragmentation_bytes: gen2_frag,
        loh_fragmentation_bytes: loh_frag,
        heap_bytes: heap.live_bytes + frag,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        gen0_objects: heap.gen0_objects,
        gen1_objects: heap.gen1_objects,
        gen2_objects: heap.gen2_objects,
        loh_objects: heap.loh_objects,
        gen0_bytes: heap.gen0_bytes,
        gen1_bytes: heap.gen1_bytes,
        gen2_bytes: heap.gen2_bytes,
        loh_bytes: heap.loh_bytes,
        gen2_committed_bytes: heap.gen2_committed_bytes,
        loh_committed_bytes: heap.loh_committed_bytes,
        allocations: heap.allocations,
        allocation_requests: heap.allocation_requests,
        allocation_failures: heap.allocation_failures,
        total_allocated_bytes: heap.total_allocated_bytes,
        total_payload_bytes: heap.total_payload_bytes,
        roots: heap.roots.length(),
        dirty_cards: heap.dirty_cards.length(),
        write_barrier_stores: heap.write_barrier_stores,
        card_dirty_marks: heap.card_dirty_marks,
        cards_scanned: heap.cards_scanned,
        cards_cleared: heap.cards_cleared,
        budget_adjustments: heap.budget_adjustments,
        budget_increases: heap.budget_increases,
        budget_decreases: heap.budget_decreases,
        heap_count_changes: heap.heap_count_changes,
        heap_count_grows: heap.heap_count_grows,
        heap_count_shrinks: heap.heap_count_shrinks,
        last_gc_kind: heap.last_gc_kind,
        last_pause_ns: heap.last_pause_ns,
        peak_lds_bytes: heap.peak_lds_bytes,
        events: heap.events.length(),
        events_dropped: heap.events_dropped)
}

function stage1_xrt_datas_event_count(heap: Stage1XrtDatasHeap) -> integer {
    return heap.events.length()
}

function stage1_xrt_datas_event_at(heap: Stage1XrtDatasHeap, index: integer) -> Option<Stage1XrtDatasEvent> {
    if index < 0 or index >= heap.events.length() then {
        return Option.none
    }
    return Option.some(value: heap.events[index])
}

// ---------------------------------------------------------------- verify

function stage1_xrt_datas_internal_verify_fail(message: string) -> Result<unit, Stage1XrtError> {
    return Result.error(problem: Stage1XrtError(message: "stage1_xrt_datas: verify: " + message))
}

function stage1_xrt_datas_verify(heap: Stage1XrtDatasHeap) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_datas_internal_validate_config(heap.config) is {
        Option.some(value: e) => {
            return Result.error(problem: Stage1XrtError(message: "stage1_xrt_datas: verify: config: " + e.message))
        }
        Option.none => { }
    }
    if heap.heaps.length() != heap.heap_count then {
        return stage1_xrt_datas_internal_verify_fail(
            "heap contexts length " + string(heap.heaps.length()) + " does not match heap_count "
                + string(heap.heap_count))
    }
    if heap.heap_count < 1 or heap.heap_count > heap.config.cores then {
        return stage1_xrt_datas_internal_verify_fail(
            "heap_count " + string(heap.heap_count) + " is out of range 1.." + string(heap.config.cores))
    }
    if heap.config.enabled and heap.heap_count > stage1_xrt_datas_internal_effective_max_heaps(heap.config) then {
        return stage1_xrt_datas_internal_verify_fail(
            "heap_count " + string(heap.heap_count) + " exceeds effective max heaps "
                + string(stage1_xrt_datas_internal_effective_max_heaps(heap.config)))
    }
    if heap.config.explicit_heap_count > 0 and heap.heap_count != heap.config.explicit_heap_count then {
        return stage1_xrt_datas_internal_verify_fail(
            "explicit heap_count " + string(heap.config.explicit_heap_count) + " not respected (heap_count "
                + string(heap.heap_count) + ")")
    }
    if not heap.config.enabled and heap.config.explicit_heap_count == 0 and heap.heap_count != heap.config.cores then {
        return stage1_xrt_datas_internal_verify_fail(
            "disabled DATAS heap_count " + string(heap.heap_count) + " must equal cores "
                + string(heap.config.cores))
    }
    let expected_adaptation = heap.config.enabled and heap.config.explicit_heap_count == 0
    if heap.heap_adaptation != expected_adaptation then {
        return stage1_xrt_datas_internal_verify_fail("heap_adaptation flag does not match config")
    }
    let count = heap.objects.length()
    let threshold = heap.config.loh_threshold_bytes
    let mutable g0o = 0
    let mutable g1o = 0
    let mutable g2o = 0
    let mutable lo = 0
    let mutable g0b = 0
    let mutable g1b = 0
    let mutable g2b = 0
    let mutable lb = 0
    let mutable gen2_prefix = true
    let mutable prev_g2_end = 0
    let mutable prev_loh_end = STAGE1_XRT_DATAS_LOH_ADDR_BASE
    let mutable i = 0
    while i < count {
        let obj = heap.objects[i]
        if obj.mark then {
            return stage1_xrt_datas_internal_verify_fail("slot " + string(i) + " still has its mark bit set")
        }
        if obj.gen < STAGE1_XRT_DATAS_GEN0 or obj.gen > STAGE1_XRT_DATAS_GEN_LOH then {
            return stage1_xrt_datas_internal_verify_fail("slot " + string(i) + " has invalid gen " + string(obj.gen))
        }
        if obj.age < 0 then {
            return stage1_xrt_datas_internal_verify_fail("slot " + string(i) + " has negative age " + string(obj.age))
        }
        if obj.gen == STAGE1_XRT_DATAS_GEN0 and obj.age != 0 then {
            return stage1_xrt_datas_internal_verify_fail("gen0 slot " + string(i) + " has non-zero age " + string(obj.age))
        }
        if obj.gen == STAGE1_XRT_DATAS_GEN1 and obj.age < 1 then {
            return stage1_xrt_datas_internal_verify_fail("gen1 slot " + string(i) + " has age " + string(obj.age))
        }
        if obj.gen == STAGE1_XRT_DATAS_GEN2 and obj.age < 1 then {
            return stage1_xrt_datas_internal_verify_fail("gen2 slot " + string(i) + " has age " + string(obj.age))
        }
        if obj.payload_bytes < 0 or obj.payload_bytes > STAGE1_XRT_DATAS_MAX_PAYLOAD_BYTES then {
            return stage1_xrt_datas_internal_verify_fail(
                "slot " + string(i) + " has invalid payload_bytes " + string(obj.payload_bytes))
        }
        if obj.refs.length() > STAGE1_XRT_DATAS_MAX_REF_FIELDS then {
            return stage1_xrt_datas_internal_verify_fail(
                "slot " + string(i) + " has too many ref fields " + string(obj.refs.length()))
        }
        let expected_size = stage1_xrt_datas_internal_footprint(obj.payload_bytes, obj.refs.length())
        if obj.size != expected_size then {
            return stage1_xrt_datas_internal_verify_fail(
                "slot " + string(i) + " size " + string(obj.size) + " does not match footprint "
                    + string(expected_size))
        }
        if obj.size > STAGE1_XRT_DATAS_MAX_OBJECT_BYTES then {
            return stage1_xrt_datas_internal_verify_fail(
                "slot " + string(i) + " size " + string(obj.size) + " exceeds maximum")
        }
        let payload_slots = stage1_xrt_datas_internal_payload_word_slots(obj.payload_bytes)
        if obj.words.length() != 0 and obj.words.length() != payload_slots then {
            return stage1_xrt_datas_internal_verify_fail(
                "slot " + string(i) + " payload words length " + string(obj.words.length())
                    + " does not match expected " + string(payload_slots))
        }
        if obj.words.length() == payload_slots and payload_slots > 0 then {
            let remainder = obj.payload_bytes % STAGE1_XRT_DATAS_WORD_BYTES
            if remainder != 0 then {
                let last_word = obj.words[payload_slots - 1]
                if (last_word >> (remainder * 8)) != 0 then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "slot " + string(i) + " payload padding bytes are non-zero")
                }
            }
        }
        if obj.gen == STAGE1_XRT_DATAS_GEN_LOH and obj.size < threshold then {
            return stage1_xrt_datas_internal_verify_fail(
                "LOH slot " + string(i) + " size " + string(obj.size) + " is below LOH threshold "
                    + string(threshold))
        }
        if obj.gen != STAGE1_XRT_DATAS_GEN_LOH and obj.size >= threshold then {
            return stage1_xrt_datas_internal_verify_fail(
                "non-LOH slot " + string(i) + " size " + string(obj.size) + " is at or above LOH threshold "
                    + string(threshold))
        }
        let mutable j = 0
        while j < obj.refs.length() {
            let t = obj.refs[j]
            if t != STAGE1_XRT_DATAS_NULL_REF and (t < 0 or t >= count) then {
                return stage1_xrt_datas_internal_verify_fail(
                    "slot " + string(i) + " reference " + string(j) + " target " + string(t)
                        + " is out of range")
            }
            j += 1
        }
        if obj.gen == STAGE1_XRT_DATAS_GEN2 then {
            if not gen2_prefix then {
                return stage1_xrt_datas_internal_verify_fail(
                    "gen2 slot " + string(i) + " appears after a non-gen2 slot")
            }
            if obj.addr < 0 then {
                return stage1_xrt_datas_internal_verify_fail(
                    "gen2 slot " + string(i) + " has negative address " + string(obj.addr))
            }
            if obj.addr < prev_g2_end then {
                return stage1_xrt_datas_internal_verify_fail(
                    "gen2 slot " + string(i) + " address " + string(obj.addr)
                        + " overlaps or precedes previous object end " + string(prev_g2_end))
            }
            prev_g2_end = obj.addr + obj.size
            if prev_g2_end > heap.gen2_committed_bytes then {
                return stage1_xrt_datas_internal_verify_fail(
                    "gen2 slot " + string(i) + " exceeds gen2_committed_bytes "
                        + string(heap.gen2_committed_bytes))
            }
            g2o += 1
            g2b += obj.size
        } else {
            gen2_prefix = false
            if obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
                if obj.addr < STAGE1_XRT_DATAS_LOH_ADDR_BASE then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "LOH slot " + string(i) + " address " + string(obj.addr) + " is below LOH base")
                }
                if obj.addr < prev_loh_end then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "LOH slot " + string(i) + " address " + string(obj.addr)
                            + " overlaps or precedes previous LOH end " + string(prev_loh_end))
                }
                prev_loh_end = obj.addr + obj.size
                if prev_loh_end > STAGE1_XRT_DATAS_LOH_ADDR_BASE + heap.loh_committed_bytes then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "LOH slot " + string(i) + " exceeds loh_committed_bytes "
                            + string(heap.loh_committed_bytes))
                }
                lo += 1
                lb += obj.size
            } else if obj.gen == STAGE1_XRT_DATAS_GEN1 then {
                if obj.addr != -1 then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "gen1 slot " + string(i) + " has non-negative address " + string(obj.addr))
                }
                g1o += 1
                g1b += obj.size
            } else {
                if obj.addr != -1 then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "gen0 slot " + string(i) + " has non-negative address " + string(obj.addr))
                }
                g0o += 1
                g0b += obj.size
            }
        }
        i += 1
    }
    if heap.live_objects != count then {
        return stage1_xrt_datas_internal_verify_fail(
            "live_objects " + string(heap.live_objects) + " does not match object table length " + string(count))
    }
    if heap.live_bytes != g0b + g1b + g2b + lb then {
        return stage1_xrt_datas_internal_verify_fail(
            "live_bytes " + string(heap.live_bytes) + " does not match scanned total "
                + string(g0b + g1b + g2b + lb))
    }
    if heap.gen0_objects != g0o or heap.gen0_bytes != g0b then {
        return stage1_xrt_datas_internal_verify_fail("gen0 cached counts/bytes do not match scan")
    }
    if heap.gen1_objects != g1o or heap.gen1_bytes != g1b then {
        return stage1_xrt_datas_internal_verify_fail("gen1 cached counts/bytes do not match scan")
    }
    if heap.gen2_objects != g2o or heap.gen2_bytes != g2b then {
        return stage1_xrt_datas_internal_verify_fail("gen2 cached counts/bytes do not match scan")
    }
    if heap.loh_objects != lo or heap.loh_bytes != lb then {
        return stage1_xrt_datas_internal_verify_fail("LOH cached counts/bytes do not match scan")
    }
    if heap.gen2_committed_bytes < 0 or heap.loh_committed_bytes < 0 then {
        return stage1_xrt_datas_internal_verify_fail("committed bytes are negative")
    }
    let gen2_frag = heap.gen2_committed_bytes - g2b
    let loh_frag = heap.loh_committed_bytes - lb
    if gen2_frag < 0 or loh_frag < 0 then {
        return stage1_xrt_datas_internal_verify_fail("live bytes exceed committed bytes")
    }
    if heap.old_fragmentation_bytes != gen2_frag + loh_frag then {
        return stage1_xrt_datas_internal_verify_fail(
            "old_fragmentation_bytes " + string(heap.old_fragmentation_bytes) + " does not match "
                + string(gen2_frag + loh_frag))
    }
    if heap.lds_bytes != g2b + lb then {
        return stage1_xrt_datas_internal_verify_fail(
            "lds_bytes " + string(heap.lds_bytes) + " does not match gen2+loh live bytes " + string(g2b + lb))
    }
    let expected_bcd = stage1_xrt_datas_internal_bcd_floored(heap)
    if heap.bcd_bytes != expected_bcd then {
        return stage1_xrt_datas_internal_verify_fail(
            "bcd_bytes " + string(heap.bcd_bytes) + " does not match formula " + string(expected_bcd))
    }
    let expected_gen2_budget = stage1_xrt_datas_internal_gen2_budget_for(heap, heap.lds_bytes)
    if heap.gen2_budget_bytes != expected_gen2_budget then {
        return stage1_xrt_datas_internal_verify_fail(
            "gen2_budget_bytes " + string(heap.gen2_budget_bytes) + " does not match formula "
                + string(expected_gen2_budget))
    }
    if heap.desired_old_bytes != heap.lds_bytes + heap.gen2_budget_bytes then {
        return stage1_xrt_datas_internal_verify_fail("desired_old_bytes does not match lds + gen2_budget")
    }
    if heap.actual_gen0_budget < heap.config.min_gen0_budget_bytes then {
        return stage1_xrt_datas_internal_verify_fail(
            "actual_gen0_budget " + string(heap.actual_gen0_budget) + " is below minimum "
                + string(heap.config.min_gen0_budget_bytes))
    }
    if heap.actual_gen0_budget > heap.config.max_gen0_budget_bytes then {
        return stage1_xrt_datas_internal_verify_fail(
            "actual_gen0_budget " + string(heap.actual_gen0_budget) + " exceeds maximum "
                + string(heap.config.max_gen0_budget_bytes))
    }
    if heap.config.enabled and heap.actual_gen0_budget > heap.bcd_bytes then {
        return stage1_xrt_datas_internal_verify_fail(
            "actual_gen0_budget " + string(heap.actual_gen0_budget) + " exceeds BCD " + string(heap.bcd_bytes))
    }
    if heap.peak_lds_bytes < heap.lds_bytes then {
        return stage1_xrt_datas_internal_verify_fail(
            "peak_lds_bytes " + string(heap.peak_lds_bytes) + " is below lds_bytes " + string(heap.lds_bytes))
    }
    let mutable r = 0
    while r < heap.roots.length() {
        let id = heap.roots[r]
        if id < 0 or id >= count then {
            return stage1_xrt_datas_internal_verify_fail(
                "root " + string(r) + " id " + string(id) + " is out of range")
        }
        r += 1
    }
    let mutable prev_card = -1
    let mutable c = 0
    while c < heap.dirty_cards.length() {
        let card = heap.dirty_cards[c]
        if card < 0 then {
            return stage1_xrt_datas_internal_verify_fail("dirty card " + string(card) + " is negative")
        }
        if card <= prev_card then {
            return stage1_xrt_datas_internal_verify_fail(
                "dirty cards are not strictly ascending at index " + string(c))
        }
        prev_card = card
        c += 1
    }
    if g0o + g1o == 0 and heap.dirty_cards.length() != 0 then {
        return stage1_xrt_datas_internal_verify_fail("dirty cards remain while no young objects exist")
    }
    i = 0
    while i < count {
        let obj = heap.objects[i]
        if obj.gen == STAGE1_XRT_DATAS_GEN2 or obj.gen == STAGE1_XRT_DATAS_GEN_LOH then {
            if stage1_xrt_datas_internal_owner_has_young_ref(heap, obj) then {
                let card = obj.addr / heap.config.card_bytes
                if not stage1_xrt_datas_internal_card_present(heap, card) then {
                    return stage1_xrt_datas_internal_verify_fail(
                        "old slot " + string(i) + " has a young reference but card " + string(card)
                            + " is not dirty")
                }
            }
        }
        i += 1
    }
    let mutable budget_sum = 0
    let mutable h = 0
    while h < heap.heaps.length() {
        let ctx = heap.heaps[h]
        if ctx.index != h then {
            return stage1_xrt_datas_internal_verify_fail(
                "allocation context index " + string(ctx.index) + " at position " + string(h))
        }
        if ctx.remaining_budget < 0 or ctx.allocations < 0 or ctx.allocated_bytes < 0 or ctx.waits < 0 or ctx.wait_time_ns < 0 then {
            return stage1_xrt_datas_internal_verify_fail(
                "allocation context " + string(h) + " has a negative counter")
        }
        budget_sum += ctx.remaining_budget
        h += 1
    }
    if budget_sum > heap.actual_gen0_budget then {
        return stage1_xrt_datas_internal_verify_fail(
            "sum of remaining heap budgets " + string(budget_sum) + " exceeds actual gen0 budget "
                + string(heap.actual_gen0_budget))
    }
    if heap.tcp_samples.length() >= heap.config.tcp_window then {
        return stage1_xrt_datas_internal_verify_fail(
            "pending TCP sample count " + string(heap.tcp_samples.length()) + " is not below window "
                + string(heap.config.tcp_window))
    }
    let mutable s = 0
    while s < heap.tcp_samples.length() {
        let sample = heap.tcp_samples[s]
        if sample < 0 or sample > 10000 then {
            return stage1_xrt_datas_internal_verify_fail(
                "pending TCP sample " + string(sample) + " is outside 0..10000")
        }
        s += 1
    }
    if heap.last_tcp_bp < 0 or heap.last_tcp_bp > 10000 then {
        return stage1_xrt_datas_internal_verify_fail("last_tcp_bp is outside 0..10000")
    }
    if heap.median_tcp_bp < 0 or heap.median_tcp_bp > 10000 then {
        return stage1_xrt_datas_internal_verify_fail("median_tcp_bp is outside 0..10000")
    }
    if heap.window_mutator_ns < 0 or heap.window_wait_ns < 0 or heap.window_allocated_bytes < 0 then {
        return stage1_xrt_datas_internal_verify_fail("window accounting is negative")
    }
    if heap.mutator_time_ns < heap.window_mutator_ns then {
        return stage1_xrt_datas_internal_verify_fail("mutator_time_ns is below window_mutator_ns")
    }
    if heap.wait_time_ns < heap.window_wait_ns then {
        return stage1_xrt_datas_internal_verify_fail("wait_time_ns is below window_wait_ns")
    }
    if heap.wait_events < 0 or heap.gc_pauses_ns < 0 then {
        return stage1_xrt_datas_internal_verify_fail("negative wait/pause counter")
    }
    if heap.total_collections != heap.gen0_collections + heap.gen1_collections + heap.full_collections then {
        return stage1_xrt_datas_internal_verify_fail("total_collections does not match generation counts")
    }
    if heap.full_collections != heap.background_full_collections + heap.compacting_collections then {
        return stage1_xrt_datas_internal_verify_fail("full_collections does not match background + compacting")
    }
    if heap.allocations != heap.live_objects + heap.reclaimed_objects then {
        return stage1_xrt_datas_internal_verify_fail(
            "allocations " + string(heap.allocations) + " does not match live_objects + reclaimed_objects")
    }
    if heap.allocation_requests != heap.allocations + heap.allocation_failures then {
        return stage1_xrt_datas_internal_verify_fail(
            "allocation_requests does not match allocations + allocation_failures")
    }
    if heap.total_allocated_bytes != heap.live_bytes + heap.reclaimed_bytes then {
        return stage1_xrt_datas_internal_verify_fail(
            "total_allocated_bytes does not match live_bytes + reclaimed_bytes")
    }
    if heap.promoted_since_full_gc < 0 or heap.promoted_objects < 0 or heap.promoted_bytes < 0 or heap.reclaimed_objects < 0 or heap.reclaimed_bytes < 0 or heap.compaction_moved_objects < 0 or heap.compaction_moved_bytes < 0 or heap.card_dirty_marks < 0 or heap.write_barrier_stores < 0 or heap.cards_scanned < 0 or heap.cards_cleared < 0 or heap.budget_adjustments < 0 or heap.budget_increases < 0 or heap.budget_decreases < 0 or heap.heap_count_changes < 0 or heap.heap_count_grows < 0 or heap.heap_count_shrinks < 0 or heap.gen0_since_gen1 < 0 or heap.total_payload_bytes < 0 then {
        return stage1_xrt_datas_internal_verify_fail("a lifetime counter is negative")
    }
    if heap.last_gc_kind < STAGE1_XRT_DATAS_GC_NONE or heap.last_gc_kind > STAGE1_XRT_DATAS_GC_COMPACTING_FULL then {
        return stage1_xrt_datas_internal_verify_fail("invalid last_gc_kind " + string(heap.last_gc_kind))
    }
    if heap.last_pause_ns < 0 or heap.last_gc_reclaimed_bytes < 0 or heap.last_gc_promoted_bytes < 0 or heap.last_gc_moved_bytes < 0 or heap.last_gc_fragmentation_before < 0 or heap.last_gc_fragmentation_after < 0 then {
        return stage1_xrt_datas_internal_verify_fail("negative last-GC statistic")
    }
    if heap.event_seq != heap.events.length() + heap.events_dropped then {
        return stage1_xrt_datas_internal_verify_fail(
            "event_seq " + string(heap.event_seq) + " does not match events + events_dropped")
    }
    if heap.events.length() > STAGE1_XRT_DATAS_EVENT_LIMIT then {
        return stage1_xrt_datas_internal_verify_fail("event log exceeds EVENT_LIMIT")
    }
    let mutable e = 0
    while e < heap.events.length() {
        let ev = heap.events[e]
        if ev.seq != e then {
            return stage1_xrt_datas_internal_verify_fail(
                "event " + string(e) + " has seq " + string(ev.seq))
        }
        if ev.tcp_bp < 0 or ev.tcp_bp > 10000 then {
            return stage1_xrt_datas_internal_verify_fail("event " + string(e) + " has invalid tcp_bp")
        }
        if ev.pause_ns < 0 or ev.wait_ns < 0 or ev.reclaimed_bytes < 0 or ev.promoted_bytes < 0 then {
            return stage1_xrt_datas_internal_verify_fail("event " + string(e) + " has a negative field")
        }
        if ev.heap_count < 1 then {
            return stage1_xrt_datas_internal_verify_fail("event " + string(e) + " has invalid heap_count")
        }
        e += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- deterministic fingerprint

function stage1_xrt_datas_internal_hash_int(state: integer, value: integer) -> integer {
    let mutable h = state
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        h = stage1_xrt.fnv1a64_byte(h, v & 255)
        v = v >> 8
        i += 1
    }
    return h
}

function stage1_xrt_datas_internal_hash_bool(state: integer, value: boolean) -> integer {
    if value then {
        return stage1_xrt_datas_internal_hash_int(state, 1)
    }
    return stage1_xrt_datas_internal_hash_int(state, 0)
}

function stage1_xrt_datas_fingerprint(heap: Stage1XrtDatasHeap) -> integer {
    let mutable h = stage1_xrt.FNV_OFFSET_64
    let cfg = heap.config
    h = stage1_xrt_datas_internal_hash_bool(h, cfg.enabled)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.cores)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.max_heaps)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.explicit_heap_count)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.conserve_memory)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.max_multiplier_milli)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.min_multiplier_milli)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.gen0_growth_percent)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.target_tcp_bp)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.tcp_window)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.loh_threshold_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.min_gen0_budget_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.initial_gen0_budget_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.max_gen0_budget_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.min_gen2_budget_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.fragmentation_threshold_percent)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.peak_drop_percent)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.gen1_interval)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.card_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.alloc_base_cost_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.alloc_bytes_per_cost_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.wait_penalty_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.gc_base_pause_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.gc_pause_per_object_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.full_pause_base_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.full_pause_per_object_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.compact_pause_per_object_ns)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.max_objects)
    h = stage1_xrt_datas_internal_hash_int(h, cfg.max_heap_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.heap_count)
    h = stage1_xrt_datas_internal_hash_bool(h, heap.heap_adaptation)
    h = stage1_xrt_datas_internal_hash_int(h, heap.lds_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.bcd_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen2_budget_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.desired_old_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.actual_gen0_budget)
    h = stage1_xrt_datas_internal_hash_int(h, heap.peak_lds_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_tcp_bp)
    h = stage1_xrt_datas_internal_hash_int(h, heap.median_tcp_bp)
    h = stage1_xrt_datas_internal_hash_int(h, heap.window_mutator_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.window_wait_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.window_allocated_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.allocation_requests)
    h = stage1_xrt_datas_internal_hash_int(h, heap.allocations)
    h = stage1_xrt_datas_internal_hash_int(h, heap.allocation_failures)
    h = stage1_xrt_datas_internal_hash_int(h, heap.total_allocated_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.total_payload_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.live_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.live_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen0_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen1_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen2_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.loh_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen0_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen1_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen2_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.loh_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen2_committed_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.loh_committed_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.old_fragmentation_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen0_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen1_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.background_full_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.compacting_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.full_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.total_collections)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gc_pauses_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.mutator_time_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.wait_events)
    h = stage1_xrt_datas_internal_hash_int(h, heap.wait_time_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.promoted_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.promoted_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.promoted_since_full_gc)
    h = stage1_xrt_datas_internal_hash_int(h, heap.reclaimed_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.reclaimed_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.compaction_moved_objects)
    h = stage1_xrt_datas_internal_hash_int(h, heap.compaction_moved_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.card_dirty_marks)
    h = stage1_xrt_datas_internal_hash_int(h, heap.write_barrier_stores)
    h = stage1_xrt_datas_internal_hash_int(h, heap.cards_scanned)
    h = stage1_xrt_datas_internal_hash_int(h, heap.cards_cleared)
    h = stage1_xrt_datas_internal_hash_int(h, heap.budget_adjustments)
    h = stage1_xrt_datas_internal_hash_int(h, heap.budget_increases)
    h = stage1_xrt_datas_internal_hash_int(h, heap.budget_decreases)
    h = stage1_xrt_datas_internal_hash_int(h, heap.heap_count_changes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.heap_count_grows)
    h = stage1_xrt_datas_internal_hash_int(h, heap.heap_count_shrinks)
    h = stage1_xrt_datas_internal_hash_int(h, heap.gen0_since_gen1)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_kind)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_pause_ns)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_reclaimed_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_promoted_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_moved_bytes)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_fragmentation_before)
    h = stage1_xrt_datas_internal_hash_int(h, heap.last_gc_fragmentation_after)
    h = stage1_xrt_datas_internal_hash_int(h, heap.event_seq)
    h = stage1_xrt_datas_internal_hash_int(h, heap.events_dropped)
    let mutable i = 0
    while i < heap.tcp_samples.length() {
        h = stage1_xrt_datas_internal_hash_int(h, heap.tcp_samples[i])
        i += 1
    }
    i = 0
    while i < heap.objects.length() {
        let obj = heap.objects[i]
        h = stage1_xrt_datas_internal_hash_int(h, obj.gen)
        h = stage1_xrt_datas_internal_hash_int(h, obj.age)
        h = stage1_xrt_datas_internal_hash_int(h, obj.payload_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, obj.size)
        h = stage1_xrt_datas_internal_hash_int(h, obj.tag)
        h = stage1_xrt_datas_internal_hash_int(h, obj.addr)
        h = stage1_xrt_datas_internal_hash_bool(h, obj.mark)
        h = stage1_xrt_datas_internal_hash_int(h, obj.refs.length())
        let mutable j = 0
        while j < obj.refs.length() {
            h = stage1_xrt_datas_internal_hash_int(h, obj.refs[j])
            j += 1
        }
        h = stage1_xrt_datas_internal_hash_int(h, obj.words.length())
        j = 0
        while j < obj.words.length() {
            h = stage1_xrt_datas_internal_hash_int(h, obj.words[j])
            j += 1
        }
        i += 1
    }
    i = 0
    while i < heap.roots.length() {
        h = stage1_xrt_datas_internal_hash_int(h, heap.roots[i])
        i += 1
    }
    i = 0
    while i < heap.dirty_cards.length() {
        h = stage1_xrt_datas_internal_hash_int(h, heap.dirty_cards[i])
        i += 1
    }
    i = 0
    while i < heap.heaps.length() {
        let ctx = heap.heaps[i]
        h = stage1_xrt_datas_internal_hash_int(h, ctx.index)
        h = stage1_xrt_datas_internal_hash_int(h, ctx.remaining_budget)
        h = stage1_xrt_datas_internal_hash_int(h, ctx.allocations)
        h = stage1_xrt_datas_internal_hash_int(h, ctx.allocated_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ctx.waits)
        h = stage1_xrt_datas_internal_hash_int(h, ctx.wait_time_ns)
        i += 1
    }
    i = 0
    while i < heap.events.length() {
        let ev = heap.events[i]
        h = stage1_xrt_datas_internal_hash_int(h, ev.seq)
        h = stage1_xrt.fnv1a64_string_seed(h, ev.kind)
        h = stage1_xrt.fnv1a64_string_seed(h, ev.detail)
        h = stage1_xrt_datas_internal_hash_int(h, ev.gen)
        h = stage1_xrt_datas_internal_hash_int(h, ev.lds_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ev.bcd_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ev.gen0_budget)
        h = stage1_xrt_datas_internal_hash_int(h, ev.tcp_bp)
        h = stage1_xrt_datas_internal_hash_int(h, ev.heap_count)
        h = stage1_xrt_datas_internal_hash_int(h, ev.pause_ns)
        h = stage1_xrt_datas_internal_hash_int(h, ev.wait_ns)
        h = stage1_xrt_datas_internal_hash_int(h, ev.reclaimed_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ev.promoted_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ev.fragmentation_bytes)
        h = stage1_xrt_datas_internal_hash_int(h, ev.heap_bytes)
        i += 1
    }
    return h
}

