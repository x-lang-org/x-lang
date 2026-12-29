// X stage1 runtime-core pure-X Green Tea GC prototype (module stage1_xrt_greentea)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// prototype modelling Go's Green Tea garbage collector (the span-based,
// locality-aware parallel marker that was a Go 1.25 experiment and became the
// default in Go 1.26).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_greentea_smoke.x` and
// `compiler/stage1/tests/xrt_gc_wave8_smoke.x`.
//
// WHAT IS MODELED (honest map of Green Tea concepts):
//   - Spans/pages: small objects (1..512 requested bytes) live in spans of
//     exactly 8 KiB (8192 bytes), aligned to 8 KiB in the model.  Every span
//     holds objects of ONE size class.  This prototype uses 32 uniform size
//     classes: multiples of 16 from 16 to 512 (16, 32, 48, ..., 512).  A span
//     holds floor(8192 / class_size) objects (tail bytes are wasted, e.g.
//     48-byte class holds 170 objects with 32 wasted bytes); the minimum span
//     population is 16 (512-byte class) and the maximum is 512 (16-byte class).
//     Go's real size-class table has more classes; uniform multiples of 16 are
//     a documented simplification.  Large objects (requested size > 512) do
//     not use spans; they stay on the classic object workbuf marking path.
//   - Inline bitsets: each span stores two bitsets, `marks` and `scans`, with
//     one bit per object index (bit i = word i/64, bit i%64 of a signed 64-bit
//     integer word; words are packed into `[integer]` lists of length
//     ceil(obj_count / 64), i.e. 1..8 words for 512..16-byte classes).  White
//     objects have neither bit set, grey objects have mark only, black objects
//     have both mark and scan set.  Marks are "discovered"; scans are "already
//     scanned".  `marks` and `scans` are monotonic during one mark cycle and
//     cleared by sweep.
//   - Per-object pointer bitmap and payload: each object record carries a
//     pointer bitmap (`ptr_bits`: one bit per 8-byte payload word, packed in
//     64-bit words; a 512-byte small object has 64 words and therefore exactly
//     one mask word, while large objects may need several mask words) and a
//     payload `[integer]` list of 8-byte words.  Pointer words hold NULL_REF
//     (-1) or a live object id; non-pointer data words hold arbitrary signed
//     64-bit values.  `has_pointers` is true iff the pointer bitmap is nonzero.
//     Noscan objects (empty pointer bitmap) are modeled per object, not as
//     separate noscan size classes; pointer discovery marks them, counts their
//     bytes, and returns without acquiring a span or enqueueing work.
//   - Span ownership protocol: each span has `owner` in
//     SPAN_UNOWNED (0) -> SPAN_ONE_MARK (1) -> SPAN_MANY_MARK (2).  Pointer
//     discovery of a pointer-bearing small object checks/sets the mark bit,
//     then tries to acquire the span: UNOWNED -> ONE_MARK records the object's
//     index as the span's `representative` and enqueues the span (once);
//     ONE_MARK -> MANY_MARK sets `hit` and clears the representative without
//     enqueueing again; MANY_MARK stays MANY_MARK.  Ownership doubles as the
//     "span is enqueued" flag.  When a span is dequeued, ownership is released
//     (set UNOWNED) BEFORE scanning, so newly discovered objects in the same
//     span during the scan can re-acquire ownership and re-enqueue the span.
//   - Span queue (per worker): a local FIFO ring buffer of capacity 256
//     (`head`/`tail` monotonic counters, index modulo 256), plus an SPMC
//     chain visible to other workers.  The chain is a sequence of ring-like
//     segments of capacity 1024 items each (Go's real SPMC rings choose their
//     capacity dynamically; 1024 is a fixed prototype choice), appended at the
//     head by the owning worker and drained from the tail (oldest segment) by
//     thieves.  `span_queue_put`: if the local ring has room, append; every
//     64 successful puts (spill period), reset the counter and compute
//     n = min(count / 2, 16); if n > 4 AND the chain is empty, drain n spans
//     from the local ring head to the chain head and report "spin up a
//     worker" (returns true).  If the local ring is full (256), drain 128
//     spans (half the ring) to the chain, insert the new span, and return
//     true.  Spills preserve FIFO order within the ring and chain.
//   - Stealing: `span_queue_steal(thief, victim)` requires the thief's local
//     ring to be empty; it takes from the victim's chain tail segment,
//     moving ceil(n/2) items capped at 128 into the thief's local ring, then
//     returns the first stolen span.  The rest stay in the thief's local ring.
//     Empty tail segments are dropped; a worker may steal from its own chain
//     (q == q2 is allowed, as in Go).
//   - Work priority (`worker_next_work`): (1) worker-local object workbuf
//     (LIFO), (2) global object workbuf (LIFO), (3) worker-local span ring
//     (FIFO), (4) global span queue (FIFO), (5) steal spans from workers
//     starting with self then round-robin (each victim's chain).  Large objects
//     use the object workbufs; small objects use span queues.  The global span
//     queue receives spans shaded from contexts without a worker (write
//     barrier and root_add during marking use the GLOBAL_WORKER sentinel -1).
//   - Dequeue/scan: releasing ownership returns the previous state.
//       * ONE_MARK -> single-object fast path: if the representative's scan
//         bit is already set, return; else set it, count bytes, and scan that
//         one object (no bitset merge or todo computation).
//       * MANY_MARK -> raw todo = marks & ~scans; merge scans |= marks; then
//         restrict todo to objects with pointers (noscan objects need no
//         scanning; they become black via the merge).  Objects are visited in
//         ascending object index = address order within the span.
//       * Dense vs sparse: if the number of pointer-bearing todo objects is
//         >= obj_count / 8 (Go's threshold), the dense kernel runs word-wise
//         over the todo bitmask (simulated bitmask/word ops in pure X; real
//         AVX-512 SIMD is NOT used); otherwise the sparse kernel visits todo
//         bits individually.  Counters distinguish fast/sparse/dense paths.
//   - Pointer discovery (`grey_object`): for small objects see ownership above;
//     for large objects set `marked`, count bytes, and if the object has
//     pointers push it on the local/global object workbuf; noscan objects count
//     bytes and stop.  `bytes_marked` counts modeled bytes at discovery.
//   - Concurrent cycle: `start_mark` validates and shades roots round-robin
//     across workers; `mark_step` runs one unit of work from the next worker in
//     round-robin order; `drain_mark` drains all work; `finish_mark` requires
//     empty queues, verifies, then sweeps.  `collect` is start+drain+finish.
//     `mark_done` reports queues/workers empty while marking.
//   - Hybrid write barrier: during PHASE_MARK, `write_barrier(old, new)` (and
//     `store_ref`) shades BOTH the old value (Yuasa deletion) and the new value
//     (Dijkstra insertion), using the global queues (worker -1).  `store_ref`
//     validates the slot is a pointer word and the target is NULL_REF or live,
//     shades old then new, then writes the slot.  When idle, the barrier is a
//     no-op and store_ref just writes.  Deletion keeps the old target alive for
//     the current cycle (floating garbage), as in Go's hybrid barrier.
//   - Allocation during mark: objects allocated while PHASE_MARK are black
//     (small: mark AND scan bits set; large: marked AND scanned true).  They
//     survive the current sweep without marker work; their pointer slots start
//     NULL_REF and later stores go through the barrier.  `alloc_during_mark`
//     and `black_allocations` count them.
//   - Sweep: `finish_mark` visits spans and large objects; marked objects
//     survive, unmarked objects are reclaimed (live=false, payload and pointer
//     bitmap cleared, slot returned to the span's free list).  Span bitsets and
//     ownership are reset; an empty span is reset and returned to the LIFO
//     span free pool.  `spans_created`, `spans_acquired`, `spans_released`,
//     `spans_reused`, `spans_in_use`, `spans_pooled` track span lifecycle.
//   - Determinism: no hash maps, time, randomness, locale, threads, or raw
//     machine memory.  All scheduling is deterministic (round-robin workers,
//     LIFO object workbufs, FIFO span queues, LIFO span pool/free slots).
//     Identical call sequences produce identical ids, bitsets, queues, stats,
//     and error messages.  Multi-worker runs are a sequential simulation: one
//     `mark_step` executes one worker's next work item atomically; no real
//     concurrency, atomics, locks, or data races exist.
//
// SIMPLIFICATIONS / HONEST LIMITS:
//   - Simulation on X records/lists, not raw memory: span "bytes" (8 KiB),
//     object modeled bytes (class size / rounded large size), and 8-byte words
//     are accounting models; the backing X lists are far larger.  There is no
//     raw pointer, real 8 KiB alignment, real SIMD/AVX-512, or machine word
//     layout.  The dense scan kernel is a pure-X word/bitmask loop, not SIMD.
//   - Sequential deterministic simulation of multiple workers; no goroutines,
//     atomics, memory fences, or concurrent mutation interleavings.  The
//     write barrier and allocation-during-mark hooks are invoked synchronously
//     by the caller between marking steps.
//   - Uniform size classes (32 multiples of 16) and per-object noscan flags
//     instead of Go's real size-class table and noscan size classes.
//   - SPMC chain segments use fixed capacity 1024; local ring is 256.  Steal
//     moves ceil(n/2) capped at 128.  The global span queue is a simple FIFO
//     list fed by global-context shading (barrier / root_add during mark);
//     Go's real work distribution differs in details.
//   - Object ids are monotonically increasing table indices and are never
//     reused; spans are reused from a LIFO pool.  Explicit free (`free`) is
//     supported only while idle for unrooted live objects: it clears the
//     payload/pointer bitmap, returns the slot to its span's free list (or
//     releases the span to the pool when empty), and counts as one reclaimed
//     object/bytes in `reclaimed_objects`/`reclaimed_bytes` (with the separate
//     `frees` counter).  Like `stage1_xrt_alloc.free`, it does not scan for
//     incoming references; clear references first or `verify` will report the
//     dangling edge.  There are no finalizers, weak references,
//     generational/incremental pacing, stack rescanning, or automatic GC
//     trigger; callers drive marking explicitly.
//   - Object kinds are not tracked separately: any payload word is either a
//     pointer word (in `ptr_bits`) or a data word.  `data_bytes` records the
//     exact byte payload length for byte/string objects (`size_bytes` remains
//     the modeled class/rounded size used for accounting); for generic/word
//     objects `data_bytes == word_count * 8`.  `get_byte`/`set_byte` view
//     non-pointer words as 8 little-endian byte lanes.  `string_obj` marks an
//     immutable UTF-8 string allocated by `alloc_string` (empty strings are
//     allowed: the modeled object is 1 byte but `data_bytes` is 0).
//   - Large objects (>512 requested bytes) are modeled with rounded 8-byte
//     sizes and classic object workbuf marking; they have no span free pool.
//   - Limits (`max_spans`, `max_large_objects`) provide deterministic OOM
//     errors; 0 means unlimited.  Backing X list memory exhaustion is not
//     recoverable.  `verify` is intended for tests/debugging, not fast paths.
//   - Roots added during mark are shaded (global queues); roots removed during
//     mark remain marked for the current cycle (conservative).  All root slots
//     are scanned at start_mark; duplicate roots are allowed.
//   - Heap/worker/span/object fields are public for inspection and deliberate
//     corruption tests, but callers must mutate them only through this API;
//     direct field mutation can violate invariants and is detected by verify.
//
// Public API (qualified as stage1_xrt_greentea.<name>):
//
//   Constants:
//     SPAN_BYTES = 8192, MAX_SMALL_BYTES = 512, SIZE_CLASS_STEP = 16,
//     SIZE_CLASS_COUNT = 32, WORD_BYTES = 8, MAX_OBJECT_BYTES = 1048576,
//     MAX_WORKERS = 64, NULL_REF = -1, MAX_BITSET_WORDS = 8,
//     SPAN_RING_CAPACITY = 256, SPAN_CHAIN_SEGMENT_CAPACITY = 1024,
//     SPILL_PERIOD = 64, SPILL_MAX = 16, SPILL_HALF = 128, STEAL_MAX = 128,
//     SPAN_UNOWNED = 0, SPAN_ONE_MARK = 1, SPAN_MANY_MARK = 2,
//     DENSE_DIVISOR = 8, PHASE_IDLE = 0, PHASE_MARK = 1,
//     WORK_NONE = 0, WORK_OBJECT = 1, WORK_SPAN = 2,
//     WORK_SOURCE_NONE = 0, WORK_SOURCE_LOCAL_OBJ = 1,
//     WORK_SOURCE_GLOBAL_OBJ = 2, WORK_SOURCE_LOCAL_SPAN = 3,
//     WORK_SOURCE_GLOBAL_SPAN = 4, WORK_SOURCE_STOLEN_SPAN = 5,
//     COLOR_WHITE = 0, COLOR_GREY = 1, COLOR_BLACK = 2,
//     GLOBAL_WORKER = -1
//
//   Heap lifecycle and observation:
//     heap_new() -> Stage1XrtGreenteaHeap                  // 1 worker, no limits
//     heap_with_workers(worker_count) -> Result<Heap, Stage1XrtError>
//     heap_with_limits(worker_count, max_spans, max_large_objects)
//         -> Result<Heap, Stage1XrtError>                 // 0 limit = unlimited
//     worker_count(heap) -> integer
//     worker_at(heap, worker_id) -> Result<Worker, Stage1XrtError>
//     stats(heap) -> Stage1XrtGreenteaStats
//     verify(heap) -> Result<unit, Stage1XrtError>
//
//   Allocation (size_bytes in 1..MAX_OBJECT_BYTES; pointer_words lists payload
//   word indices that hold references, each 0..word_count-1, no duplicates):
//     alloc(mutable heap, size_bytes, pointer_words)
//         -> Result<integer, Stage1XrtError>
//     alloc_bytes(mutable heap, size_bytes, fill = 0) -> Result<integer, Stage1XrtError>
//         // fill 0..255 fills bytes 0..size_bytes-1 (little-endian lanes)
//     alloc_words(mutable heap, word_count, fill = 0) -> Result<integer, Stage1XrtError>
//         // word_count >= 1 data words (8 bytes each), filled with `fill`
//     alloc_refs(mutable heap, ref_count) -> Result<integer, Stage1XrtError>
//         // ref_count >= 1; requested bytes = ref_count * 8; words 0..ref_count-1
//         // are pointer words (small class <= 512 bytes, otherwise large)
//     alloc_string(mutable heap, text) -> Result<integer, Stage1XrtError>
//         // immutable UTF-8 string object (empty string allowed)
//     free(mutable heap, id) -> Result<unit, Stage1XrtError>
//         // explicit free while idle; rejects rooted / dead / out-of-range ids
//     object_live(heap, id) -> boolean
//     object_info(heap, id) -> Result<Stage1XrtGreenteaObjectInfo, Stage1XrtError>
//     object_data_bytes(heap, id) -> Result<integer, Stage1XrtError>
//     object_is_string(heap, id) -> Result<boolean, Stage1XrtError>
//     string_value(heap, id) -> Result<string, Stage1XrtError>
//
//   Payload access (strictly typed words; Result errors leave heap unchanged):
//     get_ref(heap, id, word_index) -> Result<integer, Stage1XrtError>
//     store_ref(mutable heap, id, word_index, target) -> Result<unit, Stage1XrtError>
//         // target NULL_REF or live id; applies hybrid barrier while marking
//     set_ref(mutable heap, id, word_index, target) -> Result<unit, Stage1XrtError>
//         // alias of store_ref
//     get_word(heap, id, word_index) -> Result<integer, Stage1XrtError>
//         // data (non-pointer) word only
//     set_word(mutable heap, id, word_index, value) -> Result<unit, Stage1XrtError>
//         // data (non-pointer) word only; no barrier needed
//     get_byte(heap, id, index) -> Result<integer, Stage1XrtError>
//         // byte 0..255 at index 0..data_bytes-1; non-pointer word only
//     set_byte(mutable heap, id, index, value) -> Result<unit, Stage1XrtError>
//         // bytes/words only (string objects are immutable); value 0..255
//
//   Span observers:
//     span_count(heap) -> integer
//     span_info(heap, span_id) -> Result<Stage1XrtGreenteaSpanInfo, Stage1XrtError>
//     span_bits(heap, span_id) -> Result<Stage1XrtGreenteaSpanBits, Stage1XrtError>
//         // copies of marks/scans words
//     span_mark_bit(heap, span_id, index) -> Result<boolean, Stage1XrtError>
//     span_scan_bit(heap, span_id, index) -> Result<boolean, Stage1XrtError>
//     span_slot(heap, span_id, index) -> Result<integer, Stage1XrtError>
//         // object id in slot, or -1 for free/unallocated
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
//   Marking, barrier, sweep:
//     start_mark(mutable heap) -> Result<Stage1XrtGreenteaMarkStart, Stage1XrtError>
//     mark_step(mutable heap) -> Result<Stage1XrtGreenteaStep, Stage1XrtError>
//     drain_mark(mutable heap) -> Result<integer, Stage1XrtError>
//     mark_done(heap) -> boolean
//     marking(heap) -> boolean
//     finish_mark(mutable heap) -> Result<Stage1XrtGreenteaSweepResult, Stage1XrtError>
//     collect(mutable heap) -> Result<Stage1XrtGreenteaSweepResult, Stage1XrtError>
//     write_barrier(mutable heap, old_target, new_target) -> Result<unit, Stage1XrtError>
//
//   Worker queues and work priority (low-level; span ids are plain integers):
//     worker_new(id) -> Stage1XrtGreenteaWorker
//     span_queue_put(mutable worker, span_id) -> boolean   // true = spin signal
//     span_queue_get(mutable worker) -> Option<integer>    // FIFO
//     span_queue_steal(mutable thief, mutable victim) -> Option<integer>
//     worker_span_queue_len(worker) -> integer
//     worker_chain_len(worker) -> integer                  // active chain items
//     worker_chain_segment_count(worker) -> integer        // active segments
//     worker_puts_since_drain(worker) -> integer
//     worker_next_work(mutable heap, worker_id)
//         -> Result<Stage1XrtGreenteaWork, Stage1XrtError>
//
// Statistics (Stage1XrtGreenteaStats) are cumulative unless noted:
//   allocations, frees, reclaimed_objects, reclaimed_bytes, collections, live_objects,
//   live_bytes, total_allocated_bytes, peak_live_objects, peak_live_bytes,
//   live_large_objects, spans_created, spans_acquired, spans_released,
//   spans_reused, spans_in_use, spans_pooled, span_bytes_in_use,
//   large_objects_allocated, large_objects_reclaimed, objects_marked,
//   objects_scanned, bytes_marked, bytes_scanned, noscan_objects_marked,
//   fast_path_scans, fast_path_objects, sparse_spans_scanned,
//   sparse_objects_scanned, dense_spans_scanned, dense_objects_scanned,
//   span_scans, large_objects_scanned, spans_enqueued, objects_enqueued,
//   queue_puts, queue_spills, queue_spilled_spans, queue_gets, queue_steals,
//   queue_steal_spans, spin_signals, global_obj_puts, global_obj_gets,
//   global_span_puts, global_span_gets, obj_puts, obj_gets, barrier_calls,
//   barrier_old_shades, barrier_new_shades, barrier_marks, root_shades,
//   alloc_during_mark, black_allocations, invalid_refs.
//
// Error semantics: deterministic Stage1XrtError messages (prefix
// "stage1_xrt_greentea: "), Result instead of panics.  Failed operations
// leave the heap unchanged (verify still passes).  Object ids are
// 0..objects.length()-1; dead ids are rejected by live-only operations.
// Invalid sizes, pointer words, word indices, reference targets, roots, span
// ids, worker ids, phases, and limits are rejected with Result.error.

module stage1_xrt_greentea

import bytes
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_GREENTEA_SPAN_BYTES = 8192
constant STAGE1_XRT_GREENTEA_MAX_SMALL_BYTES = 512
constant STAGE1_XRT_GREENTEA_SIZE_CLASS_STEP = 16
constant STAGE1_XRT_GREENTEA_SIZE_CLASS_COUNT = 32
constant STAGE1_XRT_GREENTEA_WORD_BYTES = 8
constant STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES = 1048576
constant STAGE1_XRT_GREENTEA_MAX_WORKERS = 64
constant STAGE1_XRT_GREENTEA_NULL_REF = -1
constant STAGE1_XRT_GREENTEA_MAX_BITSET_WORDS = 8

constant STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY = 256
constant STAGE1_XRT_GREENTEA_SPAN_CHAIN_SEGMENT_CAPACITY = 1024
constant STAGE1_XRT_GREENTEA_SPILL_PERIOD = 64
constant STAGE1_XRT_GREENTEA_SPILL_MAX = 16
constant STAGE1_XRT_GREENTEA_SPILL_MIN = 5
constant STAGE1_XRT_GREENTEA_SPILL_HALF = 128
constant STAGE1_XRT_GREENTEA_STEAL_MAX = 128

constant STAGE1_XRT_GREENTEA_SPAN_UNOWNED = 0
constant STAGE1_XRT_GREENTEA_SPAN_ONE_MARK = 1
constant STAGE1_XRT_GREENTEA_SPAN_MANY_MARK = 2

constant STAGE1_XRT_GREENTEA_DENSE_DIVISOR = 8

constant STAGE1_XRT_GREENTEA_PHASE_IDLE = 0
constant STAGE1_XRT_GREENTEA_PHASE_MARK = 1

constant STAGE1_XRT_GREENTEA_WORK_NONE = 0
constant STAGE1_XRT_GREENTEA_WORK_OBJECT = 1
constant STAGE1_XRT_GREENTEA_WORK_SPAN = 2

constant STAGE1_XRT_GREENTEA_WORK_SOURCE_NONE = 0
constant STAGE1_XRT_GREENTEA_WORK_SOURCE_LOCAL_OBJ = 1
constant STAGE1_XRT_GREENTEA_WORK_SOURCE_GLOBAL_OBJ = 2
constant STAGE1_XRT_GREENTEA_WORK_SOURCE_LOCAL_SPAN = 3
constant STAGE1_XRT_GREENTEA_WORK_SOURCE_GLOBAL_SPAN = 4
constant STAGE1_XRT_GREENTEA_WORK_SOURCE_STOLEN_SPAN = 5

constant STAGE1_XRT_GREENTEA_COLOR_WHITE = 0
constant STAGE1_XRT_GREENTEA_COLOR_GREY = 1
constant STAGE1_XRT_GREENTEA_COLOR_BLACK = 2

constant STAGE1_XRT_GREENTEA_GLOBAL_WORKER = -1

// ---------------------------------------------------------------- types

// One object-table slot.  Small objects get mark/scan state from their span
// bitsets; `marked`/`scanned` are used only by large objects.  Dead objects
// retain size metadata but have empty `words` and `ptr_bits`.
record Stage1XrtGreenteaObject {
    live: boolean,
    large: boolean,
    span_id: integer,
    obj_index: integer,
    size_bytes: integer,
    word_count: integer,
    ptr_bits: [integer],
    pointer_words: integer,
    has_pointers: boolean,
    words: [integer],
    marked: boolean,
    scanned: boolean,
    data_bytes: integer,
    string_obj: boolean,
}

// One 8 KiB span of a single size class with inline mark/scan bitsets.
record Stage1XrtGreenteaSpan {
    id: integer,
    in_use: boolean,
    class_index: integer,
    obj_size: integer,
    obj_count: integer,
    words_per_bitset: integer,
    marks: [integer],
    scans: [integer],
    owner: integer,
    representative: integer,
    hit: boolean,
    slots: [integer],
    free_indices: [integer],
    alloc_next: integer,
    live_count: integer,
}

// One SPMC chain segment: a bounded FIFO with a consumed-prefix cursor.
record Stage1XrtGreenteaChainSegment {
    items: [integer],
    head: integer,
}

// Per-worker state: local span ring, SPMC chain, local object workbuf, counters.
record Stage1XrtGreenteaWorker {
    id: integer,
    ring: [integer],
    head: integer,
    tail: integer,
    puts_since_drain: integer,
    chain: [Stage1XrtGreenteaChainSegment],
    chain_head: integer,
    local_obj: [integer],
    puts: integer,
    spills: integer,
    spilled_spans: integer,
    gets: integer,
    steals: integer,
    stolen_spans: integer,
    spins: integer,
    obj_puts: integer,
    obj_gets: integer,
}

record Stage1XrtGreenteaHeap {
    objects: [Stage1XrtGreenteaObject],
    spans: [Stage1XrtGreenteaSpan],
    span_pool: [integer],
    class_current: [integer],
    roots: [integer],
    workers: [Stage1XrtGreenteaWorker],
    global_obj_workbuf: [integer],
    global_span_queue: [integer],
    global_span_head: integer,
    phase: integer,
    schedule_cursor: integer,
    max_spans: integer,
    max_large_objects: integer,
    collections: integer,
    allocations: integer,
    frees: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    live_objects: integer,
    live_bytes: integer,
    live_large_objects: integer,
    total_allocated_bytes: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    spans_created: integer,
    spans_acquired: integer,
    spans_released: integer,
    spans_reused: integer,
    spans_in_use: integer,
    large_objects_allocated: integer,
    large_objects_reclaimed: integer,
    objects_marked: integer,
    objects_scanned: integer,
    bytes_marked: integer,
    bytes_scanned: integer,
    noscan_objects_marked: integer,
    fast_path_scans: integer,
    fast_path_objects: integer,
    sparse_spans_scanned: integer,
    sparse_objects_scanned: integer,
    dense_spans_scanned: integer,
    dense_objects_scanned: integer,
    span_scans: integer,
    large_objects_scanned: integer,
    spans_enqueued: integer,
    objects_enqueued: integer,
    global_obj_puts: integer,
    global_obj_gets: integer,
    global_span_puts: integer,
    global_span_gets: integer,
    barrier_calls: integer,
    barrier_old_shades: integer,
    barrier_new_shades: integer,
    barrier_marks: integer,
    root_shades: integer,
    alloc_during_mark: integer,
    black_allocations: integer,
    invalid_refs: integer,
}

record Stage1XrtGreenteaSpanInfo {
    id: integer,
    in_use: boolean,
    class_index: integer,
    obj_size: integer,
    obj_count: integer,
    words_per_bitset: integer,
    live_count: integer,
    owner: integer,
    representative: integer,
    hit: boolean,
    alloc_next: integer,
    free_count: integer,
}

record Stage1XrtGreenteaSpanBits {
    marks: [integer],
    scans: [integer],
}

record Stage1XrtGreenteaObjectInfo {
    id: integer,
    live: boolean,
    large: boolean,
    span_id: integer,
    obj_index: integer,
    size_bytes: integer,
    word_count: integer,
    pointer_words: integer,
    color: integer,
}

record Stage1XrtGreenteaWork {
    kind: integer,
    source: integer,
    id: integer,
}

record Stage1XrtGreenteaStep {
    did_work: boolean,
    worker_id: integer,
    kind: integer,
    source: integer,
    id: integer,
    objects_scanned: integer,
    dense: boolean,
    fast_path: boolean,
}

record Stage1XrtGreenteaMarkStart {
    roots_scanned: integer,
    objects_marked: integer,
    spans_enqueued: integer,
    objects_enqueued: integer,
}

record Stage1XrtGreenteaSweepResult {
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    marked_objects: integer,
    live_objects: integer,
    live_bytes: integer,
    spans_released: integer,
    spans_in_use: integer,
    spans_pooled: integer,
    collections: integer,
}

record Stage1XrtGreenteaStats {
    allocations: integer,
    frees: integer,
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    collections: integer,
    live_objects: integer,
    live_bytes: integer,
    live_large_objects: integer,
    total_allocated_bytes: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
    spans_created: integer,
    spans_acquired: integer,
    spans_released: integer,
    spans_reused: integer,
    spans_in_use: integer,
    spans_pooled: integer,
    span_bytes_in_use: integer,
    large_objects_allocated: integer,
    large_objects_reclaimed: integer,
    objects_marked: integer,
    objects_scanned: integer,
    bytes_marked: integer,
    bytes_scanned: integer,
    noscan_objects_marked: integer,
    fast_path_scans: integer,
    fast_path_objects: integer,
    sparse_spans_scanned: integer,
    sparse_objects_scanned: integer,
    dense_spans_scanned: integer,
    dense_objects_scanned: integer,
    span_scans: integer,
    large_objects_scanned: integer,
    spans_enqueued: integer,
    objects_enqueued: integer,
    queue_puts: integer,
    queue_spills: integer,
    queue_spilled_spans: integer,
    queue_gets: integer,
    queue_steals: integer,
    queue_steal_spans: integer,
    spin_signals: integer,
    global_obj_puts: integer,
    global_obj_gets: integer,
    global_span_puts: integer,
    global_span_gets: integer,
    obj_puts: integer,
    obj_gets: integer,
    barrier_calls: integer,
    barrier_old_shades: integer,
    barrier_new_shades: integer,
    barrier_marks: integer,
    root_shades: integer,
    alloc_during_mark: integer,
    black_allocations: integer,
    invalid_refs: integer,
}

record Stage1XrtGreenteaSpanScanResult {
    objects_scanned: integer,
    dense: boolean,
    fast_path: boolean,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_greentea_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_greentea: " + message)
}

function stage1_xrt_greentea_internal_object_error(heap: Stage1XrtGreenteaHeap, id: integer) -> Option<Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    if not obj.live then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "object " + string(id) + " is not live"))
    }
    return Option.none
}

function stage1_xrt_greentea_internal_span_error(heap: Stage1XrtGreenteaHeap, span_id: integer) -> Option<Stage1XrtError> {
    if span_id < 0 or span_id >= heap.spans.length() then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "span id " + string(span_id) + " is out of range 0.." + string(heap.spans.length())))
    }
    return Option.none
}

function stage1_xrt_greentea_internal_worker_error(heap: Stage1XrtGreenteaHeap, worker_id: integer) -> Option<Stage1XrtError> {
    if worker_id < 0 or worker_id >= heap.workers.length() then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "worker id " + string(worker_id) + " is out of range 0.." + string(heap.workers.length())))
    }
    return Option.none
}

function stage1_xrt_greentea_internal_span_index_error(span_id: integer, index: integer, count: integer) -> Stage1XrtError {
    return stage1_xrt_greentea_internal_error(
        "span " + string(span_id) + " index " + string(index) + " is out of range 0.." + string(count))
}

function stage1_xrt_greentea_internal_target_error(target: integer) -> Stage1XrtError {
    return stage1_xrt_greentea_internal_error(
        "reference target " + string(target) + " is not a live object")
}

function stage1_xrt_greentea_internal_bitset_test(words: [integer], index: integer) -> boolean {
    let word_index = index / 64
    let bit = index % 64
    return ((words[word_index] >> bit) & 1) == 1
}

// Sets bit `index`; returns true iff the bit changed from 0 to 1.
function stage1_xrt_greentea_internal_bitset_set(mutable words: [integer], index: integer) -> boolean {
    let word_index = index / 64
    let bit = index % 64
    let mask = 1 << bit
    let old = words[word_index]
    if (old & mask) != 0 then {
        return false
    }
    words[word_index] = old | mask
    return true
}

function stage1_xrt_greentea_internal_bitset_clear(mutable words: [integer], index: integer) {
    let word_index = index / 64
    let bit = index % 64
    let mask = 1 << bit
    words[word_index] = words[word_index] & (mask ^ -1)
}

function stage1_xrt_greentea_internal_popcount_word(word: integer) -> integer {
    let mutable count = 0
    let mutable bit = 0
    while bit < 64 {
        if ((word >> bit) & 1) == 1 then {
            count += 1
        }
        bit += 1
    }
    return count
}

// Mask with the low `bits` bits set (0 <= bits <= 64), safe for bits = 63.
function stage1_xrt_greentea_internal_low_bits_mask(bits: integer) -> integer {
    if bits <= 0 then {
        return 0
    }
    if bits >= 64 then {
        return -1
    }
    return ((1 << (bits - 1)) - 1) * 2 + 1
}

function stage1_xrt_greentea_internal_class_size(size_bytes: integer) -> integer {
    let rounded = ((size_bytes + 15) / 16) * 16
    if rounded < 16 then {
        return 16
    }
    return rounded
}

function stage1_xrt_greentea_internal_class_index(size_bytes: integer) -> integer {
    return stage1_xrt_greentea_internal_class_size(size_bytes) / 16 - 1
}

function stage1_xrt_greentea_internal_large_size(size_bytes: integer) -> integer {
    return ((size_bytes + 7) / 8) * 8
}

// Fills bytes 0..byte_count-1 of `words` with `fill` (little-endian lanes).
// `words` must have at least ceil(byte_count / 8) entries.
function stage1_xrt_greentea_internal_fill_bytes(mutable words: [integer], byte_count: integer, fill: integer) {
    let mutable word_index = 0
    while word_index * STAGE1_XRT_GREENTEA_WORD_BYTES < byte_count {
        let remaining = byte_count - word_index * STAGE1_XRT_GREENTEA_WORD_BYTES
        let mutable lanes = STAGE1_XRT_GREENTEA_WORD_BYTES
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

function stage1_xrt_greentea_internal_byte_read(obj: Stage1XrtGreenteaObject, index: integer) -> integer {
    let word_index = index / STAGE1_XRT_GREENTEA_WORD_BYTES
    let lane = index % STAGE1_XRT_GREENTEA_WORD_BYTES
    return (obj.words[word_index] >> (lane * 8)) & 255
}

function stage1_xrt_greentea_internal_make_span(id: integer, class_index: integer) -> Stage1XrtGreenteaSpan {
    let obj_size = (class_index + 1) * STAGE1_XRT_GREENTEA_SIZE_CLASS_STEP
    let obj_count = STAGE1_XRT_GREENTEA_SPAN_BYTES / obj_size
    let bitset_words = (obj_count + 63) / 64
    let mutable marks: [integer] = []
    let mutable scans: [integer] = []
    let mutable word_index = 0
    while word_index < bitset_words {
        marks.push(0)
        scans.push(0)
        word_index += 1
    }
    let mutable slots: [integer] = []
    let mutable slot_index = 0
    while slot_index < obj_count {
        slots.push(-1)
        slot_index += 1
    }
    return Stage1XrtGreenteaSpan(
        id: id,
        in_use: true,
        class_index: class_index,
        obj_size: obj_size,
        obj_count: obj_count,
        words_per_bitset: bitset_words,
        marks: marks,
        scans: scans,
        owner: STAGE1_XRT_GREENTEA_SPAN_UNOWNED,
        representative: -1,
        hit: false,
        slots: slots,
        free_indices: [],
        alloc_next: 0,
        live_count: 0)
}

function stage1_xrt_greentea_internal_make_free_span(id: integer) -> Stage1XrtGreenteaSpan {
    return Stage1XrtGreenteaSpan(
        id: id,
        in_use: false,
        class_index: -1,
        obj_size: 0,
        obj_count: 0,
        words_per_bitset: 0,
        marks: [],
        scans: [],
        owner: STAGE1_XRT_GREENTEA_SPAN_UNOWNED,
        representative: -1,
        hit: false,
        slots: [],
        free_indices: [],
        alloc_next: 0,
        live_count: 0)
}

function stage1_xrt_greentea_internal_make_worker(id: integer) -> Stage1XrtGreenteaWorker {
    let mutable ring: [integer] = []
    let mutable index = 0
    while index < STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY {
        ring.push(0)
        index += 1
    }
    return Stage1XrtGreenteaWorker(
        id: id,
        ring: ring,
        head: 0,
        tail: 0,
        puts_since_drain: 0,
        chain: [],
        chain_head: 0,
        local_obj: [],
        puts: 0,
        spills: 0,
        spilled_spans: 0,
        gets: 0,
        steals: 0,
        stolen_spans: 0,
        spins: 0,
        obj_puts: 0,
        obj_gets: 0)
}

function stage1_xrt_greentea_internal_make_heap(worker_count: integer, max_spans: integer, max_large_objects: integer) -> Stage1XrtGreenteaHeap {
    let mutable workers: [Stage1XrtGreenteaWorker] = []
    let mutable worker_index = 0
    while worker_index < worker_count {
        workers.push(stage1_xrt_greentea_internal_make_worker(worker_index))
        worker_index += 1
    }
    let mutable class_current: [integer] = []
    let mutable class_index = 0
    while class_index < STAGE1_XRT_GREENTEA_SIZE_CLASS_COUNT {
        class_current.push(-1)
        class_index += 1
    }
    return Stage1XrtGreenteaHeap(
        objects: [],
        spans: [],
        span_pool: [],
        class_current: class_current,
        roots: [],
        workers: workers,
        global_obj_workbuf: [],
        global_span_queue: [],
        global_span_head: 0,
        phase: STAGE1_XRT_GREENTEA_PHASE_IDLE,
        schedule_cursor: 0,
        max_spans: max_spans,
        max_large_objects: max_large_objects,
        collections: 0,
        allocations: 0,
        frees: 0,
        reclaimed_objects: 0,
        reclaimed_bytes: 0,
        live_objects: 0,
        live_bytes: 0,
        live_large_objects: 0,
        total_allocated_bytes: 0,
        peak_live_objects: 0,
        peak_live_bytes: 0,
        spans_created: 0,
        spans_acquired: 0,
        spans_released: 0,
        spans_reused: 0,
        spans_in_use: 0,
        large_objects_allocated: 0,
        large_objects_reclaimed: 0,
        objects_marked: 0,
        objects_scanned: 0,
        bytes_marked: 0,
        bytes_scanned: 0,
        noscan_objects_marked: 0,
        fast_path_scans: 0,
        fast_path_objects: 0,
        sparse_spans_scanned: 0,
        sparse_objects_scanned: 0,
        dense_spans_scanned: 0,
        dense_objects_scanned: 0,
        span_scans: 0,
        large_objects_scanned: 0,
        spans_enqueued: 0,
        objects_enqueued: 0,
        global_obj_puts: 0,
        global_obj_gets: 0,
        global_span_puts: 0,
        global_span_gets: 0,
        barrier_calls: 0,
        barrier_old_shades: 0,
        barrier_new_shades: 0,
        barrier_marks: 0,
        root_shades: 0,
        alloc_during_mark: 0,
        black_allocations: 0,
        invalid_refs: 0)
}

// ---------------------------------------------------------------- heap lifecycle

function stage1_xrt_greentea_heap_new() -> Stage1XrtGreenteaHeap {
    return stage1_xrt_greentea_internal_make_heap(1, 0, 0)
}

function stage1_xrt_greentea_heap_with_workers(worker_count: integer) -> Result<Stage1XrtGreenteaHeap, Stage1XrtError> {
    return stage1_xrt_greentea_heap_with_limits(worker_count, 0, 0)
}

function stage1_xrt_greentea_heap_with_limits(worker_count: integer, max_spans: integer, max_large_objects: integer) -> Result<Stage1XrtGreenteaHeap, Stage1XrtError> {
    if worker_count < 1 or worker_count > STAGE1_XRT_GREENTEA_MAX_WORKERS then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "worker count " + string(worker_count) + " must be between 1 and " + string(STAGE1_XRT_GREENTEA_MAX_WORKERS)))
    }
    if max_spans < 0 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "max_spans " + string(max_spans) + " must not be negative"))
    }
    if max_large_objects < 0 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "max_large_objects " + string(max_large_objects) + " must not be negative"))
    }
    return Result.ok(value: stage1_xrt_greentea_internal_make_heap(worker_count, max_spans, max_large_objects))
}

function stage1_xrt_greentea_worker_count(heap: Stage1XrtGreenteaHeap) -> integer {
    return heap.workers.length()
}

function stage1_xrt_greentea_worker_at(heap: Stage1XrtGreenteaHeap, worker_id: integer) -> Result<Stage1XrtGreenteaWorker, Stage1XrtError> {
    when stage1_xrt_greentea_internal_worker_error(heap, worker_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: heap.workers[worker_id])
}

// ---------------------------------------------------------------- span acquisition

function stage1_xrt_greentea_internal_span_has_capacity(span: Stage1XrtGreenteaSpan) -> boolean {
    if span.free_indices.length() > 0 then {
        return true
    }
    return span.alloc_next < span.obj_count
}

// Returns the id of a span of `class_index` with capacity, acquiring a pooled
// or new span if none exists.  Leaves the heap unchanged on OOM error.
function stage1_xrt_greentea_internal_acquire_span(mutable heap: Stage1XrtGreenteaHeap, class_index: integer) -> Result<integer, Stage1XrtError> {
    let current_id = heap.class_current[class_index]
    if current_id >= 0 and current_id < heap.spans.length() then {
        let current = heap.spans[current_id]
        if current.in_use and current.class_index == class_index and stage1_xrt_greentea_internal_span_has_capacity(current) then {
            return Result.ok(value: current_id)
        }
    }
    heap.class_current[class_index] = -1
    // Look for an existing in-use span of this class with free capacity,
    // lowest span id first (deterministic).
    let mutable scan_id = 0
    while scan_id < heap.spans.length() {
        let span = heap.spans[scan_id]
        if span.in_use and span.class_index == class_index and stage1_xrt_greentea_internal_span_has_capacity(span) then {
            heap.class_current[class_index] = scan_id
            return Result.ok(value: scan_id)
        }
        scan_id += 1
    }
    if heap.span_pool.length() > 0 then {
        let reused_id = heap.span_pool.pop() as integer
        heap.spans[reused_id] = stage1_xrt_greentea_internal_make_span(reused_id, class_index)
        heap.spans_reused += 1
        heap.spans_acquired += 1
        heap.spans_in_use += 1
        heap.class_current[class_index] = reused_id
        return Result.ok(value: reused_id)
    }
    if heap.max_spans > 0 and heap.spans_in_use >= heap.max_spans then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "out of memory: span limit " + string(heap.max_spans) + " reached"))
    }
    let new_id = heap.spans.length()
    heap.spans.push(stage1_xrt_greentea_internal_make_span(new_id, class_index))
    heap.spans_created += 1
    heap.spans_acquired += 1
    heap.spans_in_use += 1
    heap.class_current[class_index] = new_id
    return Result.ok(value: new_id)
}

// ---------------------------------------------------------------- allocation

function stage1_xrt_greentea_internal_size_error(size_bytes: integer) -> Option<Stage1XrtError> {
    if size_bytes < 1 or size_bytes > STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "object size " + string(size_bytes) + " must be between 1 and " + string(STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES)))
    }
    return Option.none
}

function stage1_xrt_greentea_alloc(mutable heap: Stage1XrtGreenteaHeap, size_bytes: integer, pointer_words: [integer]) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_size_error(size_bytes) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable large = false
    let mutable modeled_size = 0
    let mutable word_count = 0
    let mutable mask_words = 1
    if size_bytes <= STAGE1_XRT_GREENTEA_MAX_SMALL_BYTES then {
        modeled_size = stage1_xrt_greentea_internal_class_size(size_bytes)
        word_count = modeled_size / STAGE1_XRT_GREENTEA_WORD_BYTES
        mask_words = 1
    } else {
        large = true
        modeled_size = stage1_xrt_greentea_internal_large_size(size_bytes)
        word_count = modeled_size / STAGE1_XRT_GREENTEA_WORD_BYTES
        mask_words = (word_count + 63) / 64
    }
    let mutable ptr_bits: [integer] = []
    let mutable mask_index = 0
    while mask_index < mask_words {
        ptr_bits.push(0)
        mask_index += 1
    }
    let mutable words: [integer] = []
    let mutable word_index = 0
    while word_index < word_count {
        words.push(0)
        word_index += 1
    }
    let mutable pointer_count = 0
    let mutable pointer_index = 0
    while pointer_index < pointer_words.length() {
        let pw = pointer_words[pointer_index]
        if pw < 0 or pw >= word_count then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "pointer word index " + string(pw) + " is out of range 0.." + string(word_count) + " for object size " + string(modeled_size)))
        }
        let bit_word = pw / 64
        let bit = pw % 64
        let mask = 1 << bit
        let old_bits = ptr_bits[bit_word]
        if (old_bits & mask) != 0 then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "pointer word index " + string(pw) + " is duplicated"))
        }
        ptr_bits[bit_word] = old_bits | mask
        words[pw] = STAGE1_XRT_GREENTEA_NULL_REF
        pointer_count += 1
        pointer_index += 1
    }
    let has_pointers = pointer_count > 0
    if large then {
        if heap.max_large_objects > 0 and heap.live_large_objects >= heap.max_large_objects then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "out of memory: large object limit " + string(heap.max_large_objects) + " reached"))
        }
    }
    let mutable span_id = -1
    let mutable obj_index = -1
    if not large then {
        let class_index = stage1_xrt_greentea_internal_class_index(size_bytes)
        let acquired = stage1_xrt_greentea_internal_acquire_span(heap, class_index)
        when acquired is {
            Result.ok(value: sid) => { span_id = sid }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable span = heap.spans[span_id]
        if span.free_indices.length() > 0 then {
            obj_index = span.free_indices.pop() as integer
        } else {
            obj_index = span.alloc_next
            span.alloc_next += 1
        }
    }
    let id = heap.objects.length()
    let mutable marked = false
    let mutable scanned = false
    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK then {
        heap.alloc_during_mark += 1
        heap.black_allocations += 1
        if large then {
            marked = true
            scanned = true
        }
    }
    heap.objects.push(Stage1XrtGreenteaObject(
        live: true,
        large: large,
        span_id: span_id,
        obj_index: obj_index,
        size_bytes: modeled_size,
        word_count: word_count,
        ptr_bits: ptr_bits,
        pointer_words: pointer_count,
        has_pointers: has_pointers,
        words: words,
        marked: marked,
        scanned: scanned,
        data_bytes: word_count * STAGE1_XRT_GREENTEA_WORD_BYTES,
        string_obj: false))
    if not large then {
        let mutable span = heap.spans[span_id]
        span.slots[obj_index] = id
        span.live_count += 1
        if heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK then {
            // Black allocation: mark AND scan bits set.
            let mutable marks = span.marks
            let mutable scans = span.scans
            let ignored_mark = stage1_xrt_greentea_internal_bitset_set(marks, obj_index)
            let ignored_scan = stage1_xrt_greentea_internal_bitset_set(scans, obj_index)
        }
    }
    heap.allocations += 1
    heap.live_objects += 1
    heap.live_bytes += modeled_size
    heap.total_allocated_bytes += modeled_size
    if large then {
        heap.live_large_objects += 1
        heap.large_objects_allocated += 1
    }
    if heap.live_objects > heap.peak_live_objects then {
        heap.peak_live_objects = heap.live_objects
    }
    if heap.live_bytes > heap.peak_live_bytes then {
        heap.peak_live_bytes = heap.live_bytes
    }
    return Result.ok(value: id)
}

function stage1_xrt_greentea_alloc_bytes(mutable heap: Stage1XrtGreenteaHeap, size_bytes: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_size_error(size_bytes) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if fill < 0 or fill > 255 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte fill value " + string(fill) + " must be between 0 and 255"))
    }
    let mutable no_pointers: [integer] = []
    let mutable id = -1
    when stage1_xrt_greentea_alloc(heap, size_bytes, no_pointers) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable obj = heap.objects[id]
    obj.data_bytes = size_bytes
    if fill != 0 then {
        let mutable words = obj.words
        stage1_xrt_greentea_internal_fill_bytes(words, size_bytes, fill)
    }
    return Result.ok(value: id)
}

function stage1_xrt_greentea_alloc_words(mutable heap: Stage1XrtGreenteaHeap, word_count: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    let max_words = STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES / STAGE1_XRT_GREENTEA_WORD_BYTES
    if word_count < 1 or word_count > max_words then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word count " + string(word_count) + " must be between 1 and " + string(max_words)))
    }
    let mutable no_pointers: [integer] = []
    let mutable id = -1
    when stage1_xrt_greentea_alloc(heap, word_count * STAGE1_XRT_GREENTEA_WORD_BYTES, no_pointers) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable obj = heap.objects[id]
    obj.data_bytes = word_count * STAGE1_XRT_GREENTEA_WORD_BYTES
    if fill != 0 then {
        let mutable index = 0
        while index < word_count {
            obj.words[index] = fill
            index += 1
        }
    }
    return Result.ok(value: id)
}

function stage1_xrt_greentea_alloc_string(mutable heap: Stage1XrtGreenteaHeap, text: string) -> Result<integer, Stage1XrtError> {
    let data = stage1_xrt.string_to_bytes(text)
    let byte_count = bytes.length(data)
    let mutable alloc_size = byte_count
    if alloc_size < 1 then {
        alloc_size = 1
    }
    when stage1_xrt_greentea_internal_size_error(alloc_size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable no_pointers: [integer] = []
    let mutable id = -1
    when stage1_xrt_greentea_alloc(heap, alloc_size, no_pointers) is {
        Result.ok(value: allocated) => { id = allocated }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable obj = heap.objects[id]
    obj.data_bytes = byte_count
    obj.string_obj = true
    let mutable index = 0
    while index < byte_count {
        when bytes.get(data, index) is {
            Option.some(value: byte_value) => {
                let word_index = index / STAGE1_XRT_GREENTEA_WORD_BYTES
                let lane = index % STAGE1_XRT_GREENTEA_WORD_BYTES
                obj.words[word_index] = obj.words[word_index] | ((byte_value & 255) << (lane * 8))
            }
            Option.none => { }
        }
        index += 1
    }
    return Result.ok(value: id)
}

function stage1_xrt_greentea_alloc_refs(mutable heap: Stage1XrtGreenteaHeap, ref_count: integer) -> Result<integer, Stage1XrtError> {
    if ref_count < 1 or ref_count > STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES / STAGE1_XRT_GREENTEA_WORD_BYTES then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "reference count " + string(ref_count) + " must be between 1 and "
                + string(STAGE1_XRT_GREENTEA_MAX_OBJECT_BYTES / STAGE1_XRT_GREENTEA_WORD_BYTES)))
    }
    let size_bytes = ref_count * STAGE1_XRT_GREENTEA_WORD_BYTES
    let mutable pointer_words: [integer] = []
    let mutable index = 0
    while index < ref_count {
        pointer_words.push(index)
        index += 1
    }
    return stage1_xrt_greentea_alloc(heap, size_bytes, pointer_words)
}

// Explicitly frees a live, unrooted object while the heap is idle.  Clears
// payload/pointer metadata, returns small-object slots to their span free
// list (releasing an emptied span to the pool), and counts the object/bytes
// as reclaimed (plus `frees`).  Does not scan for incoming references.
function stage1_xrt_greentea_free(mutable heap: Stage1XrtGreenteaHeap, id: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_IDLE then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object " + string(id) + " cannot be freed while marking is in progress"))
    }
    if stage1_xrt_greentea_root_contains(heap, id) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object " + string(id) + " is rooted and cannot be freed"))
    }
    let mutable obj = heap.objects[id]
    let obj_bytes = obj.size_bytes
    let obj_large = obj.large
    let span_id = obj.span_id
    let obj_index = obj.obj_index
    obj.live = false
    obj.marked = false
    obj.scanned = false
    obj.words.clear()
    obj.ptr_bits.clear()
    obj.data_bytes = 0
    obj.string_obj = false
    heap.live_objects -= 1
    heap.live_bytes -= obj_bytes
    heap.reclaimed_objects += 1
    heap.reclaimed_bytes += obj_bytes
    heap.frees += 1
    if obj_large then {
        heap.live_large_objects -= 1
        heap.large_objects_reclaimed += 1
        return Result.ok(value: ())
    }
    let mutable span = heap.spans[span_id]
    span.slots[obj_index] = -1
    span.live_count -= 1
    span.free_indices.push(obj_index)
    if span.live_count == 0 then {
        heap.spans[span_id] = stage1_xrt_greentea_internal_make_free_span(span_id)
        heap.span_pool.push(span_id)
        heap.spans_in_use -= 1
        heap.spans_released += 1
        let mutable class_index = 0
        while class_index < heap.class_current.length() {
            if heap.class_current[class_index] == span_id then {
                heap.class_current[class_index] = -1
            }
            class_index += 1
        }
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- object accessors

function stage1_xrt_greentea_object_live(heap: Stage1XrtGreenteaHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.objects.length() then {
        return false
    }
    let obj = heap.objects[id]
    return obj.live
}

function stage1_xrt_greentea_internal_object_color(heap: Stage1XrtGreenteaHeap, id: integer) -> integer {
    let obj = heap.objects[id]
    if not obj.live then {
        return STAGE1_XRT_GREENTEA_COLOR_WHITE
    }
    if obj.large then {
        if obj.marked and obj.scanned then {
            return STAGE1_XRT_GREENTEA_COLOR_BLACK
        }
        if obj.marked then {
            return STAGE1_XRT_GREENTEA_COLOR_GREY
        }
        return STAGE1_XRT_GREENTEA_COLOR_WHITE
    }
    let span = heap.spans[obj.span_id]
    let marked = stage1_xrt_greentea_internal_bitset_test(span.marks, obj.obj_index)
    let scanned = stage1_xrt_greentea_internal_bitset_test(span.scans, obj.obj_index)
    if marked and scanned then {
        return STAGE1_XRT_GREENTEA_COLOR_BLACK
    }
    if marked then {
        return STAGE1_XRT_GREENTEA_COLOR_GREY
    }
    return STAGE1_XRT_GREENTEA_COLOR_WHITE
}

function stage1_xrt_greentea_object_info(heap: Stage1XrtGreenteaHeap, id: integer) -> Result<Stage1XrtGreenteaObjectInfo, Stage1XrtError> {
    if id < 0 or id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object id " + string(id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let obj = heap.objects[id]
    let color = stage1_xrt_greentea_internal_object_color(heap, id)
    return Result.ok(value: Stage1XrtGreenteaObjectInfo(
        id: id,
        live: obj.live,
        large: obj.large,
        span_id: obj.span_id,
        obj_index: obj.obj_index,
        size_bytes: obj.size_bytes,
        word_count: obj.word_count,
        pointer_words: obj.pointer_words,
        color: color))
}

function stage1_xrt_greentea_internal_pointer_word_test(obj: Stage1XrtGreenteaObject, word_index: integer) -> boolean {
    let mask_word = word_index / 64
    let bit = word_index % 64
    return ((obj.ptr_bits[mask_word] >> bit) & 1) == 1
}

function stage1_xrt_greentea_object_data_bytes(heap: Stage1XrtGreenteaHeap, id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: heap.objects[id].data_bytes)
}

function stage1_xrt_greentea_object_is_string(heap: Stage1XrtGreenteaHeap, id: integer) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    return Result.ok(value: heap.objects[id].string_obj)
}

// Decodes a live string object's UTF-8 payload (strict validation).
function stage1_xrt_greentea_string_value(heap: Stage1XrtGreenteaHeap, id: integer) -> Result<string, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if not obj.string_obj then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object " + string(id) + " is not a string object"))
    }
    let mutable buf = stage1_xrt.buf_new(obj.data_bytes)
    let mutable index = 0
    while index < obj.data_bytes {
        stage1_xrt.buf_append_byte(buf, stage1_xrt_greentea_internal_byte_read(obj, index))
        index += 1
    }
    when stage1_xrt.buf_to_string(buf) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "string object " + string(id) + " payload is not valid UTF-8"))
        }
    }
    return Result.error(problem: stage1_xrt_greentea_internal_error(
        "string object " + string(id) + " payload is not valid UTF-8"))
}

function stage1_xrt_greentea_get_byte(heap: Stage1XrtGreenteaHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if index < 0 or index >= obj.data_bytes then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte index " + string(index) + " is out of range 0.." + string(obj.data_bytes)
                + " for object " + string(id)))
    }
    if stage1_xrt_greentea_internal_pointer_word_test(obj, index / STAGE1_XRT_GREENTEA_WORD_BYTES) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte index " + string(index) + " of object " + string(id) + " is in a pointer word"))
    }
    return Result.ok(value: stage1_xrt_greentea_internal_byte_read(obj, index))
}

function stage1_xrt_greentea_set_byte(mutable heap: Stage1XrtGreenteaHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.string_obj then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "string object " + string(id) + " is immutable"))
    }
    if index < 0 or index >= obj.data_bytes then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte index " + string(index) + " is out of range 0.." + string(obj.data_bytes)
                + " for object " + string(id)))
    }
    if stage1_xrt_greentea_internal_pointer_word_test(obj, index / STAGE1_XRT_GREENTEA_WORD_BYTES) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte index " + string(index) + " of object " + string(id) + " is in a pointer word"))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "byte value " + string(value) + " must be between 0 and 255"))
    }
    let word_index = index / STAGE1_XRT_GREENTEA_WORD_BYTES
    let lane = index % STAGE1_XRT_GREENTEA_WORD_BYTES
    let shift = lane * 8
    let mask = 255 << shift
    obj.words[word_index] = (obj.words[word_index] & (mask ^ -1)) | (value << shift)
    return Result.ok(value: ())
}

function stage1_xrt_greentea_get_ref(heap: Stage1XrtGreenteaHeap, id: integer, word_index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if word_index < 0 or word_index >= obj.word_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word index " + string(word_index) + " is out of range 0.." + string(obj.word_count) + " for object " + string(id)))
    }
    if not stage1_xrt_greentea_internal_pointer_word_test(obj, word_index) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word " + string(word_index) + " of object " + string(id) + " is not a pointer word"))
    }
    return Result.ok(value: obj.words[word_index])
}

function stage1_xrt_greentea_get_word(heap: Stage1XrtGreenteaHeap, id: integer, word_index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if word_index < 0 or word_index >= obj.word_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word index " + string(word_index) + " is out of range 0.." + string(obj.word_count) + " for object " + string(id)))
    }
    if stage1_xrt_greentea_internal_pointer_word_test(obj, word_index) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word " + string(word_index) + " of object " + string(id) + " is a pointer word; use get_ref or store_ref"))
    }
    return Result.ok(value: obj.words[word_index])
}

function stage1_xrt_greentea_set_word(mutable heap: Stage1XrtGreenteaHeap, id: integer, word_index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if word_index < 0 or word_index >= obj.word_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word index " + string(word_index) + " is out of range 0.." + string(obj.word_count) + " for object " + string(id)))
    }
    if stage1_xrt_greentea_internal_pointer_word_test(obj, word_index) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word " + string(word_index) + " of object " + string(id) + " is a pointer word; use store_ref"))
    }
    obj.words[word_index] = value
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- span observers

function stage1_xrt_greentea_span_count(heap: Stage1XrtGreenteaHeap) -> integer {
    return heap.spans.length()
}

function stage1_xrt_greentea_span_info(heap: Stage1XrtGreenteaHeap, span_id: integer) -> Result<Stage1XrtGreenteaSpanInfo, Stage1XrtError> {
    when stage1_xrt_greentea_internal_span_error(heap, span_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let span = heap.spans[span_id]
    return Result.ok(value: Stage1XrtGreenteaSpanInfo(
        id: span.id,
        in_use: span.in_use,
        class_index: span.class_index,
        obj_size: span.obj_size,
        obj_count: span.obj_count,
        words_per_bitset: span.words_per_bitset,
        live_count: span.live_count,
        owner: span.owner,
        representative: span.representative,
        hit: span.hit,
        alloc_next: span.alloc_next,
        free_count: span.free_indices.length()))
}

function stage1_xrt_greentea_internal_copy_ints(items: [integer]) -> [integer] {
    let mutable copy: [integer] = []
    let mutable index = 0
    while index < items.length() {
        copy.push(items[index])
        index += 1
    }
    return copy
}

function stage1_xrt_greentea_span_bits(heap: Stage1XrtGreenteaHeap, span_id: integer) -> Result<Stage1XrtGreenteaSpanBits, Stage1XrtError> {
    when stage1_xrt_greentea_internal_span_error(heap, span_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let span = heap.spans[span_id]
    return Result.ok(value: Stage1XrtGreenteaSpanBits(
        marks: stage1_xrt_greentea_internal_copy_ints(span.marks),
        scans: stage1_xrt_greentea_internal_copy_ints(span.scans)))
}

function stage1_xrt_greentea_internal_span_bit_query(heap: Stage1XrtGreenteaHeap, span_id: integer, index: integer, want_marks: boolean) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_greentea_internal_span_error(heap, span_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let span = heap.spans[span_id]
    if not span.in_use then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " is not in use"))
    }
    if index < 0 or index >= span.obj_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_span_index_error(span_id, index, span.obj_count))
    }
    if want_marks then {
        return Result.ok(value: stage1_xrt_greentea_internal_bitset_test(span.marks, index))
    }
    return Result.ok(value: stage1_xrt_greentea_internal_bitset_test(span.scans, index))
}

function stage1_xrt_greentea_span_mark_bit(heap: Stage1XrtGreenteaHeap, span_id: integer, index: integer) -> Result<boolean, Stage1XrtError> {
    return stage1_xrt_greentea_internal_span_bit_query(heap, span_id, index, true)
}

function stage1_xrt_greentea_span_scan_bit(heap: Stage1XrtGreenteaHeap, span_id: integer, index: integer) -> Result<boolean, Stage1XrtError> {
    return stage1_xrt_greentea_internal_span_bit_query(heap, span_id, index, false)
}

function stage1_xrt_greentea_span_slot(heap: Stage1XrtGreenteaHeap, span_id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_greentea_internal_span_error(heap, span_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let span = heap.spans[span_id]
    if not span.in_use then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " is not in use"))
    }
    if index < 0 or index >= span.obj_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_span_index_error(span_id, index, span.obj_count))
    }
    return Result.ok(value: span.slots[index])
}

// ---------------------------------------------------------------- roots

function stage1_xrt_greentea_root_add(mutable heap: Stage1XrtGreenteaHeap, id: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    heap.roots.push(id)
    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK then {
        heap.root_shades += 1
        let ignored = stage1_xrt_greentea_internal_grey_object(heap, STAGE1_XRT_GREENTEA_GLOBAL_WORKER, id)
    }
    return Result.ok(value: ())
}

function stage1_xrt_greentea_root_pop(mutable heap: Stage1XrtGreenteaHeap) -> Option<integer> {
    let count = heap.roots.length()
    if count == 0 then {
        return Option.none
    }
    let id = heap.roots.pop() as integer
    return Option.some(value: id)
}

function stage1_xrt_greentea_root_remove(mutable heap: Stage1XrtGreenteaHeap, id: integer) -> boolean {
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
    return true
}

function stage1_xrt_greentea_root_clear(mutable heap: Stage1XrtGreenteaHeap) {
    heap.roots.clear()
    return
}

function stage1_xrt_greentea_root_count(heap: Stage1XrtGreenteaHeap) -> integer {
    return heap.roots.length()
}

function stage1_xrt_greentea_root_at(heap: Stage1XrtGreenteaHeap, index: integer) -> Option<integer> {
    if index < 0 or index >= heap.roots.length() then {
        return Option.none
    }
    return Option.some(value: heap.roots[index])
}

function stage1_xrt_greentea_root_contains(heap: Stage1XrtGreenteaHeap, id: integer) -> boolean {
    let count = heap.roots.length()
    let mutable index = 0
    while index < count {
        if heap.roots[index] == id then {
            return true
        }
        index += 1
    }
    return false
}

// ---------------------------------------------------------------- statistics

function stage1_xrt_greentea_stats(heap: Stage1XrtGreenteaHeap) -> Stage1XrtGreenteaStats {
    let mutable queue_puts = 0
    let mutable queue_spills = 0
    let mutable queue_spilled_spans = 0
    let mutable queue_gets = 0
    let mutable queue_steals = 0
    let mutable queue_steal_spans = 0
    let mutable spin_signals = 0
    let mutable obj_puts = 0
    let mutable obj_gets = 0
    let mutable worker_index = 0
    while worker_index < heap.workers.length() {
        let worker = heap.workers[worker_index]
        queue_puts += worker.puts
        queue_spills += worker.spills
        queue_spilled_spans += worker.spilled_spans
        queue_gets += worker.gets
        queue_steals += worker.steals
        queue_steal_spans += worker.stolen_spans
        spin_signals += worker.spins
        obj_puts += worker.obj_puts
        obj_gets += worker.obj_gets
        worker_index += 1
    }
    return Stage1XrtGreenteaStats(
        allocations: heap.allocations,
        frees: heap.frees,
        reclaimed_objects: heap.reclaimed_objects,
        reclaimed_bytes: heap.reclaimed_bytes,
        collections: heap.collections,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        live_large_objects: heap.live_large_objects,
        total_allocated_bytes: heap.total_allocated_bytes,
        peak_live_objects: heap.peak_live_objects,
        peak_live_bytes: heap.peak_live_bytes,
        spans_created: heap.spans_created,
        spans_acquired: heap.spans_acquired,
        spans_released: heap.spans_released,
        spans_reused: heap.spans_reused,
        spans_in_use: heap.spans_in_use,
        spans_pooled: heap.span_pool.length(),
        span_bytes_in_use: heap.spans_in_use * STAGE1_XRT_GREENTEA_SPAN_BYTES,
        large_objects_allocated: heap.large_objects_allocated,
        large_objects_reclaimed: heap.large_objects_reclaimed,
        objects_marked: heap.objects_marked,
        objects_scanned: heap.objects_scanned,
        bytes_marked: heap.bytes_marked,
        bytes_scanned: heap.bytes_scanned,
        noscan_objects_marked: heap.noscan_objects_marked,
        fast_path_scans: heap.fast_path_scans,
        fast_path_objects: heap.fast_path_objects,
        sparse_spans_scanned: heap.sparse_spans_scanned,
        sparse_objects_scanned: heap.sparse_objects_scanned,
        dense_spans_scanned: heap.dense_spans_scanned,
        dense_objects_scanned: heap.dense_objects_scanned,
        span_scans: heap.span_scans,
        large_objects_scanned: heap.large_objects_scanned,
        spans_enqueued: heap.spans_enqueued,
        objects_enqueued: heap.objects_enqueued,
        queue_puts: queue_puts,
        queue_spills: queue_spills,
        queue_spilled_spans: queue_spilled_spans,
        queue_gets: queue_gets,
        queue_steals: queue_steals,
        queue_steal_spans: queue_steal_spans,
        spin_signals: spin_signals,
        global_obj_puts: heap.global_obj_puts,
        global_obj_gets: heap.global_obj_gets,
        global_span_puts: heap.global_span_puts,
        global_span_gets: heap.global_span_gets,
        obj_puts: obj_puts,
        obj_gets: obj_gets,
        barrier_calls: heap.barrier_calls,
        barrier_old_shades: heap.barrier_old_shades,
        barrier_new_shades: heap.barrier_new_shades,
        barrier_marks: heap.barrier_marks,
        root_shades: heap.root_shades,
        alloc_during_mark: heap.alloc_during_mark,
        black_allocations: heap.black_allocations,
        invalid_refs: heap.invalid_refs)
}

// ---------------------------------------------------------------- worker span queues

function stage1_xrt_greentea_worker_new(id: integer) -> Stage1XrtGreenteaWorker {
    return stage1_xrt_greentea_internal_make_worker(id)
}

function stage1_xrt_greentea_internal_chain_empty(worker: Stage1XrtGreenteaWorker) -> boolean {
    return worker.chain_head >= worker.chain.length()
}

// Appends `span_id` to the producer end (newest segment) of the SPMC chain.
function stage1_xrt_greentea_internal_chain_push(mutable worker: Stage1XrtGreenteaWorker, span_id: integer) {
    if worker.chain_head >= worker.chain.length() then {
        worker.chain.clear()
        worker.chain_head = 0
        let mutable items: [integer] = []
        items.push(span_id)
        worker.chain.push(Stage1XrtGreenteaChainSegment(items: items, head: 0))
        return
    }
    let head_index = worker.chain.length() - 1
    let mutable segment = worker.chain[head_index]
    if segment.items.length() >= STAGE1_XRT_GREENTEA_SPAN_CHAIN_SEGMENT_CAPACITY then {
        let mutable items: [integer] = []
        items.push(span_id)
        worker.chain.push(Stage1XrtGreenteaChainSegment(items: items, head: 0))
        return
    }
    segment.items.push(span_id)
    return
}

// Moves n spans from the local ring head to the chain head (FIFO order kept).
function stage1_xrt_greentea_internal_drain(mutable worker: Stage1XrtGreenteaWorker, n: integer) {
    let mutable moved = 0
    while moved < n {
        if worker.tail - worker.head <= 0 then {
            break
        }
        let span_id = worker.ring[worker.head % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY]
        worker.head += 1
        stage1_xrt_greentea_internal_chain_push(worker, span_id)
        moved += 1
    }
    if worker.head == worker.tail then {
        worker.head = 0
        worker.tail = 0
    }
    return
}

// Puts a span on the local FIFO ring; returns true when the caller should
// spin up a new worker (periodic spill or full-ring half drain).
function stage1_xrt_greentea_span_queue_put(mutable worker: Stage1XrtGreenteaWorker, span_id: integer) -> boolean {
    let count = worker.tail - worker.head
    if count < STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY then {
        worker.ring[worker.tail % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY] = span_id
        worker.tail += 1
        worker.puts += 1
        worker.puts_since_drain += 1
        if worker.puts_since_drain >= STAGE1_XRT_GREENTEA_SPILL_PERIOD then {
            worker.puts_since_drain = 0
            let new_count = worker.tail - worker.head
            let mutable n = new_count / 2
            if n > STAGE1_XRT_GREENTEA_SPILL_MAX then {
                n = STAGE1_XRT_GREENTEA_SPILL_MAX
            }
            if n >= STAGE1_XRT_GREENTEA_SPILL_MIN and stage1_xrt_greentea_internal_chain_empty(worker) then {
                stage1_xrt_greentea_internal_drain(worker, n)
                worker.spills += 1
                worker.spilled_spans += n
                worker.spins += 1
                return true
            }
        }
        return false
    }
    // Local ring full: drain half (128), then put; report spin.
    stage1_xrt_greentea_internal_drain(worker, STAGE1_XRT_GREENTEA_SPILL_HALF)
    worker.ring[worker.tail % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY] = span_id
    worker.tail += 1
    worker.puts += 1
    worker.spills += 1
    worker.spilled_spans += STAGE1_XRT_GREENTEA_SPILL_HALF
    worker.spins += 1
    return true
}

// Pops the oldest span from the local FIFO ring.
function stage1_xrt_greentea_span_queue_get(mutable worker: Stage1XrtGreenteaWorker) -> Option<integer> {
    let count = worker.tail - worker.head
    if count <= 0 then {
        return Option.none
    }
    let span_id = worker.ring[worker.head % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY]
    worker.head += 1
    worker.gets += 1
    if worker.head == worker.tail then {
        worker.head = 0
        worker.tail = 0
    }
    return Option.some(value: span_id)
}

// Steals from the victim's chain tail into the thief's local ring (which must
// be empty): moves ceil(n/2) items capped at 128 and returns the first one.
// Returns Option.none without mutating anything if the thief ring is not empty
// or the victim chain has no spans.
function stage1_xrt_greentea_span_queue_steal(mutable thief: Stage1XrtGreenteaWorker, mutable victim: Stage1XrtGreenteaWorker) -> Option<integer> {
    if thief.tail - thief.head != 0 then {
        return Option.none
    }
    while victim.chain_head < victim.chain.length() {
        let tail_index = victim.chain_head
        let mutable segment = victim.chain[tail_index]
        let active = segment.items.length() - segment.head
        if active <= 0 then {
            victim.chain_head += 1
            if victim.chain_head >= victim.chain.length() then {
                victim.chain.clear()
                victim.chain_head = 0
            }
            continue
        }
        let mutable steal_n = active - active / 2
        if steal_n > STAGE1_XRT_GREENTEA_STEAL_MAX then {
            steal_n = STAGE1_XRT_GREENTEA_STEAL_MAX
        }
        let mutable moved = 0
        while moved < steal_n {
            let span_id = segment.items[segment.head]
            segment.head += 1
            thief.ring[thief.tail % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY] = span_id
            thief.tail += 1
            moved += 1
        }
        if segment.head >= segment.items.length() then {
            victim.chain_head += 1
            if victim.chain_head >= victim.chain.length() then {
                victim.chain.clear()
                victim.chain_head = 0
            }
        }
        thief.steals += 1
        thief.stolen_spans += steal_n
        return stage1_xrt_greentea_span_queue_get(thief)
    }
    return Option.none
}

function stage1_xrt_greentea_worker_span_queue_len(worker: Stage1XrtGreenteaWorker) -> integer {
    return worker.tail - worker.head
}

function stage1_xrt_greentea_worker_chain_segment_count(worker: Stage1XrtGreenteaWorker) -> integer {
    if worker.chain_head >= worker.chain.length() then {
        return 0
    }
    return worker.chain.length() - worker.chain_head
}

function stage1_xrt_greentea_worker_chain_len(worker: Stage1XrtGreenteaWorker) -> integer {
    let mutable total = 0
    let mutable segment_index = worker.chain_head
    while segment_index < worker.chain.length() {
        let segment = worker.chain[segment_index]
        let active = segment.items.length() - segment.head
        if active > 0 then {
            total += active
        }
        segment_index += 1
    }
    return total
}

function stage1_xrt_greentea_worker_puts_since_drain(worker: Stage1XrtGreenteaWorker) -> integer {
    return worker.puts_since_drain
}

// ---------------------------------------------------------------- pointer discovery

// Marks `obj_id` (if not already marked), counts marked bytes, and enqueues
// work on worker `worker_id` (or the global queues when worker_id == -1).
// Returns 1 when the object transitioned from unmarked to marked, else 0.
function stage1_xrt_greentea_internal_grey_object(mutable heap: Stage1XrtGreenteaHeap, worker_id: integer, obj_id: integer) -> integer {
    if obj_id == STAGE1_XRT_GREENTEA_NULL_REF then {
        return 0
    }
    if obj_id < 0 or obj_id >= heap.objects.length() then {
        heap.invalid_refs += 1
        return 0
    }
    let mutable obj = heap.objects[obj_id]
    if not obj.live then {
        heap.invalid_refs += 1
        return 0
    }
    if obj.large then {
        if obj.marked then {
            return 0
        }
        obj.marked = true
        heap.objects_marked += 1
        heap.bytes_marked += obj.size_bytes
        if not obj.has_pointers then {
            heap.noscan_objects_marked += 1
            return 1
        }
        heap.objects_enqueued += 1
        if worker_id >= 0 then {
            let mutable worker = heap.workers[worker_id]
            worker.local_obj.push(obj_id)
            worker.obj_puts += 1
        } else {
            heap.global_obj_workbuf.push(obj_id)
            heap.global_obj_puts += 1
        }
        return 1
    }
    let mutable span = heap.spans[obj.span_id]
    let index = obj.obj_index
    let mutable marks = span.marks
    let marked_now = stage1_xrt_greentea_internal_bitset_set(marks, index)
    if not marked_now then {
        return 0
    }
    heap.objects_marked += 1
    heap.bytes_marked += obj.size_bytes
    if not obj.has_pointers then {
        heap.noscan_objects_marked += 1
        return 1
    }
    if span.owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED then {
        span.owner = STAGE1_XRT_GREENTEA_SPAN_ONE_MARK
        span.representative = index
        span.hit = false
        heap.spans_enqueued += 1
        if worker_id >= 0 then {
            let mutable worker = heap.workers[worker_id]
            let ignored_spin = stage1_xrt_greentea_span_queue_put(worker, span.id)
        } else {
            heap.global_span_queue.push(span.id)
            heap.global_span_puts += 1
        }
        return 1
    }
    if span.owner == STAGE1_XRT_GREENTEA_SPAN_ONE_MARK then {
        span.owner = STAGE1_XRT_GREENTEA_SPAN_MANY_MARK
        span.representative = -1
        span.hit = true
        return 1
    }
    return 1
}

// ---------------------------------------------------------------- scanning

function stage1_xrt_greentea_internal_scan_small_object(mutable heap: Stage1XrtGreenteaHeap, worker_id: integer, span_id: integer, index: integer) -> Result<unit, Stage1XrtError> {
    let span = heap.spans[span_id]
    if index < 0 or index >= span.obj_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_span_index_error(span_id, index, span.obj_count))
    }
    let obj_id = span.slots[index]
    if obj_id < 0 or obj_id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " slot " + string(index) + " does not hold a live object"))
    }
    let obj = heap.objects[obj_id]
    if not obj.live then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " slot " + string(index) + " points to dead object " + string(obj_id)))
    }
    let mutable mask_word_index = 0
    while mask_word_index < obj.ptr_bits.length() {
        let bits = obj.ptr_bits[mask_word_index]
        if bits != 0 then {
            let mutable bit = 0
            while bit < 64 {
                if ((bits >> bit) & 1) == 1 then {
                    let word_index = mask_word_index * 64 + bit
                    if word_index < obj.word_count then {
                        let target = obj.words[word_index]
                        if target != STAGE1_XRT_GREENTEA_NULL_REF then {
                            let ignored = stage1_xrt_greentea_internal_grey_object(heap, worker_id, target)
                        }
                    }
                }
                bit += 1
            }
        }
        mask_word_index += 1
    }
    return Result.ok(value: ())
}

function stage1_xrt_greentea_internal_scan_large_object(mutable heap: Stage1XrtGreenteaHeap, worker_id: integer, obj_id: integer) -> Result<unit, Stage1XrtError> {
    if obj_id < 0 or obj_id >= heap.objects.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object id " + string(obj_id) + " is out of range 0.." + string(heap.objects.length())))
    }
    let mutable obj = heap.objects[obj_id]
    if not obj.live then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object " + string(obj_id) + " is not live"))
    }
    if not obj.large then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "object " + string(obj_id) + " is not a large object"))
    }
    if not obj.marked then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "large object " + string(obj_id) + " is not marked"))
    }
    if obj.scanned then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "large object " + string(obj_id) + " is already scanned"))
    }
    obj.scanned = true
    let mutable mask_word_index = 0
    while mask_word_index < obj.ptr_bits.length() {
        let bits = obj.ptr_bits[mask_word_index]
        if bits != 0 then {
            let mutable bit = 0
            while bit < 64 {
                if ((bits >> bit) & 1) == 1 then {
                    let word_index = mask_word_index * 64 + bit
                    if word_index < obj.word_count then {
                        let target = obj.words[word_index]
                        if target != STAGE1_XRT_GREENTEA_NULL_REF then {
                            let ignored = stage1_xrt_greentea_internal_grey_object(heap, worker_id, target)
                        }
                    }
                }
                bit += 1
            }
        }
        mask_word_index += 1
    }
    heap.large_objects_scanned += 1
    heap.objects_scanned += 1
    heap.bytes_scanned += obj.size_bytes
    return Result.ok(value: ())
}

// Dequeues and scans one span: releases ownership, takes the ONE_MARK fast
// path or the MANY_MARK todo path (dense or sparse), scanning objects in
// ascending index (address) order.
function stage1_xrt_greentea_internal_scan_span(mutable heap: Stage1XrtGreenteaHeap, worker_id: integer, span_id: integer) -> Result<Stage1XrtGreenteaSpanScanResult, Stage1XrtError> {
    when stage1_xrt_greentea_internal_span_error(heap, span_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable span = heap.spans[span_id]
    if not span.in_use then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " is not in use"))
    }
    let prev_owner = span.owner
    let representative = span.representative
    if prev_owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " is not owned by any worker"))
    }
    if prev_owner != STAGE1_XRT_GREENTEA_SPAN_ONE_MARK and prev_owner != STAGE1_XRT_GREENTEA_SPAN_MANY_MARK then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " has invalid ownership state " + string(prev_owner)))
    }
    if prev_owner == STAGE1_XRT_GREENTEA_SPAN_ONE_MARK and (representative < 0 or representative >= span.obj_count) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "span " + string(span_id) + " has invalid representative " + string(representative)))
    }
    span.owner = STAGE1_XRT_GREENTEA_SPAN_UNOWNED
    span.representative = -1
    span.hit = false
    heap.span_scans += 1
    if prev_owner == STAGE1_XRT_GREENTEA_SPAN_ONE_MARK then {
        let mutable scans = span.scans
        let already_scanned = stage1_xrt_greentea_internal_bitset_test(scans, representative)
        heap.fast_path_scans += 1
        if already_scanned then {
            return Result.ok(value: Stage1XrtGreenteaSpanScanResult(
                objects_scanned: 0,
                dense: false,
                fast_path: true))
        }
        let ignored_set = stage1_xrt_greentea_internal_bitset_set(scans, representative)
        heap.fast_path_objects += 1
        heap.objects_scanned += 1
        heap.bytes_scanned += span.obj_size
        let scanned = stage1_xrt_greentea_internal_scan_small_object(heap, worker_id, span_id, representative)
        when scanned is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.ok(value: Stage1XrtGreenteaSpanScanResult(
            objects_scanned: 1,
            dense: false,
            fast_path: true))
    }
    // MANY_MARK: compute todo (pointer-bearing objects only) and merge scans |= marks.
    let word_count = span.words_per_bitset
    let mutable todo: [integer] = []
    let mutable word_index = 0
    while word_index < word_count {
        todo.push(0)
        word_index += 1
    }
    let mutable objs_todo = 0
    word_index = 0
    while word_index < word_count {
        let marks_word = span.marks[word_index]
        let scans_word = span.scans[word_index]
        let raw_todo = marks_word & (scans_word ^ -1)
        let mutable scans_list = span.scans
        scans_list[word_index] = scans_word | marks_word
        if raw_todo != 0 then {
            let mutable bit = 0
            while bit < 64 {
                if ((raw_todo >> bit) & 1) == 1 then {
                    let index = word_index * 64 + bit
                    if index < span.obj_count then {
                        let obj_id = span.slots[index]
                        if obj_id >= 0 and obj_id < heap.objects.length() then {
                            let obj = heap.objects[obj_id]
                            if obj.live and obj.has_pointers then {
                                let todo_word = index / 64
                                let todo_bit = index % 64
                                todo[todo_word] = todo[todo_word] | (1 << todo_bit)
                                objs_todo += 1
                            }
                        }
                    }
                }
                bit += 1
            }
        }
        word_index += 1
    }
    let dense = objs_todo >= span.obj_count / STAGE1_XRT_GREENTEA_DENSE_DIVISOR
    if dense then {
        heap.dense_spans_scanned += 1
        heap.dense_objects_scanned += objs_todo
    } else {
        heap.sparse_spans_scanned += 1
        heap.sparse_objects_scanned += objs_todo
    }
    // Visit todo bits in ascending object index order (address order).
    word_index = 0
    while word_index < word_count {
        let todo_word_value = todo[word_index]
        if todo_word_value != 0 then {
            let mutable bit = 0
            while bit < 64 {
                if ((todo_word_value >> bit) & 1) == 1 then {
                    let index = word_index * 64 + bit
                    if index < span.obj_count then {
                        heap.objects_scanned += 1
                        heap.bytes_scanned += span.obj_size
                        let scanned = stage1_xrt_greentea_internal_scan_small_object(heap, worker_id, span_id, index)
                        when scanned is {
                            Result.ok(value: _) => { }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
                bit += 1
            }
        }
        word_index += 1
    }
    return Result.ok(value: Stage1XrtGreenteaSpanScanResult(
        objects_scanned: objs_todo,
        dense: dense,
        fast_path: false))
}

// ---------------------------------------------------------------- work selection and marking

function stage1_xrt_greentea_internal_global_span_pop(mutable heap: Stage1XrtGreenteaHeap) -> Option<integer> {
    if heap.global_span_head >= heap.global_span_queue.length() then {
        if heap.global_span_queue.length() > 0 then {
            heap.global_span_queue.clear()
            heap.global_span_head = 0
        }
        return Option.none
    }
    let span_id = heap.global_span_queue[heap.global_span_head]
    heap.global_span_head += 1
    heap.global_span_gets += 1
    if heap.global_span_head >= heap.global_span_queue.length() then {
        heap.global_span_queue.clear()
        heap.global_span_head = 0
    }
    return Option.some(value: span_id)
}

// Priority: local object workbuf, global object workbuf, local span ring,
// global span queue, then steal spans (self first, then round-robin victims).
function stage1_xrt_greentea_worker_next_work(mutable heap: Stage1XrtGreenteaHeap, worker_id: integer) -> Result<Stage1XrtGreenteaWork, Stage1XrtError> {
    when stage1_xrt_greentea_internal_worker_error(heap, worker_id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable worker = heap.workers[worker_id]
    if worker.local_obj.length() > 0 then {
        let obj_id = worker.local_obj.pop() as integer
        worker.obj_gets += 1
        return Result.ok(value: Stage1XrtGreenteaWork(
            kind: STAGE1_XRT_GREENTEA_WORK_OBJECT,
            source: STAGE1_XRT_GREENTEA_WORK_SOURCE_LOCAL_OBJ,
            id: obj_id))
    }
    if heap.global_obj_workbuf.length() > 0 then {
        let obj_id = heap.global_obj_workbuf.pop() as integer
        heap.global_obj_gets += 1
        return Result.ok(value: Stage1XrtGreenteaWork(
            kind: STAGE1_XRT_GREENTEA_WORK_OBJECT,
            source: STAGE1_XRT_GREENTEA_WORK_SOURCE_GLOBAL_OBJ,
            id: obj_id))
    }
    let local_span = stage1_xrt_greentea_span_queue_get(worker)
    when local_span is {
        Option.some(value: span_id) => {
            return Result.ok(value: Stage1XrtGreenteaWork(
                kind: STAGE1_XRT_GREENTEA_WORK_SPAN,
                source: STAGE1_XRT_GREENTEA_WORK_SOURCE_LOCAL_SPAN,
                id: span_id))
        }
        Option.none => { }
    }
    let global_span = stage1_xrt_greentea_internal_global_span_pop(heap)
    when global_span is {
        Option.some(value: span_id) => {
            return Result.ok(value: Stage1XrtGreenteaWork(
                kind: STAGE1_XRT_GREENTEA_WORK_SPAN,
                source: STAGE1_XRT_GREENTEA_WORK_SOURCE_GLOBAL_SPAN,
                id: span_id))
        }
        Option.none => { }
    }
    let worker_count = heap.workers.length()
    let mutable offset = 0
    while offset < worker_count {
        let victim_id = (worker_id + offset) % worker_count
        let mutable victim = heap.workers[victim_id]
        let stolen = stage1_xrt_greentea_span_queue_steal(worker, victim)
        when stolen is {
            Option.some(value: span_id) => {
                return Result.ok(value: Stage1XrtGreenteaWork(
                    kind: STAGE1_XRT_GREENTEA_WORK_SPAN,
                    source: STAGE1_XRT_GREENTEA_WORK_SOURCE_STOLEN_SPAN,
                    id: span_id))
            }
            Option.none => { }
        }
        offset += 1
    }
    return Result.ok(value: Stage1XrtGreenteaWork(
        kind: STAGE1_XRT_GREENTEA_WORK_NONE,
        source: STAGE1_XRT_GREENTEA_WORK_SOURCE_NONE,
        id: -1))
}

function stage1_xrt_greentea_internal_any_work(heap: Stage1XrtGreenteaHeap) -> boolean {
    if heap.global_obj_workbuf.length() > 0 then {
        return true
    }
    if heap.global_span_head < heap.global_span_queue.length() then {
        return true
    }
    let mutable worker_index = 0
    while worker_index < heap.workers.length() {
        let worker = heap.workers[worker_index]
        if worker.local_obj.length() > 0 then {
            return true
        }
        if worker.tail - worker.head > 0 then {
            return true
        }
        if worker.chain_head < worker.chain.length() then {
            return true
        }
        worker_index += 1
    }
    return false
}

function stage1_xrt_greentea_marking(heap: Stage1XrtGreenteaHeap) -> boolean {
    return heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK
}

function stage1_xrt_greentea_mark_done(heap: Stage1XrtGreenteaHeap) -> boolean {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return false
    }
    return not stage1_xrt_greentea_internal_any_work(heap)
}

function stage1_xrt_greentea_start_mark(mutable heap: Stage1XrtGreenteaHeap) -> Result<Stage1XrtGreenteaMarkStart, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_IDLE then {
        return Result.error(problem: stage1_xrt_greentea_internal_error("mark already in progress"))
    }
    let mutable index = 0
    while index < heap.roots.length() {
        let root_id = heap.roots[index]
        when stage1_xrt_greentea_internal_object_error(heap, root_id) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
        index += 1
    }
    heap.phase = STAGE1_XRT_GREENTEA_PHASE_MARK
    heap.schedule_cursor = 0
    let before_marked = heap.objects_marked
    let before_spans = heap.spans_enqueued
    let before_objects = heap.objects_enqueued
    index = 0
    while index < heap.roots.length() {
        let worker_id = index % heap.workers.length()
        let root_id = heap.roots[index]
        let ignored = stage1_xrt_greentea_internal_grey_object(heap, worker_id, root_id)
        heap.root_shades += 1
        index += 1
    }
    return Result.ok(value: Stage1XrtGreenteaMarkStart(
        roots_scanned: heap.roots.length(),
        objects_marked: heap.objects_marked - before_marked,
        spans_enqueued: heap.spans_enqueued - before_spans,
        objects_enqueued: heap.objects_enqueued - before_objects))
}

function stage1_xrt_greentea_mark_step(mutable heap: Stage1XrtGreenteaHeap) -> Result<Stage1XrtGreenteaStep, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return Result.error(problem: stage1_xrt_greentea_internal_error("mark is not active"))
    }
    let worker_count = heap.workers.length()
    let mutable offset = 0
    let mutable found_worker = -1
    let mutable work = Stage1XrtGreenteaWork(
        kind: STAGE1_XRT_GREENTEA_WORK_NONE,
        source: STAGE1_XRT_GREENTEA_WORK_SOURCE_NONE,
        id: -1)
    while offset < worker_count {
        let worker_id = (heap.schedule_cursor + offset) % worker_count
        let candidate_result = stage1_xrt_greentea_worker_next_work(heap, worker_id)
        let mutable candidate = Stage1XrtGreenteaWork(
            kind: STAGE1_XRT_GREENTEA_WORK_NONE,
            source: STAGE1_XRT_GREENTEA_WORK_SOURCE_NONE,
            id: -1)
        when candidate_result is {
            Result.ok(value: found) => { candidate = found }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if candidate.kind != STAGE1_XRT_GREENTEA_WORK_NONE then {
            found_worker = worker_id
            work = candidate
            offset = worker_count
        } else {
            offset += 1
        }
    }
    if found_worker < 0 then {
        return Result.ok(value: Stage1XrtGreenteaStep(
            did_work: false,
            worker_id: -1,
            kind: STAGE1_XRT_GREENTEA_WORK_NONE,
            source: STAGE1_XRT_GREENTEA_WORK_SOURCE_NONE,
            id: -1,
            objects_scanned: 0,
            dense: false,
            fast_path: false))
    }
    heap.schedule_cursor = (found_worker + 1) % worker_count
    if work.kind == STAGE1_XRT_GREENTEA_WORK_OBJECT then {
        let scanned = stage1_xrt_greentea_internal_scan_large_object(heap, found_worker, work.id)
        when scanned is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        return Result.ok(value: Stage1XrtGreenteaStep(
            did_work: true,
            worker_id: found_worker,
            kind: STAGE1_XRT_GREENTEA_WORK_OBJECT,
            source: work.source,
            id: work.id,
            objects_scanned: 1,
            dense: false,
            fast_path: false))
    }
    if work.kind == STAGE1_XRT_GREENTEA_WORK_SPAN then {
        let scan_result = stage1_xrt_greentea_internal_scan_span(heap, found_worker, work.id)
        when scan_result is {
            Result.ok(value: scan) => {
                return Result.ok(value: Stage1XrtGreenteaStep(
                    did_work: true,
                    worker_id: found_worker,
                    kind: STAGE1_XRT_GREENTEA_WORK_SPAN,
                    source: work.source,
                    id: work.id,
                    objects_scanned: scan.objects_scanned,
                    dense: scan.dense,
                    fast_path: scan.fast_path))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: stage1_xrt_greentea_internal_error(
        "worker returned invalid work kind " + string(work.kind)))
}

function stage1_xrt_greentea_drain_mark(mutable heap: Stage1XrtGreenteaHeap) -> Result<integer, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return Result.error(problem: stage1_xrt_greentea_internal_error("mark is not active"))
    }
    let mutable steps = 0
    let mutable running = true
    while running {
        let step_result = stage1_xrt_greentea_mark_step(heap)
        when step_result is {
            Result.ok(value: step) => {
                if step.did_work then {
                    steps += 1
                } else {
                    running = false
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: steps)
}

// ---------------------------------------------------------------- write barrier and reference stores

function stage1_xrt_greentea_write_barrier(mutable heap: Stage1XrtGreenteaHeap, old_target: integer, new_target: integer) -> Result<unit, Stage1XrtError> {
    if old_target != STAGE1_XRT_GREENTEA_NULL_REF then {
        when stage1_xrt_greentea_internal_object_error(heap, old_target) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
    }
    if new_target != STAGE1_XRT_GREENTEA_NULL_REF then {
        when stage1_xrt_greentea_internal_object_error(heap, new_target) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
    }
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return Result.ok(value: ())
    }
    heap.barrier_calls += 1
    if old_target != STAGE1_XRT_GREENTEA_NULL_REF then {
        heap.barrier_old_shades += 1
        let newly_marked = stage1_xrt_greentea_internal_grey_object(heap, STAGE1_XRT_GREENTEA_GLOBAL_WORKER, old_target)
        if newly_marked == 1 then {
            heap.barrier_marks += 1
        }
    }
    if new_target != STAGE1_XRT_GREENTEA_NULL_REF then {
        heap.barrier_new_shades += 1
        let newly_marked = stage1_xrt_greentea_internal_grey_object(heap, STAGE1_XRT_GREENTEA_GLOBAL_WORKER, new_target)
        if newly_marked == 1 then {
            heap.barrier_marks += 1
        }
    }
    return Result.ok(value: ())
}

function stage1_xrt_greentea_store_ref(mutable heap: Stage1XrtGreenteaHeap, id: integer, word_index: integer, target: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_greentea_internal_object_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if word_index < 0 or word_index >= obj.word_count then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word index " + string(word_index) + " is out of range 0.." + string(obj.word_count) + " for object " + string(id)))
    }
    if not stage1_xrt_greentea_internal_pointer_word_test(obj, word_index) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "word " + string(word_index) + " of object " + string(id) + " is not a pointer word"))
    }
    if target != STAGE1_XRT_GREENTEA_NULL_REF then {
        if target < 0 or target >= heap.objects.length() then {
            return Result.error(problem: stage1_xrt_greentea_internal_target_error(target))
        }
        let target_obj = heap.objects[target]
        if not target_obj.live then {
            return Result.error(problem: stage1_xrt_greentea_internal_target_error(target))
        }
    }
    let old_target = obj.words[word_index]
    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK then {
        let barrier = stage1_xrt_greentea_write_barrier(heap, old_target, target)
        when barrier is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    obj.words[word_index] = target
    return Result.ok(value: ())
}

function stage1_xrt_greentea_set_ref(mutable heap: Stage1XrtGreenteaHeap, id: integer, word_index: integer, target: integer) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_greentea_store_ref(heap, id, word_index, target)
}

// ---------------------------------------------------------------- sweep

function stage1_xrt_greentea_finish_mark(mutable heap: Stage1XrtGreenteaHeap) -> Result<Stage1XrtGreenteaSweepResult, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return Result.error(problem: stage1_xrt_greentea_internal_error("mark is not active"))
    }
    if stage1_xrt_greentea_internal_any_work(heap) then {
        return Result.error(problem: stage1_xrt_greentea_internal_error("mark not complete: work remains"))
    }
    let pre_check = stage1_xrt_greentea_verify(heap)
    when pre_check is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable reclaimed_objects = 0
    let mutable reclaimed_bytes = 0
    let mutable spans_released = 0
    let mutable span_id = 0
    while span_id < heap.spans.length() {
        let mutable span = heap.spans[span_id]
        if span.in_use then {
            let mutable slot_index = 0
            while slot_index < span.obj_count {
                let obj_id = span.slots[slot_index]
                if obj_id >= 0 then {
                    let mark_set = stage1_xrt_greentea_internal_bitset_test(span.marks, slot_index)
                    if not mark_set then {
                        let mutable obj = heap.objects[obj_id]
                        let obj_bytes = obj.size_bytes
                        obj.live = false
                        obj.marked = false
                        obj.scanned = false
                        obj.words.clear()
                        obj.ptr_bits.clear()
                        obj.data_bytes = 0
                        obj.string_obj = false
                        span.slots[slot_index] = -1
                        span.live_count -= 1
                        span.free_indices.push(slot_index)
                        heap.live_objects -= 1
                        heap.live_bytes -= obj_bytes
                        heap.reclaimed_objects += 1
                        heap.reclaimed_bytes += obj_bytes
                        reclaimed_objects += 1
                        reclaimed_bytes += obj_bytes
                    }
                }
                slot_index += 1
            }
            let mutable word_index = 0
            while word_index < span.words_per_bitset {
                span.marks[word_index] = 0
                span.scans[word_index] = 0
                word_index += 1
            }
            span.owner = STAGE1_XRT_GREENTEA_SPAN_UNOWNED
            span.representative = -1
            span.hit = false
            if span.live_count == 0 then {
                heap.spans[span_id] = stage1_xrt_greentea_internal_make_free_span(span_id)
                heap.span_pool.push(span_id)
                heap.spans_in_use -= 1
                heap.spans_released += 1
                spans_released += 1
            }
        }
        span_id += 1
    }
    let mutable obj_id = 0
    while obj_id < heap.objects.length() {
        let mutable obj = heap.objects[obj_id]
        if obj.live and obj.large then {
            if obj.marked then {
                obj.marked = false
                obj.scanned = false
            } else {
                let obj_bytes = obj.size_bytes
                obj.live = false
                obj.marked = false
                obj.scanned = false
                obj.words.clear()
                obj.ptr_bits.clear()
                obj.data_bytes = 0
                obj.string_obj = false
                heap.live_objects -= 1
                heap.live_bytes -= obj_bytes
                heap.live_large_objects -= 1
                heap.reclaimed_objects += 1
                heap.reclaimed_bytes += obj_bytes
                heap.large_objects_reclaimed += 1
                reclaimed_objects += 1
                reclaimed_bytes += obj_bytes
            }
        }
        obj_id += 1
    }
    let mutable worker_index = 0
    while worker_index < heap.workers.length() {
        let mutable worker = heap.workers[worker_index]
        worker.head = 0
        worker.tail = 0
        worker.puts_since_drain = 0
        worker.chain.clear()
        worker.chain_head = 0
        worker.local_obj.clear()
        worker_index += 1
    }
    heap.global_obj_workbuf.clear()
    heap.global_span_queue.clear()
    heap.global_span_head = 0
    let mutable class_index = 0
    while class_index < heap.class_current.length() {
        heap.class_current[class_index] = -1
        class_index += 1
    }
    heap.schedule_cursor = 0
    heap.collections += 1
    heap.phase = STAGE1_XRT_GREENTEA_PHASE_IDLE
    let post_check = stage1_xrt_greentea_verify(heap)
    when post_check is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: Stage1XrtGreenteaSweepResult(
        reclaimed_objects: reclaimed_objects,
        reclaimed_bytes: reclaimed_bytes,
        marked_objects: heap.live_objects,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        spans_released: spans_released,
        spans_in_use: heap.spans_in_use,
        spans_pooled: heap.span_pool.length(),
        collections: heap.collections))
}

function stage1_xrt_greentea_collect(mutable heap: Stage1XrtGreenteaHeap) -> Result<Stage1XrtGreenteaSweepResult, Stage1XrtError> {
    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_IDLE then {
        let started = stage1_xrt_greentea_start_mark(heap)
        when started is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let drained = stage1_xrt_greentea_drain_mark(heap)
    when drained is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_xrt_greentea_finish_mark(heap)
}

// ---------------------------------------------------------------- invariants

function stage1_xrt_greentea_internal_verify_span_entry(heap: Stage1XrtGreenteaHeap, span_id: integer, mutable counts: [integer]) -> Option<Stage1XrtError> {
    if span_id < 0 or span_id >= heap.spans.length() then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued span " + string(span_id) + " is out of range"))
    }
    let span = heap.spans[span_id]
    if not span.in_use then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued span " + string(span_id) + " is not in use"))
    }
    if span.owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued span " + string(span_id) + " is not owned"))
    }
    if counts[span_id] != 0 then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: span " + string(span_id) + " is queued more than once"))
    }
    counts[span_id] += 1
    return Option.none
}

function stage1_xrt_greentea_internal_verify_object_entry(heap: Stage1XrtGreenteaHeap, obj_id: integer, mutable counts: [integer]) -> Option<Stage1XrtError> {
    if obj_id < 0 or obj_id >= heap.objects.length() then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " is out of range"))
    }
    let obj = heap.objects[obj_id]
    if not obj.live then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " is not live"))
    }
    if not obj.large then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " is not a large object"))
    }
    if not obj.marked then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " is not marked"))
    }
    if obj.scanned then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " is already scanned"))
    }
    if not obj.has_pointers then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: queued object " + string(obj_id) + " has no pointers"))
    }
    if counts[obj_id] != 0 then {
        return Option.some(value: stage1_xrt_greentea_internal_error(
            "verify: object " + string(obj_id) + " is queued more than once"))
    }
    counts[obj_id] += 1
    return Option.none
}

function stage1_xrt_greentea_verify(heap: Stage1XrtGreenteaHeap) -> Result<unit, Stage1XrtError> {
    if heap.phase != STAGE1_XRT_GREENTEA_PHASE_IDLE and heap.phase != STAGE1_XRT_GREENTEA_PHASE_MARK then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: phase " + string(heap.phase) + " is invalid"))
    }
    if heap.workers.length() < 1 or heap.workers.length() > STAGE1_XRT_GREENTEA_MAX_WORKERS then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: worker count " + string(heap.workers.length()) + " is invalid"))
    }
    if heap.max_spans < 0 or heap.max_large_objects < 0 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: negative limit"))
    }
    if heap.schedule_cursor < 0 or heap.schedule_cursor >= heap.workers.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: schedule_cursor " + string(heap.schedule_cursor) + " is out of range"))
    }
    if heap.class_current.length() != STAGE1_XRT_GREENTEA_SIZE_CLASS_COUNT then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: class_current length " + string(heap.class_current.length()) + " is invalid"))
    }
    if heap.allocations < 0 or heap.frees < 0 or heap.reclaimed_objects < 0 or heap.reclaimed_bytes < 0 or heap.collections < 0 or heap.live_objects < 0 or heap.live_bytes < 0 or heap.live_large_objects < 0 or heap.total_allocated_bytes < 0 or heap.peak_live_objects < 0 or heap.peak_live_bytes < 0 or heap.spans_created < 0 or heap.spans_acquired < 0 or heap.spans_released < 0 or heap.spans_reused < 0 or heap.spans_in_use < 0 or heap.large_objects_allocated < 0 or heap.large_objects_reclaimed < 0 or heap.objects_marked < 0 or heap.objects_scanned < 0 or heap.bytes_marked < 0 or heap.bytes_scanned < 0 or heap.noscan_objects_marked < 0 or heap.fast_path_scans < 0 or heap.fast_path_objects < 0 or heap.sparse_spans_scanned < 0 or heap.sparse_objects_scanned < 0 or heap.dense_spans_scanned < 0 or heap.dense_objects_scanned < 0 or heap.span_scans < 0 or heap.large_objects_scanned < 0 or heap.spans_enqueued < 0 or heap.objects_enqueued < 0 or heap.global_obj_puts < 0 or heap.global_obj_gets < 0 or heap.global_span_puts < 0 or heap.global_span_gets < 0 or heap.barrier_calls < 0 or heap.barrier_old_shades < 0 or heap.barrier_new_shades < 0 or heap.barrier_marks < 0 or heap.root_shades < 0 or heap.alloc_during_mark < 0 or heap.black_allocations < 0 or heap.invalid_refs < 0 then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: negative lifetime counter"))
    }
    if heap.objects.length() != heap.allocations then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: object table length " + string(heap.objects.length())
                + " does not match allocations " + string(heap.allocations)))
    }
    if heap.allocations != heap.live_objects + heap.reclaimed_objects then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: allocations " + string(heap.allocations)
                + " does not match live_objects + reclaimed_objects "
                + string(heap.live_objects + heap.reclaimed_objects)))
    }
    if heap.frees > heap.reclaimed_objects then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: frees " + string(heap.frees)
                + " exceeds reclaimed_objects " + string(heap.reclaimed_objects)))
    }
    if heap.total_allocated_bytes != heap.live_bytes + heap.reclaimed_bytes then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: total_allocated_bytes " + string(heap.total_allocated_bytes)
                + " does not match live_bytes + reclaimed_bytes "
                + string(heap.live_bytes + heap.reclaimed_bytes)))
    }
    if heap.peak_live_objects < heap.live_objects then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: peak_live_objects " + string(heap.peak_live_objects)
                + " is below live_objects " + string(heap.live_objects)))
    }
    if heap.peak_live_bytes < heap.live_bytes then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: peak_live_bytes " + string(heap.peak_live_bytes)
                + " is below live_bytes " + string(heap.live_bytes)))
    }
    if heap.spans_created != heap.spans.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: spans_created " + string(heap.spans_created)
                + " does not match span table length " + string(heap.spans.length())))
    }
    if heap.spans_in_use + heap.span_pool.length() != heap.spans_created then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: spans_in_use + spans_pooled does not match spans_created"))
    }
    if heap.spans_acquired != heap.spans_created + heap.spans_reused then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: spans_acquired does not match spans_created + spans_reused"))
    }
    if heap.spans_reused > heap.spans_released then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: spans_reused " + string(heap.spans_reused)
                + " exceeds spans_released " + string(heap.spans_released)))
    }
    if heap.objects_scanned != heap.fast_path_objects + heap.sparse_objects_scanned + heap.dense_objects_scanned + heap.large_objects_scanned then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: objects_scanned does not match fast/sparse/dense/large scan counters"))
    }
    if heap.span_scans != heap.fast_path_scans + heap.sparse_spans_scanned + heap.dense_spans_scanned then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: span_scans does not match fast/sparse/dense span counters"))
    }
    if heap.fast_path_objects > heap.fast_path_scans then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: fast_path_objects exceeds fast_path_scans"))
    }
    if heap.objects_scanned > heap.objects_marked then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: objects_scanned exceeds objects_marked"))
    }
    if heap.bytes_scanned > heap.bytes_marked then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: bytes_scanned exceeds bytes_marked"))
    }
    if heap.black_allocations > heap.alloc_during_mark or heap.alloc_during_mark > heap.allocations then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: allocation-during-mark counters are inconsistent"))
    }
    if heap.barrier_marks > heap.barrier_old_shades + heap.barrier_new_shades then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: barrier_marks exceeds barrier shade counters"))
    }
    if heap.global_span_head < 0 or heap.global_span_head > heap.global_span_queue.length() then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: global_span_head " + string(heap.global_span_head) + " is out of range"))
    }
    let mutable queued_span_counts: [integer] = []
    let mutable span_count_index = 0
    while span_count_index < heap.spans.length() {
        queued_span_counts.push(0)
        span_count_index += 1
    }
    let mutable queued_obj_counts: [integer] = []
    let mutable obj_count_index = 0
    while obj_count_index < heap.objects.length() {
        queued_obj_counts.push(0)
        obj_count_index += 1
    }

    // ---- queues
    let mutable worker_index = 0
    while worker_index < heap.workers.length() {
        let worker = heap.workers[worker_index]
        if worker.id != worker_index then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " has id " + string(worker.id)))
        }
        if worker.ring.length() != STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " ring length is invalid"))
        }
        if worker.head < 0 or worker.tail < worker.head or worker.tail - worker.head > STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " ring head/tail are invalid"))
        }
        if worker.puts_since_drain < 0 or worker.puts_since_drain >= STAGE1_XRT_GREENTEA_SPILL_PERIOD then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " puts_since_drain is invalid"))
        }
        if worker.chain_head < 0 or worker.chain_head > worker.chain.length() then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " chain_head is invalid"))
        }
        if worker.chain_head == worker.chain.length() and worker.chain.length() > 0 then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: worker " + string(worker_index) + " chain is not cleared when empty"))
        }
        if heap.phase == STAGE1_XRT_GREENTEA_PHASE_IDLE then {
            if worker.head != 0 or worker.tail != 0 or worker.chain.length() != 0 or worker.chain_head != 0 or worker.local_obj.length() != 0 or worker.puts_since_drain != 0 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: worker " + string(worker_index) + " queue state is not reset while idle"))
            }
        }
        let ring_count = worker.tail - worker.head
        let mutable ring_offset = 0
        while ring_offset < ring_count {
            let span_id = worker.ring[(worker.head + ring_offset) % STAGE1_XRT_GREENTEA_SPAN_RING_CAPACITY]
            when stage1_xrt_greentea_internal_verify_span_entry(heap, span_id, queued_span_counts) is {
                Option.some(value: e) => { return Result.error(problem: e) }
                Option.none => { }
            }
            ring_offset += 1
        }
        let mutable segment_index = worker.chain_head
        while segment_index < worker.chain.length() {
            let segment = worker.chain[segment_index]
            if segment.items.length() == 0 or segment.items.length() > STAGE1_XRT_GREENTEA_SPAN_CHAIN_SEGMENT_CAPACITY then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: worker " + string(worker_index) + " chain segment length is invalid"))
            }
            if segment.head < 0 or segment.head >= segment.items.length() then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: worker " + string(worker_index) + " chain segment head is invalid"))
            }
            if segment.items.length() - segment.head <= 0 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: worker " + string(worker_index) + " has an empty chain segment"))
            }
            let mutable item_index = segment.head
            while item_index < segment.items.length() {
                let span_id = segment.items[item_index]
                when stage1_xrt_greentea_internal_verify_span_entry(heap, span_id, queued_span_counts) is {
                    Option.some(value: e) => { return Result.error(problem: e) }
                    Option.none => { }
                }
                item_index += 1
            }
            segment_index += 1
        }
        let mutable local_obj_index = 0
        while local_obj_index < worker.local_obj.length() {
            let obj_id = worker.local_obj[local_obj_index]
            when stage1_xrt_greentea_internal_verify_object_entry(heap, obj_id, queued_obj_counts) is {
                Option.some(value: e) => { return Result.error(problem: e) }
                Option.none => { }
            }
            local_obj_index += 1
        }
        worker_index += 1
    }
    let mutable global_obj_index = 0
    while global_obj_index < heap.global_obj_workbuf.length() {
        let obj_id = heap.global_obj_workbuf[global_obj_index]
        when stage1_xrt_greentea_internal_verify_object_entry(heap, obj_id, queued_obj_counts) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
        global_obj_index += 1
    }
    let mutable global_span_index = heap.global_span_head
    while global_span_index < heap.global_span_queue.length() {
        let span_id = heap.global_span_queue[global_span_index]
        when stage1_xrt_greentea_internal_verify_span_entry(heap, span_id, queued_span_counts) is {
            Option.some(value: e) => { return Result.error(problem: e) }
            Option.none => { }
        }
        global_span_index += 1
    }
    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_IDLE then {
        if heap.global_obj_workbuf.length() != 0 or heap.global_span_queue.length() != 0 or heap.global_span_head != 0 then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: global queues are not empty while idle"))
        }
    }

    // ---- spans
    let mutable in_use_spans = 0
    let mutable span_id = 0
    while span_id < heap.spans.length() {
        let span = heap.spans[span_id]
        if span.id != span_id then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: span " + string(span_id) + " has id " + string(span.id)))
        }
        if span.in_use then {
            in_use_spans += 1
            if span.class_index < 0 or span.class_index >= STAGE1_XRT_GREENTEA_SIZE_CLASS_COUNT then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " class_index " + string(span.class_index) + " is invalid"))
            }
            let expected_size = (span.class_index + 1) * STAGE1_XRT_GREENTEA_SIZE_CLASS_STEP
            let expected_count = STAGE1_XRT_GREENTEA_SPAN_BYTES / expected_size
            let expected_words = (expected_count + 63) / 64
            if span.obj_size != expected_size then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " obj_size " + string(span.obj_size) + " is invalid"))
            }
            if span.obj_count != expected_count then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " obj_count " + string(span.obj_count) + " is invalid"))
            }
            if span.words_per_bitset != expected_words then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " words_per_bitset " + string(span.words_per_bitset) + " is invalid"))
            }
            if span.marks.length() != expected_words or span.scans.length() != expected_words then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " bitset length is invalid"))
            }
            if span.slots.length() != expected_count then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " slots length is invalid"))
            }
            if span.alloc_next < 0 or span.alloc_next > span.obj_count then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " alloc_next " + string(span.alloc_next) + " is invalid"))
            }
            if span.live_count < 0 or span.live_count > span.obj_count then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " live_count " + string(span.live_count) + " is invalid"))
            }
            if span.owner < STAGE1_XRT_GREENTEA_SPAN_UNOWNED or span.owner > STAGE1_XRT_GREENTEA_SPAN_MANY_MARK then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " owner " + string(span.owner) + " is invalid"))
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED and (span.representative != -1 or span.hit) then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " unowned state has representative/hit set"))
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_ONE_MARK and (span.representative < 0 or span.representative >= span.obj_count or span.hit) then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " ONE_MARK state has invalid representative/hit"))
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_MANY_MARK and (span.representative != -1 or not span.hit) then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " MANY_MARK state has invalid representative/hit"))
            }
            let mutable word_index = 0
            while word_index < expected_words {
                let marks_word = span.marks[word_index]
                let scans_word = span.scans[word_index]
                if (scans_word & (marks_word ^ -1)) != 0 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " scans are not a subset of marks"))
                }
                let mutable valid_bits = -1
                if word_index == expected_words - 1 and span.obj_count % 64 != 0 then {
                    valid_bits = stage1_xrt_greentea_internal_low_bits_mask(span.obj_count % 64)
                }
                if (marks_word & (valid_bits ^ -1)) != 0 or (scans_word & (valid_bits ^ -1)) != 0 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " has bitset tail bits set"))
                }
                if heap.phase == STAGE1_XRT_GREENTEA_PHASE_IDLE and (marks_word != 0 or scans_word != 0) then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " has non-zero bitset while idle"))
                }
                word_index += 1
            }
            let mutable free_seen: [integer] = []
            let mutable free_init = 0
            while free_init < span.obj_count {
                free_seen.push(0)
                free_init += 1
            }
            let mutable free_index = 0
            while free_index < span.free_indices.length() {
                let slot = span.free_indices[free_index]
                if slot < 0 or slot >= span.obj_count or slot >= span.alloc_next then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " free index " + string(slot) + " is invalid"))
                }
                if free_seen[slot] != 0 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " has duplicate free index " + string(slot)))
                }
                free_seen[slot] = 1
                if span.slots[slot] != -1 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " free index " + string(slot) + " is occupied"))
                }
                free_index += 1
            }
            let mutable counted_live = 0
            let mutable slot_index = 0
            while slot_index < span.obj_count {
                let obj_id = span.slots[slot_index]
                let mark_bit = stage1_xrt_greentea_internal_bitset_test(span.marks, slot_index)
                let scan_bit = stage1_xrt_greentea_internal_bitset_test(span.scans, slot_index)
                if obj_id == -1 then {
                    if mark_bit or scan_bit then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " mark bit set on free slot " + string(slot_index)))
                    }
                    if slot_index < span.alloc_next and free_seen[slot_index] == 0 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " free slot " + string(slot_index) + " is not in free_indices"))
                    }
                } else {
                    counted_live += 1
                    if slot_index >= span.alloc_next then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " slot " + string(slot_index) + " is beyond alloc_next"))
                    }
                    if free_seen[slot_index] != 0 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " slot " + string(slot_index) + " is both live and free"))
                    }
                    if obj_id < 0 or obj_id >= heap.objects.length() then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " slot " + string(slot_index) + " object id is out of range"))
                    }
                    let obj = heap.objects[obj_id]
                    if not obj.live then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " slot " + string(slot_index) + " points to dead object " + string(obj_id)))
                    }
                    if obj.large then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: span " + string(span_id) + " slot " + string(slot_index) + " points to large object " + string(obj_id)))
                    }
                    if obj.span_id != span.id or obj.obj_index != slot_index then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " span/obj_index does not match span " + string(span_id) + " slot " + string(slot_index)))
                    }
                    if obj.size_bytes != span.obj_size then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " size does not match span class"))
                    }
                    if obj.word_count != span.obj_size / STAGE1_XRT_GREENTEA_WORD_BYTES then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " word_count is invalid for span class"))
                    }
                    if obj.ptr_bits.length() != 1 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " ptr_bits length is invalid"))
                    }
                    let valid_ptr_bits = stage1_xrt_greentea_internal_low_bits_mask(obj.word_count)
                    if (obj.ptr_bits[0] & (valid_ptr_bits ^ -1)) != 0 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " ptr_bits tail bits set"))
                    }
                    if stage1_xrt_greentea_internal_popcount_word(obj.ptr_bits[0]) != obj.pointer_words then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " pointer_words does not match ptr_bits"))
                    }
                    if obj.has_pointers != (obj.pointer_words > 0) then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " has_pointers does not match pointer_words"))
                    }
                    if obj.words.length() != obj.word_count then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: object " + string(obj_id) + " payload length does not match word_count"))
                    }
                    if obj.marked or obj.scanned then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: small object " + string(obj_id) + " uses large mark fields"))
                    }
                }
                slot_index += 1
            }
            if span.live_count != counted_live then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " live_count " + string(span.live_count)
                        + " does not match scanned " + string(counted_live)))
            }
            let mutable pending = 0
            word_index = 0
            while word_index < expected_words {
                let raw_todo = span.marks[word_index] & (span.scans[word_index] ^ -1)
                if raw_todo != 0 then {
                    let mutable bit = 0
                    while bit < 64 {
                        if ((raw_todo >> bit) & 1) == 1 then {
                            let index = word_index * 64 + bit
                            if index < span.obj_count then {
                                let obj_id = span.slots[index]
                                if obj_id >= 0 and obj_id < heap.objects.length() then {
                                    let obj = heap.objects[obj_id]
                                    if obj.has_pointers then {
                                        pending += 1
                                    }
                                }
                            }
                        }
                        bit += 1
                    }
                }
                word_index += 1
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED and pending != 0 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " is unowned but has pending pointer objects"))
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_ONE_MARK then {
                if pending != 1 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " ONE_MARK pending count " + string(pending) + " is not 1"))
                }
                let rep_obj_id = span.slots[span.representative]
                if rep_obj_id < 0 or rep_obj_id >= heap.objects.length() then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " representative slot is not live"))
                }
                let rep_obj = heap.objects[rep_obj_id]
                if not rep_obj.has_pointers then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " representative is noscan"))
                }
                let rep_mark = stage1_xrt_greentea_internal_bitset_test(span.marks, span.representative)
                let rep_scan = stage1_xrt_greentea_internal_bitset_test(span.scans, span.representative)
                if not rep_mark or rep_scan then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: span " + string(span_id) + " representative is not pending"))
                }
            }
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_MANY_MARK and pending < 2 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " MANY_MARK pending count " + string(pending) + " is below 2"))
            }
            let queued_count = queued_span_counts[span.id]
            if span.owner == STAGE1_XRT_GREENTEA_SPAN_UNOWNED and queued_count != 0 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: span " + string(span_id) + " is queued while unowned"))
            }
            if span.owner != STAGE1_XRT_GREENTEA_SPAN_UNOWNED and queued_count != 1 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: owned span " + string(span_id) + " is not queued exactly once"))
            }
        } else {
            if span.class_index != -1 or span.obj_size != 0 or span.obj_count != 0 or span.words_per_bitset != 0 or span.marks.length() != 0 or span.scans.length() != 0 or span.slots.length() != 0 or span.free_indices.length() != 0 or span.alloc_next != 0 or span.live_count != 0 or span.owner != STAGE1_XRT_GREENTEA_SPAN_UNOWNED or span.representative != -1 or span.hit then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: pooled span " + string(span_id) + " is not reset"))
            }
        }
        span_id += 1
    }
    if heap.spans_in_use != in_use_spans then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: spans_in_use " + string(heap.spans_in_use) + " does not match scanned " + string(in_use_spans)))
    }
    let mutable class_check = 0
    while class_check < heap.class_current.length() {
        let current_id = heap.class_current[class_check]
        if current_id != -1 then {
            if current_id < 0 or current_id >= heap.spans.length() then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: class_current[" + string(class_check) + "] span " + string(current_id)
                        + " is out of range"))
            }
            let current_span = heap.spans[current_id]
            if not current_span.in_use then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: class_current[" + string(class_check) + "] points to pooled span "
                        + string(current_id)))
            }
            if current_span.class_index != class_check then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: class_current[" + string(class_check) + "] points to span "
                        + string(current_id) + " of class " + string(current_span.class_index)))
            }
        }
        class_check += 1
    }
    let mutable pool_seen: [integer] = []
    let mutable pool_init = 0
    while pool_init < heap.spans.length() {
        pool_seen.push(0)
        pool_init += 1
    }
    let mutable pool_index = 0
    while pool_index < heap.span_pool.length() {
        let pooled_id = heap.span_pool[pool_index]
        if pooled_id < 0 or pooled_id >= heap.spans.length() then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: span pool entry " + string(pooled_id) + " is out of range"))
        }
        if pool_seen[pooled_id] != 0 then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: span pool contains duplicate " + string(pooled_id)))
        }
        pool_seen[pooled_id] = 1
        let pooled_span = heap.spans[pooled_id]
        if pooled_span.in_use then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: span pool contains in-use span " + string(pooled_id)))
        }
        pool_index += 1
    }
    span_id = 0
    while span_id < heap.spans.length() {
        let span = heap.spans[span_id]
        if not span.in_use and pool_seen[span_id] == 0 then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: free span " + string(span_id) + " is not in the span pool"))
        }
        span_id += 1
    }

    // ---- objects, references, tri-color invariant
    let mutable counted_live_objects = 0
    let mutable counted_live_bytes = 0
    let mutable counted_live_large = 0
    let mutable obj_id = 0
    while obj_id < heap.objects.length() {
        let obj = heap.objects[obj_id]
        if not obj.live then {
            if obj.words.length() != 0 or obj.ptr_bits.length() != 0 then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: dead object " + string(obj_id) + " retains payload"))
            }
            if obj.marked or obj.scanned then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: dead object " + string(obj_id) + " retains mark state"))
            }
            if obj.data_bytes != 0 or obj.string_obj then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: dead object " + string(obj_id) + " retains data metadata"))
            }
        } else {
            counted_live_objects += 1
            counted_live_bytes += obj.size_bytes
            if obj.data_bytes < 0 or obj.data_bytes > obj.word_count * STAGE1_XRT_GREENTEA_WORD_BYTES then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: object " + string(obj_id) + " data_bytes " + string(obj.data_bytes) + " is invalid"))
            }
            if obj.string_obj and obj.has_pointers then {
                return Result.error(problem: stage1_xrt_greentea_internal_error(
                    "verify: string object " + string(obj_id) + " has pointer words"))
            }
            if obj.large then {
                counted_live_large += 1
                if obj.span_id != -1 or obj.obj_index != -1 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " has span coordinates"))
                }
                if obj.size_bytes <= STAGE1_XRT_GREENTEA_MAX_SMALL_BYTES or obj.size_bytes % STAGE1_XRT_GREENTEA_WORD_BYTES != 0 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " size_bytes " + string(obj.size_bytes) + " is invalid"))
                }
                if obj.word_count != obj.size_bytes / STAGE1_XRT_GREENTEA_WORD_BYTES then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " word_count is invalid"))
                }
                let mask_words = (obj.word_count + 63) / 64
                if obj.ptr_bits.length() != mask_words then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " ptr_bits length is invalid"))
                }
                let mutable popcount = 0
                let mutable mask_index = 0
                while mask_index < mask_words {
                    let bits = obj.ptr_bits[mask_index]
                    let remaining = obj.word_count - mask_index * 64
                    let valid_bits = stage1_xrt_greentea_internal_low_bits_mask(remaining)
                    if (bits & (valid_bits ^ -1)) != 0 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: large object " + string(obj_id) + " ptr_bits tail bits set"))
                    }
                    popcount += stage1_xrt_greentea_internal_popcount_word(bits)
                    mask_index += 1
                }
                if popcount != obj.pointer_words then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " pointer_words does not match ptr_bits"))
                }
                if obj.has_pointers != (obj.pointer_words > 0) then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " has_pointers does not match pointer_words"))
                }
                if obj.words.length() != obj.word_count then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " payload length does not match word_count"))
                }
                if obj.scanned and not obj.marked then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " is scanned but not marked"))
                }
                if heap.phase == STAGE1_XRT_GREENTEA_PHASE_IDLE and (obj.marked or obj.scanned) then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: large object " + string(obj_id) + " is marked while idle"))
                }
                let queued = queued_obj_counts[obj_id]
                if obj.marked and obj.has_pointers and not obj.scanned then {
                    if queued != 1 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: marked large object " + string(obj_id) + " is not queued exactly once"))
                    }
                } else {
                    if queued != 0 then {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: large object " + string(obj_id) + " is queued but not pending"))
                    }
                }
            } else {
                if obj.span_id < 0 or obj.span_id >= heap.spans.length() then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " span_id is out of range"))
                }
                let span = heap.spans[obj.span_id]
                if not span.in_use then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " lives in a pooled span"))
                }
                if obj.obj_index < 0 or obj.obj_index >= span.obj_count or span.slots[obj.obj_index] != obj_id then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " is not in its span slot"))
                }
                if obj.ptr_bits.length() != 1 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " ptr_bits length is invalid"))
                }
                let valid_bits = stage1_xrt_greentea_internal_low_bits_mask(obj.word_count)
                if (obj.ptr_bits[0] & (valid_bits ^ -1)) != 0 then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " ptr_bits tail bits set"))
                }
                if stage1_xrt_greentea_internal_popcount_word(obj.ptr_bits[0]) != obj.pointer_words then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " pointer_words does not match ptr_bits"))
                }
                if obj.has_pointers != (obj.pointer_words > 0) then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " has_pointers does not match pointer_words"))
                }
                if obj.words.length() != obj.word_count then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " payload length does not match word_count"))
                }
                if obj.marked or obj.scanned then {
                    return Result.error(problem: stage1_xrt_greentea_internal_error(
                        "verify: small object " + string(obj_id) + " uses large mark fields"))
                }
            }
            if obj.string_obj then {
                let mutable sbuf = stage1_xrt.buf_new(obj.data_bytes)
                let mutable sindex = 0
                while sindex < obj.data_bytes {
                    stage1_xrt.buf_append_byte(sbuf, stage1_xrt_greentea_internal_byte_read(obj, sindex))
                    sindex += 1
                }
                when stage1_xrt.buf_to_string(sbuf) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => {
                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                            "verify: string object " + string(obj_id) + " payload is not valid UTF-8"))
                    }
                }
            }
            let color = stage1_xrt_greentea_internal_object_color(heap, obj_id)
            let mutable mask_index = 0
            while mask_index < obj.ptr_bits.length() {
                let bits = obj.ptr_bits[mask_index]
                if bits != 0 then {
                    let mutable bit = 0
                    while bit < 64 {
                        if ((bits >> bit) & 1) == 1 then {
                            let word_index = mask_index * 64 + bit
                            if word_index < obj.word_count then {
                                let target = obj.words[word_index]
                                if target != STAGE1_XRT_GREENTEA_NULL_REF then {
                                    if target < 0 or target >= heap.objects.length() then {
                                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                                            "verify: object " + string(obj_id) + " reference word " + string(word_index)
                                                + " target " + string(target) + " is out of range"))
                                    }
                                    let target_obj = heap.objects[target]
                                    if not target_obj.live then {
                                        return Result.error(problem: stage1_xrt_greentea_internal_error(
                                            "verify: object " + string(obj_id) + " reference word " + string(word_index)
                                                + " target " + string(target) + " is not live"))
                                    }
                                    if heap.phase == STAGE1_XRT_GREENTEA_PHASE_MARK and color == STAGE1_XRT_GREENTEA_COLOR_BLACK then {
                                        let target_color = stage1_xrt_greentea_internal_object_color(heap, target)
                                        if target_color == STAGE1_XRT_GREENTEA_COLOR_WHITE then {
                                            return Result.error(problem: stage1_xrt_greentea_internal_error(
                                                "verify: black object " + string(obj_id) + " points to white object " + string(target)))
                                        }
                                    }
                                }
                            }
                        }
                        bit += 1
                    }
                }
                mask_index += 1
            }
        }
        obj_id += 1
    }
    if heap.live_objects != counted_live_objects then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: live_objects " + string(heap.live_objects) + " does not match scanned " + string(counted_live_objects)))
    }
    if heap.live_bytes != counted_live_bytes then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: live_bytes " + string(heap.live_bytes) + " does not match scanned " + string(counted_live_bytes)))
    }
    if heap.live_large_objects != counted_live_large then {
        return Result.error(problem: stage1_xrt_greentea_internal_error(
            "verify: live_large_objects " + string(heap.live_large_objects) + " does not match scanned " + string(counted_live_large)))
    }
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id < 0 or root_id >= heap.objects.length() then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: root " + string(root_index) + " id " + string(root_id) + " is out of range"))
        }
        let root_obj = heap.objects[root_id]
        if not root_obj.live then {
            return Result.error(problem: stage1_xrt_greentea_internal_error(
                "verify: root " + string(root_index) + " points to dead object " + string(root_id)))
        }
        root_index += 1
    }
    return Result.ok(value: ())
}
