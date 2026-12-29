// X stage1 runtime-core pure-X memory primitives prototype (module stage1_xrt_mem)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X model of the ten
// `_runtime_mem_*` C runtime primitives (alloc/free/read/write and the
// cstr/wstr helpers).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_mem_smoke.x`.  It does not replace any C symbol
// or change the compiler/runtime.
//
// Design constraints:
//   - Pure X source only; imports `bytes` (the stdlib Bytes boundary type used
//     by read/write to match the runtime's Bytes contract) and `stage1_xrt`
//     (Stage1XrtError, list-backed buffers, and UTF-8 helpers).  No third-party
//     dependencies and no `_runtime_mem_*` calls; the allocation table and
//     payload bytes are ordinary X lists/records.
//   - Deterministic: no clocks, randomness, hash maps, locale, or thread state.
//   - No panics: invalid sizes, invalid addresses, invalid frees, modeled OOM,
//     and malformed cstr/wstr data return Result.error with deterministic
//     messages (the C runtime panics or has undefined behavior instead).
//
// Runtime mapping table (all entries wired through the pure-X runtime assembly, Round 3):
//
//   C runtime primitive                     pure-X replacement
//   --------------------------------------  ------------------------------------------
//   _runtime_mem_alloc(size)                stage1_xrt_mem.alloc(space, size)
//   _runtime_mem_free(ptr)                  stage1_xrt_mem.free(space, ptr)
//   _runtime_mem_read(ptr, len)             stage1_xrt_mem.read(space, ptr, len)
//   _runtime_mem_write(ptr, bytes)          stage1_xrt_mem.write(space, ptr, bytes)
//   _runtime_mem_read_cstr(ptr)             stage1_xrt_mem.read_cstr(space, ptr)
//   _runtime_mem_read_wstr(ptr)             stage1_xrt_mem.read_wstr(space, ptr)
//   _runtime_mem_write_cstr(ptr, text)      stage1_xrt_mem.write_cstr(space, ptr, text)
//   _runtime_mem_write_wstr(ptr, text)      stage1_xrt_mem.write_wstr(space, ptr, text)
//   _runtime_mem_alloc_wstr(text)           stage1_xrt_mem.alloc_wstr(space, text)
//   _runtime_mem_alloc_cstr(text)           stage1_xrt_mem.alloc_cstr(space, text)
//
// Semantics summary (matched from compiler/lib/runtime_source.ml
// x_builtin_mem_* and compiler/stage1/src/stage1_runtime_c.x):
//   alloc(size)          size must be 0..1073741824 (1 GiB); memory is
//                        zero-initialized; returns an integer address (0 is
//                        reserved for NULL and is never returned).  The C
//                        runtime uses calloc(1, size ? size : 1), so size 0
//                        reserves one accessible zero byte; this model matches
//                        that (allocation accessible size is max(size, 1)).
//   free(ptr)            ptr == 0 (NULL) is a no-op; otherwise frees the live
//                        allocation whose base is exactly ptr.
//   read(ptr, len)       len must be 0..1 GiB; ptr == 0 or len == 0 yields an
//                        empty Bytes value; otherwise returns a fresh Bytes
//                        copy of len bytes starting at ptr.
//   write(ptr, bytes)    ptr == 0 returns 0; otherwise copies the bytes at ptr
//                        and returns the byte count (0 for an empty Bytes).
//   read_cstr(ptr)       ptr == 0 yields ""; otherwise reads UTF-8 bytes up to
//                        the first NUL byte and returns a string.
//   read_wstr(ptr)       ptr == 0 yields ""; otherwise reads little-endian
//                        UTF-16 code units up to the first 0x0000 unit, decodes
//                        surrogate pairs, maps lone surrogates to U+FFFD, and
//                        returns a UTF-8 string.
//   write_cstr(ptr, s)   ptr == 0 returns 0; otherwise writes the UTF-8 bytes
//                        of s plus a NUL terminator and returns len + 1.
//   write_wstr(ptr, s)   ptr == 0 returns 0; otherwise writes UTF-16LE code
//                        units of s plus a 0x0000 terminator and returns
//                        (units + 1) * 2 bytes.  As in the C runtime (which
//                        uses strlen on the copied string), conversion stops at
//                        an embedded U+0000 scalar.
//   alloc_cstr(s)        allocates UTF-8 bytes of s plus a NUL terminator
//                        (size = byte_len + 1) and returns the address.
//   alloc_wstr(s)        allocates UTF-16LE code units of s plus a 0x0000
//                        terminator (size = (units + 1) * 2) and returns the
//                        address; conversion stops at an embedded U+0000.
//
// Modeled flat address space (simulation on X data structures, NOT machine
// memory):
//   - `Stage1XrtMemSpace` holds an ordered allocation table plus deterministic
//     counters.  Address 0 is NULL.  Real (non-null) addresses are positive
//     byte addresses starting at ADDR_BASE (65536), aligned to ALIGN (16)
//     bytes, with a GUARD (16) byte unmapped redzone after every allocation
//     block.  Addresses are ordinary X integers, so callers can do pointer
//     arithmetic exactly like the runtime: `base + offset`.
//   - Each `Stage1XrtMemAllocation` entry has a diagnostic `id` (monotonic
//     allocation sequence number, not the public handle), `base` address,
//     `capacity` (aligned address span in bytes), `size` (accessible logical
//     byte count, always >= 1), `live` flag, and `data` (`[integer]` list of
//     byte values 0..255, length == size while live and empty while free).
//     The public handle is the base address; `id` is only exposed through
//     allocation_info/table inspection.
//   - Allocations are looked up by address against `[base, base + capacity)`
//     in table order.  Read/write/cstr/wstr bounds are checked against the
//     allocation's logical `size`, so alignment padding between `size` and
//     `capacity` is unmapped for data access.  The guard gap after each block
//     makes a one-past-the-end pointer fail as "not in any allocation".
//   - On free, the entry is marked not live and its data list is cleared; the
//     entry stays in the table (tombstone) so double free and stale-address
//     diagnostics are deterministic.  Allocation first scans the table for
//     the lowest-base free entry whose capacity is at least the aligned
//     request (first-fit reuse; the entry keeps its original capacity, so a
//     larger freed block can serve a smaller request with internal
//     fragmentation).  If no free entry fits, the bump pointer `next_addr`
//     appends a new entry at the end of the address space.
//   - Zero initialization: every successful alloc (fresh or reused) creates a
//     fresh zero-filled data list of the accessible size.
//   - Determinism: no hash maps, clocks, randomness, locale, or iteration-order
//     dependence.  Addresses, reuse order, table order, statistics, and error
//     messages are fully determined by the call sequence.
//
// Public API (qualified as stage1_xrt_mem.<name>):
//   Constants:
//     NULL = 0, MAX_ALLOC = 1073741824, MAX_LIMIT = 1073741824
//     DEFAULT_LIMIT = 1048576, ADDR_BASE = 65536, ALIGN = 16, GUARD = 16
//
//   Space lifecycle and observers:
//     space_new() -> Stage1XrtMemSpace
//     space_new_with_limit(limit_bytes) -> Result<Stage1XrtMemSpace, Stage1XrtError>
//     space_limit(space) -> integer
//     entry_count(space) -> integer
//     allocation_info(space, addr) -> Result<Stage1XrtMemAllocationInfo, Stage1XrtError>
//     is_live(space, addr) -> boolean
//     stats(space) -> Stage1XrtMemStats
//     verify(space) -> Result<unit, Stage1XrtError>
//
//   Runtime primitives:
//     alloc(mutable space, size) -> Result<integer, Stage1XrtError>
//     free(mutable space, addr) -> Result<unit, Stage1XrtError>
//     read(space, addr, len) -> Result<Bytes, Stage1XrtError>
//     write(mutable space, addr, data: Bytes) -> Result<integer, Stage1XrtError>
//     read_cstr(space, addr) -> Result<string, Stage1XrtError>
//     write_cstr(mutable space, addr, text) -> Result<integer, Stage1XrtError>
//     read_wstr(space, addr) -> Result<string, Stage1XrtError>
//     write_wstr(mutable space, addr, text) -> Result<integer, Stage1XrtError>
//     alloc_wstr(mutable space, text) -> Result<integer, Stage1XrtError>
//     alloc_cstr(mutable space, text) -> Result<integer, Stage1XrtError>
//
// Statistics (Stage1XrtMemStats):
//   allocations            successful alloc calls (fresh and reused)
//   frees                  successful non-null free calls
//   reused                 successful alloc calls served from a free entry
//   live_allocations       live entries
//   free_allocations       free entries in the table
//   entries                allocation table length (live + free)
//   live_bytes             sum of accessible sizes of live allocations
//   peak_live_bytes        high-water live_bytes
//   peak_live_allocations  high-water live_allocations
//   total_allocated_bytes  cumulative accessible bytes of successful allocs
//   reserved_bytes         sum of capacities of all entries (address span
//                          excluding guard gaps)
//   address_span           last entry end minus ADDR_BASE (0 when empty)
//   limit_bytes            modeled live-byte limit for this space
//
// Invariants checked by verify: entry bases start at ADDR_BASE and advance by
// capacity + GUARD (sorted, non-overlapping, aligned); capacities are positive
// multiples of ALIGN and at most MAX_ALLOC; 1 <= size <= capacity; live entries
// have data.length() == size with every byte in 0..255; free entries have empty
// data; entry ids are distinct and below next_id; next_addr equals the end of
// the last entry plus GUARD (or ADDR_BASE when empty); counters match the
// scanned table; live_bytes <= limit_bytes; peak counters are >= current
// values; allocations == frees + live_allocations; reused <= allocations and
// reused <= frees; total_allocated_bytes >= live_bytes and >= peak_live_bytes.
//
// Error semantics (deterministic Stage1XrtError messages; Result instead of
// C runtime panics or undefined behavior):
//   - alloc rejects size < 0 or > MAX_ALLOC ("invalid size").  A modeled
//     arena limit (default DEFAULT_LIMIT = 1 MiB, configurable 0..MAX_LIMIT)
//     rejects allocations whose accessible bytes would push live_bytes over
//     the limit ("out of memory"); address-space arithmetic overflow is also
//     reported as out of memory.
//   - read rejects len < 0 or > MAX_ALLOC ("invalid length") before null/size
//     handling, matching the runtime order.
//   - Non-null addresses not inside any allocation ("not in any allocation"),
//     addresses inside a freed allocation ("belongs to a freed allocation"),
//     and ranges extending past the allocation's logical size ("exceed
//     allocation bounds") return Result.error.  The C runtime performs no
//     bounds checks here (out-of-bounds access is undefined behavior).
//   - free(0) succeeds as a no-op.  Freeing an interior address ("not an
//     allocation base"), an unmapped address ("is not allocated"), or an
//     already-free base ("double free") returns Result.error.  As in C, if a
//     freed address has since been reused by a new allocation, freeing it again
//     frees the new allocation.
//   - read_cstr/read_wstr return Result.error when no NUL terminator exists
//     within the allocation's logical bounds, when the start address is outside
//     the logical bounds, or (read_cstr) when the bytes before the NUL are not
//     valid UTF-8.  The C runtime would read past the allocation or assume
//     valid UTF-8; this model is stricter and never reads outside bounds.
//   - cstr/wstr writers return Result.error when the bytes to write (including
//     the terminator) do not fit from addr to the end of the allocation; the
//     allocation is left unchanged.  Text that does not fit is never truncated.
//   - alloc_cstr/alloc_wstr validate their derived size against MAX_ALLOC and
//     the modeled limit and return the same errors as alloc on failure.
//
// Explicit deviations and honest limits:
//   - Simulation only; wired into the pure-X runtime assembly (Round 3), not to the compiler/runtime.  Addresses are
//     modeled integers in a list-backed table, not real pointers; they cannot
//     be passed to FFI, native code, or `_runtime_mem_*`.  The backing X lists
//     consume far more host memory than the modeled byte counts.
//   - The modeled arena limit (default 1 MiB) is a prototype safety cap, not a
//     C runtime behavior: the C runtime accepts any single allocation up to
//     1 GiB and only panics when calloc fails.  Callers needing to model larger
//     live totals can raise the limit up to MAX_LIMIT via space_new_with_limit,
//     but the list-backed prototype becomes slow/memory-heavy near that size.
//   - Guard gaps, 16-byte alignment, and first-fit block reuse without splitting
//     or coalescing are model choices, not properties of the C malloc/calloc
//     heap.  Freeing a block never shrinks the address space; tombstones stay
//     in the table, so entry count grows with the number of bumped address
//     ranges.  Reusing a larger free block keeps its capacity (internal
//     fragmentation), and bounds checks use the new logical size, not the
//     capacity.
//   - No generation tags or provenance: a stale address can alias a later
//     allocation that reuses the same base (like use-after-free in C); only
//     currently-free tombstones and unmapped gaps are distinguished.  Because
//     the address space is flat and untyped, an address computed to equal
//     another allocation's base (or any byte in its range) is indistinguishable
//     from a pointer to that allocation, just as in raw pointer arithmetic.
//   - UTF-16 is fixed to little-endian 2-byte code units starting at addr
//     (matching x86/Windows native uint16_t layout used by the stage0 runtime);
//     the model imposes no alignment requirement on wstr addresses, whereas a
//     strict-alignment target could fault on odd pointers in C.  Encoding stops
//     at an embedded U+0000 (matching the C runtime's strlen-based conversion);
//     cstr write/alloc preserve embedded NUL bytes, and read_cstr stops at the
//     first NUL, also matching C.
//   - Invalid scalar values in X strings are normalized to U+FFFD during wstr
//     encoding (matching stage1_xrt UTF-8 normalization); lone UTF-16 surrogates
//     decode to U+FFFD (matching the runtime helper).
//   - Single-threaded, not alias-safe for direct field mutation: callers must
//     mutate spaces only through this API.  Direct field mutation can violate
//     invariants and is detected by verify, not prevented.  Memory exhaustion
//     of the backing X lists themselves is not recoverable.  verify is
//     O(entries + live bytes + entries^2 for id uniqueness) and intended for
//     tests/debugging, not the allocation fast path.

module stage1_xrt_mem

import bytes
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_MEM_NULL = 0
constant STAGE1_XRT_MEM_MAX_ALLOC = 1073741824
constant STAGE1_XRT_MEM_MAX_LIMIT = 1073741824
constant STAGE1_XRT_MEM_DEFAULT_LIMIT = 1048576
constant STAGE1_XRT_MEM_ADDR_BASE = 65536
constant STAGE1_XRT_MEM_ALIGN = 16
constant STAGE1_XRT_MEM_GUARD = 16

// ---------------------------------------------------------------- types

// One allocation-table entry.  Fields are maintained by this module's API;
// treat them as read-only observers.  `id` is a diagnostic allocation sequence
// number; the public handle is `base`.
record Stage1XrtMemAllocation {
    id: integer,
    base: integer,
    capacity: integer,
    size: integer,
    live: boolean,
    data: [integer],
}

// Result of allocation_info: the entry containing an address plus the byte
// offset of that address within the entry's reserved capacity.
record Stage1XrtMemAllocationInfo {
    id: integer,
    base: integer,
    capacity: integer,
    size: integer,
    live: boolean,
    offset: integer,
}

// Modeled address space and deterministic counters.
record Stage1XrtMemSpace {
    entries: [Stage1XrtMemAllocation],
    next_id: integer,
    next_addr: integer,
    limit_bytes: integer,
    allocations: integer,
    frees: integer,
    reused: integer,
    live_allocations: integer,
    free_allocations: integer,
    live_bytes: integer,
    peak_live_bytes: integer,
    peak_live_allocations: integer,
    total_allocated_bytes: integer,
}

// Snapshot of the space counters plus derived address-space totals.
record Stage1XrtMemStats {
    allocations: integer,
    frees: integer,
    reused: integer,
    live_allocations: integer,
    free_allocations: integer,
    entries: integer,
    live_bytes: integer,
    peak_live_bytes: integer,
    peak_live_allocations: integer,
    total_allocated_bytes: integer,
    reserved_bytes: integer,
    address_span: integer,
    limit_bytes: integer,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_mem_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_mem: " + message)
}

// Builds a fresh zero-filled byte list of `count` entries (count >= 0).
function stage1_xrt_mem_internal_zeros(count: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(0)
        index += 1
    }
    return out
}

// Aligns a positive byte count up to the modeled alignment.
function stage1_xrt_mem_internal_align_up(value: integer) -> integer {
    let remainder = value % STAGE1_XRT_MEM_ALIGN
    if remainder == 0 then {
        return value
    }
    return value + (STAGE1_XRT_MEM_ALIGN - remainder)
}

// Returns the index of the table entry whose reserved range
// [base, base + capacity) contains addr, or -1.
function stage1_xrt_mem_internal_find_containing(space: Stage1XrtMemSpace, addr: integer) -> integer {
    let count = space.entries.length()
    let mutable index = 0
    while index < count {
        let entry = space.entries[index]
        if addr >= entry.base and addr - entry.base < entry.capacity then {
            return index
        }
        index += 1
    }
    return -1
}

// Returns the index of the table entry whose base address equals addr, or -1.
function stage1_xrt_mem_internal_find_base(space: Stage1XrtMemSpace, addr: integer) -> integer {
    let count = space.entries.length()
    let mutable index = 0
    while index < count {
        let entry = space.entries[index]
        if entry.base == addr then {
            return index
        }
        if entry.base > addr then {
            return -1
        }
        index += 1
    }
    return -1
}

// Finds the live entry containing addr, or returns a deterministic error
// naming the operation and reason.  The returned index identifies the table
// entry in space.entries.
function stage1_xrt_mem_internal_require_live(space: Stage1XrtMemSpace, addr: integer, operation: string) -> Result<integer, Stage1XrtError> {
    let index = stage1_xrt_mem_internal_find_containing(space, addr)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            operation + ": address " + string(addr) + " is not in any allocation"))
    }
    let entry = space.entries[index]
    if not entry.live then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            operation + ": address " + string(addr) + " belongs to a freed allocation"))
    }
    return Result.ok(value: index)
}

// UTF-8 bytes of a string in a fresh list-backed buffer (no NUL terminator).
function stage1_xrt_mem_internal_utf8_buffer(text: string) -> Stage1XrtBuffer {
    let total = stage1_xrt.utf8_byte_length_text(text)
    let mutable out = stage1_xrt.buf_new(total)
    stage1_xrt.buf_append_string(out, text)
    return out
}

// Encodes the Unicode scalars of text as UTF-16 code units (without a NUL
// terminator), stopping at the first U+0000 scalar to match the C runtime's
// strlen-based conversion.  Invalid scalars normalize to U+FFFD; supplementary
// scalars become a high/low surrogate pair.
function stage1_xrt_mem_internal_encode_utf16(text: string) -> [integer] {
    let count = text.length()
    let mutable units: [integer] = []
    let mutable index = 0
    while index < count {
        let raw = text[index] as integer
        let codepoint = stage1_xrt.utf8_normalize_scalar(raw)
        if codepoint == 0 then {
            break
        }
        if codepoint <= 65535 then {
            units.push(codepoint)
        } else {
            let value = codepoint - 65536
            units.push(55296 + (value >> 10))
            units.push(56320 + (value & 1023))
        }
        index += 1
    }
    return units
}

// Decodes UTF-16 code units (no terminator included) to a UTF-8 X string.
// Surrogate pairs combine; lone or unpaired surrogates map to U+FFFD.
function stage1_xrt_mem_internal_decode_utf16(units: [integer]) -> Result<string, Stage1XrtError> {
    let count = units.length()
    let mutable out = stage1_xrt.buf_new(0)
    let mutable index = 0
    while index < count {
        let unit = units[index] & 65535
        let mutable codepoint = unit
        let mutable advance = 1
        if unit >= 55296 and unit <= 56319 then {
            if index + 1 < count then {
                let next_unit = units[index + 1] & 65535
                if next_unit >= 56320 and next_unit <= 57343 then {
                    codepoint = 65536 + ((unit - 55296) << 10) + (next_unit - 56320)
                    advance = 2
                } else {
                    codepoint = 65533
                }
            } else {
                codepoint = 65533
            }
        } else if unit >= 56320 and unit <= 57343 then {
            codepoint = 65533
        }
        stage1_xrt.utf8_encode_into(out, codepoint)
        index += advance
    }
    when stage1_xrt.buf_to_string(out) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "internal UTF-16 decode produced invalid UTF-8"))
        }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error(
        "internal UTF-16 decode produced invalid UTF-8"))
}

// Internal allocation path: validates size and the modeled limit, then reuses
// the first free entry whose capacity fits or bumps a new entry at next_addr.
// Returns the table index of the allocated entry.
function stage1_xrt_mem_internal_allocate(mutable space: Stage1XrtMemSpace, size: integer) -> Result<integer, Stage1XrtError> {
    if size < 0 or size > STAGE1_XRT_MEM_MAX_ALLOC then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid size " + string(size) + " (must be between 0 and "
                + string(STAGE1_XRT_MEM_MAX_ALLOC) + ")"))
    }
    // The C runtime calls calloc(1, size ? size : 1), so size 0 reserves one
    // accessible zero byte.
    let mutable accessible = size
    if accessible == 0 then {
        accessible = 1
    }
    if space.limit_bytes < 0 or accessible > space.limit_bytes - space.live_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "out of memory: request of " + string(accessible) + " bytes with "
                + string(space.live_bytes) + " live exceeds limit "
                + string(space.limit_bytes)))
    }
    let needed_capacity = stage1_xrt_mem_internal_align_up(accessible)
    let count = space.entries.length()
    let mutable fit = -1
    let mutable index = 0
    while index < count and fit < 0 {
        let entry = space.entries[index]
        if not entry.live and entry.capacity >= needed_capacity then {
            fit = index
        }
        index += 1
    }
    if fit >= 0 then {
        let mutable entry = space.entries[fit]
        entry.id = space.next_id
        space.next_id += 1
        entry.size = accessible
        entry.live = true
        entry.data = stage1_xrt_mem_internal_zeros(accessible)
        space.entries[fit] = entry
        space.allocations += 1
        space.reused += 1
        space.live_allocations += 1
        space.free_allocations -= 1
        space.live_bytes += accessible
        space.total_allocated_bytes += accessible
        if space.live_bytes > space.peak_live_bytes then {
            space.peak_live_bytes = space.live_bytes
        }
        if space.live_allocations > space.peak_live_allocations then {
            space.peak_live_allocations = space.live_allocations
        }
        return Result.ok(value: fit)
    }
    let base = space.next_addr
    if base <= 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "out of memory: address space exhausted"))
    }
    if needed_capacity > 9223372036854775807 - base - STAGE1_XRT_MEM_GUARD then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "out of memory: address space exhausted"))
    }
    let mutable entry = Stage1XrtMemAllocation(
        id: space.next_id,
        base: base,
        capacity: needed_capacity,
        size: accessible,
        live: true,
        data: stage1_xrt_mem_internal_zeros(accessible))
    space.next_id += 1
    space.entries.push(entry)
    space.next_addr = base + needed_capacity + STAGE1_XRT_MEM_GUARD
    space.allocations += 1
    space.live_allocations += 1
    space.live_bytes += accessible
    space.total_allocated_bytes += accessible
    if space.live_bytes > space.peak_live_bytes then {
        space.peak_live_bytes = space.live_bytes
    }
    if space.live_allocations > space.peak_live_allocations then {
        space.peak_live_allocations = space.live_allocations
    }
    return Result.ok(value: space.entries.length() - 1)
}

// Internal space constructor with an already-validated limit.
function stage1_xrt_mem_internal_space(limit_bytes: integer) -> Stage1XrtMemSpace {
    return Stage1XrtMemSpace(
        entries: [],
        next_id: 0,
        next_addr: STAGE1_XRT_MEM_ADDR_BASE,
        limit_bytes: limit_bytes,
        allocations: 0,
        frees: 0,
        reused: 0,
        live_allocations: 0,
        free_allocations: 0,
        live_bytes: 0,
        peak_live_bytes: 0,
        peak_live_allocations: 0,
        total_allocated_bytes: 0)
}

// ---------------------------------------------------------------- space lifecycle

function stage1_xrt_mem_space_new() -> Stage1XrtMemSpace {
    return stage1_xrt_mem_internal_space(STAGE1_XRT_MEM_DEFAULT_LIMIT)
}

function stage1_xrt_mem_space_new_with_limit(limit_bytes: integer) -> Result<Stage1XrtMemSpace, Stage1XrtError> {
    if limit_bytes < 0 or limit_bytes > STAGE1_XRT_MEM_MAX_LIMIT then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "limit " + string(limit_bytes) + " must be between 0 and "
                + string(STAGE1_XRT_MEM_MAX_LIMIT)))
    }
    return Result.ok(value: stage1_xrt_mem_internal_space(limit_bytes))
}

function stage1_xrt_mem_space_limit(space: Stage1XrtMemSpace) -> integer {
    return space.limit_bytes
}

function stage1_xrt_mem_entry_count(space: Stage1XrtMemSpace) -> integer {
    return space.entries.length()
}

// ---------------------------------------------------------------- runtime primitives

// Allocates size zero-initialized bytes (size 0 reserves one accessible zero
// byte, matching calloc(1, size ? size : 1)).  Returns the modeled base address.
function stage1_xrt_mem_alloc(mutable space: Stage1XrtMemSpace, size: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_mem_internal_allocate(space, size) is {
        Result.ok(value: index) => {
            let base = space.entries[index].base
            return Result.ok(value: base)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("allocation failed"))
}

// Frees the live allocation whose base is exactly addr.  addr == 0 is a no-op
// (like free(NULL)); interior, unmapped, and already-free addresses error.
function stage1_xrt_mem_free(mutable space: Stage1XrtMemSpace, addr: integer) -> Result<unit, Stage1XrtError> {
    if addr == 0 then {
        return Result.ok(value: ())
    }
    let index = stage1_xrt_mem_internal_find_base(space, addr)
    if index < 0 then {
        let containing = stage1_xrt_mem_internal_find_containing(space, addr)
        if containing >= 0 then {
            let base = space.entries[containing].base
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "invalid free: address " + string(addr)
                    + " is not an allocation base (base is " + string(base) + ")"))
        }
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid free: address " + string(addr) + " is not allocated"))
    }
    let mutable entry = space.entries[index]
    if not entry.live then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid free: double free of address " + string(addr)))
    }
    let size = entry.size
    entry.live = false
    entry.data = []
    space.entries[index] = entry
    space.frees += 1
    space.live_allocations -= 1
    space.free_allocations += 1
    space.live_bytes -= size
    return Result.ok(value: ())
}

// Reads len bytes starting at addr as a fresh Bytes value.  Valid len is
// 0..MAX_ALLOC; addr == 0 or len == 0 returns an empty Bytes (matching the C
// runtime, which validates len before the null check and returns empty for a
// null pointer).  Otherwise the whole range must lie within one live
// allocation's logical bounds.
function stage1_xrt_mem_read(space: Stage1XrtMemSpace, addr: integer, len: integer) -> Result<Bytes, Stage1XrtError> {
    if len < 0 or len > STAGE1_XRT_MEM_MAX_ALLOC then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid length " + string(len) + " (must be between 0 and "
                + string(STAGE1_XRT_MEM_MAX_ALLOC) + ")"))
    }
    if addr == 0 or len == 0 then {
        let empty = bytes.new(0)
        return Result.ok(value: empty)
    }
    when stage1_xrt_mem_internal_require_live(space, addr, "read") is {
        Result.ok(value: index) => {
            let entry = space.entries[index]
            let offset = addr - entry.base
            if offset >= entry.size or len > entry.size - offset then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "read: " + string(len) + " bytes at address " + string(addr)
                        + " exceed allocation bounds (size " + string(entry.size) + ")"))
            }
            let out = bytes.new(len)
            let mutable byte_index = 0
            while byte_index < len {
                bytes.append(out, entry.data[offset + byte_index] & 255)
                byte_index += 1
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("read failed"))
}

// Copies data at addr and returns the number of bytes copied.  addr == 0
// returns 0; an empty Bytes returns 0 without accessing memory (matching the C
// runtime).  Otherwise the range must lie within one live allocation.
function stage1_xrt_mem_write(mutable space: Stage1XrtMemSpace, addr: integer, data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if addr == 0 then {
        return Result.ok(value: 0)
    }
    if count == 0 then {
        return Result.ok(value: 0)
    }
    when stage1_xrt_mem_internal_require_live(space, addr, "write") is {
        Result.ok(value: index) => {
            let mutable entry = space.entries[index]
            let offset = addr - entry.base
            if offset >= entry.size or count > entry.size - offset then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "write: " + string(count) + " bytes at address " + string(addr)
                        + " exceed allocation bounds (size " + string(entry.size) + ")"))
            }
            let mutable byte_index = 0
            while byte_index < count {
                entry.data[offset + byte_index] = stage1_xrt.byte_at(data, byte_index) & 255
                byte_index += 1
            }
            space.entries[index] = entry
            return Result.ok(value: count)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("write failed"))
}

// Reads a NUL-terminated UTF-8 string starting at addr.  addr == 0 returns "".
// The NUL must occur within the allocation's logical bounds and the bytes
// before it must be valid UTF-8.
function stage1_xrt_mem_read_cstr(space: Stage1XrtMemSpace, addr: integer) -> Result<string, Stage1XrtError> {
    if addr == 0 then {
        return Result.ok(value: "")
    }
    when stage1_xrt_mem_internal_require_live(space, addr, "read_cstr") is {
        Result.ok(value: index) => {
            let entry = space.entries[index]
            let offset = addr - entry.base
            if offset >= entry.size then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "read_cstr: address " + string(addr)
                        + " is outside allocation bounds (size " + string(entry.size) + ")"))
            }
            let mutable position = offset
            let mutable found = false
            while position < entry.size and not found {
                if entry.data[position] == 0 then {
                    found = true
                } else {
                    position += 1
                }
            }
            if not found then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "read_cstr: no NUL terminator within allocation bounds (size "
                        + string(entry.size) + ")"))
            }
            let mutable out = stage1_xrt.buf_new(position - offset)
            let mutable byte_index = offset
            while byte_index < position {
                stage1_xrt.buf_append_byte(out, entry.data[byte_index] & 255)
                byte_index += 1
            }
            when stage1_xrt.buf_to_string(out) is {
                Result.ok(value: text) => { return Result.ok(value: text) }
                Result.error(problem: _) => {
                    return Result.error(problem: stage1_xrt_mem_internal_error(
                        "read_cstr: bytes are not valid UTF-8"))
                }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("read_cstr failed"))
}

// Writes the UTF-8 bytes of text plus a NUL terminator at addr and returns the
// byte count including the terminator (len + 1).  addr == 0 returns 0.  The
// whole range must fit in the live allocation; on failure nothing is written.
function stage1_xrt_mem_write_cstr(mutable space: Stage1XrtMemSpace, addr: integer, text: string) -> Result<integer, Stage1XrtError> {
    if addr == 0 then {
        return Result.ok(value: 0)
    }
    let mutable encoded = stage1_xrt_mem_internal_utf8_buffer(text)
    let count = stage1_xrt.buf_length(encoded)
    when stage1_xrt_mem_internal_require_live(space, addr, "write_cstr") is {
        Result.ok(value: index) => {
            let mutable entry = space.entries[index]
            let offset = addr - entry.base
            // Need count + 1 bytes; rewritten as count >= remaining to avoid
            // overflowing count + 1 on hostile sizes.
            if offset >= entry.size or count >= entry.size - offset then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "write_cstr: " + string(count) + " bytes plus terminator at address "
                        + string(addr) + " exceed allocation bounds (size "
                        + string(entry.size) + ")"))
            }
            let mutable byte_index = 0
            while byte_index < count {
                entry.data[offset + byte_index] = encoded.data[byte_index] & 255
                byte_index += 1
            }
            entry.data[offset + count] = 0
            space.entries[index] = entry
            return Result.ok(value: count + 1)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("write_cstr failed"))
}

// Reads a NUL-terminated UTF-16LE string starting at addr, decoding surrogate
// pairs and mapping lone surrogates to U+FFFD.  addr == 0 returns "".  The
// 0x0000 terminator must occur within the allocation's logical bounds.
function stage1_xrt_mem_read_wstr(space: Stage1XrtMemSpace, addr: integer) -> Result<string, Stage1XrtError> {
    if addr == 0 then {
        return Result.ok(value: "")
    }
    when stage1_xrt_mem_internal_require_live(space, addr, "read_wstr") is {
        Result.ok(value: index) => {
            let entry = space.entries[index]
            let offset = addr - entry.base
            if offset >= entry.size then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "read_wstr: address " + string(addr)
                        + " is outside allocation bounds (size " + string(entry.size) + ")"))
            }
            let mutable units: [integer] = []
            let mutable position = offset
            let mutable found = false
            while position + 1 < entry.size and not found {
                let low_byte = entry.data[position] & 255
                let high_byte = entry.data[position + 1] & 255
                let unit = low_byte | (high_byte << 8)
                position += 2
                if unit == 0 then {
                    found = true
                } else {
                    units.push(unit)
                }
            }
            if not found then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "read_wstr: no NUL terminator within allocation bounds (size "
                        + string(entry.size) + ")"))
            }
            return stage1_xrt_mem_internal_decode_utf16(units)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("read_wstr failed"))
}

// Writes text as UTF-16LE code units plus a 0x0000 terminator at addr and
// returns the byte count including the terminator, ((units + 1) * 2).
// addr == 0 returns 0.  Conversion stops at an embedded U+0000 scalar (matching
// the C runtime's strlen-based helper).  On failure nothing is written.
function stage1_xrt_mem_write_wstr(mutable space: Stage1XrtMemSpace, addr: integer, text: string) -> Result<integer, Stage1XrtError> {
    if addr == 0 then {
        return Result.ok(value: 0)
    }
    let units = stage1_xrt_mem_internal_encode_utf16(text)
    let unit_count = units.length()
    if unit_count >= STAGE1_XRT_MEM_MAX_ALLOC / 2 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "write_wstr: text is too large for the allocation size limit"))
    }
    let byte_count = (unit_count + 1) * 2
    when stage1_xrt_mem_internal_require_live(space, addr, "write_wstr") is {
        Result.ok(value: index) => {
            let mutable entry = space.entries[index]
            let offset = addr - entry.base
            if offset >= entry.size or byte_count > entry.size - offset then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "write_wstr: " + string(byte_count) + " bytes at address "
                        + string(addr) + " exceed allocation bounds (size "
                        + string(entry.size) + ")"))
            }
            let mutable unit_index = 0
            while unit_index < unit_count {
                let unit = units[unit_index] & 65535
                entry.data[offset + unit_index * 2] = unit & 255
                entry.data[offset + unit_index * 2 + 1] = (unit >> 8) & 255
                unit_index += 1
            }
            entry.data[offset + unit_count * 2] = 0
            entry.data[offset + unit_count * 2 + 1] = 0
            space.entries[index] = entry
            return Result.ok(value: byte_count)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("write_wstr failed"))
}

// Allocates a NUL-terminated UTF-8 copy of text (size = utf8 bytes + 1) and
// returns its base address.  Embedded NUL bytes are preserved in the buffer,
// as in the C runtime; read_cstr stops at the first NUL.
function stage1_xrt_mem_alloc_cstr(mutable space: Stage1XrtMemSpace, text: string) -> Result<integer, Stage1XrtError> {
    let mutable encoded = stage1_xrt_mem_internal_utf8_buffer(text)
    let count = stage1_xrt.buf_length(encoded)
    if count >= STAGE1_XRT_MEM_MAX_ALLOC then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid size " + string(count + 1) + " (must be between 0 and "
                + string(STAGE1_XRT_MEM_MAX_ALLOC) + ")"))
    }
    when stage1_xrt_mem_internal_allocate(space, count + 1) is {
        Result.ok(value: index) => {
            let mutable entry = space.entries[index]
            let mutable byte_index = 0
            while byte_index < count {
                entry.data[byte_index] = encoded.data[byte_index] & 255
                byte_index += 1
            }
            entry.data[count] = 0
            space.entries[index] = entry
            let base = entry.base
            return Result.ok(value: base)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("alloc_cstr failed"))
}

// Allocates a NUL-terminated UTF-16LE copy of text (size = (units + 1) * 2)
// and returns its base address.  Conversion stops at an embedded U+0000
// scalar, matching the C runtime's strlen-based helper.
function stage1_xrt_mem_alloc_wstr(mutable space: Stage1XrtMemSpace, text: string) -> Result<integer, Stage1XrtError> {
    let units = stage1_xrt_mem_internal_encode_utf16(text)
    let unit_count = units.length()
    if unit_count >= STAGE1_XRT_MEM_MAX_ALLOC / 2 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "invalid size: text is too large for the allocation size limit"))
    }
    let size = (unit_count + 1) * 2
    when stage1_xrt_mem_internal_allocate(space, size) is {
        Result.ok(value: index) => {
            let mutable entry = space.entries[index]
            let mutable unit_index = 0
            while unit_index < unit_count {
                let unit = units[unit_index] & 65535
                entry.data[unit_index * 2] = unit & 255
                entry.data[unit_index * 2 + 1] = (unit >> 8) & 255
                unit_index += 1
            }
            entry.data[unit_count * 2] = 0
            entry.data[unit_count * 2 + 1] = 0
            space.entries[index] = entry
            let base = entry.base
            return Result.ok(value: base)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_mem_internal_error("alloc_wstr failed"))
}

// ---------------------------------------------------------------- observers

// Returns the table entry containing addr (live or free) plus addr's offset
// from the entry base.  addr == 0 and unmapped addresses return Result.error.
function stage1_xrt_mem_allocation_info(space: Stage1XrtMemSpace, addr: integer) -> Result<Stage1XrtMemAllocationInfo, Stage1XrtError> {
    let index = stage1_xrt_mem_internal_find_containing(space, addr)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "allocation_info: address " + string(addr) + " is not in any allocation"))
    }
    let entry = space.entries[index]
    return Result.ok(value: Stage1XrtMemAllocationInfo(
        id: entry.id,
        base: entry.base,
        capacity: entry.capacity,
        size: entry.size,
        live: entry.live,
        offset: addr - entry.base))
}

// True when addr lies in the logical [base, base + size) range of a live
// allocation.  Padding within a live entry's capacity and guard gaps are false.
function stage1_xrt_mem_is_live(space: Stage1XrtMemSpace, addr: integer) -> boolean {
    let index = stage1_xrt_mem_internal_find_containing(space, addr)
    if index < 0 then {
        return false
    }
    let entry = space.entries[index]
    if not entry.live then {
        return false
    }
    return addr - entry.base < entry.size
}

function stage1_xrt_mem_stats(space: Stage1XrtMemSpace) -> Stage1XrtMemStats {
    let count = space.entries.length()
    let mutable reserved_bytes = 0
    let mutable index = 0
    while index < count {
        let entry = space.entries[index]
        reserved_bytes += entry.capacity
        index += 1
    }
    let mutable address_span = 0
    if count > 0 then {
        let last = space.entries[count - 1]
        address_span = last.base + last.capacity - STAGE1_XRT_MEM_ADDR_BASE
    }
    return Stage1XrtMemStats(
        allocations: space.allocations,
        frees: space.frees,
        reused: space.reused,
        live_allocations: space.live_allocations,
        free_allocations: space.free_allocations,
        entries: count,
        live_bytes: space.live_bytes,
        peak_live_bytes: space.peak_live_bytes,
        peak_live_allocations: space.peak_live_allocations,
        total_allocated_bytes: space.total_allocated_bytes,
        reserved_bytes: reserved_bytes,
        address_span: address_span,
        limit_bytes: space.limit_bytes)
}

// Checks the address-space and accounting invariants listed in the module
// header.  O(entries + live bytes + entries^2 for id uniqueness); intended for
// tests/debugging, not the allocation fast path.
function stage1_xrt_mem_verify(space: Stage1XrtMemSpace) -> Result<unit, Stage1XrtError> {
    if space.limit_bytes < 0 or space.limit_bytes > STAGE1_XRT_MEM_MAX_LIMIT then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: limit " + string(space.limit_bytes) + " is out of range 0.."
                + string(STAGE1_XRT_MEM_MAX_LIMIT)))
    }
    if space.next_id < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: next_id " + string(space.next_id) + " is negative"))
    }
    if space.next_addr < STAGE1_XRT_MEM_ADDR_BASE then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: next_addr " + string(space.next_addr) + " is below ADDR_BASE "
                + string(STAGE1_XRT_MEM_ADDR_BASE)))
    }
    if space.allocations < 0 or space.frees < 0 or space.reused < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: negative lifetime counter"))
    }
    if space.live_allocations < 0 or space.free_allocations < 0 or space.live_bytes < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: negative lifetime counter"))
    }
    if space.peak_live_bytes < 0 or space.peak_live_allocations < 0 or space.total_allocated_bytes < 0 then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: negative lifetime counter"))
    }
    let count = space.entries.length()
    let mutable live_allocations = 0
    let mutable free_allocations = 0
    let mutable live_bytes = 0
    let mutable expected_base = STAGE1_XRT_MEM_ADDR_BASE
    let mutable index = 0
    while index < count {
        let entry = space.entries[index]
        if entry.id < 0 or entry.id >= space.next_id then {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "verify: entry " + string(index) + " id " + string(entry.id)
                    + " is out of range for next_id " + string(space.next_id)))
        }
        if entry.base != expected_base then {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "verify: entry " + string(index) + " base " + string(entry.base)
                    + " does not match expected base " + string(expected_base)))
        }
        if entry.capacity < STAGE1_XRT_MEM_ALIGN or entry.capacity % STAGE1_XRT_MEM_ALIGN != 0 then {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "verify: entry " + string(index) + " capacity " + string(entry.capacity)
                    + " must be a positive multiple of " + string(STAGE1_XRT_MEM_ALIGN)))
        }
        if entry.capacity > STAGE1_XRT_MEM_MAX_ALLOC then {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "verify: entry " + string(index) + " capacity " + string(entry.capacity)
                    + " exceeds " + string(STAGE1_XRT_MEM_MAX_ALLOC)))
        }
        if entry.size < 1 or entry.size > entry.capacity then {
            return Result.error(problem: stage1_xrt_mem_internal_error(
                "verify: entry " + string(index) + " size " + string(entry.size)
                    + " is out of range 1.." + string(entry.capacity)))
        }
        if entry.live then {
            live_allocations += 1
            live_bytes += entry.size
            let data_length = entry.data.length()
            if data_length != entry.size then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "verify: live entry " + string(index) + " data length "
                        + string(data_length) + " does not match size "
                        + string(entry.size)))
            }
            let mutable byte_index = 0
            while byte_index < data_length {
                let value = entry.data[byte_index]
                if value < 0 or value > 255 then {
                    return Result.error(problem: stage1_xrt_mem_internal_error(
                        "verify: entry " + string(index) + " byte " + string(byte_index)
                            + " has byte value " + string(value) + " outside 0..255"))
                }
                byte_index += 1
            }
        } else {
            free_allocations += 1
            let data_length = entry.data.length()
            if data_length != 0 then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "verify: free entry " + string(index) + " retains data (length "
                        + string(data_length) + ")"))
            }
        }
        expected_base = entry.base + entry.capacity + STAGE1_XRT_MEM_GUARD
        index += 1
    }
    if space.next_addr != expected_base then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: next_addr " + string(space.next_addr)
                + " does not match expected " + string(expected_base)))
    }
    if space.live_allocations != live_allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: live_allocations " + string(space.live_allocations)
                + " does not match scanned " + string(live_allocations)))
    }
    if space.free_allocations != free_allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: free_allocations " + string(space.free_allocations)
                + " does not match scanned " + string(free_allocations)))
    }
    if count != live_allocations + free_allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: entries " + string(count)
                + " does not match live_allocations + free_allocations"))
    }
    if space.live_bytes != live_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: live_bytes " + string(space.live_bytes)
                + " does not match scanned " + string(live_bytes)))
    }
    if space.live_bytes > space.limit_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: live_bytes " + string(space.live_bytes)
                + " exceeds limit " + string(space.limit_bytes)))
    }
    if space.peak_live_bytes < space.live_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: peak_live_bytes " + string(space.peak_live_bytes)
                + " is below live_bytes " + string(space.live_bytes)))
    }
    if space.peak_live_allocations < space.live_allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: peak_live_allocations " + string(space.peak_live_allocations)
                + " is below live_allocations " + string(space.live_allocations)))
    }
    if space.allocations != space.frees + space.live_allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: allocations " + string(space.allocations)
                + " does not match frees + live_allocations "
                + string(space.frees + space.live_allocations)))
    }
    if space.reused > space.allocations then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: reused " + string(space.reused)
                + " exceeds allocations " + string(space.allocations)))
    }
    if space.reused > space.frees then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: reused " + string(space.reused)
                + " exceeds frees " + string(space.frees)))
    }
    if space.total_allocated_bytes < space.live_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: total_allocated_bytes " + string(space.total_allocated_bytes)
                + " is below live_bytes " + string(space.live_bytes)))
    }
    if space.total_allocated_bytes < space.peak_live_bytes then {
        return Result.error(problem: stage1_xrt_mem_internal_error(
            "verify: total_allocated_bytes " + string(space.total_allocated_bytes)
                + " is below peak_live_bytes " + string(space.peak_live_bytes)))
    }
    let mutable first = 0
    while first < count {
        let first_entry = space.entries[first]
        let first_id = first_entry.id
        let mutable second = first + 1
        while second < count {
            let second_entry = space.entries[second]
            if second_entry.id == first_id then {
                return Result.error(problem: stage1_xrt_mem_internal_error(
                    "verify: duplicate id " + string(first_id) + " in entries "
                        + string(first) + " and " + string(second)))
            }
            second += 1
        }
        first += 1
    }
    return Result.ok(value: ())
}
