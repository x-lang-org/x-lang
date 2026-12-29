// X stage1 runtime-core pure-X hash map prototype (module stage1_xrt_map)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X prototype of a
// runtime-level open-addressing hash map for a future X-implemented runtime.
// Nothing in the compiler, stage1 self-hosting compiler, or stdlib imports it
// yet; it is only exercised by `compiler/stage1/tests/xrt_map_smoke.x` and
// `compiler/stage1/tests/xrt_map_list_wave7_smoke.x`.
//
// Design constraints:
//   - Pure X source only (no C changes, no third-party dependencies).  The
//     only import is `stage1_xrt`, used for its deterministic FNV-1a 32-bit
//     string hash (`fnv1a32_string`); no `_runtime_*` calls and no built-in
//     map type are used.
//   - String keys (UTF-8, compared by content equality; no normalization or
//     case folding) map to signed 64-bit `integer` values.
//   - Open addressing with linear probing, explicit tombstones, and a fixed
//     load-factor resize policy.  The backing store is three parallel X lists
//     (`keys: [string]`, `values: [integer]`, `states: [integer]`) holding
//     `capacity` slots; slot states are 0 = empty, 1 = occupied, 2 = tombstone.
//     `length` counts occupied slots; `used` counts occupied + tombstone slots.
//   - Deterministic: the hash, probe sequence, growth, and iteration order do
//     not depend on locale, time, randomness, or process state.
//   - No panics: invalid construction input returns a typed `Stage1XrtError`
//     in `Result`; all other operations are total over valid map values.
//
// Public API (qualified as stage1_xrt_map.<name>; declarations carry the
// `stage1_xrt_map_` prefix and can also be called by their full names):
//
//   Types:
//     record Stage1XrtMap        // internal invariants; do not construct or
//                                // mutate fields outside this API
//     record Stage1XrtMapEntry { key: string, value: integer }
//     record Stage1XrtMapStats {
//         capacity: integer, length: integer, used: integer,
//         tombstones: integer, empty_slots: integer,
//         threshold: integer, load_per_mille: integer,
//     }
//     record Stage1XrtMapIterator {
//         entries: [Stage1XrtMapEntry], index: integer,
//     }                          // snapshot cursor; fields are internal
//
//   Constants:
//     MIN_CAPACITY = 8           // first allocated slot capacity
//     MAX_CAPACITY = 1073741824  // prototype maximum slot capacity (2^30)
//     MAX_ENTRIES = 751619276    // floor(MAX_CAPACITY * 7 / 10)
//     LOAD_NUMERATOR = 7         // load threshold = capacity * 7 / 10
//     LOAD_DENOMINATOR = 10
//
//   Hashing:
//     hash_key(key) -> integer   // FNV-1a 32-bit over UTF-8 key bytes,
//                                // 0..0xFFFFFFFF
//
//   Construction and observers:
//     new() -> Stage1XrtMap
//     with_capacity(expected_entries) -> Result<Stage1XrtMap, Stage1XrtError>
//     capacity(map) -> integer               // slot count; 0 when unallocated
//     length(map) -> integer                 // live entries
//     size(map) -> integer                   // alias of length
//     is_empty(map) -> boolean
//     load_threshold(map) -> integer         // floor(capacity * 7 / 10)
//     stats(map) -> Stage1XrtMapStats        // capacity/count/load snapshot
//     validate(map) -> Result<unit, Stage1XrtError>
//                                            // check all internal invariants
//
//   Lookup:
//     get(map, key) -> Option<integer>
//     get_or_default(map, key, fallback) -> integer
//     get_entry(map, key) -> Option<Stage1XrtMapEntry>
//     contains(map, key) -> boolean
//     contains_key(map, key) -> boolean      // alias of contains
//
//   Mutation:
//     insert(mutable map, key, value) -> Option<integer>  // previous value
//     put(mutable map, key, value) -> Option<integer>     // alias of insert
//     try_insert(mutable map, key, value) -> Result<Option<integer>, Stage1XrtError>
//     update(mutable map, key, value) -> boolean          // existing keys only
//     remove(mutable map, key) -> Option<integer>         // previous value
//     clear(mutable map)                                  // keeps capacity
//     resize(mutable map, new_capacity) -> Result<unit, Stage1XrtError>
//     reserve(mutable map, additional_entries) -> Result<unit, Stage1XrtError>
//
//   Deterministic snapshots (fresh lists; never live views):
//     keys(map) -> [string]                  // ascending key order
//     values(map) -> [integer]               // matching keys() order
//     entries(map) -> [Stage1XrtMapEntry]    // matching keys() order
//     entry_at(map, index) -> Result<Stage1XrtMapEntry, Stage1XrtError>
//     key_at(map, index) -> Result<string, Stage1XrtError>
//     value_at(map, index) -> Result<integer, Stage1XrtError>
//                                            // sorted-order indexed access
//
//   Deterministic iteration:
//     iterator(map) -> Stage1XrtMapIterator
//     iterator_next(mutable it) -> Option<Stage1XrtMapEntry>
//     iterator_has_next(it) -> boolean
//     iterator_position(it) -> integer       // entries consumed
//     iterator_reset(mutable it)
//
// Hash semantics:
//   `hash_key` is FNV-1a 32-bit (offset basis 2166136261, prime 16777619)
//   applied to the UTF-8 bytes of the key via `stage1_xrt.fnv1a32_string`,
//   which hashes the UTF-8 encoding of each string scalar without allocating.
//   For valid X strings this is byte-identical to FNV-1a over UTF-8 bytes,
//   including embedded NUL scalars (encoded as byte 0x00).  Keys are compared
//   by exact content equality; the empty string is a valid key.  No Unicode
//   normalization or case folding is performed, so "é" (U+00E9) and
//   "e\u0301" (e + combining acute) are distinct keys.  The hash is
//   deterministic and unseeded, so adversarial keys can force collisions;
//   FNV-1a is not a cryptographic hash.
//
// Capacity and growth contract:
//   - Slot capacity is either 0 (unallocated) or a power of two in
//     [MIN_CAPACITY, MAX_CAPACITY].  `new()` and `with_capacity(0)` start
//     unallocated (capacity 0); the first `insert`/`put` of a new key
//     allocates MIN_CAPACITY (8) slots.
//   - `with_capacity(expected_entries)` rejects expected_entries < 0 or
//     > MAX_ENTRIES with Result.error.  For positive expected entries it
//     allocates the smallest power-of-two slot capacity >= MIN_CAPACITY whose
//     threshold floor(capacity * LOAD_NUMERATOR / LOAD_DENOMINATOR) is at
//     least expected_entries, so up to expected_entries new keys can be
//     inserted without a resize.  For example: 1..5 -> 8 slots, 6..11 -> 16,
//     12..22 -> 32, 23..44 -> 64.
//   - Load threshold: before inserting a new key, if `used + 1` exceeds
//     floor(capacity * 7 / 10), the table is rebuilt.  If `length + 1` also
//     exceeds the threshold and capacity < MAX_CAPACITY, capacity doubles;
//     otherwise (tombstones dominate, or capacity is already MAX_CAPACITY) the
//     same capacity is rehashed in place to purge tombstones.  Inserting an
//     existing key (an update) never triggers a resize.
//   - `remove` turns the slot into a tombstone; `used` is unchanged until a
//     rebuild, except that removing the last live entry clears all tombstones
//     in place (`used = 0`, capacity retained).
//   - `clear` resets all slots in place and retains capacity.  Capacity never
//     shrinks automatically; explicit `resize` is the only shrinking
//     operation.
//   - `keys`, `values`, and `entries` return snapshots sorted by ascending key
//     order (Unicode scalar order, which equals unsigned UTF-8 byte order for
//     valid X strings), independent of insertion order, tombstone placement,
//     and slot capacity.  `keys[i]`, `values[i]`, and `entries[i]` describe
//     the same entry.
//
// Statistics and explicit capacity control:
//   - `stats(map)` is computed on demand from the map fields (no counters are
//     stored):
//       capacity        slot count (0 when unallocated)
//       length          live entries
//       used            occupied + tombstone slots
//       tombstones      used - length
//       empty_slots     capacity - used
//       threshold       floor(capacity * 7 / 10), 0 when capacity is 0
//       load_per_mille  floor(length * 1000 / capacity), 0 when capacity is 0
//     `load_threshold(map)` returns the same value as `stats(map).threshold`.
//   - `resize(mutable map, new_capacity)` accepts 0 only when the map is empty
//     (resets to unallocated capacity 0) or a power of two in
//     [MIN_CAPACITY, MAX_CAPACITY] whose load threshold is at least `length`.
//     It rebuilds the table at exactly `new_capacity` (growing or shrinking)
//     and purges tombstones (`used` becomes `length`).  Invalid capacities and
//     capacities too small for the live entries return Result.error and leave
//     the map unchanged.  This is the only operation that shrinks capacity.
//   - `reserve(mutable map, additional_entries)` ensures room for
//     `length + additional_entries` live entries under the load threshold.
//     Negative values and sums above MAX_ENTRIES return Result.error and
//     leave the map unchanged.  When capacity must grow, it grows to the
//     smallest power-of-two capacity in [MIN_CAPACITY, MAX_CAPACITY] whose
//     threshold is at least the required count, rehashing and purging
//     tombstones; when the current capacity already suffices it is a no-op.
//     It never shrinks.  A valid request near MAX_ENTRIES is memory-bound
//     because the prototype preallocates all slots.
//
// Iteration:
//   - `iterator(map)` snapshots `entries(map)` and returns a forward cursor.
//     `iterator_next` yields entries in ascending key order and returns
//     Option.none after the end (repeated calls keep returning none).
//     `iterator_has_next` tests whether another entry remains.
//     `iterator_position` is the number of entries consumed, clamped to
//     0..snapshot length.  `iterator_reset` rewinds to the first entry.  The snapshot
//     is independent of later map mutations; create a new iterator to observe
//     changes.
//   - `entry_at`, `key_at`, and `value_at` expose sorted-order indexed access
//     with bounds 0 <= index < length; out-of-range indices return
//     Result.error.  They recompute the sorted snapshot on each call, so
//     sequential iteration should use `iterator`.
//
// Validation and checked insert:
//   - `validate(map)` checks: equal lengths of keys/values/states; capacity 0
//     or a power of two in [MIN_CAPACITY, MAX_CAPACITY]; 0 <= length <= used
//     <= capacity; slot states in {EMPTY, OCCUPIED, TOMBSTONE}; empty and
//     tombstone slots hold "" and 0; occupied/tombstone counts equal length
//     and used; and every occupied key is findable at its own slot (which
//     also rejects duplicate keys).  The first failed invariant is reported
//     deterministically.
//   - `try_insert` behaves like `insert` for valid maps, except that adding a
//     new key when `length >= MAX_ENTRIES` returns Result.error (entry-count
//     overflow guard).  Existing-key updates still succeed at that limit.
//     Legacy `insert`/`put` keep their documented behavior.
//
// Semantics of individual operations:
//   - `insert`/`put` returns Some(previous) when the key was present and
//     replaces its value, or None when a new entry was added.
//   - `try_insert` returns Result.ok(Some(previous)) for an existing key,
//     Result.ok(None) for a new entry, and Result.error when the entry-count
//     overflow guard fires.
//   - `update` changes the value only when the key is already present and
//     returns true; an absent key leaves the map unchanged and returns false.
//   - `get` returns Some(value) or None; `get_or_default` returns the stored
//     value or `fallback`; `get_entry` returns Some(entry) with the key and
//     value or None; `contains`/`contains_key` test key presence.
//   - `remove` returns Some(previous) and removes the key, or None if absent.
//   - `keys`, `values`, and `entries` are fresh lists; mutating them does not
//     affect the map.  Entries record is `Stage1XrtMapEntry`.
//   - `resize` and `reserve` return Result.ok(()) on success; their errors
//     leave the map unchanged.
//   - `validate` returns Result.ok(()) for every map built through this API;
//     corruption errors are deterministic and do not mutate the map.
//
// Explicit limitations (prototype):
//   - Backed by ordinary X lists.  Every resize/rebuild allocates three fresh
//     lists and rehashes all live entries (O(capacity) time and memory), and
//     snapshots scan all slots including tombstones (O(capacity + n log n)).
//     `entry_at`/`key_at`/`value_at` and `iterator(map)` build a sorted
//     snapshot, so they are O(capacity + n log n); `validate` is O(n * probes).
//     This is a correctness prototype, not a production runtime map.
//   - Memory exhaustion is not recoverable (same caveat as stage1_xrt
//     buffers); `with_capacity`, `resize`, and `reserve` validate only their
//     numeric ranges, so a large valid request is memory-bound.  A
//     list-backed table near MAX_CAPACITY is not practically allocatable.
//   - At MAX_CAPACITY, growth is impossible.  If the table is completely full
//     of live entries (`length == capacity`), inserting a new key is a no-op
//     that leaves the map unchanged and returns None; existing-key updates
//     still work.  This state is unreachable without exhausting memory in
//     this prototype.
//   - Only string -> integer (i64) entries are provided; there is no
//     string -> string variant and no generic value parameter.
//   - Single-threaded and not alias/shared-growth safe.  Callers must not
//     construct Stage1XrtMap directly or mutate its fields; invariants
//     (parallel list lengths, power-of-two capacity, state/length/used
//     consistency) are established by new/with_capacity and maintained only
//     through this API.
//   - Linear probing means adversarial or highly colliding keys degrade
//     lookups/inserts/removes toward O(n) probes; probes are bounded by the
//     slot capacity.
//   - No Unicode normalization, locale-aware ordering, or grapheme handling.

module stage1_xrt_map

import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_MAP_MIN_CAPACITY = 8
constant STAGE1_XRT_MAP_MAX_CAPACITY = 1073741824
constant STAGE1_XRT_MAP_MAX_ENTRIES = 751619276
constant STAGE1_XRT_MAP_LOAD_NUMERATOR = 7
constant STAGE1_XRT_MAP_LOAD_DENOMINATOR = 10

constant STAGE1_XRT_MAP_STATE_EMPTY = 0
constant STAGE1_XRT_MAP_STATE_OCCUPIED = 1
constant STAGE1_XRT_MAP_STATE_TOMBSTONE = 2

// ---------------------------------------------------------------- types

// Internal invariants (established by new/with_capacity, maintained by the
// API below): keys/values/states have equal length `capacity`; states only
// contain 0/1/2; length counts 1s; used counts 1s and 2s; capacity is 0 or a
// power of two in [MIN_CAPACITY, MAX_CAPACITY].  Do not construct or mutate
// fields outside this module.
record Stage1XrtMap {
    keys: [string],
    values: [integer],
    states: [integer],
    length: integer,
    used: integer,
}

record Stage1XrtMapEntry {
    key: string,
    value: integer,
}

record Stage1XrtMapStats {
    capacity: integer,
    length: integer,
    used: integer,
    tombstones: integer,
    empty_slots: integer,
    threshold: integer,
    load_per_mille: integer,
}

// Snapshot cursor for deterministic ascending-key iteration.  Fields are
// internal invariants maintained by iterator/iterator_next/iterator_reset.
record Stage1XrtMapIterator {
    entries: [Stage1XrtMapEntry],
    index: integer,
}

// ---------------------------------------------------------------- internal helpers

// Load threshold for a slot capacity: floor(capacity * 7 / 10).
function stage1_xrt_map_internal_threshold(capacity: integer) -> integer {
    if capacity <= 0 then {
        return 0
    }
    return (capacity * STAGE1_XRT_MAP_LOAD_NUMERATOR) / STAGE1_XRT_MAP_LOAD_DENOMINATOR
}

// Allocates a fresh, all-empty map with `capacity` slots.
function stage1_xrt_map_internal_alloc(capacity: integer) -> Stage1XrtMap {
    let mutable keys: [string] = []
    let mutable values: [integer] = []
    let mutable states: [integer] = []
    let mutable index = 0
    while index < capacity {
        keys.push("")
        values.push(0)
        states.push(STAGE1_XRT_MAP_STATE_EMPTY)
        index += 1
    }
    return Stage1XrtMap(keys: keys, values: values, states: states, length: 0, used: 0)
}

// String ordering by Unicode scalar value, which equals unsigned UTF-8 byte
// order for valid X strings.  Allocation-free (unlike stage1_xrt.string_compare).
function stage1_xrt_map_internal_string_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable index = 0
    while index < limit {
        let left = a[index] as integer
        let right = b[index] as integer
        if left < right then {
            return -1
        }
        if left > right then {
            return 1
        }
        index += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

// Stable merge sort of entries by ascending key.
function stage1_xrt_map_internal_sort_entries(items: [Stage1XrtMapEntry]) -> [Stage1XrtMapEntry] {
    let count = items.length()
    if count <= 1 then {
        return items
    }
    let middle = count / 2
    let mutable left: [Stage1XrtMapEntry] = []
    let mutable right: [Stage1XrtMapEntry] = []
    let mutable index = 0
    while index < middle {
        left.push(items[index])
        index += 1
    }
    while index < count {
        right.push(items[index])
        index += 1
    }
    let sorted_left = stage1_xrt_map_internal_sort_entries(left)
    let sorted_right = stage1_xrt_map_internal_sort_entries(right)
    let mutable out: [Stage1XrtMapEntry] = []
    let mutable left_index = 0
    let mutable right_index = 0
    while left_index < sorted_left.length() and right_index < sorted_right.length() {
        let left_key = sorted_left[left_index].key
        let right_key = sorted_right[right_index].key
        if stage1_xrt_map_internal_string_compare(left_key, right_key) <= 0 then {
            out.push(sorted_left[left_index])
            left_index += 1
        } else {
            out.push(sorted_right[right_index])
            right_index += 1
        }
    }
    while left_index < sorted_left.length() {
        out.push(sorted_left[left_index])
        left_index += 1
    }
    while right_index < sorted_right.length() {
        out.push(sorted_right[right_index])
        right_index += 1
    }
    return out
}

// Rebuilds the table at `new_capacity` (power of two, > 0) from the live
// entries only, purging tombstones.  `length` is unchanged; `used` becomes
// `length`.  Callers guarantee live entries fit in the new table.
function stage1_xrt_map_internal_rehash(mutable map: Stage1XrtMap, new_capacity: integer) {
    let old_keys = map.keys
    let old_values = map.values
    let old_states = map.states
    let old_capacity = old_states.length()
    let mutable new_keys: [string] = []
    let mutable new_values: [integer] = []
    let mutable new_states: [integer] = []
    let mutable slot = 0
    while slot < new_capacity {
        new_keys.push("")
        new_values.push(0)
        new_states.push(STAGE1_XRT_MAP_STATE_EMPTY)
        slot += 1
    }
    let mask = new_capacity - 1
    let mutable index = 0
    while index < old_capacity {
        if old_states[index] == STAGE1_XRT_MAP_STATE_OCCUPIED then {
            let key = old_keys[index]
            let value = old_values[index]
            let hash = stage1_xrt_map_hash_key(key)
            let mutable target = hash & mask
            let mutable placed = false
            let mutable probes = 0
            while not placed and probes < new_capacity {
                if new_states[target] == STAGE1_XRT_MAP_STATE_EMPTY then {
                    new_states[target] = STAGE1_XRT_MAP_STATE_OCCUPIED
                    new_keys[target] = key
                    new_values[target] = value
                    placed = true
                } else {
                    target = (target + 1) & mask
                    probes += 1
                }
            }
        }
        index += 1
    }
    map.keys = new_keys
    map.values = new_values
    map.states = new_states
    map.used = map.length
    return
}

// Returns the occupied slot index for `key`, or -1 when absent.
function stage1_xrt_map_internal_find(map: Stage1XrtMap, key: string) -> integer {
    let capacity = map.states.length()
    if capacity <= 0 or map.length <= 0 then {
        return -1
    }
    let mask = capacity - 1
    let hash = stage1_xrt_map_hash_key(key)
    let mutable index = hash & mask
    let mutable probes = 0
    while probes < capacity {
        let state = map.states[index]
        if state == STAGE1_XRT_MAP_STATE_EMPTY then {
            return -1
        }
        if state == STAGE1_XRT_MAP_STATE_OCCUPIED and map.keys[index] == key then {
            return index
        }
        index = (index + 1) & mask
        probes += 1
    }
    return -1
}

// ---------------------------------------------------------------- hashing

// Deterministic FNV-1a 32-bit hash over the UTF-8 bytes of `key`, returned in
// 0..0xFFFFFFFF.  See the header for the full hash contract.
function stage1_xrt_map_hash_key(key: string) -> integer {
    return stage1_xrt.fnv1a32_string(key)
}

// ---------------------------------------------------------------- construction

// Empty map with capacity 0 (unallocated); the first new-key insert allocates
// MIN_CAPACITY (8) slots.
function stage1_xrt_map_new() -> Stage1XrtMap {
    return Stage1XrtMap(keys: [], values: [], states: [], length: 0, used: 0)
}

// Allocates enough slot capacity to insert `expected_entries` new keys without
// a resize.  expected_entries = 0 returns an unallocated map (capacity 0).
// Negative values and values above MAX_ENTRIES return Result.error.
function stage1_xrt_map_with_capacity(expected_entries: integer) -> Result<Stage1XrtMap, Stage1XrtError> {
    if expected_entries < 0 or expected_entries > STAGE1_XRT_MAP_MAX_ENTRIES then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: expected entries " + string(expected_entries)
                + " must be between 0 and " + string(STAGE1_XRT_MAP_MAX_ENTRIES)))
    }
    if expected_entries == 0 then {
        return Result.ok(value: stage1_xrt_map_new())
    }
    let mutable slots = STAGE1_XRT_MAP_MIN_CAPACITY
    while stage1_xrt_map_internal_threshold(slots) < expected_entries {
        slots = slots * 2
    }
    return Result.ok(value: stage1_xrt_map_internal_alloc(slots))
}

// ---------------------------------------------------------------- observers

// Backing slot capacity: 0 when unallocated, otherwise a power of two in
// [MIN_CAPACITY, MAX_CAPACITY].
function stage1_xrt_map_capacity(map: Stage1XrtMap) -> integer {
    return map.states.length()
}

function stage1_xrt_map_length(map: Stage1XrtMap) -> integer {
    return map.length
}

// Alias of length.
function stage1_xrt_map_size(map: Stage1XrtMap) -> integer {
    return map.length
}

function stage1_xrt_map_is_empty(map: Stage1XrtMap) -> boolean {
    return map.length == 0
}

// Load threshold for the map's current capacity: floor(capacity * 7 / 10),
// or 0 when the map is unallocated.
function stage1_xrt_map_load_threshold(map: Stage1XrtMap) -> integer {
    return stage1_xrt_map_internal_threshold(map.states.length())
}

// On-demand capacity/load statistics.  See the header for field semantics.
function stage1_xrt_map_stats(map: Stage1XrtMap) -> Stage1XrtMapStats {
    let capacity = map.states.length()
    let mutable load_per_mille = 0
    if capacity > 0 then {
        load_per_mille = (map.length * 1000) / capacity
    }
    return Stage1XrtMapStats(
        capacity: capacity,
        length: map.length,
        used: map.used,
        tombstones: map.used - map.length,
        empty_slots: capacity - map.used,
        threshold: stage1_xrt_map_internal_threshold(capacity),
        load_per_mille: load_per_mille)
}

// Checks all internal invariants; see the header for the exact contract.
// Never mutates the map.
function stage1_xrt_map_validate(map: Stage1XrtMap) -> Result<unit, Stage1XrtError> {
    let key_count = map.keys.length()
    let value_count = map.values.length()
    let state_count = map.states.length()
    if key_count != value_count or key_count != state_count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: validate: parallel arrays have lengths "
                + string(key_count) + ", " + string(value_count) + ", " + string(state_count)))
    }
    let capacity = state_count
    if capacity != 0 then {
        if capacity < STAGE1_XRT_MAP_MIN_CAPACITY or capacity > STAGE1_XRT_MAP_MAX_CAPACITY then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: validate: capacity " + string(capacity)
                    + " is outside " + string(STAGE1_XRT_MAP_MIN_CAPACITY) + ".." + string(STAGE1_XRT_MAP_MAX_CAPACITY)))
        }
        if (capacity & (capacity - 1)) != 0 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: validate: capacity " + string(capacity) + " is not a power of two"))
        }
    }
    if map.length < 0 or map.used < 0 or map.length > map.used or map.used > capacity then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: validate: counters length=" + string(map.length)
                + " used=" + string(map.used) + " are inconsistent with capacity " + string(capacity)))
    }
    let mutable occupied = 0
    let mutable non_empty = 0
    let mutable index = 0
    while index < capacity {
        let state = map.states[index]
        if state == STAGE1_XRT_MAP_STATE_EMPTY then {
            if map.keys[index] != "" or map.values[index] != 0 then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_map: validate: empty slot " + string(index) + " carries data"))
            }
        } else if state == STAGE1_XRT_MAP_STATE_OCCUPIED then {
            occupied += 1
            non_empty += 1
        } else if state == STAGE1_XRT_MAP_STATE_TOMBSTONE then {
            non_empty += 1
            if map.keys[index] != "" or map.values[index] != 0 then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_map: validate: tombstone slot " + string(index) + " carries data"))
            }
        } else {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: validate: slot " + string(index) + " has invalid state " + string(state)))
        }
        index += 1
    }
    if occupied != map.length then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: validate: length " + string(map.length)
                + " does not match occupied slots " + string(occupied)))
    }
    if non_empty != map.used then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: validate: used " + string(map.used)
                + " does not match occupied+tombstone slots " + string(non_empty)))
    }
    // Counts are consistent now, so internal_find can probe normally.  Every
    // occupied key must be found at its own slot; duplicates leave at least
    // one copy unfindable.
    index = 0
    while index < capacity {
        if map.states[index] == STAGE1_XRT_MAP_STATE_OCCUPIED then {
            let slot = stage1_xrt_map_internal_find(map, map.keys[index])
            if slot != index then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_map: validate: key at slot " + string(index)
                        + " is not findable at its slot (duplicate or misplaced)"))
            }
        }
        index += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- lookup

function stage1_xrt_map_get(map: Stage1XrtMap, key: string) -> Option<integer> {
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot < 0 then {
        return Option.none
    }
    return Option.some(value: map.values[slot])
}

function stage1_xrt_map_get_or_default(map: Stage1XrtMap, key: string, fallback: integer) -> integer {
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot < 0 then {
        return fallback
    }
    return map.values[slot]
}

function stage1_xrt_map_contains(map: Stage1XrtMap, key: string) -> boolean {
    return stage1_xrt_map_internal_find(map, key) >= 0
}

// Alias of contains.
function stage1_xrt_map_contains_key(map: Stage1XrtMap, key: string) -> boolean {
    return stage1_xrt_map_internal_find(map, key) >= 0
}

// Returns the stored key/value pair as an entry, or Option.none when absent.
function stage1_xrt_map_get_entry(map: Stage1XrtMap, key: string) -> Option<Stage1XrtMapEntry> {
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot < 0 then {
        return Option.none
    }
    return Option.some(value: Stage1XrtMapEntry(key: map.keys[slot], value: map.values[slot]))
}

// ---------------------------------------------------------------- mutation

// Inserts or replaces `key`.  Returns Some(previous) when the key was present,
// or None when a new entry was added.  Existing-key updates never resize.
function stage1_xrt_map_insert(mutable map: Stage1XrtMap, key: string, value: integer) -> Option<integer> {
    let mutable capacity = map.states.length()
    if capacity == 0 then {
        let fresh = stage1_xrt_map_internal_alloc(STAGE1_XRT_MAP_MIN_CAPACITY)
        map.keys = fresh.keys
        map.values = fresh.values
        map.states = fresh.states
        map.length = 0
        map.used = 0
        capacity = STAGE1_XRT_MAP_MIN_CAPACITY
    }
    let hash = stage1_xrt_map_hash_key(key)
    let mutable mask = capacity - 1
    let mutable index = hash & mask
    let mutable first_tombstone = -1
    let mutable found = -1
    let mutable insert_at = -1
    let mutable probes = 0
    let mutable stop = false
    while probes < capacity and not stop {
        let state = map.states[index]
        if state == STAGE1_XRT_MAP_STATE_EMPTY then {
            if first_tombstone >= 0 then {
                insert_at = first_tombstone
            } else {
                insert_at = index
            }
            stop = true
        } else if state == STAGE1_XRT_MAP_STATE_OCCUPIED and map.keys[index] == key then {
            found = index
            stop = true
        } else {
            if state == STAGE1_XRT_MAP_STATE_TOMBSTONE and first_tombstone < 0 then {
                first_tombstone = index
            }
            index = (index + 1) & mask
            probes += 1
        }
    }
    if found < 0 and insert_at < 0 and first_tombstone >= 0 then {
        // No empty slot within capacity probes; the table is full of live
        // entries and tombstones, so the first tombstone is the only slot.
        insert_at = first_tombstone
    }
    if found >= 0 then {
        let previous = map.values[found]
        map.values[found] = value
        return Option.some(value: previous)
    }
    // Prototype limit: at MAX_CAPACITY a completely full table cannot grow.
    if capacity >= STAGE1_XRT_MAP_MAX_CAPACITY and map.used >= capacity and map.length >= capacity then {
        return Option.none
    }
    let threshold = stage1_xrt_map_internal_threshold(capacity)
    if map.used + 1 > threshold then {
        let mutable new_capacity = capacity
        if capacity < STAGE1_XRT_MAP_MAX_CAPACITY and map.length + 1 > threshold then {
            new_capacity = capacity * 2
        }
        stage1_xrt_map_internal_rehash(map, new_capacity)
        capacity = map.states.length()
        mask = capacity - 1
        // The rebuilt table has no tombstones; recompute the insertion slot.
        let mutable target = hash & mask
        let mutable placed = false
        let mutable reprobes = 0
        while not placed and reprobes < capacity {
            if map.states[target] == STAGE1_XRT_MAP_STATE_EMPTY then {
                insert_at = target
                placed = true
            } else {
                target = (target + 1) & mask
                reprobes += 1
            }
        }
        if not placed then {
            return Option.none
        }
    }
    if insert_at < 0 then {
        return Option.none
    }
    let mutable was_tombstone = false
    if map.states[insert_at] == STAGE1_XRT_MAP_STATE_TOMBSTONE then {
        was_tombstone = true
    }
    map.states[insert_at] = STAGE1_XRT_MAP_STATE_OCCUPIED
    map.keys[insert_at] = key
    map.values[insert_at] = value
    map.length += 1
    if not was_tombstone then {
        map.used += 1
    }
    return Option.none
}

// Alias of insert.
function stage1_xrt_map_put(mutable map: Stage1XrtMap, key: string, value: integer) -> Option<integer> {
    return stage1_xrt_map_insert(map, key, value)
}

// Checked insert: like insert for valid maps, but adding a new key when
// length >= MAX_ENTRIES returns Result.error (entry-count overflow guard).
// Existing-key updates always succeed and never resize.
function stage1_xrt_map_try_insert(mutable map: Stage1XrtMap, key: string, value: integer) -> Result<Option<integer>, Stage1XrtError> {
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot >= 0 then {
        let previous = map.values[slot]
        map.values[slot] = value
        return Result.ok(value: Option.some(value: previous))
    }
    if map.length >= STAGE1_XRT_MAP_MAX_ENTRIES then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: try_insert would exceed maximum entries " + string(STAGE1_XRT_MAP_MAX_ENTRIES)))
    }
    when stage1_xrt_map_insert(map, key, value) is {
        Option.some(value: previous) => {
            return Result.ok(value: Option.some(value: previous))
        }
        Option.none => {
            return Result.ok(value: Option.none)
        }
    }
    return Result.ok(value: Option.none)
}

// Updates the value of an existing key and returns true; an absent key leaves
// the map unchanged and returns false.  Never inserts or resizes.
function stage1_xrt_map_update(mutable map: Stage1XrtMap, key: string, value: integer) -> boolean {
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot < 0 then {
        return false
    }
    map.values[slot] = value
    return true
}

// Removes `key`.  Returns Some(previous) when present, or None when absent.
// The slot becomes a tombstone; removing the last live entry clears all
// tombstones in place while retaining capacity.
function stage1_xrt_map_remove(mutable map: Stage1XrtMap, key: string) -> Option<integer> {
    let capacity = map.states.length()
    if capacity <= 0 or map.length <= 0 then {
        return Option.none
    }
    let slot = stage1_xrt_map_internal_find(map, key)
    if slot < 0 then {
        return Option.none
    }
    let removed = map.values[slot]
    map.states[slot] = STAGE1_XRT_MAP_STATE_TOMBSTONE
    map.keys[slot] = ""
    map.values[slot] = 0
    map.length -= 1
    if map.length == 0 then {
        let mutable index = 0
        while index < capacity {
            if map.states[index] != STAGE1_XRT_MAP_STATE_EMPTY then {
                map.states[index] = STAGE1_XRT_MAP_STATE_EMPTY
                map.keys[index] = ""
                map.values[index] = 0
            }
            index += 1
        }
        map.used = 0
    }
    return Option.some(value: removed)
}

// Removes all entries in place; capacity is retained for reuse.
function stage1_xrt_map_clear(mutable map: Stage1XrtMap) {
    let capacity = map.states.length()
    let mutable index = 0
    while index < capacity {
        map.states[index] = STAGE1_XRT_MAP_STATE_EMPTY
        map.keys[index] = ""
        map.values[index] = 0
        index += 1
    }
    map.length = 0
    map.used = 0
    return
}

// Rebuilds the table at exactly `new_capacity` (0 for an empty map, or a
// power of two in [MIN_CAPACITY, MAX_CAPACITY] whose load threshold is at
// least length).  Purging tombstones sets used = length.  Errors leave the
// map unchanged.
function stage1_xrt_map_resize(mutable map: Stage1XrtMap, new_capacity: integer) -> Result<unit, Stage1XrtError> {
    if new_capacity != 0 then {
        if new_capacity < STAGE1_XRT_MAP_MIN_CAPACITY or new_capacity > STAGE1_XRT_MAP_MAX_CAPACITY then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: resize capacity " + string(new_capacity)
                    + " must be 0 or a power of two between " + string(STAGE1_XRT_MAP_MIN_CAPACITY)
                    + " and " + string(STAGE1_XRT_MAP_MAX_CAPACITY)))
        }
        if (new_capacity & (new_capacity - 1)) != 0 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: resize capacity " + string(new_capacity)
                    + " must be 0 or a power of two between " + string(STAGE1_XRT_MAP_MIN_CAPACITY)
                    + " and " + string(STAGE1_XRT_MAP_MAX_CAPACITY)))
        }
    }
    if new_capacity == 0 then {
        if map.length != 0 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_map: resize to 0 requires an empty map, length is " + string(map.length)))
        }
        map.keys = []
        map.values = []
        map.states = []
        map.length = 0
        map.used = 0
        return Result.ok(value: ())
    }
    let threshold = stage1_xrt_map_internal_threshold(new_capacity)
    if map.length > threshold then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: resize capacity " + string(new_capacity)
                + " holds at most " + string(threshold) + " entries, map has " + string(map.length)))
    }
    stage1_xrt_map_internal_rehash(map, new_capacity)
    return Result.ok(value: ())
}

// Ensures room for `additional_entries` new keys under the load threshold.
// Negative values and length + additional_entries > MAX_ENTRIES return
// Result.error.  Grows to the smallest sufficient power-of-two capacity
// (rehashing and purging tombstones); never shrinks.
function stage1_xrt_map_reserve(mutable map: Stage1XrtMap, additional_entries: integer) -> Result<unit, Stage1XrtError> {
    if additional_entries < 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: reserve additional entries " + string(additional_entries)
                + " must not be negative"))
    }
    if additional_entries > STAGE1_XRT_MAP_MAX_ENTRIES or map.length > STAGE1_XRT_MAP_MAX_ENTRIES - additional_entries then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: reserve " + string(additional_entries) + " from length "
                + string(map.length) + " exceeds maximum entries " + string(STAGE1_XRT_MAP_MAX_ENTRIES)))
    }
    let required = map.length + additional_entries
    if required == 0 then {
        return Result.ok(value: ())
    }
    let capacity = map.states.length()
    if capacity > 0 and stage1_xrt_map_internal_threshold(capacity) >= required then {
        return Result.ok(value: ())
    }
    let mutable slots = capacity
    if slots < STAGE1_XRT_MAP_MIN_CAPACITY then {
        slots = STAGE1_XRT_MAP_MIN_CAPACITY
    }
    while stage1_xrt_map_internal_threshold(slots) < required {
        slots = slots * 2
    }
    if slots == capacity then {
        return Result.ok(value: ())
    }
    stage1_xrt_map_internal_rehash(map, slots)
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- snapshots

// Live entries sorted by ascending key (Unicode scalar / UTF-8 byte order).
// The returned list is a fresh snapshot; mutating it does not affect the map.
function stage1_xrt_map_entries(map: Stage1XrtMap) -> [Stage1XrtMapEntry] {
    let mutable out: [Stage1XrtMapEntry] = []
    let capacity = map.states.length()
    let mutable index = 0
    while index < capacity {
        if map.states[index] == STAGE1_XRT_MAP_STATE_OCCUPIED then {
            out.push(Stage1XrtMapEntry(key: map.keys[index], value: map.values[index]))
        }
        index += 1
    }
    return stage1_xrt_map_internal_sort_entries(out)
}

function stage1_xrt_map_keys(map: Stage1XrtMap) -> [string] {
    let entries = stage1_xrt_map_entries(map)
    let mutable out: [string] = []
    let mutable index = 0
    while index < entries.length() {
        out.push(entries[index].key)
        index += 1
    }
    return out
}

function stage1_xrt_map_values(map: Stage1XrtMap) -> [integer] {
    let entries = stage1_xrt_map_entries(map)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < entries.length() {
        out.push(entries[index].value)
        index += 1
    }
    return out
}

// Sorted-order indexed access (0 <= index < length); out-of-range indices
// return Result.error.  Recomputes the sorted snapshot on each call.
function stage1_xrt_map_entry_at(map: Stage1XrtMap, index: integer) -> Result<Stage1XrtMapEntry, Stage1XrtError> {
    let entries = stage1_xrt_map_entries(map)
    if index < 0 or index >= entries.length() then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_map: entry index " + string(index) + " is out of range 0.." + string(entries.length())))
    }
    return Result.ok(value: entries[index])
}

function stage1_xrt_map_key_at(map: Stage1XrtMap, index: integer) -> Result<string, Stage1XrtError> {
    when stage1_xrt_map_entry_at(map, index) is {
        Result.ok(value: entry) => {
            return Result.ok(value: entry.key)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1XrtError(message: "stage1_xrt_map: key_at failed"))
}

function stage1_xrt_map_value_at(map: Stage1XrtMap, index: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_map_entry_at(map, index) is {
        Result.ok(value: entry) => {
            return Result.ok(value: entry.value)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1XrtError(message: "stage1_xrt_map: value_at failed"))
}

// ---------------------------------------------------------------- iteration

// Snapshots the sorted entries and returns a forward cursor over them.
function stage1_xrt_map_iterator(map: Stage1XrtMap) -> Stage1XrtMapIterator {
    return Stage1XrtMapIterator(entries: stage1_xrt_map_entries(map), index: 0)
}

// Returns the next entry in ascending key order, or Option.none after the
// last entry.  Repeated calls past the end keep returning none.
function stage1_xrt_map_iterator_next(mutable it: Stage1XrtMapIterator) -> Option<Stage1XrtMapEntry> {
    let count = it.entries.length()
    if it.index < 0 or it.index >= count then {
        return Option.none
    }
    let entry = it.entries[it.index]
    it.index += 1
    return Option.some(value: entry)
}

function stage1_xrt_map_iterator_has_next(it: Stage1XrtMapIterator) -> boolean {
    return it.index >= 0 and it.index < it.entries.length()
}

// Number of entries already consumed, clamped to 0..length.
function stage1_xrt_map_iterator_position(it: Stage1XrtMapIterator) -> integer {
    let count = it.entries.length()
    if it.index < 0 then {
        return 0
    }
    if it.index > count then {
        return count
    }
    return it.index
}

// Rewinds the cursor to the first entry of the same snapshot.
function stage1_xrt_map_iterator_reset(mutable it: Stage1XrtMapIterator) {
    it.index = 0
    return
}
