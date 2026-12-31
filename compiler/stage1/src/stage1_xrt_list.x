// X stage1 runtime-core pure-X dynamic vector/list prototype (module stage1_xrt_list)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X prototype of a
// runtime-level dynamic array/vector for a future X-implemented runtime.
// Nothing in the compiler, stage1 self-hosting compiler, or stdlib imports it
// yet; it is only exercised by `compiler/stage1/tests/xrt_list_smoke.x` and
// `compiler/stage1/tests/xrt_map_list_wave7_smoke.x`.
//
// Design constraints:
//   - Pure X source only, no third-party dependencies.  The only import is
//     `stage1_xrt` for the shared `Stage1XrtError` type (the same error type
//     used by `stage1_xrt_bytes_api` and `stage1_xrt_fmt`).  No `_runtime_*`
//     primitives are called directly.
//   - Generic record `Stage1XrtVec<T>` was chosen over separate integer and
//     string variants because X generics work cleanly: stdlib already defines
//     generic records (`collections.Deque<T>`, `ring.Ring<T>`, `maps.MapEntry<K, V>`)
//     and generic functions over `[T]` (`lists.*<T>`), and the stage0 C23
//     backend instantiates them.  One implementation therefore serves every
//     element type with an identical API and no duplicated logic.
//   - Prototype storage: an ordinary X `[T]` list (`items`) whose length IS
//     the vector length, plus a `capacity` integer tracking the logical
//     reserved capacity.  X lists have no uninitialized slot or default value
//     for an arbitrary `T`, so capacity is a tracked bound rather than
//     preallocated storage: `with_capacity` and `reserve` record a larger
//     bound without allocating, and the backing X list grows itself as
//     elements are pushed.  A future runtime can replace the backing store
//     with raw memory without changing callers.
//   - Deterministic growth policy (mirrors `stage1_xrt` buffer growth):
//     MIN_CAPACITY is 16.  `new()` starts at capacity 0; `with_capacity(n)`
//     uses exactly n (0 <= n <= MAX_CAPACITY); `from_list(items)` uses the
//     exact input length; `slice` and `concat` use the exact result length;
//     `clone`/`copy` preserve the source capacity.  Whenever `push`, `insert`,
//     `resize`, `reserve`, or `extend` needs more capacity, the new capacity
//     starts at max(current_capacity, 16) and doubles until it is at least the
//     required length, clamped to MAX_CAPACITY.  Capacity never shrinks on
//     `pop`, `remove`, `clear`, `truncate`, or `extend`.  Repeated `push` is
//     amortized O(1) (capacity doubling plus backing list append).
//   - Bounds and error contract: every indexed operation checks bounds before
//     mutating anything.  Failures return `Result.error` with a deterministic
//     `Stage1XrtError.message` and leave the vector unchanged.  `pop` returns
//     `Option.none` on an empty vector; `clear`, `reverse`, and the observers
//     are total except `first`/`last` on an empty vector.  Error conditions:
//     `with_capacity` outside 0..MAX_CAPACITY; `reserve`, `push`, `insert`,
//     `resize`, `concat`, and `extend` whose resulting length would exceed
//     MAX_CAPACITY; out-of-range indices for `get`/`set` (0 <= i < length),
//     `insert` (0 <= i <= length), `remove`/`swap` (0 <= i < length),
//     `truncate` (0 <= n <= length), and `slice` (0 <= start <= end <= length,
//     half-open `[start, end)`); and `first`/`last` on an empty vector.
//   - Aliasing: `from_list` copies its input list; `to_list`, `slice`,
//     `clone`/`copy`, `concat`, and `iterator` return fresh storage or
//     snapshots; and two distinct vectors never share a backing list.  Note
//     that in X records are reference objects, so assigning a vector to
//     another variable aliases that same vector (use `clone` or `copy` for an
//     independent copy), exactly like any mutable container.
//
// Public API (qualified as stage1_xrt_list.<name>):
//
//   Types:
//     Stage1XrtVec<T>                        // fields items: [T], capacity: integer
//                                            // internal invariants; construct via API only
//     Stage1XrtVecIterator<T>                // snapshot cursor: items: [T], index: integer
//                                            // internal invariants; create via iterator()
//
//   Constants:
//     MIN_CAPACITY = 16                      // first growth step from below 16
//     MAX_CAPACITY = 4611686018427387903     // INT64_HALF_MAX; capacity arithmetic guard
//
//   Construction:
//     new() -> Stage1XrtVec<T>                              // empty, capacity 0
//     with_capacity(capacity) -> Result<Stage1XrtVec<T>, Stage1XrtError>
//     from_list(items: [T]) -> Stage1XrtVec<T>              // copies; capacity = length
//     clone(vec) -> Stage1XrtVec<T>                         // copies; keeps capacity
//     copy(vec) -> Stage1XrtVec<T>                          // alias of clone
//
//   Observers:
//     length(vec) -> integer
//     capacity(vec) -> integer
//     is_empty(vec) -> boolean
//     get(vec, index) -> Result<T, Stage1XrtError>
//     first(vec) -> Result<T, Stage1XrtError>               // error when empty
//     last(vec) -> Result<T, Stage1XrtError>                // error when empty
//     to_list(vec) -> [T]                                   // fresh copy
//
//   Mutation:
//     push(mutable vec, value) -> Result<unit, Stage1XrtError>
//     pop(mutable vec) -> Option<T>                         // none when empty
//     set(mutable vec, index, value) -> Result<unit, Stage1XrtError>
//     insert(mutable vec, index, value) -> Result<unit, Stage1XrtError>
//     remove(mutable vec, index) -> Result<T, Stage1XrtError>
//     clear(mutable vec)                                    // keeps capacity
//     reserve(mutable vec, additional) -> Result<unit, Stage1XrtError>
//     truncate(mutable vec, new_length) -> Result<unit, Stage1XrtError>
//     resize(mutable vec, new_length, value) -> Result<unit, Stage1XrtError>
//     reverse(mutable vec)                                  // in place
//     swap(mutable vec, first, second) -> Result<unit, Stage1XrtError>
//     extend(mutable vec, other: Stage1XrtVec<T>) -> Result<unit, Stage1XrtError>
//
//   Bulk / queries:
//     slice(vec, start, end) -> Result<Stage1XrtVec<T>, Stage1XrtError>
//                                            // fresh copy of [start, end)
//     concat(a, b) -> Result<Stage1XrtVec<T>, Stage1XrtError>
//                                            // fresh vector, capacity = a.length + b.length
//     contains(vec, value) -> boolean        // uses element `==`
//     equal(a, b) -> boolean                 // uses element `==`
//     index_of(vec, value) -> Option<integer>        // first match
//     last_index_of(vec, value) -> Option<integer>   // last match
//     count(vec, value) -> integer           // number of matching elements
//
//   Deterministic iteration:
//     iterator(vec) -> Stage1XrtVecIterator<T>
//     iterator_next(mutable it) -> Option<T>
//     iterator_has_next(it) -> boolean
//     iterator_position(it) -> integer       // elements consumed
//     iterator_reset(mutable it)
//
// Element equality: `contains`, `equal`, `index_of`, `last_index_of`, and
// `count` compare elements with X's generic `==`, so the element type must
// support it (integers, booleans, characters, strings, records/choices with
// value equality).  `!=` is not used because it is not allowed on choice
// types; comparisons are written as `not (a == b)`.
//
// Bulk semantics:
//   - `copy` is an alias of `clone`: independent storage, same capacity.
//   - `concat(a, b)` returns a fresh vector containing a's elements followed
//     by b's elements, with capacity exactly a.length + b.length (like
//     `from_list` and `slice`), independent of both inputs.  If the combined
//     length would exceed MAX_CAPACITY it returns Result.error and allocates
//     nothing (this guard is arithmetic; real X lists cannot reach that size).
//   - `extend(mutable vec, other)` appends a snapshot of `other`'s elements.
//     Because the snapshot is taken first, `extend(vec, vec)` doubles the
//     contents safely.  It grows capacity by the standard policy when needed,
//     never shrinks, and returns Result.error without modifying `vec` if the
//     combined length would exceed MAX_CAPACITY (again unreachable with real
//     list lengths, but the sum is guarded against signed overflow).
//   - `first` and `last` return Result.error on an empty vector.
//   - `iterator(vec)` snapshots the elements (a fresh copy) and returns a
//     forward cursor.  `iterator_next` yields elements in index order and
//     returns Option.none after the end (repeated calls keep returning none).
//     `iterator_has_next` tests whether another element remains;
//     `iterator_position` is the number of elements consumed, clamped to
//     0..snapshot length; `iterator_reset` rewinds to the first element.  The snapshot
//     is independent of later vector mutations; create a new iterator to
//     observe changes.
//   - Search helpers use element `==` and return the first/last matching
//     index or Option.none; `count` returns the number of matches.
//
// Complexity: `push` (amortized), `pop`, `get`, `set`, `length`, `capacity`,
// and `swap` are O(1); `insert` and `remove` shift up to O(n) elements;
// `slice`, `from_list`, `to_list`, `clone`, `copy`, `concat`, `extend`,
// `contains`, `equal`, `index_of`, `last_index_of`, `count`, `reverse`, and
// `iterator` (snapshot copy) are O(n), and `iterator_next` is O(1).
//
// Explicit limitations:
//   - Prototype backed by an X list/array: capacity is logical tracking, not
//     preallocated memory, and the backing list's own internal growth is not
//     exposed.  There is no `shrink_to_fit`; capacity is monotonic until the
//     vector is dropped.  `reserve` with additional <= 0 is a no-op.
//   - `from_list` assumes the input list length fits the prototype bound; in
//     practice MAX_CAPACITY (about 4.6e18 elements) is unreachable.  If a
//     caller somehow passed a longer list, its capacity would equal that
//     length and subsequent growth would report the capacity error.
//   - No sorting, map/filter callbacks, custom allocator, or view slices
//     (`slice` returns an independent copy; `iterator` holds a snapshot copy).
//     `contains`, `equal`, and the search helpers have no comparator
//     callback; they rely on runtime `==` semantics, so function values,
//     maps, or cyclic structures may compare by identity or behave
//     differently than structural equality.
//   - Single-threaded prototype: not thread-safe and no shared-growth alias
//     protection (stage1 is single-threaded).  `Stage1XrtVec` fields are
//     invariants established by this API; callers must not construct or
//     mutate them directly.  Memory exhaustion is not recoverable; MAX_CAPACITY
//     guards arithmetic only.

module stage1_xrt_list

import stage1_xrt

// ---------------------------------------------------------------- types and constants

// Dynamic vector prototype.  `items.length()` is the logical length; `capacity`
// is always >= items.length() and is grown deterministically by this module.
// Callers must treat both fields as read-only internals and use the API below.
record Stage1XrtVec<T> {
    items: [T],
    capacity: integer,
}

// Snapshot cursor for deterministic forward iteration.  Fields are internal
// invariants maintained by iterator/iterator_next/iterator_reset.
record Stage1XrtVecIterator<T> {
    items: [T],
    index: integer,
}

// Minimum capacity selected when growth starts from a smaller capacity.
constant STAGE1_XRT_LIST_MIN_CAPACITY = 16
// INT64_HALF_MAX, matching stage1_xrt's buffer overflow guard.
constant STAGE1_XRT_LIST_MAX_CAPACITY = 4611686018427387903

// ---------------------------------------------------------------- internal helpers

// Deterministic capacity growth: start at max(current, MIN_CAPACITY), double
// until >= need, clamp to MAX_CAPACITY.  Callers guarantee 1 <= need <= MAX.
function stage1_xrt_list_internal_grow(current: integer, need: integer) -> integer {
    let mutable next_capacity = current
    if next_capacity < STAGE1_XRT_LIST_MIN_CAPACITY then {
        next_capacity = STAGE1_XRT_LIST_MIN_CAPACITY
    }
    while next_capacity < need {
        if next_capacity > STAGE1_XRT_LIST_MAX_CAPACITY / 2 then {
            next_capacity = STAGE1_XRT_LIST_MAX_CAPACITY
        } else {
            next_capacity = next_capacity * 2
        }
    }
    return next_capacity
}

function stage1_xrt_list_internal_index_error(index: integer, count: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_list: index " + string(index) + " is out of range 0.." + string(count))
}

function stage1_xrt_list_internal_capacity_error(capacity: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_list: capacity " + string(capacity) + " must be between 0 and " + string(STAGE1_XRT_LIST_MAX_CAPACITY))
}

// ---------------------------------------------------------------- construction

function stage1_xrt_list_new<T>() -> Stage1XrtVec<T> {
    return Stage1XrtVec(items: [], capacity: 0)
}

// Creates an empty vector whose logical capacity is exactly `capacity`.
// Negative capacities and capacities above MAX_CAPACITY return Result.error.
// Capacity is a tracked bound (no backing storage is preallocated).
function stage1_xrt_list_with_capacity<T>(capacity: integer) -> Result<Stage1XrtVec<T>, Stage1XrtError> {
    if capacity < 0 or capacity > STAGE1_XRT_LIST_MAX_CAPACITY then {
        return Result.error(problem: stage1_xrt_list_internal_capacity_error(capacity))
    }
    return Result.ok(value: Stage1XrtVec(items: [], capacity: capacity))
}

// Copies the elements of `items` into a new vector.  Capacity equals the input
// length, so the first push beyond it grows by the standard policy.
function stage1_xrt_list_from_list<T>(items: [T]) -> Stage1XrtVec<T> {
    let count = items.length()
    let mutable copy: [T] = []
    let mutable index = 0
    while index < count {
        copy.push(items[index])
        index += 1
    }
    return Stage1XrtVec(items: copy, capacity: count)
}

// Returns an independent copy of `vec` with the same elements and capacity.
function stage1_xrt_list_clone<T>(vec: Stage1XrtVec<T>) -> Stage1XrtVec<T> {
    let count = vec.items.length()
    let mutable copy: [T] = []
    let mutable index = 0
    while index < count {
        copy.push(vec.items[index])
        index += 1
    }
    return Stage1XrtVec(items: copy, capacity: vec.capacity)
}

// Alias of clone: independent storage, same elements and capacity.
function stage1_xrt_list_copy<T>(vec: Stage1XrtVec<T>) -> Stage1XrtVec<T> {
    return stage1_xrt_list_clone(vec)
}

// ---------------------------------------------------------------- observers

function stage1_xrt_list_length<T>(vec: Stage1XrtVec<T>) -> integer {
    return vec.items.length()
}

function stage1_xrt_list_capacity<T>(vec: Stage1XrtVec<T>) -> integer {
    return vec.capacity
}

function stage1_xrt_list_is_empty<T>(vec: Stage1XrtVec<T>) -> boolean {
    return vec.items.length() == 0
}

// Bounds-checked read: 0 <= index < length, otherwise Result.error.
function stage1_xrt_list_get<T>(vec: Stage1XrtVec<T>, index: integer) -> Result<T, Stage1XrtError> {
    let count = vec.items.length()
    if index < 0 or index >= count then {
        return Result.error(problem: stage1_xrt_list_internal_index_error(index, count))
    }
    return Result.ok(value: vec.items[index])
}

// Returns a fresh list copy of the elements; mutating the result does not
// affect the vector.
function stage1_xrt_list_to_list<T>(vec: Stage1XrtVec<T>) -> [T] {
    let count = vec.items.length()
    let mutable out: [T] = []
    let mutable index = 0
    while index < count {
        out.push(vec.items[index])
        index += 1
    }
    return out
}

// Bounds-checked first element; empty vectors return Result.error.
function stage1_xrt_list_first<T>(vec: Stage1XrtVec<T>) -> Result<T, Stage1XrtError> {
    let count = vec.items.length()
    if count == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: first of empty vector"))
    }
    return Result.ok(value: vec.items[0])
}

// Bounds-checked last element; empty vectors return Result.error.
function stage1_xrt_list_last<T>(vec: Stage1XrtVec<T>) -> Result<T, Stage1XrtError> {
    let count = vec.items.length()
    if count == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: last of empty vector"))
    }
    return Result.ok(value: vec.items[count - 1])
}

// ---------------------------------------------------------------- mutation

// Appends `value`.  Grows capacity deterministically when full; only fails if
// growth would exceed MAX_CAPACITY, leaving the vector unchanged.
function stage1_xrt_list_push<T>(mutable vec: Stage1XrtVec<T>, value: T) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    if count + 1 > vec.capacity then {
        if count >= STAGE1_XRT_LIST_MAX_CAPACITY then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_list: push would exceed maximum capacity " + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
        }
        vec.capacity = stage1_xrt_list_internal_grow(vec.capacity, count + 1)
    }
    vec.items.push(value)
    return Result.ok(value: ())
}

// Removes and returns the last element, or Option.none when empty.  Capacity
// is unchanged.
function stage1_xrt_list_pop<T>(mutable vec: Stage1XrtVec<T>) -> Option<T> {
    let count = vec.items.length()
    if count == 0 then {
        return Option.none
    }
    let value = vec.items[count - 1]
    vec.items.pop()
    return Option.some(value: value)
}

// Bounds-checked write: 0 <= index < length.  Errors leave the vector
// unchanged.
function stage1_xrt_list_set<T>(mutable vec: Stage1XrtVec<T>, index: integer, value: T) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    if index < 0 or index >= count then {
        return Result.error(problem: stage1_xrt_list_internal_index_error(index, count))
    }
    vec.items[index] = value
    return Result.ok(value: ())
}

// Inserts `value` before `index`; 0 <= index <= length (index == length
// appends).  Elements at/after index shift right by one.  Grows capacity when
// needed; errors leave the vector unchanged.
function stage1_xrt_list_insert<T>(mutable vec: Stage1XrtVec<T>, index: integer, value: T) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    if index < 0 or index > count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: insert index " + string(index) + " is out of range 0.." + string(count)))
    }
    if count + 1 > vec.capacity then {
        if count >= STAGE1_XRT_LIST_MAX_CAPACITY then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_list: insert would exceed maximum capacity " + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
        }
        vec.capacity = stage1_xrt_list_internal_grow(vec.capacity, count + 1)
    }
    vec.items.push(value)
    let mutable position = count
    while position > index {
        vec.items[position] = vec.items[position - 1]
        position -= 1
    }
    vec.items[index] = value
    return Result.ok(value: ())
}

// Removes and returns the element at `index`; 0 <= index < length.  Later
// elements shift left by one; capacity is unchanged.  Errors leave the vector
// unchanged.
function stage1_xrt_list_remove<T>(mutable vec: Stage1XrtVec<T>, index: integer) -> Result<T, Stage1XrtError> {
    let count = vec.items.length()
    if index < 0 or index >= count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: remove index " + string(index) + " is out of range 0.." + string(count)))
    }
    let removed = vec.items[index]
    let mutable position = index
    while position < count - 1 {
        vec.items[position] = vec.items[position + 1]
        position += 1
    }
    vec.items.pop()
    return Result.ok(value: removed)
}

// Drops all elements but keeps the tracked capacity for reuse.
function stage1_xrt_list_clear<T>(mutable vec: Stage1XrtVec<T>) {
    vec.items.clear()
    return
}

// Ensures room for `additional` more elements.  additional <= 0 is a no-op;
// requests whose length + additional exceeds MAX_CAPACITY return Result.error
// and leave capacity unchanged.  Never reduces capacity and never changes
// length.
function stage1_xrt_list_reserve<T>(mutable vec: Stage1XrtVec<T>, additional: integer) -> Result<unit, Stage1XrtError> {
    if additional <= 0 then {
        return Result.ok(value: ())
    }
    let count = vec.items.length()
    if additional > STAGE1_XRT_LIST_MAX_CAPACITY or count > STAGE1_XRT_LIST_MAX_CAPACITY - additional then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: reserve " + string(additional) + " from length " + string(count) + " exceeds maximum capacity " + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
    }
    let need = count + additional
    if need <= vec.capacity then {
        return Result.ok(value: ())
    }
    vec.capacity = stage1_xrt_list_internal_grow(vec.capacity, need)
    return Result.ok(value: ())
}

// Shrinks the logical length to new_length (0 <= new_length <= length) by
// dropping trailing elements; capacity is unchanged.  Errors leave the vector
// unchanged.
function stage1_xrt_list_truncate<T>(mutable vec: Stage1XrtVec<T>, new_length: integer) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    if new_length < 0 or new_length > count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: truncate length " + string(new_length) + " is out of range 0.." + string(count)))
    }
    while vec.items.length() > new_length {
        vec.items.pop()
    }
    return Result.ok(value: ())
}

// Resizes to new_length: truncates when shorter, appends `value` when longer
// (growing capacity deterministically).  new_length must be in
// 0..MAX_CAPACITY; errors leave the vector unchanged.
function stage1_xrt_list_resize<T>(mutable vec: Stage1XrtVec<T>, new_length: integer, value: T) -> Result<unit, Stage1XrtError> {
    if new_length < 0 or new_length > STAGE1_XRT_LIST_MAX_CAPACITY then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: resize length " + string(new_length) + " is out of range 0.." + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
    }
    let count = vec.items.length()
    if new_length <= count then {
        while vec.items.length() > new_length {
            vec.items.pop()
        }
        return Result.ok(value: ())
    }
    if new_length > vec.capacity then {
        vec.capacity = stage1_xrt_list_internal_grow(vec.capacity, new_length)
    }
    while vec.items.length() < new_length {
        vec.items.push(value)
    }
    return Result.ok(value: ())
}

// Reverses elements in place.  Capacity is unchanged.
function stage1_xrt_list_reverse<T>(mutable vec: Stage1XrtVec<T>) {
    let mutable left = 0
    let mutable right = vec.items.length() - 1
    while left < right {
        let saved = vec.items[left]
        vec.items[left] = vec.items[right]
        vec.items[right] = saved
        left += 1
        right -= 1
    }
    return
}

// Swaps elements at `first` and `second`; both indices must be in 0..length.
// Swapping an index with itself is a valid no-op.  Errors leave the vector
// unchanged.
function stage1_xrt_list_swap<T>(mutable vec: Stage1XrtVec<T>, first: integer, second: integer) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    if first < 0 or first >= count or second < 0 or second >= count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: swap indices (" + string(first) + ", " + string(second) + ") are out of range 0.." + string(count)))
    }
    if first != second then {
        let saved = vec.items[first]
        vec.items[first] = vec.items[second]
        vec.items[second] = saved
    }
    return Result.ok(value: ())
}

// Appends a snapshot of `other`'s elements.  Self-extension doubles the
// contents safely because the snapshot is taken before appending.  Grows
// capacity by the standard policy when needed; returns Result.error and leaves
// `vec` unchanged if the combined length would exceed MAX_CAPACITY.
function stage1_xrt_list_extend<T>(mutable vec: Stage1XrtVec<T>, other: Stage1XrtVec<T>) -> Result<unit, Stage1XrtError> {
    let count = vec.items.length()
    let other_count = other.items.length()
    if other_count > STAGE1_XRT_LIST_MAX_CAPACITY - count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: extend by " + string(other_count) + " from length "
                + string(count) + " exceeds maximum capacity " + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
    }
    if other_count == 0 then {
        return Result.ok(value: ())
    }
    let mutable snapshot: [T] = []
    let mutable index = 0
    while index < other_count {
        snapshot.push(other.items[index])
        index += 1
    }
    let need = count + other_count
    if need > vec.capacity then {
        vec.capacity = stage1_xrt_list_internal_grow(vec.capacity, need)
    }
    index = 0
    while index < snapshot.length() {
        vec.items.push(snapshot[index])
        index += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- bulk and queries

// Returns an independent copy of the half-open range [start, end) with
// capacity = end - start.  Requires 0 <= start <= end <= length.
function stage1_xrt_list_slice<T>(vec: Stage1XrtVec<T>, start: integer, end: integer) -> Result<Stage1XrtVec<T>, Stage1XrtError> {
    let count = vec.items.length()
    if start < 0 or end < start or end > count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: slice bounds [" + string(start) + ", " + string(end) + ") are out of range for length " + string(count)))
    }
    let result_length = end - start
    let mutable out: [T] = []
    let mutable index = start
    while index < end {
        out.push(vec.items[index])
        index += 1
    }
    return Result.ok(value: Stage1XrtVec(items: out, capacity: result_length))
}

// First-position linear search using element `==`.
function stage1_xrt_list_contains<T>(vec: Stage1XrtVec<T>, value: T) -> boolean {
    let count = vec.items.length()
    let mutable index = 0
    while index < count {
        if vec.items[index] == value then {
            return true
        }
        index += 1
    }
    return false
}

// Length-and-element equality using element `==`.
function stage1_xrt_list_equal<T>(a: Stage1XrtVec<T>, b: Stage1XrtVec<T>) -> boolean {
    let count = a.items.length()
    if count != b.items.length() then {
        return false
    }
    let mutable index = 0
    while index < count {
        if not (a.items[index] == b.items[index]) then {
            return false
        }
        index += 1
    }
    return true
}

// Fresh vector containing a's elements followed by b's elements; capacity is
// exactly a.length + b.length.  Independent of both inputs.  Returns
// Result.error if the combined length would exceed MAX_CAPACITY.
function stage1_xrt_list_concat<T>(a: Stage1XrtVec<T>, b: Stage1XrtVec<T>) -> Result<Stage1XrtVec<T>, Stage1XrtError> {
    let a_count = a.items.length()
    let b_count = b.items.length()
    if b_count > STAGE1_XRT_LIST_MAX_CAPACITY - a_count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_list: concat lengths " + string(a_count) + " + " + string(b_count)
                + " exceed maximum capacity " + string(STAGE1_XRT_LIST_MAX_CAPACITY)))
    }
    let total = a_count + b_count
    let mutable out: [T] = []
    let mutable index = 0
    while index < a_count {
        out.push(a.items[index])
        index += 1
    }
    index = 0
    while index < b_count {
        out.push(b.items[index])
        index += 1
    }
    return Result.ok(value: Stage1XrtVec(items: out, capacity: total))
}

// First index whose element equals `value`, or Option.none.
function stage1_xrt_list_index_of<T>(vec: Stage1XrtVec<T>, value: T) -> Option<integer> {
    let count = vec.items.length()
    let mutable index = 0
    while index < count {
        if vec.items[index] == value then {
            return Option.some(value: index)
        }
        index += 1
    }
    return Option.none
}

// Last index whose element equals `value`, or Option.none.
function stage1_xrt_list_last_index_of<T>(vec: Stage1XrtVec<T>, value: T) -> Option<integer> {
    let count = vec.items.length()
    let mutable index = count - 1
    while index >= 0 {
        if vec.items[index] == value then {
            return Option.some(value: index)
        }
        index -= 1
    }
    return Option.none
}

// Number of elements equal to `value` using element `==`.
function stage1_xrt_list_count<T>(vec: Stage1XrtVec<T>, value: T) -> integer {
    let count = vec.items.length()
    let mutable matches = 0
    let mutable index = 0
    while index < count {
        if vec.items[index] == value then {
            matches += 1
        }
        index += 1
    }
    return matches
}

// ---------------------------------------------------------------- iteration

// Snapshots the elements into a fresh list and returns a forward cursor.
function stage1_xrt_list_iterator<T>(vec: Stage1XrtVec<T>) -> Stage1XrtVecIterator<T> {
    return Stage1XrtVecIterator(items: stage1_xrt_list_to_list(vec), index: 0)
}

// Returns the next element in index order, or Option.none after the last
// element.  Repeated calls past the end keep returning none.
function stage1_xrt_list_iterator_next<T>(mutable it: Stage1XrtVecIterator<T>) -> Option<T> {
    let count = it.items.length()
    if it.index < 0 or it.index >= count then {
        return Option.none
    }
    let value = it.items[it.index]
    it.index += 1
    return Option.some(value: value)
}

function stage1_xrt_list_iterator_has_next<T>(it: Stage1XrtVecIterator<T>) -> boolean {
    return it.index >= 0 and it.index < it.items.length()
}

// Number of elements already consumed, clamped to 0..length.
function stage1_xrt_list_iterator_position<T>(it: Stage1XrtVecIterator<T>) -> integer {
    let count = it.items.length()
    if it.index < 0 then {
        return 0
    }
    if it.index > count then {
        return count
    }
    return it.index
}

// Rewinds the cursor to the first element of the same snapshot.
function stage1_xrt_list_iterator_reset<T>(mutable it: Stage1XrtVecIterator<T>) {
    it.index = 0
    return
}
