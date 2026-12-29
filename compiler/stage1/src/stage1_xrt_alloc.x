// X stage1 runtime-core pure-X allocator/GC prototype (module stage1_xrt_alloc)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X
// prototype modelling a heap, object headers, bump allocation with free-list
// reuse, root management, and stop-the-world mark-sweep collection.  Nothing
// in the compiler, stage1 self-hosting compiler, or stdlib imports it yet; it
// is only exercised by `compiler/stage1/tests/xrt_alloc_smoke.x`.
//
// DIRECTION NOTE (2026-12-25): the runtime GC implementation direction is
// Java ZGC-style (region-based heap, colored pointers, load barriers,
// concurrent mark/relocate/remap, generational minor/major); that design is
// prototyped separately in `stage1_xrt_zgc.x`.  This module remains a simple
// stop-the-world mark-sweep baseline for comparison/tests, not the target GC.
//
// Model (simulation on X data structures, not raw machine memory):
//   - `Stage1XrtAllocHeap.objects` is the object table: an ordinary X list of
//     `Stage1XrtAllocObject` records.  Each slot carries header metadata
//     (`kind`, `size`, `mark`, `free`, `next_free`) plus a payload `[integer]`
//     list.  Object ids are table indices, not addresses; there are no raw
//     pointers, alignment, or machine word layouts here.
//   - `next_slot` is the bump pointer: slots `0..next_slot-1` exist.  An
//     allocation pops the intrusive LIFO free list (`free_head`, linked
//     through `next_free`) when non-empty and otherwise bumps `next_slot` and
//     appends a new table record.  Slot reuse and free are O(1).
//   - Payload units depend on the object kind:
//       KIND_BYTES  (1): `size` bytes, each 0..255; mutable via set_byte.
//       KIND_WORDS  (2): `size` signed 64-bit X integer words; mutable.
//       KIND_REFS   (3): `size` object ids or NULL_REF (-1); traced by GC.
//       KIND_STRING (4): `size` UTF-8 bytes, immutable; validated UTF-8.
//     Only KIND_REFS payloads are traced as edges; byte/word/string payloads
//     are opaque data.
//   - Byte accounting is a deterministic simulation model: every slot is
//     charged HEADER_BYTES (16) plus payload bytes (1 per byte/string byte,
//     8 per word/reference).  These numbers model a plausible layout; they do
//     not describe the actual size of the X records/lists backing this
//     simulation.
//   - Roots are object ids in `roots` with a parallel `root_counts` list per
//     slot.  Duplicate roots are allowed (like multiple stack slots or
//     handles referencing the same object); `root_add` is O(1), and `free`
//     rejects any object with a nonzero root count.  `root_remove` removes the
//     last matching occurrence; `root_pop` is LIFO; `root_clear` clears all.
//   - Mark-sweep: marking seeds an iterative worklist from the roots (cycles
//     terminate via the mark bit; no recursion depth risk), traverses only
//     KIND_REFS payloads, then sweeps slots in descending id order.  Marked
//     live slots clear their mark bit and stay live; unmarked live slots are
//     marked free and pushed onto the free list (so a contiguous reclaimed
//     range is reused lowest-id first); already-free slots are skipped.  All
//     marks are cleared when `collect` returns.
//   - Determinism: no hash maps, time, randomness, locale, or iteration-order
//     dependence.  Allocation ids, free-list reuse order, GC sweep order,
//     statistics, and error messages are fully determined by the call
//     sequence.
//
// Public API (qualified as stage1_xrt_alloc.<name>):
//
//   Constants:
//     KIND_BYTES = 1, KIND_WORDS = 2, KIND_REFS = 3, KIND_STRING = 4
//     NULL_REF = -1
//     HEADER_BYTES = 16, WORD_BYTES = 8
//     MAX_OBJECT_SIZE = 1048576 (units; negative/oversized rejected)
//
//   Heap lifecycle:
//     heap_new() -> Stage1XrtAllocHeap
//     alloc_bytes(mutable heap, size, fill = 0) -> Result<integer, Stage1XrtError>
//     alloc_words(mutable heap, size, fill = 0) -> Result<integer, Stage1XrtError>
//     alloc_refs(mutable heap, size) -> Result<integer, Stage1XrtError>
//                                                        // entries start NULL_REF
//     alloc_string(mutable heap, text) -> Result<integer, Stage1XrtError>
//     free(mutable heap, id) -> Result<unit, Stage1XrtError>
//
//   Header and observers:
//     header(heap, id) -> Result<Stage1XrtAllocHeader, Stage1XrtError>
//                                                        // works for free slots too
//     is_live(heap, id) -> boolean
//     object_bytes(heap, id) -> Result<integer, Stage1XrtError>
//                                                        // modeled header+payload
//     string_value(heap, id) -> Result<string, Stage1XrtError>
//
//   Word/byte/reference access (bounds- and kind-checked):
//     get_byte(heap, id, index) -> Result<integer, Stage1XrtError>
//                                                        // bytes or string
//     set_byte(mutable heap, id, index, value) -> Result<unit, Stage1XrtError>
//                                                        // bytes only, value 0..255
//     get_word(heap, id, index) -> Result<integer, Stage1XrtError>
//     set_word(mutable heap, id, index, value) -> Result<unit, Stage1XrtError>
//     get_ref(heap, id, index) -> Result<integer, Stage1XrtError>
//     set_ref(mutable heap, id, index, target) -> Result<unit, Stage1XrtError>
//                                                        // target NULL_REF or live id
//
//   Root management:
//     root_add(mutable heap, id) -> Result<unit, Stage1XrtError>
//     root_pop(mutable heap) -> Option<integer>
//     root_remove(mutable heap, id) -> boolean           // last matching root
//     root_clear(mutable heap)
//     root_count(heap) -> integer
//     root_at(heap, index) -> Option<integer>
//     root_contains(heap, id) -> boolean
//
//   Collection, statistics and invariants:
//     collect(mutable heap) -> Stage1XrtAllocCollection
//     stats(heap) -> Stage1XrtAllocStats
//     verify(heap) -> Result<unit, Stage1XrtError>
//
// Statistics (Stage1XrtAllocStats):
//   allocations            successful alloc calls (including free-list reuse)
//   frees                  successful explicit free calls (not GC reclaims)
//   collections            number of collect calls
//   reclaimed              total objects reclaimed by GC
//   live_objects           currently live objects
//   free_objects           slots currently on the free list
//   slots                  next_slot (object table high-water mark)
//   live_bytes             modeled bytes of live slots
//   free_bytes             modeled bytes of free slots (retained kind/size)
//   allocated_bytes        live_bytes + free_bytes
//   total_allocated_bytes  cumulative modeled bytes of every alloc call
//   peak_live_objects      high-water live object count
//   peak_live_bytes        high-water live byte count
// Invariants (checked by verify): slots == live_objects + free_objects;
// allocations == live_objects + frees + reclaimed; live_bytes/free_bytes match
// the table; the free list is acyclic and contains every free slot once; roots
// reference live slots and root_counts matches roots; live KIND_REFS targets
// are NULL_REF or live slots; live string payloads are valid UTF-8; all mark
// bits are clear between collections.
//
// Error semantics (deterministic Stage1XrtError messages, Result instead of
// panics):
//   - Object ids are valid in 0..next_slot-1; header/object_bytes accept free
//     slots, while read/write/string_value/root_add require live slots.
//   - alloc size must be 0..MAX_OBJECT_SIZE; alloc_bytes fill must be 0..255.
//   - set_byte checks id/live, kind (string is immutable), index, then value.
//   - set_ref checks id/live, kind, index, then target liveness.
//   - free checks id range, already-free, then root count.
//   - index bounds are half-open: 0 <= index < size; a size-0 object accepts
//     no indices.
//
// Explicit limitations (honest scope):
//   - Simulation only; wired into the pure-X runtime assembly (Round 3), not to the compiler/runtime.  No raw memory,
//     pointers, alignment, or real allocation; the X lists holding the table
//     and payloads are far larger than the modeled byte counts.
//   - No moving/compacting collector, generational/incremental/concurrent GC,
//     weak references, finalizers, or automatic GC trigger/threshold; callers
//     invoke collect explicitly.
//   - Explicit free does not scan for incoming references.  Freeing an object
//     that another live object still references leaves a dangling reference:
//     set_ref rejects non-live targets at write time, collect skips invalid or
//     free targets defensively, and verify reports the dangling edge.
//   - Root removal by id is O(root_count); root slots have no generation
//     counters and roots do not keep freed slots alive (free is rejected while
//     rooted, and roots must be removed first).
//   - Only KIND_REFS edges are traced; integer words are opaque even if they
//     happen to hold object ids.
//   - Single-threaded and not alias-safe: heap/object fields are public for
//     inspection, but callers must mutate the heap only through this API.
//     Direct field mutation can violate invariants and is detected by verify,
//     not prevented.  Memory exhaustion of the backing X lists is not
//     recoverable, and object sizes are capped at MAX_OBJECT_SIZE.

module stage1_xrt_alloc

import bytes
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_ALLOC_KIND_BYTES = 1
constant STAGE1_XRT_ALLOC_KIND_WORDS = 2
constant STAGE1_XRT_ALLOC_KIND_REFS = 3
constant STAGE1_XRT_ALLOC_KIND_STRING = 4
constant STAGE1_XRT_ALLOC_NULL_REF = -1
constant STAGE1_XRT_ALLOC_HEADER_BYTES = 16
constant STAGE1_XRT_ALLOC_WORD_BYTES = 8
constant STAGE1_XRT_ALLOC_MAX_OBJECT_SIZE = 1048576

// ---------------------------------------------------------------- types

// One object-table slot: header metadata plus a list-backed payload.  Fields
// are maintained by this module's API; treat them as read-only observers.
record Stage1XrtAllocObject {
    kind: integer,
    size: integer,
    mark: boolean,
    free: boolean,
    next_free: integer,
    payload: [integer],
}

record Stage1XrtAllocHeap {
    objects: [Stage1XrtAllocObject],
    next_slot: integer,
    free_head: integer,
    roots: [integer],
    root_counts: [integer],
    allocations: integer,
    frees: integer,
    collections: integer,
    reclaimed: integer,
    live_objects: integer,
    free_objects: integer,
    live_bytes: integer,
    free_bytes: integer,
    total_allocated_bytes: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
}

// Snapshot of the object header metadata for one slot (live or free).
record Stage1XrtAllocHeader {
    kind: integer,
    size: integer,
    mark: boolean,
    free: boolean,
}

record Stage1XrtAllocStats {
    allocations: integer,
    frees: integer,
    collections: integer,
    reclaimed: integer,
    live_objects: integer,
    free_objects: integer,
    slots: integer,
    live_bytes: integer,
    free_bytes: integer,
    allocated_bytes: integer,
    total_allocated_bytes: integer,
    peak_live_objects: integer,
    peak_live_bytes: integer,
}

// Result of one mark-sweep collection.  In a consistent heap
// `marked_objects == live_objects` after the sweep.
record Stage1XrtAllocCollection {
    reclaimed_objects: integer,
    reclaimed_bytes: integer,
    marked_objects: integer,
    live_objects: integer,
    live_bytes: integer,
    collections: integer,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_alloc_internal_kind_name(kind: integer) -> string {
    if kind == STAGE1_XRT_ALLOC_KIND_BYTES then {
        return "bytes"
    }
    if kind == STAGE1_XRT_ALLOC_KIND_WORDS then {
        return "words"
    }
    if kind == STAGE1_XRT_ALLOC_KIND_REFS then {
        return "refs"
    }
    if kind == STAGE1_XRT_ALLOC_KIND_STRING then {
        return "string"
    }
    return "unknown"
}

// Modeled payload bytes for a valid kind/size pair.
function stage1_xrt_alloc_internal_payload_bytes(kind: integer, size: integer) -> integer {
    if kind == STAGE1_XRT_ALLOC_KIND_BYTES or kind == STAGE1_XRT_ALLOC_KIND_STRING then {
        return size
    }
    if kind == STAGE1_XRT_ALLOC_KIND_WORDS or kind == STAGE1_XRT_ALLOC_KIND_REFS then {
        return size * STAGE1_XRT_ALLOC_WORD_BYTES
    }
    return 0
}

// Modeled slot footprint: fixed header plus payload.
function stage1_xrt_alloc_internal_slot_bytes(kind: integer, size: integer) -> integer {
    return STAGE1_XRT_ALLOC_HEADER_BYTES + stage1_xrt_alloc_internal_payload_bytes(kind, size)
}

function stage1_xrt_alloc_internal_id_error(heap: Stage1XrtAllocHeap, id: integer) -> Option<Stage1XrtError> {
    if id < 0 or id >= heap.next_slot then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_alloc: object id " + string(id)
                + " is out of range 0.." + string(heap.next_slot)))
    }
    return Option.none
}

function stage1_xrt_alloc_internal_free_error(id: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: object " + string(id) + " is free")
}

// Validates id range and liveness (not on the free list).
function stage1_xrt_alloc_internal_live_error(heap: Stage1XrtAllocHeap, id: integer) -> Option<Stage1XrtError> {
    when stage1_xrt_alloc_internal_id_error(heap, id) is {
        Option.some(value: e) => { return Option.some(value: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.free then {
        return Option.some(value: stage1_xrt_alloc_internal_free_error(id))
    }
    return Option.none
}

function stage1_xrt_alloc_internal_size_error(size: integer) -> Option<Stage1XrtError> {
    if size < 0 or size > STAGE1_XRT_ALLOC_MAX_OBJECT_SIZE then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_alloc: object size " + string(size)
                + " must be between 0 and " + string(STAGE1_XRT_ALLOC_MAX_OBJECT_SIZE)))
    }
    return Option.none
}

function stage1_xrt_alloc_internal_kind_error(id: integer, actual_kind: integer, expected: string) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: object " + string(id) + " has kind "
            + stage1_xrt_alloc_internal_kind_name(actual_kind) + ", expected " + expected)
}

function stage1_xrt_alloc_internal_index_error(id: integer, unit: string, index: integer, size: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: " + unit + " index " + string(index)
            + " is out of range 0.." + string(size) + " for object " + string(id))
}

function stage1_xrt_alloc_internal_byte_value_error(value: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: byte value " + string(value)
            + " must be between 0 and 255")
}

function stage1_xrt_alloc_internal_fill_value_error(value: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: byte fill value " + string(value)
            + " must be between 0 and 255")
}

function stage1_xrt_alloc_internal_ref_target_error(target: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_alloc: reference target " + string(target)
            + " is not a live object")
}

// Builds a payload list of `count` copies of `value`.
function stage1_xrt_alloc_internal_filled(count: integer, value: integer) -> [integer] {
    let mutable payload: [integer] = []
    let mutable index = 0
    while index < count {
        payload.push(value)
        index += 1
    }
    return payload
}

// Shared allocation path: reuse the free-list head or bump the table.
// Callers validate kind/size/fill and payload length == size.
function stage1_xrt_alloc_internal_allocate(mutable heap: Stage1XrtAllocHeap, kind: integer, size: integer, payload: [integer]) -> Result<integer, Stage1XrtError> {
    let new_bytes = stage1_xrt_alloc_internal_slot_bytes(kind, size)
    let mutable id = -1
    if heap.free_head >= 0 then {
        id = heap.free_head
        let old = heap.objects[id]
        heap.free_head = old.next_free
        let old_bytes = stage1_xrt_alloc_internal_slot_bytes(old.kind, old.size)
        heap.free_objects -= 1
        heap.free_bytes -= old_bytes
        heap.objects[id] = Stage1XrtAllocObject(
            kind: kind,
            size: size,
            mark: false,
            free: false,
            next_free: -1,
            payload: payload)
        // root_counts[id] is 0 for a free slot (free rejects rooted objects).
    } else {
        id = heap.next_slot
        heap.next_slot += 1
        heap.objects.push(Stage1XrtAllocObject(
            kind: kind,
            size: size,
            mark: false,
            free: false,
            next_free: -1,
            payload: payload))
        heap.root_counts.push(0)
    }
    heap.allocations += 1
    heap.live_objects += 1
    heap.live_bytes += new_bytes
    heap.total_allocated_bytes += new_bytes
    if heap.live_objects > heap.peak_live_objects then {
        heap.peak_live_objects = heap.live_objects
    }
    if heap.live_bytes > heap.peak_live_bytes then {
        heap.peak_live_bytes = heap.live_bytes
    }
    return Result.ok(value: id)
}

// ---------------------------------------------------------------- heap lifecycle

function stage1_xrt_alloc_heap_new() -> Stage1XrtAllocHeap {
    return Stage1XrtAllocHeap(
        objects: [],
        next_slot: 0,
        free_head: -1,
        roots: [],
        root_counts: [],
        allocations: 0,
        frees: 0,
        collections: 0,
        reclaimed: 0,
        live_objects: 0,
        free_objects: 0,
        live_bytes: 0,
        free_bytes: 0,
        total_allocated_bytes: 0,
        peak_live_objects: 0,
        peak_live_bytes: 0)
}

// Allocates a KIND_BYTES object of `size` bytes filled with `fill` (0..255).
function stage1_xrt_alloc_alloc_bytes(mutable heap: Stage1XrtAllocHeap, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    if fill < 0 or fill > 255 then {
        return Result.error(problem: stage1_xrt_alloc_internal_fill_value_error(fill))
    }
    let payload = stage1_xrt_alloc_internal_filled(size, fill)
    return stage1_xrt_alloc_internal_allocate(heap, STAGE1_XRT_ALLOC_KIND_BYTES, size, payload)
}

// Allocates a KIND_WORDS object of `size` signed integer words filled with
// `fill`.
function stage1_xrt_alloc_alloc_words(mutable heap: Stage1XrtAllocHeap, size: integer, fill: integer = 0) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let payload = stage1_xrt_alloc_internal_filled(size, fill)
    return stage1_xrt_alloc_internal_allocate(heap, STAGE1_XRT_ALLOC_KIND_WORDS, size, payload)
}

// Allocates a KIND_REFS object of `size` null references.
function stage1_xrt_alloc_alloc_refs(mutable heap: Stage1XrtAllocHeap, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_size_error(size) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let payload = stage1_xrt_alloc_internal_filled(size, STAGE1_XRT_ALLOC_NULL_REF)
    return stage1_xrt_alloc_internal_allocate(heap, STAGE1_XRT_ALLOC_KIND_REFS, size, payload)
}

// Allocates an immutable KIND_STRING object holding the UTF-8 bytes of `text`.
function stage1_xrt_alloc_alloc_string(mutable heap: Stage1XrtAllocHeap, text: string) -> Result<integer, Stage1XrtError> {
    let byte_count = stage1_xrt.utf8_byte_length_text(text)
    when stage1_xrt_alloc_internal_size_error(byte_count) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let data = stage1_xrt.string_to_bytes(text)
    let count = bytes.length(data)
    let mutable payload: [integer] = []
    let mutable index = 0
    while index < count {
        when bytes.get(data, index) is {
            Option.some(value: byte_value) => { payload.push(byte_value & 255) }
            Option.none => { }
        }
        index += 1
    }
    return stage1_xrt_alloc_internal_allocate(heap, STAGE1_XRT_ALLOC_KIND_STRING, count, payload)
}

// Explicitly frees a live, unrooted object.  O(1): does not scan for incoming
// references (see the limitations in the module header).
function stage1_xrt_alloc_free(mutable heap: Stage1XrtAllocHeap, id: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_alloc_internal_id_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.free then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: object " + string(id) + " is already free"))
    }
    if heap.root_counts[id] > 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: object " + string(id) + " is rooted and cannot be freed"))
    }
    let old_bytes = stage1_xrt_alloc_internal_slot_bytes(obj.kind, obj.size)
    obj.free = true
    obj.mark = false
    obj.next_free = heap.free_head
    heap.free_head = id
    heap.free_objects += 1
    heap.free_bytes += old_bytes
    heap.live_objects -= 1
    heap.live_bytes -= old_bytes
    heap.frees += 1
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- header and observers

// Returns the header metadata of slot `id` (live or free).
function stage1_xrt_alloc_header(heap: Stage1XrtAllocHeap, id: integer) -> Result<Stage1XrtAllocHeader, Stage1XrtError> {
    when stage1_xrt_alloc_internal_id_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    return Result.ok(value: Stage1XrtAllocHeader(
        kind: obj.kind,
        size: obj.size,
        mark: obj.mark,
        free: obj.free))
}

function stage1_xrt_alloc_is_live(heap: Stage1XrtAllocHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.next_slot then {
        return false
    }
    let obj = heap.objects[id]
    if obj.free then {
        return false
    }
    return true
}

// Modeled header+payload bytes for slot `id` (live or free).
function stage1_xrt_alloc_object_bytes(heap: Stage1XrtAllocHeap, id: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_id_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    return Result.ok(value: stage1_xrt_alloc_internal_slot_bytes(obj.kind, obj.size))
}

// Decodes a live KIND_STRING payload as strict UTF-8.
function stage1_xrt_alloc_string_value(heap: Stage1XrtAllocHeap, id: integer) -> Result<string, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_STRING then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "string"))
    }
    let mutable buf = stage1_xrt.buf_new(obj.size)
    let mutable index = 0
    while index < obj.size {
        stage1_xrt.buf_append_byte(buf, obj.payload[index] & 255)
        index += 1
    }
    when stage1_xrt.buf_to_string(buf) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: string object " + string(id) + " payload is not valid UTF-8"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_alloc: string object " + string(id) + " payload is not valid UTF-8"))
}

// ---------------------------------------------------------------- byte access

// Reads one byte (0..255) from a live KIND_BYTES or KIND_STRING object.
function stage1_xrt_alloc_get_byte(heap: Stage1XrtAllocHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_BYTES and obj.kind != STAGE1_XRT_ALLOC_KIND_STRING then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "bytes or string"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "byte", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

// Writes one byte (0..255) into a live KIND_BYTES object.  KIND_STRING payloads
// are immutable.
function stage1_xrt_alloc_set_byte(mutable heap: Stage1XrtAllocHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind == STAGE1_XRT_ALLOC_KIND_STRING then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: string object " + string(id) + " is immutable"))
    }
    if obj.kind != STAGE1_XRT_ALLOC_KIND_BYTES then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "bytes"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "byte", index, obj.size))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_alloc_internal_byte_value_error(value))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- word access

function stage1_xrt_alloc_get_word(heap: Stage1XrtAllocHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "word", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

function stage1_xrt_alloc_set_word(mutable heap: Stage1XrtAllocHeap, id: integer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_WORDS then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "words"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "word", index, obj.size))
    }
    obj.payload[index] = value
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- reference access

// Reads a reference slot: NULL_REF (-1) or a live object id.
function stage1_xrt_alloc_get_ref(heap: Stage1XrtAllocHeap, id: integer, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_REFS then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "reference", index, obj.size))
    }
    return Result.ok(value: obj.payload[index])
}

// Writes a reference slot: NULL_REF (-1) or a currently live object id.
// Self-references are allowed (cycles are traced safely by collect).
function stage1_xrt_alloc_set_ref(mutable heap: Stage1XrtAllocHeap, id: integer, index: integer, target: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    let mutable obj = heap.objects[id]
    if obj.kind != STAGE1_XRT_ALLOC_KIND_REFS then {
        return Result.error(problem: stage1_xrt_alloc_internal_kind_error(id, obj.kind, "refs"))
    }
    if index < 0 or index >= obj.size then {
        return Result.error(problem: stage1_xrt_alloc_internal_index_error(id, "reference", index, obj.size))
    }
    if target != STAGE1_XRT_ALLOC_NULL_REF then {
        if target < 0 or target >= heap.next_slot then {
            return Result.error(problem: stage1_xrt_alloc_internal_ref_target_error(target))
        }
        let target_obj = heap.objects[target]
        if target_obj.free then {
            return Result.error(problem: stage1_xrt_alloc_internal_ref_target_error(target))
        }
    }
    obj.payload[index] = target
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- roots

// Adds a root reference to a live object.  Duplicate roots are allowed and
// each add is O(1).
function stage1_xrt_alloc_root_add(mutable heap: Stage1XrtAllocHeap, id: integer) -> Result<unit, Stage1XrtError> {
    when stage1_xrt_alloc_internal_live_error(heap, id) is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { }
    }
    heap.roots.push(id)
    heap.root_counts[id] += 1
    return Result.ok(value: ())
}

// Pops the most recently added root slot (LIFO).
function stage1_xrt_alloc_root_pop(mutable heap: Stage1XrtAllocHeap) -> Option<integer> {
    let count = heap.roots.length()
    if count == 0 then {
        return Option.none
    }
    let id = heap.roots.pop() as integer
    if id >= 0 and id < heap.next_slot then {
        if heap.root_counts[id] > 0 then {
            heap.root_counts[id] -= 1
        }
    }
    return Option.some(value: id)
}

// Removes the last root slot equal to `id`; false when no such root exists.
function stage1_xrt_alloc_root_remove(mutable heap: Stage1XrtAllocHeap, id: integer) -> boolean {
    if id < 0 or id >= heap.next_slot then {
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
    if heap.root_counts[id] > 0 then {
        heap.root_counts[id] -= 1
    }
    return true
}

// Removes every root.
function stage1_xrt_alloc_root_clear(mutable heap: Stage1XrtAllocHeap) {
    let count = heap.roots.length()
    let mutable index = 0
    while index < count {
        let id = heap.roots[index]
        if id >= 0 and id < heap.next_slot then {
            if heap.root_counts[id] > 0 then {
                heap.root_counts[id] -= 1
            }
        }
        index += 1
    }
    heap.roots.clear()
    return
}

function stage1_xrt_alloc_root_count(heap: Stage1XrtAllocHeap) -> integer {
    return heap.roots.length()
}

function stage1_xrt_alloc_root_at(heap: Stage1XrtAllocHeap, index: integer) -> Option<integer> {
    if index < 0 or index >= heap.roots.length() then {
        return Option.none
    }
    return Option.some(value: heap.roots[index])
}

function stage1_xrt_alloc_root_contains(heap: Stage1XrtAllocHeap, id: integer) -> boolean {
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

// ---------------------------------------------------------------- mark-sweep collection

// Runs a stop-the-world mark-sweep collection.  Invalid/free root ids and
// reference targets are skipped defensively (verify reports them).  Reclaimed
// slots are pushed onto the free list in descending-id sweep order, so the
// lowest reclaimed id becomes the free-list head.
function stage1_xrt_alloc_collect(mutable heap: Stage1XrtAllocHeap) -> Stage1XrtAllocCollection {
    let mutable marked_objects = 0
    let mutable work: [integer] = []
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id >= 0 and root_id < heap.next_slot then {
            let mutable root_obj = heap.objects[root_id]
            if not root_obj.free and not root_obj.mark then {
                root_obj.mark = true
                marked_objects += 1
                work.push(root_id)
            }
        }
        root_index += 1
    }
    while work.length() > 0 {
        let id = work.pop() as integer
        let obj = heap.objects[id]
        if obj.kind == STAGE1_XRT_ALLOC_KIND_REFS then {
            let payload = obj.payload
            let mutable limit = obj.size
            if limit > payload.length() then {
                limit = payload.length()
            }
            let mutable index = 0
            while index < limit {
                let target = payload[index]
                if target >= 0 and target < heap.next_slot then {
                    let mutable child = heap.objects[target]
                    if not child.free and not child.mark then {
                        child.mark = true
                        marked_objects += 1
                        work.push(target)
                    }
                }
                index += 1
            }
        }
    }
    let mutable reclaimed_objects = 0
    let mutable reclaimed_bytes = 0
    let mutable id = heap.next_slot - 1
    while id >= 0 {
        let mutable obj = heap.objects[id]
        if obj.free then {
            obj.mark = false
        } else if obj.mark then {
            obj.mark = false
        } else {
            let bytes = stage1_xrt_alloc_internal_slot_bytes(obj.kind, obj.size)
            obj.free = true
            obj.mark = false
            obj.next_free = heap.free_head
            heap.free_head = id
            heap.live_objects -= 1
            heap.live_bytes -= bytes
            heap.free_objects += 1
            heap.free_bytes += bytes
            heap.reclaimed += 1
            reclaimed_objects += 1
            reclaimed_bytes += bytes
        }
        id -= 1
    }
    heap.collections += 1
    return Stage1XrtAllocCollection(
        reclaimed_objects: reclaimed_objects,
        reclaimed_bytes: reclaimed_bytes,
        marked_objects: marked_objects,
        live_objects: heap.live_objects,
        live_bytes: heap.live_bytes,
        collections: heap.collections)
}

// ---------------------------------------------------------------- statistics and invariants

function stage1_xrt_alloc_stats(heap: Stage1XrtAllocHeap) -> Stage1XrtAllocStats {
    return Stage1XrtAllocStats(
        allocations: heap.allocations,
        frees: heap.frees,
        collections: heap.collections,
        reclaimed: heap.reclaimed,
        live_objects: heap.live_objects,
        free_objects: heap.free_objects,
        slots: heap.next_slot,
        live_bytes: heap.live_bytes,
        free_bytes: heap.free_bytes,
        allocated_bytes: heap.live_bytes + heap.free_bytes,
        total_allocated_bytes: heap.total_allocated_bytes,
        peak_live_objects: heap.peak_live_objects,
        peak_live_bytes: heap.peak_live_bytes)
}

// Checks the heap invariants listed in the module header.  O(slots + payload
// words + roots); intended for tests, debugging, and optional stress checks,
// not the allocation fast path.
function stage1_xrt_alloc_verify(heap: Stage1XrtAllocHeap) -> Result<unit, Stage1XrtError> {
    let slot_count = heap.next_slot
    if slot_count < 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: next_slot " + string(slot_count) + " is negative"))
    }
    if heap.objects.length() != slot_count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: object table length " + string(heap.objects.length())
                + " does not match next_slot " + string(slot_count)))
    }
    if heap.root_counts.length() != slot_count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: root_counts length " + string(heap.root_counts.length())
                + " does not match next_slot " + string(slot_count)))
    }
    if heap.free_head < -1 or heap.free_head >= slot_count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: free_head " + string(heap.free_head)
                + " is out of range for " + string(slot_count) + " slots"))
    }
    let mutable live_objects = 0
    let mutable free_objects = 0
    let mutable live_bytes = 0
    let mutable free_bytes = 0
    let mutable index = 0
    while index < slot_count {
        let obj = heap.objects[index]
        if obj.kind < STAGE1_XRT_ALLOC_KIND_BYTES or obj.kind > STAGE1_XRT_ALLOC_KIND_STRING then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: slot " + string(index)
                    + " has invalid kind " + string(obj.kind)))
        }
        if obj.size < 0 or obj.size > STAGE1_XRT_ALLOC_MAX_OBJECT_SIZE then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: slot " + string(index)
                    + " has invalid size " + string(obj.size)))
        }
        if obj.payload.length() != obj.size then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: slot " + string(index)
                    + " payload length " + string(obj.payload.length())
                    + " does not match size " + string(obj.size)))
        }
        if obj.mark then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: slot " + string(index)
                    + " still has its mark bit set"))
        }
        let slot_bytes = stage1_xrt_alloc_internal_slot_bytes(obj.kind, obj.size)
        if obj.free then {
            free_objects += 1
            free_bytes += slot_bytes
            if obj.next_free < -1 or obj.next_free >= slot_count then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_alloc: verify: free slot " + string(index)
                        + " has invalid next_free " + string(obj.next_free)))
            }
        } else {
            live_objects += 1
            live_bytes += slot_bytes
            if obj.next_free != -1 then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_alloc: verify: live slot " + string(index)
                        + " has next_free " + string(obj.next_free)))
            }
            if obj.kind == STAGE1_XRT_ALLOC_KIND_BYTES or obj.kind == STAGE1_XRT_ALLOC_KIND_STRING then {
                let mutable byte_index = 0
                while byte_index < obj.size {
                    let byte_value = obj.payload[byte_index]
                    if byte_value < 0 or byte_value > 255 then {
                        return Result.error(problem: Stage1XrtError(
                            message: "stage1_xrt_alloc: verify: slot " + string(index)
                                + " byte " + string(byte_index) + " has value " + string(byte_value)
                                + " outside 0..255"))
                    }
                    byte_index += 1
                }
                if obj.kind == STAGE1_XRT_ALLOC_KIND_STRING then {
                    let mutable buf = stage1_xrt.buf_new(obj.size)
                    let mutable copy_index = 0
                    while copy_index < obj.size {
                        stage1_xrt.buf_append_byte(buf, obj.payload[copy_index])
                        copy_index += 1
                    }
                    when stage1_xrt.buf_to_string(buf) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: _) => {
                            return Result.error(problem: Stage1XrtError(
                                message: "stage1_xrt_alloc: verify: string slot " + string(index)
                                    + " payload is not valid UTF-8"))
                        }
                    }
                }
            }
            if obj.kind == STAGE1_XRT_ALLOC_KIND_REFS then {
                let mutable ref_index = 0
                while ref_index < obj.size {
                    let target = obj.payload[ref_index]
                    if target != STAGE1_XRT_ALLOC_NULL_REF then {
                        if target < 0 or target >= slot_count then {
                            return Result.error(problem: Stage1XrtError(
                                message: "stage1_xrt_alloc: verify: slot " + string(index)
                                    + " reference " + string(ref_index) + " target " + string(target)
                                    + " is out of range"))
                        }
                        let target_obj = heap.objects[target]
                        if target_obj.free then {
                            return Result.error(problem: Stage1XrtError(
                                message: "stage1_xrt_alloc: verify: slot " + string(index)
                                    + " reference " + string(ref_index) + " points to free slot "
                                    + string(target)))
                        }
                    }
                    ref_index += 1
                }
            }
        }
        index += 1
    }
    if heap.live_objects != live_objects then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: live_objects " + string(heap.live_objects)
                + " does not match scanned " + string(live_objects)))
    }
    if heap.free_objects != free_objects then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: free_objects " + string(heap.free_objects)
                + " does not match scanned " + string(free_objects)))
    }
    if heap.live_bytes != live_bytes then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: live_bytes " + string(heap.live_bytes)
                + " does not match scanned " + string(live_bytes)))
    }
    if heap.free_bytes != free_bytes then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: free_bytes " + string(heap.free_bytes)
                + " does not match scanned " + string(free_bytes)))
    }
    if heap.next_slot != heap.live_objects + heap.free_objects then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: slots " + string(heap.next_slot)
                + " does not match live_objects + free_objects "
                + string(heap.live_objects + heap.free_objects)))
    }
    if heap.allocations != heap.live_objects + heap.frees + heap.reclaimed then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: allocations " + string(heap.allocations)
                + " does not match live_objects + frees + reclaimed "
                + string(heap.live_objects + heap.frees + heap.reclaimed)))
    }
    if heap.allocations < 0 or heap.frees < 0 or heap.collections < 0 or heap.reclaimed < 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: negative lifetime counter"))
    }
    if heap.peak_live_objects < heap.live_objects then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: peak_live_objects "
                + string(heap.peak_live_objects) + " is below live_objects "
                + string(heap.live_objects)))
    }
    if heap.peak_live_bytes < heap.live_bytes then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: peak_live_bytes "
                + string(heap.peak_live_bytes) + " is below live_bytes "
                + string(heap.live_bytes)))
    }
    if heap.total_allocated_bytes < heap.live_bytes + heap.free_bytes then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: total_allocated_bytes "
                + string(heap.total_allocated_bytes) + " is below current slot bytes "
                + string(heap.live_bytes + heap.free_bytes)))
    }
    if heap.total_allocated_bytes < heap.peak_live_bytes then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: total_allocated_bytes "
                + string(heap.total_allocated_bytes) + " is below peak_live_bytes "
                + string(heap.peak_live_bytes)))
    }
    let mutable cursor = heap.free_head
    let mutable seen = 0
    while cursor != -1 {
        if cursor < 0 or cursor >= slot_count then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: free list link " + string(cursor)
                    + " is out of range"))
        }
        let obj = heap.objects[cursor]
        if not obj.free then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: free list contains live slot "
                    + string(cursor)))
        }
        seen += 1
        if seen > free_objects then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: free list contains a cycle or more entries than free_objects"))
        }
        cursor = obj.next_free
    }
    if seen != free_objects then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_alloc: verify: free list length " + string(seen)
                + " does not match free_objects " + string(free_objects)))
    }
    let mutable expected_counts: [integer] = []
    let mutable count_index = 0
    while count_index < slot_count {
        expected_counts.push(0)
        count_index += 1
    }
    let mutable root_index = 0
    while root_index < heap.roots.length() {
        let root_id = heap.roots[root_index]
        if root_id < 0 or root_id >= slot_count then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: root " + string(root_index)
                    + " id " + string(root_id) + " is out of range"))
        }
        let root_obj = heap.objects[root_id]
        if root_obj.free then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: root " + string(root_index)
                    + " points to free slot " + string(root_id)))
        }
        expected_counts[root_id] += 1
        root_index += 1
    }
    let mutable count_check = 0
    while count_check < slot_count {
        if heap.root_counts[count_check] != expected_counts[count_check] then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_alloc: verify: root_counts[" + string(count_check)
                    + "] is " + string(heap.root_counts[count_check]) + ", expected "
                    + string(expected_counts[count_check])))
        }
        count_check += 1
    }
    return Result.ok(value: ())
}
