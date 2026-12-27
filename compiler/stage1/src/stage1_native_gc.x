// X stage1 self-hosting compiler: pure-X native x86_64 mark-sweep GC runtime
// helpers (module stage1_native_gc)
//
// STATUS: core helpers are WIRED into the stage1_native native backend (wave 8)
// through `stage1_native_gc_emit_into_ranges` / `stage1_native_gc_build_result_with_ranges`,
// which append the conservative range-root collector `xgc_collect_ranges` to
// the original nine-symbol image (`emit_into` / `build` stay byte-identical for
// `native_gc_smoke.x`).  stage1_native emits GC-aware allocator helpers and
// entry stubs that initialize the GC state, capture the entry stack top, and
// collect on allocation pressure.  The module itself remains standalone and
// deterministic: it generates position-independent x86_64 machine code with
// `stage1_x64_asm` for a stop-the-world mark-sweep collector that extends the
// wave-6 native heap/string layout.  Integration into `stage1_native.x`
// (GC allocator wrappers, entry stubs, linker data layout, conservative root
// scanning) lives in the owned native/linker modules.
//
// Design overview
// ===============
// Object layout (all words little-endian u64; object base is 16-byte aligned):
//   header base = payload - 32
//     [base +  0] total block size in bytes (u64; >= 32, multiple of 16)
//     [base +  8] kind (u64; 0 = free block, 1 = bytes, 2 = words, 3 = refs,
//                 4 = string)
//     [base + 16] mark (u64; 0 = unmarked, 1 = marked; always 0 between
//                 collections)
//     [base + 24] next_free (u64; free-list link, 0 = end / in use)
//     [base + 32] payload (the user pointer returned by allocation)
// The payload pointer keeps the wave-6 string layout `{ u64 len; bytes }` at
// offset 0 of the pointer: `xgc_alloc_string` writes the byte length at
// `[payload+0]` and returns `payload`, so existing wave-6 string readers
// (`[ptr]` = len, `ptr+8` = bytes) work unchanged.  Wave-6's bump allocator
// allocated `len + 8` bytes without a header; to use these helpers the native
// allocator must allocate `align16(32 + payload_bytes)` and initialize the
// 32-byte header (or route allocation through `xgc_alloc*`).  This module does
// NOT change stage1_native.x.
//
// Heap / GC state (`Stage1NativeGcState`, 176 bytes, 16-byte aligned, passed
// by pointer to every helper; no absolute data addresses are embedded):
//   offset   field (all u64)
//     0   magic = 0x58474331 ("XGC1")
//     8   arena_base      (first block base; 16-byte aligned)
//    16   arena_cursor    (next bump address; one-past-last block)
//    24   arena_limit     (end of caller-supplied arena)
//    32   free_head       (first free block header, 0 = none)
//    40   mark_stack_base (caller-supplied u64 worklist buffer)
//    48   mark_stack_cap  (capacity in u64 entries, >= 1)
//    56   mark_stack_top  (current worklist length)
//    64   mark_overflow   (1 while a collection is aborting on overflow)
//    72   stats_allocations    successful allocations (incl. free-list reuse)
//    80   stats_alloc_bytes    cumulative aligned block bytes handed out
//    88   stats_collections    completed collections (sweeps)
//    96   stats_reclaimed      cumulative objects reclaimed by sweep
//   104   stats_live_objects   live objects after the last completed sweep
//   112   stats_live_bytes     live block bytes after the last completed sweep
//   120   stats_marked         objects newly marked in the last collection
//   128   stats_roots_scanned  valid root slots examined in the last collection
//   136   stats_invalid_roots  invalid root values/offsets skipped (last collect)
//   144   stats_invalid_refs   invalid refs skipped during marking (last collect)
//   152   stats_errors         cumulative failed operations (any nonzero status
//                              or failed allocation)
//   160   last_error           status of the most recent operation (0 = ok)
//   168   reserved (0)
//
// Root scanning / stack-map descriptors
// =====================================
// `stage1_xrt_stackmaps` computes per-function frame layouts where slot i lives
// at `[rbp - 8*(i+1)]` and root lists are `Stage1XrtStackRoot` records with
// `sr_offset = -8*(slot+1)`.  The runtime ABI consumes those offsets directly:
//   - A frame descriptor is 24 bytes (3 u64 words):
//       { rbp_value, root_offsets_ptr, root_offsets_count }
//     where `root_offsets_ptr` points to an array of signed 64-bit rbp-relative
//     byte offsets (the exact values returned by
//     `stage1_xrt_stackmaps.root_offsets`).  `xgc_collect(state, frames_ptr,
//     frame_count)` walks `frame_count` descriptors; `xgc_collect_frame(state,
//     rbp, offsets_ptr, offsets_count)` is the single-frame convenience entry.
//   - A root slot value is a u64 object payload pointer (or 0 for null).  Null
//     is skipped silently.  A root offset that is not negative or is below
//     -1048576, and a nonzero slot value that is unaligned or outside
//     `[arena_base, arena_cursor)` or whose header fails validation, is skipped
//     WITHOUT dereferencing it and counted in `stats_invalid_roots`.  Offsets
//     >= 0 and offsets below -1048576 are rejected before touching the stack.
//   - `Stage1NativeGcFrame` and `stage1_native_gc_encode_frames` build the
//     24-byte descriptors deterministically for tests/harnesses.
//
// Public runtime helper ABI (x86_64, target-specific entry wrappers)
// ==================================================================
// Public symbols (all prefixed `xgc_`):
//   xgc_init(state, arena_base, arena_size, mark_stack_base, mark_stack_entries)
//       -> status (0 ok, 1 invalid argument; state untouched on failure)
//   xgc_alloc(state, payload_bytes, kind) -> payload pointer or 0
//   xgc_alloc_bytes(state, payload_bytes) -> pointer or 0 (kind 1)
//   xgc_alloc_words(state, word_count) -> pointer or 0 (kind 2, 8*count bytes)
//   xgc_alloc_refs(state, ref_count) -> pointer or 0 (kind 3, 8*count bytes)
//   xgc_alloc_string(state, byte_len) -> pointer or 0 (kind 4; payload is
//       `{ u64 len; bytes }`; writes len at [ptr+0], returns ptr)
//   xgc_collect(state, frames_ptr, frame_count) -> status
//   xgc_collect_frame(state, rbp, offsets_ptr, offsets_count) -> status
//   xgc_clear_marks(state) -> status (clears all marks and resets worklist)
// Status codes: 0 ok, 1 invalid argument/state/descriptor, 2 allocation
// failure (invalid size/kind, arena full, size overflow), 3 mark-stack
// overflow (collection aborted before sweep; marks cleared; heap unchanged),
// 4 heap corruption detected (invalid arena/block header; sweep may stop early
// after clearing/keeping whatever was already processed).
//
// Calling convention: public entry wrappers follow the target platform ABI
// (Windows: rcx, rdx, r8, r9, 5th arg at [rsp+40] with 32-byte shadow space;
// Linux SysV: rdi, rsi, rdx, rcx, r8).  Internal core helpers use rdi, rsi,
// rdx, rcx, r8.  All helpers preserve rbp, rbx, r12-r15, rdi and rsi; rsp is
// kept 16-byte aligned at internal calls.  Helper code is
// position-independent: no data addresses are embedded and `gi_relocations`
// is always empty.  A harness/caller embeds data addresses itself (e.g. via
// object relocations or linker-patched imm64) and passes pointers explicitly.
//
// Allocation/free-list/sweep behavior
// ===================================
//   - Allocation rounds `32 + payload_bytes` up to 16 bytes (minimum 32) and
//     first scans the intrusive LIFO free list for a block of size >= need.
//     A block with remainder >= 32 is split (remainder becomes a free block in
//     place of the original); a smaller remainder is kept inside the block
//     (wasted bytes, block size stays larger).  Payload+padding bytes are
//     zeroed deterministically.  Otherwise the bump cursor advances; overflow
//     or cursor+need > limit fails with status 2 and returns 0.
//   - Marking seeds from frame root slots; each newly marked object is pushed
//     on the worklist; `xgc_collect` drains it iteratively (no recursion).
//     Only KIND_REFS payloads are traced: every u64 entry is treated as a
//     candidate object payload pointer (0 = null; invalid entries are skipped
//     and counted in `stats_invalid_refs`).  Cycles terminate via the mark bit.
//     KIND_BYTES / KIND_WORDS / KIND_STRING payloads are opaque (no edges).
//   - If the worklist is full, collection aborts with status 3: all marks are
//     cleared, the worklist is reset, and NO sweep happens (all live objects
//     remain allocated).
//   - Sweep walks blocks linearly from `arena_base` to `arena_cursor` using
//     each block's size (validating size/kind/bounds).  Free blocks (kind 0)
//     stay on the free list.  Marked live blocks clear their mark and count
//     toward live objects/bytes.  Unmarked live blocks become free (kind 0,
//     mark 0) and are pushed onto the free list; `stats_reclaimed` increases.
//   - `xgc_clear_marks` walks the arena and clears mark bits (validating
//     headers), resets the worklist and `mark_overflow`, and sets last_error 0.
//
// Determinism: no time, randomness, hash maps, locale, or I/O.  Code bytes,
// entry offsets, descriptors and helper behavior depend only on the target.

module stage1_native_gc

import bytes
import stage1_x64_asm
import stage1_xir
import stage1_xrt
import stage1_xrt_stackmaps

// ---------------------------------------------------------------- constants

constant STAGE1_NATIVE_GC_MAGIC = 0x58474331

// Object header (relative to block base = payload - 32).
constant STAGE1_NATIVE_GC_HDR_SIZE = 0
constant STAGE1_NATIVE_GC_HDR_KIND = 8
constant STAGE1_NATIVE_GC_HDR_MARK = 16
constant STAGE1_NATIVE_GC_HDR_NEXT_FREE = 24
constant STAGE1_NATIVE_GC_HEADER_SIZE = 32
constant STAGE1_NATIVE_GC_PAYLOAD_OFFSET = 32
constant STAGE1_NATIVE_GC_ALIGN = 16
constant STAGE1_NATIVE_GC_MIN_OBJECT_SIZE = 32
constant STAGE1_NATIVE_GC_MAX_PAYLOAD = 0x10000000

// Object kinds.
constant STAGE1_NATIVE_GC_KIND_BYTES = 1
constant STAGE1_NATIVE_GC_KIND_WORDS = 2
constant STAGE1_NATIVE_GC_KIND_REFS = 3
constant STAGE1_NATIVE_GC_KIND_STRING = 4
constant STAGE1_NATIVE_GC_MAX_COUNT_WORDS_REFS = 0x02000000

// State field offsets (u64 each).
constant STAGE1_NATIVE_GC_OFF_MAGIC = 0
constant STAGE1_NATIVE_GC_OFF_ARENA_BASE = 8
constant STAGE1_NATIVE_GC_OFF_ARENA_CURSOR = 16
constant STAGE1_NATIVE_GC_OFF_ARENA_LIMIT = 24
constant STAGE1_NATIVE_GC_OFF_FREE_HEAD = 32
constant STAGE1_NATIVE_GC_OFF_MARK_BASE = 40
constant STAGE1_NATIVE_GC_OFF_MARK_CAP = 48
constant STAGE1_NATIVE_GC_OFF_MARK_TOP = 56
constant STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW = 64
constant STAGE1_NATIVE_GC_OFF_STATS_ALLOCATIONS = 72
constant STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES = 80
constant STAGE1_NATIVE_GC_OFF_STATS_COLLECTIONS = 88
constant STAGE1_NATIVE_GC_OFF_STATS_RECLAIMED = 96
constant STAGE1_NATIVE_GC_OFF_STATS_LIVE_OBJECTS = 104
constant STAGE1_NATIVE_GC_OFF_STATS_LIVE_BYTES = 112
constant STAGE1_NATIVE_GC_OFF_STATS_MARKED = 120
constant STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED = 128
constant STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS = 136
constant STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS = 144
constant STAGE1_NATIVE_GC_OFF_STATS_ERRORS = 152
constant STAGE1_NATIVE_GC_OFF_LAST_ERROR = 160
constant STAGE1_NATIVE_GC_OFF_RESERVED = 168
constant STAGE1_NATIVE_GC_STATE_SIZE = 176

// Frame descriptor (3 u64 words) and root bounds.
constant STAGE1_NATIVE_GC_FRAME_SIZE = 24
constant STAGE1_NATIVE_GC_MAX_ROOT_OFFSET = -1048576
constant STAGE1_NATIVE_GC_MAX_FRAMES = 65536
constant STAGE1_NATIVE_GC_MAX_ROOTS_PER_FRAME = 1048576
// Conservative range descriptor (`xgc_collect_ranges`): each range is
// { u64 lo; u64 hi } (16 bytes, half-open byte range, aligned inward to
// 8-byte words).  At most this many ranges per collection.
constant STAGE1_NATIVE_GC_RANGE_SIZE = 16
constant STAGE1_NATIVE_GC_MAX_RANGES = 1024

// Status codes.
constant STAGE1_NATIVE_GC_STATUS_OK = 0
constant STAGE1_NATIVE_GC_STATUS_INVALID = 1
constant STAGE1_NATIVE_GC_STATUS_OOM = 2
constant STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW = 3
constant STAGE1_NATIVE_GC_STATUS_CORRUPT = 4

// Public helper symbol names.
constant STAGE1_NATIVE_GC_SYM_INIT = "xgc_init"
constant STAGE1_NATIVE_GC_SYM_ALLOC = "xgc_alloc"
constant STAGE1_NATIVE_GC_SYM_ALLOC_BYTES = "xgc_alloc_bytes"
constant STAGE1_NATIVE_GC_SYM_ALLOC_WORDS = "xgc_alloc_words"
constant STAGE1_NATIVE_GC_SYM_ALLOC_REFS = "xgc_alloc_refs"
constant STAGE1_NATIVE_GC_SYM_ALLOC_STRING = "xgc_alloc_string"
constant STAGE1_NATIVE_GC_SYM_COLLECT = "xgc_collect"
constant STAGE1_NATIVE_GC_SYM_COLLECT_FRAME = "xgc_collect_frame"
constant STAGE1_NATIVE_GC_SYM_CLEAR_MARKS = "xgc_clear_marks"
constant STAGE1_NATIVE_GC_SYM_COLLECT_RANGES = "xgc_collect_ranges"

// Internal core labels (reserved in any buffer passed to emit_into).
constant STAGE1_NATIVE_GC_CORE_INIT = "__xgc_core_init"
constant STAGE1_NATIVE_GC_CORE_ALLOC = "__xgc_core_alloc"
constant STAGE1_NATIVE_GC_CORE_ALLOC_STRING = "__xgc_core_alloc_string"
constant STAGE1_NATIVE_GC_CORE_ALLOC_COUNT = "__xgc_core_alloc_count"
constant STAGE1_NATIVE_GC_CORE_MARK_CANDIDATE = "__xgc_core_mark_candidate"
constant STAGE1_NATIVE_GC_CORE_MARK_LOOP = "__xgc_core_mark_loop"
constant STAGE1_NATIVE_GC_CORE_SCAN_FRAME = "__xgc_core_scan_frame"
constant STAGE1_NATIVE_GC_CORE_CLEAR_MARKS = "__xgc_core_clear_marks"
constant STAGE1_NATIVE_GC_CORE_SWEEP = "__xgc_core_sweep"
constant STAGE1_NATIVE_GC_CORE_COLLECT = "__xgc_core_collect"
constant STAGE1_NATIVE_GC_CORE_COLLECT_FRAME = "__xgc_core_collect_frame"
constant STAGE1_NATIVE_GC_CORE_COLLECT_RANGES = "__xgc_core_collect_ranges"

// ---------------------------------------------------------------- types

choice Stage1NativeGcTarget {
    gt_windows,
    gt_linux,
}

record Stage1NativeGcError {
    message: string,
}

record Stage1NativeGcEntry {
    ge_name: string,
    ge_offset: integer,
}

record Stage1NativeGcReloc {
    gr_offset: integer,
    gr_symbol: string,
    gr_kind: string,
    gr_addend: integer,
}

record Stage1NativeGcDescriptor {
    gd_name: string,
    gd_value: integer,
}

record Stage1NativeGcFrame {
    gf_rbp: integer,
    gf_offsets_ptr: integer,
    gf_offsets_count: integer,
}

record Stage1NativeGcImage {
    gi_target: Stage1NativeGcTarget,
    gi_code: [integer],
    gi_entries: [Stage1NativeGcEntry],
    gi_relocations: [Stage1NativeGcReloc],
    gi_state_size: integer,
    gi_header_size: integer,
    gi_payload_offset: integer,
    gi_frame_size: integer,
}

record Stage1NativeGcEmitResult {
    ger_entries: [Stage1NativeGcEntry],
    ger_relocations: [Stage1NativeGcReloc],
}

// ---------------------------------------------------------------- public queries

function stage1_native_gc_state_size() -> integer {
    return STAGE1_NATIVE_GC_STATE_SIZE
}

function stage1_native_gc_header_size() -> integer {
    return STAGE1_NATIVE_GC_HEADER_SIZE
}

function stage1_native_gc_payload_offset() -> integer {
    return STAGE1_NATIVE_GC_PAYLOAD_OFFSET
}

function stage1_native_gc_frame_size() -> integer {
    return STAGE1_NATIVE_GC_FRAME_SIZE
}

function stage1_native_gc_target_name(target: Stage1NativeGcTarget) -> string {
    when target is {
        Stage1NativeGcTarget.gt_windows => { return "windows" }
        Stage1NativeGcTarget.gt_linux => { return "linux" }
    }
    return "unknown"
}

function stage1_native_gc_kind_name(kind: integer) -> string {
    if kind == STAGE1_NATIVE_GC_KIND_BYTES then {
        return "bytes"
    } else if kind == STAGE1_NATIVE_GC_KIND_WORDS then {
        return "words"
    } else if kind == STAGE1_NATIVE_GC_KIND_REFS then {
        return "refs"
    } else if kind == STAGE1_NATIVE_GC_KIND_STRING then {
        return "string"
    }
    return "unknown"
}

function stage1_native_gc_ranges_symbol_name() -> string {
    return STAGE1_NATIVE_GC_SYM_COLLECT_RANGES
}

function stage1_native_gc_symbol_names() -> [string] {
    let mutable names: [string] = []
    names.push(STAGE1_NATIVE_GC_SYM_INIT)
    names.push(STAGE1_NATIVE_GC_SYM_ALLOC)
    names.push(STAGE1_NATIVE_GC_SYM_ALLOC_BYTES)
    names.push(STAGE1_NATIVE_GC_SYM_ALLOC_WORDS)
    names.push(STAGE1_NATIVE_GC_SYM_ALLOC_REFS)
    names.push(STAGE1_NATIVE_GC_SYM_ALLOC_STRING)
    names.push(STAGE1_NATIVE_GC_SYM_COLLECT)
    names.push(STAGE1_NATIVE_GC_SYM_COLLECT_FRAME)
    names.push(STAGE1_NATIVE_GC_SYM_CLEAR_MARKS)
    return names
}

function stage1_native_gc_entry_offset(entries: [Stage1NativeGcEntry], name: string) -> Option<integer> {
    let mutable i = 0
    while i < entries.length() {
        if entries[i].ge_name == name then {
            return Option.some(value: entries[i].ge_offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_gc_descriptor_add(mutable items: [Stage1NativeGcDescriptor], name: string, value: integer) {
    items.push(Stage1NativeGcDescriptor(gd_name: name, gd_value: value))
}

function stage1_native_gc_descriptors() -> [Stage1NativeGcDescriptor] {
    let mutable items: [Stage1NativeGcDescriptor] = []
    stage1_native_gc_descriptor_add(items, "magic", STAGE1_NATIVE_GC_MAGIC)
    stage1_native_gc_descriptor_add(items, "state_size", STAGE1_NATIVE_GC_STATE_SIZE)
    stage1_native_gc_descriptor_add(items, "header_size", STAGE1_NATIVE_GC_HEADER_SIZE)
    stage1_native_gc_descriptor_add(items, "payload_offset", STAGE1_NATIVE_GC_PAYLOAD_OFFSET)
    stage1_native_gc_descriptor_add(items, "align", STAGE1_NATIVE_GC_ALIGN)
    stage1_native_gc_descriptor_add(items, "min_object_size", STAGE1_NATIVE_GC_MIN_OBJECT_SIZE)
    stage1_native_gc_descriptor_add(items, "max_payload", STAGE1_NATIVE_GC_MAX_PAYLOAD)
    stage1_native_gc_descriptor_add(items, "max_count_words_refs", STAGE1_NATIVE_GC_MAX_COUNT_WORDS_REFS)
    stage1_native_gc_descriptor_add(items, "hdr_size", STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_native_gc_descriptor_add(items, "hdr_kind", STAGE1_NATIVE_GC_HDR_KIND)
    stage1_native_gc_descriptor_add(items, "hdr_mark", STAGE1_NATIVE_GC_HDR_MARK)
    stage1_native_gc_descriptor_add(items, "hdr_next_free", STAGE1_NATIVE_GC_HDR_NEXT_FREE)
    stage1_native_gc_descriptor_add(items, "kind_bytes", STAGE1_NATIVE_GC_KIND_BYTES)
    stage1_native_gc_descriptor_add(items, "kind_words", STAGE1_NATIVE_GC_KIND_WORDS)
    stage1_native_gc_descriptor_add(items, "kind_refs", STAGE1_NATIVE_GC_KIND_REFS)
    stage1_native_gc_descriptor_add(items, "kind_string", STAGE1_NATIVE_GC_KIND_STRING)
    stage1_native_gc_descriptor_add(items, "off_magic", STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_native_gc_descriptor_add(items, "off_arena_base", STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_native_gc_descriptor_add(items, "off_arena_cursor", STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_native_gc_descriptor_add(items, "off_arena_limit", STAGE1_NATIVE_GC_OFF_ARENA_LIMIT)
    stage1_native_gc_descriptor_add(items, "off_free_head", STAGE1_NATIVE_GC_OFF_FREE_HEAD)
    stage1_native_gc_descriptor_add(items, "off_mark_base", STAGE1_NATIVE_GC_OFF_MARK_BASE)
    stage1_native_gc_descriptor_add(items, "off_mark_cap", STAGE1_NATIVE_GC_OFF_MARK_CAP)
    stage1_native_gc_descriptor_add(items, "off_mark_top", STAGE1_NATIVE_GC_OFF_MARK_TOP)
    stage1_native_gc_descriptor_add(items, "off_mark_overflow", STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW)
    stage1_native_gc_descriptor_add(items, "off_stats_allocations", STAGE1_NATIVE_GC_OFF_STATS_ALLOCATIONS)
    stage1_native_gc_descriptor_add(items, "off_stats_alloc_bytes", STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES)
    stage1_native_gc_descriptor_add(items, "off_stats_collections", STAGE1_NATIVE_GC_OFF_STATS_COLLECTIONS)
    stage1_native_gc_descriptor_add(items, "off_stats_reclaimed", STAGE1_NATIVE_GC_OFF_STATS_RECLAIMED)
    stage1_native_gc_descriptor_add(items, "off_stats_live_objects", STAGE1_NATIVE_GC_OFF_STATS_LIVE_OBJECTS)
    stage1_native_gc_descriptor_add(items, "off_stats_live_bytes", STAGE1_NATIVE_GC_OFF_STATS_LIVE_BYTES)
    stage1_native_gc_descriptor_add(items, "off_stats_marked", STAGE1_NATIVE_GC_OFF_STATS_MARKED)
    stage1_native_gc_descriptor_add(items, "off_stats_roots_scanned", STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED)
    stage1_native_gc_descriptor_add(items, "off_stats_invalid_roots", STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS)
    stage1_native_gc_descriptor_add(items, "off_stats_invalid_refs", STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS)
    stage1_native_gc_descriptor_add(items, "off_stats_errors", STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_native_gc_descriptor_add(items, "off_last_error", STAGE1_NATIVE_GC_OFF_LAST_ERROR)
    stage1_native_gc_descriptor_add(items, "frame_size", STAGE1_NATIVE_GC_FRAME_SIZE)
    stage1_native_gc_descriptor_add(items, "max_root_offset", STAGE1_NATIVE_GC_MAX_ROOT_OFFSET)
    stage1_native_gc_descriptor_add(items, "max_frames", STAGE1_NATIVE_GC_MAX_FRAMES)
    stage1_native_gc_descriptor_add(items, "max_roots_per_frame", STAGE1_NATIVE_GC_MAX_ROOTS_PER_FRAME)
    stage1_native_gc_descriptor_add(items, "range_size", STAGE1_NATIVE_GC_RANGE_SIZE)
    stage1_native_gc_descriptor_add(items, "max_ranges", STAGE1_NATIVE_GC_MAX_RANGES)
    stage1_native_gc_descriptor_add(items, "status_ok", STAGE1_NATIVE_GC_STATUS_OK)
    stage1_native_gc_descriptor_add(items, "status_invalid", STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_native_gc_descriptor_add(items, "status_oom", STAGE1_NATIVE_GC_STATUS_OOM)
    stage1_native_gc_descriptor_add(items, "status_mark_overflow", STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_native_gc_descriptor_add(items, "status_corrupt", STAGE1_NATIVE_GC_STATUS_CORRUPT)
    return items
}

function stage1_native_gc_descriptor_value(name: string) -> Option<integer> {
    let items = stage1_native_gc_descriptors()
    let mutable i = 0
    while i < items.length() {
        if items[i].gd_name == name then {
            return Option.some(value: items[i].gd_value)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_gc_abi_text() -> string {
    return `stage1_native_gc native mark-sweep helper ABI (WIRED into stage1_native via emit_into_ranges)
object header at payload-32: [0]=block size u64, [8]=kind u64, [16]=mark u64,
[24]=next_free u64; payload at base+32; string payload is {u64 len; bytes}.
state size 176: magic 0, arena_base 8, arena_cursor 16, arena_limit 24,
free_head 32, mark_base 40, mark_cap 48, mark_top 56, mark_overflow 64,
allocations 72, alloc_bytes 80, collections 88, reclaimed 96, live_objects 104,
live_bytes 112, marked 120, roots_scanned 128, invalid_roots 136,
invalid_refs 144, errors 152, last_error 160.
frame descriptor 24 bytes: rbp, root_offsets_ptr, root_offsets_count.
range descriptor 16 bytes: lo, hi (conservative 8-byte word scan).
public symbols: xgc_init, xgc_alloc, xgc_alloc_bytes, xgc_alloc_words,
xgc_alloc_refs, xgc_alloc_string, xgc_collect, xgc_collect_frame,
xgc_clear_marks; emit_into_ranges additionally appends xgc_collect_ranges.`
}

// ---------------------------------------------------------------- stack-map glue

function stage1_native_gc_root_offsets(roots: [Stage1XrtStackRoot]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < roots.length() {
        out.push(roots[i].sr_offset)
        i += 1
    }
    return out
}

function stage1_native_gc_function_root_offsets(map: Stage1XrtStackFunctionMap) -> [integer] {
    return stage1_native_gc_root_offsets(map.sm_all_roots)
}

function stage1_native_gc_safepoint_root_offsets(map: Stage1XrtStackFunctionMap, instruction_index: integer) -> Option<[integer]> {
    when stage1_xrt_stackmaps.lookup_safepoint(map, instruction_index) is {
        Option.some(value: sp) => {
            return Option.some(value: stage1_native_gc_root_offsets(sp.sp_roots))
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_native_gc_append_u64(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 32) & 255)
    bytes.append(out, (value >> 40) & 255)
    bytes.append(out, (value >> 48) & 255)
    bytes.append(out, (value >> 56) & 255)
}

function stage1_native_gc_encode_frames(frames: [Stage1NativeGcFrame]) -> Bytes {
    let mutable out = bytes.new(0)
    let mutable i = 0
    while i < frames.length() {
        stage1_native_gc_append_u64(out, frames[i].gf_rbp)
        stage1_native_gc_append_u64(out, frames[i].gf_offsets_ptr)
        stage1_native_gc_append_u64(out, frames[i].gf_offsets_count)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- emitter helpers

function xgc_emit_fn_begin(mutable buf: Stage1X64Asm, frame_size: integer) {
    stage1_x64_prologue(buf, frame_size)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -8, Stage1X64Reg.r_rdi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -16, Stage1X64Reg.r_rsi)
}

function xgc_emit_fn_end(mutable buf: Stage1X64Asm) {
    stage1_x64_mov_reg_mem(buf, Stage1X64Reg.r_rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, Stage1X64Reg.r_rsi, Stage1X64Reg.r_rbp, -16)
    stage1_x64_epilogue(buf)
}

// Store last_error = status_reg and increment stats_errors.  State must be
// valid; status_reg and scratch_reg must be distinct.
function xgc_emit_set_error(mutable buf: Stage1X64Asm, state_reg: Stage1X64Reg, status_reg: Stage1X64Reg, scratch_reg: Stage1X64Reg) {
    stage1_x64_mov_mem_reg(buf, state_reg, STAGE1_NATIVE_GC_OFF_LAST_ERROR, status_reg)
    stage1_x64_mov_reg_mem(buf, scratch_reg, state_reg, STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_x64_add_reg_imm32(buf, scratch_reg, 1)
    stage1_x64_mov_mem_reg(buf, state_reg, STAGE1_NATIVE_GC_OFF_STATS_ERRORS, scratch_reg)
}

function xgc_emit_zero_range(mutable buf: Stage1X64Asm, base_reg: Stage1X64Reg, start_off: integer, end_off: integer, zero_reg: Stage1X64Reg) {
    let mutable off = start_off
    while off <= end_off {
        stage1_x64_mov_mem_reg(buf, base_reg, off, zero_reg)
        off += 8
    }
}

function xgc_emit_mov_imm32(mutable buf: Stage1X64Asm, reg: Stage1X64Reg, value: integer) {
    stage1_x64_mov_reg_imm32(buf, reg, value)
}

// ---------------------------------------------------------------- core: init

function xgc_emit_core_init(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_INIT)
    xgc_emit_fn_begin(buf, 16)
    // rdi=state, rsi=arena_base, rdx=arena_size, rcx=mark_base, r8=mark_cap
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_init_invalid")
    stage1_x64_test_reg_reg(buf, rsi, rsi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_init_invalid")
    stage1_x64_mov_reg_reg(buf, rax, rsi)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_init_invalid")
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_init_invalid")
    stage1_x64_test_reg_reg(buf, r8, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_init_invalid")
    stage1_x64_cmp_reg_imm32(buf, rdx, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_init_invalid")
    // limit = arena_base + arena_size; carry -> invalid
    stage1_x64_mov_reg_reg(buf, r9, rsi)
    stage1_x64_add_reg_reg(buf, r9, rdx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_init_invalid")
    // magic
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MAGIC, rax)
    // arena fields
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_ARENA_BASE, rsi)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR, rsi)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_ARENA_LIMIT, r9)
    // mark fields
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_BASE, rcx)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_CAP, r8)
    // zero free_head, mark_top, mark_overflow, stats, last_error, reserved
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rax)
    xgc_emit_zero_range(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ALLOCATIONS, STAGE1_NATIVE_GC_OFF_RESERVED, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_init_done")
    stage1_x64_asm_label(buf, "__xgc_init_invalid")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_init_done")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: alloc

function xgc_emit_core_alloc(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_ALLOC)
    xgc_emit_fn_begin(buf, 112)
    // save args: rdi=state, rsi=payload_bytes, rdx=kind
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, rdx)
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_alloc_no_state")
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_no_state")
    // kind in 1..4
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_imm32(buf, rax, 1)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_invalid")
    stage1_x64_cmp_reg_imm32(buf, rax, 4)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_invalid")
    // payload_bytes <= MAX_PAYLOAD (unsigned; negatives are huge)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -24)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAX_PAYLOAD)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_invalid")
    // need = (payload + 47) & -16
    stage1_x64_add_reg_imm32(buf, rax, 47)
    stage1_x64_and_reg_imm32(buf, rax, -16)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    // prev = 0, cur = free_head
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rax)
    stage1_x64_mov_reg_mem(buf, r10, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r10)
    stage1_x64_asm_label(buf, "__xgc_alloc_free_loop")
    stage1_x64_mov_reg_mem(buf, r10, Stage1X64Reg.r_rbp, -56)
    stage1_x64_test_reg_reg(buf, r10, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_alloc_bump")
    // validate free block pointer: aligned, in [base, cursor)
    stage1_x64_mov_reg_reg(buf, rax, r10)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_corrupt")
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_x64_mov_reg_mem(buf, r9, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_x64_cmp_reg_reg(buf, r10, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_corrupt")
    stage1_x64_cmp_reg_reg(buf, r10, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_alloc_corrupt")
    // size = [cur+0], kind field must be 0
    stage1_x64_mov_reg_mem(buf, r11, r10, STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_x64_cmp_reg_imm32(buf, r11, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r11)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r10)
    stage1_x64_add_reg_reg(buf, rax, r11)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_corrupt")
    stage1_x64_cmp_reg_reg(buf, rax, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_corrupt")
    stage1_x64_mov_reg_mem(buf, rax, r10, STAGE1_NATIVE_GC_HDR_KIND)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_corrupt")
    // next = [cur+24]
    stage1_x64_mov_reg_mem(buf, r9, r10, STAGE1_NATIVE_GC_HDR_NEXT_FREE)
    // if size >= need -> found
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_cmp_reg_reg(buf, r11, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_alloc_found_free")
    // prev = cur; cur = next
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, r10)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r9)
    stage1_x64_jmp(buf, "__xgc_alloc_free_loop")
    // found_free: r10=cur, r11=size, r9=next, need=[rbp-40], prev=[rbp-48]
    stage1_x64_asm_label(buf, "__xgc_alloc_found_free")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -64, r9)
    stage1_x64_mov_reg_reg(buf, rax, r11)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -40)
    stage1_x64_sub_reg_reg(buf, rax, rcx)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -72, rax)
    stage1_x64_cmp_reg_imm32(buf, rax, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_no_split")
    // split: rem_base = cur + need
    stage1_x64_mov_reg_reg(buf, rcx, r10)
    stage1_x64_mov_reg_mem(buf, rdx, Stage1X64Reg.r_rbp, -40)
    stage1_x64_add_reg_reg(buf, rcx, rdx)
    stage1_x64_mov_mem_reg(buf, rcx, STAGE1_NATIVE_GC_HDR_SIZE, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rcx, STAGE1_NATIVE_GC_HDR_KIND, rax)
    stage1_x64_mov_mem_reg(buf, rcx, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_mov_mem_reg(buf, rcx, STAGE1_NATIVE_GC_HDR_NEXT_FREE, r9)
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -48)
    stage1_x64_test_reg_reg(buf, r8, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_link_rem_prev")
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD, rcx)
    stage1_x64_jmp(buf, "__xgc_alloc_split_linked")
    stage1_x64_asm_label(buf, "__xgc_alloc_link_rem_prev")
    stage1_x64_mov_mem_reg(buf, r8, STAGE1_NATIVE_GC_HDR_NEXT_FREE, rcx)
    stage1_x64_asm_label(buf, "__xgc_alloc_split_linked")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_SIZE, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -88, rax)
    stage1_x64_jmp(buf, "__xgc_alloc_use_block")
    // no_split: unlink cur, keep its larger block size
    stage1_x64_asm_label(buf, "__xgc_alloc_no_split")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -48)
    stage1_x64_test_reg_reg(buf, r8, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_alloc_link_cur_prev")
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD, r9)
    stage1_x64_jmp(buf, "__xgc_alloc_cur_linked")
    stage1_x64_asm_label(buf, "__xgc_alloc_link_cur_prev")
    stage1_x64_mov_mem_reg(buf, r8, STAGE1_NATIVE_GC_HDR_NEXT_FREE, r9)
    stage1_x64_asm_label(buf, "__xgc_alloc_cur_linked")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -88, r11)
    // use_block: r10=block; write kind/mark/next_free
    stage1_x64_asm_label(buf, "__xgc_alloc_use_block")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -32)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_KIND, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_NEXT_FREE, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r10)
    stage1_x64_jmp(buf, "__xgc_alloc_zero_payload")
    // bump
    stage1_x64_asm_label(buf, "__xgc_alloc_bump")
    stage1_x64_mov_reg_mem(buf, r10, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_x64_mov_reg_mem(buf, r11, Stage1X64Reg.r_rbp, -40)
    stage1_x64_mov_reg_reg(buf, rax, r10)
    stage1_x64_add_reg_reg(buf, rax, r11)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_alloc_oom")
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_ARENA_LIMIT)
    stage1_x64_cmp_reg_reg(buf, rax, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_oom")
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR, rax)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_SIZE, r11)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -32)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_KIND, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_NEXT_FREE, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r10)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -88, r11)
    // zero payload+padding bytes (size - 32 is a multiple of 16)
    stage1_x64_asm_label(buf, "__xgc_alloc_zero_payload")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -56)
    stage1_x64_add_reg_imm32(buf, r8, STAGE1_NATIVE_GC_PAYLOAD_OFFSET)
    stage1_x64_mov_reg_mem(buf, r9, Stage1X64Reg.r_rbp, -56)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -88)
    stage1_x64_add_reg_reg(buf, r9, rcx)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_asm_label(buf, "__xgc_alloc_zero_loop")
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_alloc_zero_done")
    stage1_x64_mov_mem_reg(buf, r8, 0, rax)
    stage1_x64_add_reg_imm32(buf, r8, 8)
    stage1_x64_jmp(buf, "__xgc_alloc_zero_loop")
    stage1_x64_asm_label(buf, "__xgc_alloc_zero_done")
    // result = block + 32
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -56)
    stage1_x64_add_reg_imm32(buf, rax, STAGE1_NATIVE_GC_PAYLOAD_OFFSET)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -80, rax)
    // stats
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ALLOCATIONS)
    stage1_x64_add_reg_imm32(buf, r8, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ALLOCATIONS, r8)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES)
    stage1_x64_mov_reg_mem(buf, r9, Stage1X64Reg.r_rbp, -88)
    stage1_x64_add_reg_reg(buf, r8, r9)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES, r8)
    stage1_x64_xor_reg_reg(buf, r8, r8)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, r8)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -80)
    stage1_x64_jmp(buf, "__xgc_alloc_done")
    // error paths (state valid)
    stage1_x64_asm_label(buf, "__xgc_alloc_invalid")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    xgc_emit_set_error(buf, rdi, rax, r8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_alloc_done")
    stage1_x64_asm_label(buf, "__xgc_alloc_oom")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_OOM)
    xgc_emit_set_error(buf, rdi, rax, r8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_alloc_done")
    stage1_x64_asm_label(buf, "__xgc_alloc_corrupt")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_CORRUPT)
    xgc_emit_set_error(buf, rdi, rax, r8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_alloc_done")
    stage1_x64_asm_label(buf, "__xgc_alloc_no_state")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_asm_label(buf, "__xgc_alloc_done")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: alloc_string

function xgc_emit_core_alloc_string(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_ALLOC_STRING)
    xgc_emit_fn_begin(buf, 48)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    // payload = byte_len + 8 unless byte_len > MAX_PAYLOAD - 8
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    xgc_emit_mov_imm32(buf, r9, STAGE1_NATIVE_GC_MAX_PAYLOAD - 8)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_string_bad")
    stage1_x64_mov_reg_reg(buf, r9, r8)
    stage1_x64_add_reg_imm32(buf, r9, 8)
    stage1_x64_jmp(buf, "__xgc_alloc_string_call")
    stage1_x64_asm_label(buf, "__xgc_alloc_string_bad")
    xgc_emit_mov_imm32(buf, r9, STAGE1_NATIVE_GC_MAX_PAYLOAD + 1)
    stage1_x64_asm_label(buf, "__xgc_alloc_string_call")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, r9)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_reg(buf, rsi, r9)
    xgc_emit_mov_imm32(buf, rdx, STAGE1_NATIVE_GC_KIND_STRING)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_ALLOC)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_alloc_string_done")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    stage1_x64_mov_mem_reg(buf, rax, 0, r8)
    stage1_x64_asm_label(buf, "__xgc_alloc_string_done")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: alloc_count

function xgc_emit_core_alloc_count(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_ALLOC_COUNT)
    xgc_emit_fn_begin(buf, 48)
    // rdi=state, rsi=count, rdx=kind
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, rdx)
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    xgc_emit_mov_imm32(buf, r9, STAGE1_NATIVE_GC_MAX_COUNT_WORDS_REFS)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_alloc_count_bad")
    stage1_x64_imul_reg_reg_imm32(buf, r9, r8, 8)
    stage1_x64_jmp(buf, "__xgc_alloc_count_call")
    stage1_x64_asm_label(buf, "__xgc_alloc_count_bad")
    xgc_emit_mov_imm32(buf, r9, STAGE1_NATIVE_GC_MAX_PAYLOAD + 1)
    stage1_x64_asm_label(buf, "__xgc_alloc_count_call")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, r9)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_reg(buf, rsi, r9)
    stage1_x64_mov_reg_mem(buf, rdx, Stage1X64Reg.r_rbp, -32)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_ALLOC)
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: mark_candidate

function xgc_emit_core_mark_candidate(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_MARK_CANDIDATE)
    xgc_emit_fn_begin(buf, 16)
    // rdi=state (valid), rsi=candidate value, rdx=is_root (0/1)
    stage1_x64_test_reg_reg(buf, rsi, rsi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_mark_candidate_ok")
    stage1_x64_mov_reg_reg(buf, rax, rsi)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_mark_candidate_invalid")
    stage1_x64_mov_reg_reg(buf, r10, rsi)
    stage1_x64_sub_reg_imm32(buf, r10, STAGE1_NATIVE_GC_HEADER_SIZE)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_x64_mov_reg_mem(buf, r9, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_x64_cmp_reg_reg(buf, r10, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_mark_candidate_invalid")
    stage1_x64_cmp_reg_reg(buf, r10, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_mark_candidate_invalid")
    // size/kind validation
    stage1_x64_mov_reg_mem(buf, r11, r10, STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_x64_mov_reg_mem(buf, rax, r10, STAGE1_NATIVE_GC_HDR_KIND)
    stage1_x64_cmp_reg_imm32(buf, r11, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_mark_candidate_invalid")
    stage1_x64_mov_reg_reg(buf, rcx, r11)
    stage1_x64_and_reg_imm32(buf, rcx, 15)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_mark_candidate_invalid")
    stage1_x64_cmp_reg_imm32(buf, rax, 1)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_mark_candidate_invalid")
    stage1_x64_cmp_reg_imm32(buf, rax, 4)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_mark_candidate_invalid")
    stage1_x64_mov_reg_reg(buf, rcx, r10)
    stage1_x64_add_reg_reg(buf, rcx, r11)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_mark_candidate_invalid")
    stage1_x64_cmp_reg_reg(buf, rcx, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_mark_candidate_invalid")
    // already marked?
    stage1_x64_mov_reg_mem(buf, rcx, r10, STAGE1_NATIVE_GC_HDR_MARK)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_mark_candidate_ok")
    // mark = 1; stats_marked++
    xgc_emit_mov_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, r10, STAGE1_NATIVE_GC_HDR_MARK, rcx)
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, rcx)
    // push base if worklist has room
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_MARK_CAP)
    stage1_x64_cmp_reg_reg(buf, rcx, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_mark_candidate_overflow")
    stage1_x64_mov_reg_mem(buf, r9, rdi, STAGE1_NATIVE_GC_OFF_MARK_BASE)
    stage1_x64_mov_reg_reg(buf, rax, rcx)
    stage1_x64_imul_reg_reg_imm32(buf, rax, rax, 8)
    stage1_x64_add_reg_reg(buf, r9, rax)
    stage1_x64_mov_mem_reg(buf, r9, 0, r10)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rcx)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_mark_candidate_done")
    stage1_x64_asm_label(buf, "__xgc_mark_candidate_overflow")
    xgc_emit_mov_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rcx)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_jmp(buf, "__xgc_mark_candidate_done")
    stage1_x64_asm_label(buf, "__xgc_mark_candidate_invalid")
    stage1_x64_test_reg_reg(buf, rdx, rdx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_mark_candidate_invalid_ref")
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS, rcx)
    stage1_x64_jmp(buf, "__xgc_mark_candidate_ok")
    stage1_x64_asm_label(buf, "__xgc_mark_candidate_invalid_ref")
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS, rcx)
    stage1_x64_asm_label(buf, "__xgc_mark_candidate_ok")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_asm_label(buf, "__xgc_mark_candidate_done")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: mark_loop

function xgc_emit_core_mark_loop(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_MARK_LOOP)
    xgc_emit_fn_begin(buf, 64)
    // locals: -24 base, -32 ptr, -40 end
    stage1_x64_asm_label(buf, "__xgc_mark_loop_top")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_mark_loop_done")
    stage1_x64_sub_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rcx)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_MARK_BASE)
    stage1_x64_mov_reg_reg(buf, rax, rcx)
    stage1_x64_imul_reg_reg_imm32(buf, rax, rax, 8)
    stage1_x64_add_reg_reg(buf, r8, rax)
    stage1_x64_mov_reg_mem(buf, r10, r8, 0)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, r10)
    // trace only KIND_REFS
    stage1_x64_mov_reg_mem(buf, rax, r10, STAGE1_NATIVE_GC_HDR_KIND)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_KIND_REFS)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_mark_loop_top")
    // ptr = base + 32; end = base + size
    stage1_x64_mov_reg_reg(buf, r8, r10)
    stage1_x64_add_reg_imm32(buf, r8, STAGE1_NATIVE_GC_PAYLOAD_OFFSET)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, r8)
    stage1_x64_mov_reg_mem(buf, r9, r10, STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_x64_add_reg_reg(buf, r10, r9)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, r10)
    stage1_x64_asm_label(buf, "__xgc_mark_loop_ref")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -32)
    stage1_x64_mov_reg_mem(buf, r9, Stage1X64Reg.r_rbp, -40)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_mark_loop_top")
    stage1_x64_mov_reg_mem(buf, rsi, r8, 0)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_xor_reg_reg(buf, rdx, rdx)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_MARK_CANDIDATE)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_mark_loop_return")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -32)
    stage1_x64_add_reg_imm32(buf, r8, 8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, r8)
    stage1_x64_jmp(buf, "__xgc_mark_loop_ref")
    stage1_x64_asm_label(buf, "__xgc_mark_loop_done")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_asm_label(buf, "__xgc_mark_loop_return")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: scan_frame

function xgc_emit_core_scan_frame(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_SCAN_FRAME)
    xgc_emit_fn_begin(buf, 96)
    // rdi=state, rsi=rbp, rdx=offsets_ptr, rcx=count
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, rdx)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rcx)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_scan_frame_ok")
    stage1_x64_test_reg_reg(buf, rsi, rsi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_scan_frame_invalid")
    stage1_x64_test_reg_reg(buf, rdx, rdx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_scan_frame_invalid")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rax)
    stage1_x64_asm_label(buf, "__xgc_scan_frame_loop")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -48)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -40)
    stage1_x64_cmp_reg_reg(buf, rax, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_scan_frame_ok")
    // offsets_ptr + index*8
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -32)
    stage1_x64_mov_reg_reg(buf, r9, rax)
    stage1_x64_imul_reg_reg_imm32(buf, r9, r9, 8)
    stage1_x64_add_reg_reg(buf, r8, r9)
    stage1_x64_mov_reg_mem(buf, r10, r8, 0)
    // offset must be negative and >= -1048576
    stage1_x64_test_reg_reg(buf, r10, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ns, "__xgc_scan_frame_invalid_offset")
    stage1_x64_cmp_reg_imm32(buf, r10, STAGE1_NATIVE_GC_MAX_ROOT_OFFSET)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_l, "__xgc_scan_frame_invalid_offset")
    // slot_addr = rbp + offset; value = [slot_addr]
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    stage1_x64_add_reg_reg(buf, r8, r10)
    stage1_x64_mov_reg_mem(buf, rsi, r8, 0)
    // roots_scanned++
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED, rcx)
    xgc_emit_mov_imm32(buf, rdx, 1)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_MARK_CANDIDATE)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_scan_frame_return")
    stage1_x64_jmp(buf, "__xgc_scan_frame_next")
    stage1_x64_asm_label(buf, "__xgc_scan_frame_invalid_offset")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS, rcx)
    stage1_x64_asm_label(buf, "__xgc_scan_frame_next")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -48)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rax)
    stage1_x64_jmp(buf, "__xgc_scan_frame_loop")
    stage1_x64_asm_label(buf, "__xgc_scan_frame_ok")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_scan_frame_return")
    stage1_x64_asm_label(buf, "__xgc_scan_frame_invalid")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_scan_frame_return")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: clear_marks

function xgc_emit_core_clear_marks(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    xgc_emit_fn_begin(buf, 64)
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_clear_marks_invalid_state")
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_clear_marks_invalid_state")
    // arena bounds: base aligned, base <= cursor <= limit
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_x64_mov_reg_mem(buf, r9, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_x64_mov_reg_mem(buf, r10, rdi, STAGE1_NATIVE_GC_OFF_ARENA_LIMIT)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_clear_marks_corrupt")
    stage1_x64_cmp_reg_reg(buf, r9, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_clear_marks_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r8)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_clear_marks_corrupt")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, r8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, r9)
    stage1_x64_asm_label(buf, "__xgc_clear_marks_loop")
    stage1_x64_mov_reg_mem(buf, r11, Stage1X64Reg.r_rbp, -24)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_reg(buf, r11, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_clear_marks_ok")
    stage1_x64_mov_reg_mem(buf, r8, r11, STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_x64_mov_reg_mem(buf, r9, r11, STAGE1_NATIVE_GC_HDR_KIND)
    stage1_x64_cmp_reg_imm32(buf, r8, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_clear_marks_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r8)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_clear_marks_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r11)
    stage1_x64_add_reg_reg(buf, rax, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_clear_marks_corrupt")
    stage1_x64_cmp_reg_reg(buf, rax, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_clear_marks_corrupt")
    stage1_x64_test_reg_reg(buf, r9, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_clear_marks_skip")
    stage1_x64_xor_reg_reg(buf, rdx, rdx)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_MARK, rdx)
    stage1_x64_asm_label(buf, "__xgc_clear_marks_skip")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rax)
    stage1_x64_jmp(buf, "__xgc_clear_marks_loop")
    stage1_x64_asm_label(buf, "__xgc_clear_marks_ok")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_jmp(buf, "__xgc_clear_marks_return")
    stage1_x64_asm_label(buf, "__xgc_clear_marks_corrupt")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_CORRUPT)
    xgc_emit_set_error(buf, rdi, rax, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_CORRUPT)
    stage1_x64_jmp(buf, "__xgc_clear_marks_return")
    stage1_x64_asm_label(buf, "__xgc_clear_marks_invalid_state")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_clear_marks_return")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: sweep

function xgc_emit_core_sweep(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_SWEEP)
    xgc_emit_fn_begin(buf, 112)
    // locals: -24 p, -32 cursor, -40 live, -48 live_bytes, -56 reclaimed,
    //         -64 size, -72 kind, -80 mark, -88 newp
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_sweep_invalid_state")
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_sweep_invalid_state")
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_x64_mov_reg_mem(buf, r9, rdi, STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_x64_mov_reg_mem(buf, r10, rdi, STAGE1_NATIVE_GC_OFF_ARENA_LIMIT)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_sweep_corrupt")
    stage1_x64_cmp_reg_reg(buf, r9, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_sweep_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r8)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_sweep_corrupt")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, r8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, r9)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, rax)
    stage1_x64_asm_label(buf, "__xgc_sweep_loop")
    stage1_x64_mov_reg_mem(buf, r11, Stage1X64Reg.r_rbp, -24)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_reg(buf, r11, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_sweep_done")
    stage1_x64_mov_reg_mem(buf, r8, r11, STAGE1_NATIVE_GC_HDR_SIZE)
    stage1_x64_mov_reg_mem(buf, r9, r11, STAGE1_NATIVE_GC_HDR_KIND)
    stage1_x64_mov_reg_mem(buf, r10, r11, STAGE1_NATIVE_GC_HDR_MARK)
    stage1_x64_cmp_reg_imm32(buf, r8, 32)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_sweep_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r8)
    stage1_x64_and_reg_imm32(buf, rax, 15)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_sweep_corrupt")
    stage1_x64_cmp_reg_imm32(buf, r9, STAGE1_NATIVE_GC_KIND_STRING)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_sweep_corrupt")
    stage1_x64_mov_reg_reg(buf, rax, r11)
    stage1_x64_add_reg_reg(buf, rax, r8)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_sweep_corrupt")
    stage1_x64_cmp_reg_reg(buf, rax, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_sweep_corrupt")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -64, r8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -72, r9)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -80, r10)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -88, rax)
    stage1_x64_test_reg_reg(buf, r9, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_sweep_free_block")
    stage1_x64_test_reg_reg(buf, r10, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_sweep_dead")
    // live: clear mark, live++, live_bytes += size
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -48)
    stage1_x64_add_reg_reg(buf, rax, r8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rax)
    stage1_x64_jmp(buf, "__xgc_sweep_advance")
    stage1_x64_asm_label(buf, "__xgc_sweep_free_block")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_jmp(buf, "__xgc_sweep_advance")
    stage1_x64_asm_label(buf, "__xgc_sweep_dead")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_KIND, rax)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_MARK, rax)
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD)
    stage1_x64_mov_mem_reg(buf, r11, STAGE1_NATIVE_GC_HDR_NEXT_FREE, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_FREE_HEAD, r11)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -56)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, rax)
    stage1_x64_asm_label(buf, "__xgc_sweep_advance")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -88)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rax)
    stage1_x64_jmp(buf, "__xgc_sweep_loop")
    stage1_x64_asm_label(buf, "__xgc_sweep_done")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_LIVE_OBJECTS, rax)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -48)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_LIVE_BYTES, rax)
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_STATS_RECLAIMED)
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -56)
    stage1_x64_add_reg_reg(buf, rax, r8)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_RECLAIMED, rax)
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_STATS_COLLECTIONS)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_COLLECTIONS, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_sweep_return")
    stage1_x64_asm_label(buf, "__xgc_sweep_corrupt")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_CORRUPT)
    xgc_emit_set_error(buf, rdi, rax, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_CORRUPT)
    stage1_x64_jmp(buf, "__xgc_sweep_return")
    stage1_x64_asm_label(buf, "__xgc_sweep_invalid_state")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_sweep_return")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: collect

function xgc_emit_core_collect(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_COLLECT)
    xgc_emit_fn_begin(buf, 128)
    // rdi=state, rsi=frames_ptr, rdx=frame_count
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, rdx)
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_invalid_state")
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_collect_invalid_state")
    // frames validation
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -32)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_frames_ok")
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -24)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_invalid_arg")
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAX_FRAMES)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_collect_invalid_arg")
    stage1_x64_asm_label(buf, "__xgc_collect_frames_ok")
    // clear marks first (validates heap, resets worklist)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_collect_return")
    // reset per-collection counters
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_asm_label(buf, "__xgc_collect_frame_loop")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_reg(buf, rax, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_collect_frames_done")
    // frame_ptr = frames_ptr + index*24
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    stage1_x64_mov_reg_reg(buf, r9, rax)
    stage1_x64_imul_reg_reg_imm32(buf, r9, r9, 24)
    stage1_x64_add_reg_reg(buf, r8, r9)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, r8)
    stage1_x64_mov_reg_mem(buf, r9, r8, 0)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r9)
    stage1_x64_mov_reg_mem(buf, r10, r8, 8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -64, r10)
    stage1_x64_mov_reg_mem(buf, r11, r8, 16)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -72, r11)
    stage1_x64_test_reg_reg(buf, r11, r11)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_next_frame")
    stage1_x64_test_reg_reg(buf, r9, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_abort_invalid")
    stage1_x64_test_reg_reg(buf, r10, r10)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_abort_invalid")
    stage1_x64_cmp_reg_imm32(buf, r11, STAGE1_NATIVE_GC_MAX_ROOTS_PER_FRAME)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_collect_abort_invalid")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rsi, Stage1X64Reg.r_rbp, -56)
    stage1_x64_mov_reg_mem(buf, rdx, Stage1X64Reg.r_rbp, -64)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -72)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_SCAN_FRAME)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_collect_abort_from_rax")
    stage1_x64_asm_label(buf, "__xgc_collect_next_frame")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_jmp(buf, "__xgc_collect_frame_loop")
    stage1_x64_asm_label(buf, "__xgc_collect_frames_done")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_MARK_LOOP)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_collect_abort_from_rax")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_SWEEP)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_collect_return")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_collect_return")
    // abort with status in rax (1 or 3 or 4)
    stage1_x64_asm_label(buf, "__xgc_collect_abort_from_rax")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -80, rax)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_collect_abort_overflow")
    stage1_x64_jmp(buf, "__xgc_collect_abort_status")
    stage1_x64_asm_label(buf, "__xgc_collect_abort_invalid")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -80, rax)
    stage1_x64_asm_label(buf, "__xgc_collect_abort_status")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -80)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_x64_add_reg_imm32(buf, r8, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS, r8)
    stage1_x64_xor_reg_reg(buf, r8, r8)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, r8)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -80)
    stage1_x64_jmp(buf, "__xgc_collect_return")
    stage1_x64_asm_label(buf, "__xgc_collect_abort_overflow")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, rax)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_x64_add_reg_imm32(buf, r8, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_jmp(buf, "__xgc_collect_return")
    stage1_x64_asm_label(buf, "__xgc_collect_invalid_arg")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    xgc_emit_set_error(buf, rdi, rax, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_jmp(buf, "__xgc_collect_return")
    stage1_x64_asm_label(buf, "__xgc_collect_invalid_state")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_collect_return")
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- core: collect_frame

function xgc_emit_core_collect_frame(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_COLLECT_FRAME)
    xgc_emit_fn_begin(buf, 64)
    // rdi=state, rsi=rbp, rdx=offsets_ptr, rcx=count
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rdx)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, Stage1X64Reg.r_rcx)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_lea_reg_mem(buf, rsi, Stage1X64Reg.r_rbp, -48)
    xgc_emit_mov_imm32(buf, rdx, 1)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_COLLECT)
    xgc_emit_fn_end(buf)
}

// ---------------------------------------------------------------- public wrappers

function xgc_emit_sysv_wrapper_body(mutable buf: Stage1X64Asm, core: string) {
    stage1_x64_jmp(buf, core)
}

function xgc_emit_win64_wrapper_body(mutable buf: Stage1X64Asm, core: string, nargs: integer) {
    let rdi = Stage1X64Reg.r_rdi
    let rsi = Stage1X64Reg.r_rsi
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    stage1_x64_push(buf, rdi)
    stage1_x64_push(buf, rsi)
    stage1_x64_sub_rsp(buf, 8)
    stage1_x64_mov_reg_reg(buf, rdi, rcx)
    if nargs >= 2 then {
        stage1_x64_mov_reg_reg(buf, rsi, rdx)
    }
    if nargs >= 3 then {
        stage1_x64_mov_reg_reg(buf, rdx, r8)
    }
    if nargs >= 4 then {
        stage1_x64_mov_reg_reg(buf, rcx, r9)
    }
    if nargs >= 5 then {
        stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rsp, 64)
    }
    stage1_x64_call_label(buf, core)
    stage1_x64_add_reg_imm32(buf, Stage1X64Reg.r_rsp, 8)
    stage1_x64_pop(buf, rsi)
    stage1_x64_pop(buf, rdi)
    stage1_x64_ret(buf)
}

function xgc_emit_kind_wrapper_body(mutable buf: Stage1X64Asm, target: Stage1NativeGcTarget, core: string, kind: integer) {
    let rdi = Stage1X64Reg.r_rdi
    let rsi = Stage1X64Reg.r_rsi
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    when target is {
        Stage1NativeGcTarget.gt_linux => {
            xgc_emit_mov_imm32(buf, rdx, kind)
            stage1_x64_jmp(buf, core)
        }
        Stage1NativeGcTarget.gt_windows => {
            stage1_x64_push(buf, rdi)
            stage1_x64_push(buf, rsi)
            stage1_x64_sub_rsp(buf, 8)
            stage1_x64_mov_reg_reg(buf, rdi, rcx)
            stage1_x64_mov_reg_reg(buf, rsi, rdx)
            xgc_emit_mov_imm32(buf, rdx, kind)
            stage1_x64_call_label(buf, core)
            stage1_x64_add_reg_imm32(buf, Stage1X64Reg.r_rsp, 8)
            stage1_x64_pop(buf, rsi)
            stage1_x64_pop(buf, rdi)
            stage1_x64_ret(buf)
        }
    }
}

function xgc_emit_public_wrapper(
    mutable buf: Stage1X64Asm,
    target: Stage1NativeGcTarget,
    core: string,
    nargs: integer) {
    when target is {
        Stage1NativeGcTarget.gt_linux => { xgc_emit_sysv_wrapper_body(buf, core) }
        Stage1NativeGcTarget.gt_windows => { xgc_emit_win64_wrapper_body(buf, core, nargs) }
    }
}

function xgc_emit_public_kind_wrapper(
    mutable buf: Stage1X64Asm,
    target: Stage1NativeGcTarget,
    core: string,
    kind: integer) {
    xgc_emit_kind_wrapper_body(buf, target, core, kind)
}

function stage1_native_gc_emit_into(mutable buf: Stage1X64Asm, target: Stage1NativeGcTarget) -> Stage1NativeGcEmitResult {
    xgc_emit_core_init(buf)
    xgc_emit_core_alloc(buf)
    xgc_emit_core_alloc_string(buf)
    xgc_emit_core_alloc_count(buf)
    xgc_emit_core_mark_candidate(buf)
    xgc_emit_core_mark_loop(buf)
    xgc_emit_core_scan_frame(buf)
    xgc_emit_core_clear_marks(buf)
    xgc_emit_core_sweep(buf)
    xgc_emit_core_collect(buf)
    xgc_emit_core_collect_frame(buf)
    let mutable entries: [Stage1NativeGcEntry] = []
    // xgc_init(state, arena_base, arena_size, mark_base, mark_cap)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_INIT)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_INIT, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_INIT, 5)
    // xgc_alloc(state, payload_bytes, kind)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_ALLOC)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_ALLOC, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_ALLOC, 3)
    // xgc_alloc_bytes(state, payload_bytes)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_ALLOC_BYTES)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_ALLOC_BYTES, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_kind_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_ALLOC, STAGE1_NATIVE_GC_KIND_BYTES)
    // xgc_alloc_words(state, count)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_ALLOC_WORDS)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_ALLOC_WORDS, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_kind_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_ALLOC_COUNT, STAGE1_NATIVE_GC_KIND_WORDS)
    // xgc_alloc_refs(state, count)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_ALLOC_REFS)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_ALLOC_REFS, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_kind_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_ALLOC_COUNT, STAGE1_NATIVE_GC_KIND_REFS)
    // xgc_alloc_string(state, byte_len)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_ALLOC_STRING)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_ALLOC_STRING, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_ALLOC_STRING, 2)
    // xgc_collect(state, frames_ptr, frame_count)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_COLLECT)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_COLLECT, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_COLLECT, 3)
    // xgc_collect_frame(state, rbp, offsets_ptr, offsets_count)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_COLLECT_FRAME)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_COLLECT_FRAME, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_COLLECT_FRAME, 4)
    // xgc_clear_marks(state)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_CLEAR_MARKS)
    entries.push(Stage1NativeGcEntry(ge_name: STAGE1_NATIVE_GC_SYM_CLEAR_MARKS, ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS, 1)
    let mutable relocs: [Stage1NativeGcReloc] = []
    return Stage1NativeGcEmitResult(ger_entries: entries, ger_relocations: relocs)
}

function stage1_native_gc_build_result(target: Stage1NativeGcTarget) -> Result<Stage1NativeGcImage, Stage1NativeGcError> {
    let mutable buf = stage1_x64_asm_new()
    let emitted = stage1_native_gc_emit_into(buf, target)
    when stage1_x64_asm_finish(buf) is {
        Result.ok(value: code) => {
            return Result.ok(value: Stage1NativeGcImage(
                gi_target: target,
                gi_code: code,
                gi_entries: emitted.ger_entries,
                gi_relocations: emitted.ger_relocations,
                gi_state_size: STAGE1_NATIVE_GC_STATE_SIZE,
                gi_header_size: STAGE1_NATIVE_GC_HEADER_SIZE,
                gi_payload_offset: STAGE1_NATIVE_GC_PAYLOAD_OFFSET,
                gi_frame_size: STAGE1_NATIVE_GC_FRAME_SIZE))
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeGcError(
                message: "stage1_native_gc: assembler error: " + e.message))
        }
    }
    return Result.error(problem: Stage1NativeGcError(message: "stage1_native_gc: unreachable"))
}

function stage1_native_gc_build(target: Stage1NativeGcTarget) -> Stage1NativeGcImage {
    when stage1_native_gc_build_result(target) is {
        Result.ok(value: image) => { return image }
        Result.error(problem: e) => {
            throw Stage1NativeGcError(message: e.message)
        }
    }
    let empty: [integer] = []
    return Stage1NativeGcImage(
        gi_target: target,
        gi_code: empty,
        gi_entries: [],
        gi_relocations: [],
        gi_state_size: STAGE1_NATIVE_GC_STATE_SIZE,
        gi_header_size: STAGE1_NATIVE_GC_HEADER_SIZE,
        gi_payload_offset: STAGE1_NATIVE_GC_PAYLOAD_OFFSET,
        gi_frame_size: STAGE1_NATIVE_GC_FRAME_SIZE)
}

// ---------------------------------------------------------------- core: collect_ranges

// Conservative range-root collection: like `xgc_collect`, but instead of
// 24-byte frame descriptors it scans `range_count` 16-byte { lo; hi }
// descriptors, treating every 8-byte word in the half-open range [lo, hi)
// (aligned inward: lo rounded up, hi rounded down) as a root candidate.
// Candidates go through the same strict validation as frame roots (aligned,
// header base inside [arena_base, arena_cursor), valid size/kind/bounds);
// null is skipped silently and anything else invalid is counted in
// `stats_invalid_roots` without dereferencing.  Per-collection stats
// (marked/roots_scanned/invalid_roots/invalid_refs) are reset, marks are
// cleared first, marking is iterative via the shared mark loop, and sweep
// runs only when marking completed without worklist overflow.  Status codes
// and abort behavior match `xgc_collect`.
function xgc_emit_core_collect_ranges(mutable buf: Stage1X64Asm) {
    let rax = Stage1X64Reg.r_rax
    let rcx = Stage1X64Reg.r_rcx
    let rdx = Stage1X64Reg.r_rdx
    let rsi = Stage1X64Reg.r_rsi
    let rdi = Stage1X64Reg.r_rdi
    let r8 = Stage1X64Reg.r_r8
    let r9 = Stage1X64Reg.r_r9
    let r10 = Stage1X64Reg.r_r10
    let r11 = Stage1X64Reg.r_r11
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_CORE_COLLECT_RANGES)
    xgc_emit_fn_begin(buf, 96)
    // locals: -24 ranges_ptr, -32 range_count, -40 index, -48 p, -56 end,
    //         -64 abort status
    // rdi=state, rsi=ranges_ptr, rdx=range_count
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -24, rsi)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -32, rdx)
    stage1_x64_test_reg_reg(buf, rdi, rdi)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_ranges_invalid_state")
    stage1_x64_mov_reg_mem(buf, rax, rdi, STAGE1_NATIVE_GC_OFF_MAGIC)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAGIC)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_ranges_invalid_state")
    // range_count <= MAX_RANGES; nonzero count requires a non-null pointer
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_MAX_RANGES)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_a, "__xgc_ranges_invalid_arg")
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_ranges_args_ok")
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -24)
    stage1_x64_test_reg_reg(buf, rcx, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_ranges_invalid_arg")
    stage1_x64_asm_label(buf, "__xgc_ranges_args_ok")
    // clear marks first (validates heap, resets worklist)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_ranges_return")
    // reset per-collection counters
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_ROOTS, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_INVALID_REFS, rax)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_asm_label(buf, "__xgc_ranges_loop")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_mov_reg_mem(buf, rcx, Stage1X64Reg.r_rbp, -32)
    stage1_x64_cmp_reg_reg(buf, rax, rcx)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_ranges_done")
    // range_ptr = ranges_ptr + index * 16
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -24)
    stage1_x64_mov_reg_reg(buf, r9, rax)
    stage1_x64_imul_reg_reg_imm32(buf, r9, r9, 16)
    stage1_x64_add_reg_reg(buf, r8, r9)
    // lo = [range+0], hi = [range+8]
    stage1_x64_mov_reg_mem(buf, r10, r8, 0)
    stage1_x64_mov_reg_mem(buf, r11, r8, 8)
    // lo = (lo + 7) & -8; carry -> skip range
    stage1_x64_add_reg_imm32(buf, r10, 7)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_b, "__xgc_ranges_next")
    stage1_x64_and_reg_imm32(buf, r10, -8)
    // end = hi & -8
    stage1_x64_and_reg_imm32(buf, r11, -8)
    // empty range -> skip
    stage1_x64_cmp_reg_reg(buf, r10, r11)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_ranges_next")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, r10)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -56, r11)
    stage1_x64_asm_label(buf, "__xgc_ranges_slot")
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -48)
    stage1_x64_mov_reg_mem(buf, r9, Stage1X64Reg.r_rbp, -56)
    stage1_x64_cmp_reg_reg(buf, r8, r9)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ae, "__xgc_ranges_next")
    stage1_x64_mov_reg_mem(buf, rsi, r8, 0)
    // roots_scanned++
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rcx, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED)
    stage1_x64_add_reg_imm32(buf, rcx, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ROOTS_SCANNED, rcx)
    xgc_emit_mov_imm32(buf, rdx, 1)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_MARK_CANDIDATE)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_ranges_abort_from_rax")
    // p += 8
    stage1_x64_mov_reg_mem(buf, r8, Stage1X64Reg.r_rbp, -48)
    stage1_x64_add_reg_imm32(buf, r8, 8)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -48, r8)
    stage1_x64_jmp(buf, "__xgc_ranges_slot")
    stage1_x64_asm_label(buf, "__xgc_ranges_next")
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -40)
    stage1_x64_add_reg_imm32(buf, rax, 1)
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -40, rax)
    stage1_x64_jmp(buf, "__xgc_ranges_loop")
    stage1_x64_asm_label(buf, "__xgc_ranges_done")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_MARK_LOOP)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_ranges_abort_from_rax")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_SWEEP)
    stage1_x64_test_reg_reg(buf, rax, rax)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, "__xgc_ranges_return")
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_jmp(buf, "__xgc_ranges_return")
    // abort with status in rax (3 mark overflow, or other nonzero)
    stage1_x64_asm_label(buf, "__xgc_ranges_abort_from_rax")
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -64, rax)
    stage1_x64_cmp_reg_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_jcc(buf, Stage1X64Cc.cc_e, "__xgc_ranges_abort_overflow")
    stage1_x64_jmp(buf, "__xgc_ranges_abort_status")
    stage1_x64_asm_label(buf, "__xgc_ranges_abort_status")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -64)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_x64_add_reg_imm32(buf, r8, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS, r8)
    stage1_x64_xor_reg_reg(buf, r8, r8)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, r8)
    stage1_x64_mov_reg_mem(buf, rax, Stage1X64Reg.r_rbp, -64)
    stage1_x64_jmp(buf, "__xgc_ranges_return")
    stage1_x64_asm_label(buf, "__xgc_ranges_abort_overflow")
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_call_label(buf, STAGE1_NATIVE_GC_CORE_CLEAR_MARKS)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    stage1_x64_xor_reg_reg(buf, rax, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_TOP, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_MARK_OVERFLOW, rax)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_MARKED, rax)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_LAST_ERROR, rax)
    stage1_x64_mov_reg_mem(buf, r8, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS)
    stage1_x64_add_reg_imm32(buf, r8, 1)
    stage1_x64_mov_mem_reg(buf, rdi, STAGE1_NATIVE_GC_OFF_STATS_ERRORS, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_MARK_OVERFLOW)
    stage1_x64_jmp(buf, "__xgc_ranges_return")
    stage1_x64_asm_label(buf, "__xgc_ranges_invalid_arg")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_mov_reg_mem(buf, rdi, Stage1X64Reg.r_rbp, -8)
    xgc_emit_set_error(buf, rdi, rax, r8)
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_jmp(buf, "__xgc_ranges_return")
    stage1_x64_asm_label(buf, "__xgc_ranges_invalid_state")
    xgc_emit_mov_imm32(buf, rax, STAGE1_NATIVE_GC_STATUS_INVALID)
    stage1_x64_asm_label(buf, "__xgc_ranges_return")
    xgc_emit_fn_end(buf)
}

// Emits the original nine-symbol image plus the appended conservative
// range-root collector (`xgc_collect_ranges`).  Existing entry offsets and the
// original code bytes are unchanged; the new entry is appended at the end.
function stage1_native_gc_emit_into_ranges(mutable buf: Stage1X64Asm, target: Stage1NativeGcTarget) -> Stage1NativeGcEmitResult {
    let base = stage1_native_gc_emit_into(buf, target)
    let mutable entries: [Stage1NativeGcEntry] = []
    let mutable i = 0
    while i < base.ger_entries.length() {
        entries.push(base.ger_entries[i])
        i += 1
    }
    xgc_emit_core_collect_ranges(buf)
    stage1_x64_asm_label(buf, STAGE1_NATIVE_GC_SYM_COLLECT_RANGES)
    entries.push(Stage1NativeGcEntry(
        ge_name: STAGE1_NATIVE_GC_SYM_COLLECT_RANGES,
        ge_offset: stage1_x64_asm_length(buf)))
    xgc_emit_public_wrapper(buf, target, STAGE1_NATIVE_GC_CORE_COLLECT_RANGES, 3)
    let mutable relocs: [Stage1NativeGcReloc] = []
    return Stage1NativeGcEmitResult(ger_entries: entries, ger_relocations: relocs)
}

function stage1_native_gc_build_result_with_ranges(target: Stage1NativeGcTarget) -> Result<Stage1NativeGcImage, Stage1NativeGcError> {
    let mutable buf = stage1_x64_asm_new()
    let emitted = stage1_native_gc_emit_into_ranges(buf, target)
    when stage1_x64_asm_finish(buf) is {
        Result.ok(value: code) => {
            return Result.ok(value: Stage1NativeGcImage(
                gi_target: target,
                gi_code: code,
                gi_entries: emitted.ger_entries,
                gi_relocations: emitted.ger_relocations,
                gi_state_size: STAGE1_NATIVE_GC_STATE_SIZE,
                gi_header_size: STAGE1_NATIVE_GC_HEADER_SIZE,
                gi_payload_offset: STAGE1_NATIVE_GC_PAYLOAD_OFFSET,
                gi_frame_size: STAGE1_NATIVE_GC_FRAME_SIZE))
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeGcError(
                message: "stage1_native_gc: assembler error: " + e.message))
        }
    }
    return Result.error(problem: Stage1NativeGcError(message: "stage1_native_gc: unreachable"))
}
