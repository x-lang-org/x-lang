// X standard library: collection capacity/iterator helpers (module coll2x)
//
// Complements collections/maps with the remaining VecDeque/BinaryHeap/
// BTree/HashMap/HashSet operations: capacity-aware wrappers over the list/
// map-backed containers (capacity reports current backing length; reserve/
// shrink are managed by the X GC-backed list and return success), plus
// range, splice, extract_if, swap_remove and iterator view helpers.

module coll2x

import collections
import errors
import hash2x
import maps
import vecx

choice TryReserveErrorKind {
    alloc_error,
    capacity_overflow,
}

record TryReserveError {
    kind_value: TryReserveErrorKind,
    message: string,
}

record VecDequeIter<T> {
    items: [T],
}

record VecDequeIterMut<T> {
    items: [T],
}

record VecDequeIntoIter<T> {
    items: [T],
}

record VecDequeDrain<T> {
    items: [T],
}

record VecDequeExtractIf<T> {
    items: [T],
}

record VecDequeSplice<T> {
    items: [T],
}

record BinaryHeapPeekMut<T> {
    items: [T],
}

record BinaryHeapDrain<T> {
    items: [T],
}

record BinaryHeapIntoIter<T> {
    items: [T],
}

record VecDrain<T> {
    items: [T],
}

record VecIntoIter<T> {
    items: [T],
}

record VecExtractIf<T> {
    items: [T],
}

record VecSplice<T> {
    items: [T],
}

record VecPeekMut<T> {
    items: [T],
}

record OccupiedEntry<K, V> {
    key: K,
    value: V,
}

record VacantEntry<K, V> {
    key: K,
}

record CursorMut<K, V> {
    key: K,
}

// ---- Deque/VecDeque helpers ----

function coll2x_deque_allocator<T>(deque: Deque<T>) -> integer { return 0 }

function coll2x_deque_capacity<T>(deque: Deque<T>) -> integer {
    return deque.items.length()
}

function coll2x_deque_reserve<T>(deque: Deque<T>, additional: integer) {
    if additional < 0 or deque.items.length() > 9223372036854775807 - additional then {
        _runtime_fail("coll2x.deque_reserve: capacity overflow")
    }
}

function coll2x_deque_reserve_exact<T>(deque: Deque<T>, additional: integer) {
    coll2x_deque_reserve(deque, additional)
}

function coll2x_deque_try_reserve<T>(deque: Deque<T>, additional: integer) -> Result<unit, TryReserveError> {
    if additional < 0 then {
        return Result.error(problem: TryReserveError(kind_value: TryReserveErrorKind.capacity_overflow, message: "negative capacity"))
    }
    if deque.items.length() > 9223372036854775807 - additional then {
        return Result.error(problem: TryReserveError(kind_value: TryReserveErrorKind.capacity_overflow, message: "capacity overflow"))
    }
    return Result.ok(value: ())
}

function coll2x_deque_try_reserve_exact<T>(deque: Deque<T>, additional: integer) -> Result<unit, TryReserveError> {
    return coll2x_deque_try_reserve(deque, additional)
}

function coll2x_deque_shrink_to_fit<T>(deque: Deque<T>) {
    let ignored = deque.items.length()
}

function coll2x_deque_shrink_to<T>(deque: Deque<T>, min_capacity: integer) {
    if min_capacity < 0 then { _runtime_fail("coll2x.deque_shrink_to: negative min capacity") }
}

function coll2x_deque_extend_from_within<T>(deque: Deque<T>, start: integer, end: integer) {
    let mutable items = deque.items
    let mutable i = start
    while i < end and i < items.length() {
        items.push(items[i])
        i += 1
    }
}

function coll2x_deque_retain_back<T>(deque: Deque<T>, predicate: function(T) -> boolean) {
    let mutable items = deque.items
    let mutable i = items.length() - 1
    let mutable keep: [T] = []
    while i >= 0 {
        if predicate(items[i]) then { keep.push(items[i]) }
        i -= 1
    }
    items.clear()
    i = keep.length() - 1
    while i >= 0 {
        items.push(keep[i])
        i -= 1
    }
}

function coll2x_deque_swap_remove_back<T>(deque: Deque<T>, index: integer) -> Option<T> {
    let mutable items = deque.items
    if index < 0 or index >= items.length() then { return Option.none }
    let removed = items[index]
    let last = items.length() - 1
    items[index] = items[last]
    items.pop()
    return Option.some(value: removed)
}

function coll2x_deque_swap_remove_front<T>(deque: Deque<T>, index: integer) -> Option<T> {
    let mutable items = deque.items
    if index < 0 or index >= items.length() then { return Option.none }
    if index != 0 then {
        let tmp = items[0]
        items[0] = items[index]
        items[index] = tmp
    }
    let removed = items[0]
    let mutable i = 1
    while i < items.length() {
        items[i - 1] = items[i]
        i += 1
    }
    items.pop()
    return Option.some(value: removed)
}

function coll2x_deque_range<T>(deque: Deque<T>, start: integer, end: integer) -> [T] {
    let items = deque.items
    let mutable out: [T] = []
    let mutable i = start
    while i < end and i < items.length() {
        if i >= 0 then { out.push(items[i]) }
        i += 1
    }
    return out
}

function coll2x_deque_range_mut<T>(deque: Deque<T>, start: integer, end: integer) -> [T] {
    return coll2x_deque_range(deque, start, end)
}

function coll2x_deque_extract_if<T>(deque: Deque<T>, predicate: function(T) -> boolean) -> [T] {
    let mutable items = deque.items
    let mutable kept: [T] = []
    let mutable extracted: [T] = []
    let mutable i = 0
    while i < items.length() {
        let value = items[i]
        if predicate(value) then { extracted.push(value) } else { kept.push(value) }
        i += 1
    }
    items.clear()
    i = 0
    while i < kept.length() {
        items.push(kept[i])
        i += 1
    }
    return extracted
}

function coll2x_deque_splice<T>(deque: Deque<T>, start: integer, end: integer, replacement: [T]) -> [T] {
    let mutable items = deque.items
    let mutable removed: [T] = []
    let mutable i = start
    while i < end and i < items.length() {
        removed.push(items[i])
        i += 1
    }
    let mutable result: [T] = []
    i = 0
    while i < start and i < items.length() {
        result.push(items[i])
        i += 1
    }
    i = 0
    while i < replacement.length() {
        result.push(replacement[i])
        i += 1
    }
    i = end
    while i < items.length() {
        result.push(items[i])
        i += 1
    }
    items.clear()
    i = 0
    while i < result.length() {
        items.push(result[i])
        i += 1
    }
    return removed
}

function coll2x_deque_iter_as_slices<T>(iter: VecDequeIter<T>) -> ([T], [T]) {
    let mutable empty: [T] = []
    return (iter.items, empty)
}

function coll2x_deque_iter_mut_as_slices<T>(iter: VecDequeIterMut<T>) -> ([T], [T]) {
    let mutable empty: [T] = []
    return (iter.items, empty)
}

function coll2x_deque_iter_mut_as_mut_slices<T>(iter: VecDequeIterMut<T>) -> ([T], [T]) {
    return coll2x_deque_iter_mut_as_slices(iter)
}

function coll2x_deque_iter_mut_into_slices<T>(iter: VecDequeIterMut<T>) -> ([T], [T]) {
    return coll2x_deque_iter_mut_as_slices(iter)
}

function coll2x_deque_iter_next<T>(iter: VecDequeIter<T>) -> Option<T> {
    let mutable items = iter.items
    if items.length() == 0 then { return Option.none }
    let first = items[0]
    let mutable i = 1
    let mutable rest: [T] = []
    while i < items.length() {
        rest.push(items[i])
        i += 1
    }
    items.clear()
    i = 0
    while i < rest.length() {
        items.push(rest[i])
        i += 1
    }
    return Option.some(value: first)
}

// ---- BinaryHeap helpers ----

function coll2x_heap_allocator<T>(heap: PriorityQueue<T>) -> integer { return 0 }

function coll2x_heap_capacity<T>(heap: PriorityQueue<T>) -> integer {
    return heap.items.length()
}

function coll2x_heap_reserve<T>(heap: PriorityQueue<T>, additional: integer) {
    if additional < 0 or heap.items.length() > 9223372036854775807 - additional then {
        _runtime_fail("coll2x.heap_reserve: capacity overflow")
    }
}

function coll2x_heap_reserve_exact<T>(heap: PriorityQueue<T>, additional: integer) {
    coll2x_heap_reserve(heap, additional)
}

function coll2x_heap_try_reserve<T>(heap: PriorityQueue<T>, additional: integer) -> Result<unit, TryReserveError> {
    if additional < 0 or heap.items.length() > 9223372036854775807 - additional then {
        return Result.error(problem: TryReserveError(kind_value: TryReserveErrorKind.capacity_overflow, message: "capacity overflow"))
    }
    return Result.ok(value: ())
}

function coll2x_heap_try_reserve_exact<T>(heap: PriorityQueue<T>, additional: integer) -> Result<unit, TryReserveError> {
    return coll2x_heap_try_reserve(heap, additional)
}

function coll2x_heap_shrink_to_fit<T>(heap: PriorityQueue<T>) {
    let ignored = heap.items.length()
}

function coll2x_heap_shrink_to<T>(heap: PriorityQueue<T>, min_capacity: integer) {
    if min_capacity < 0 then { _runtime_fail("coll2x.heap_shrink_to: negative min capacity") }
}

function coll2x_heap_peekmut_pop<T>(entry: BinaryHeapPeekMut<T>) -> Option<T> {
    let mutable items = entry.items
    let count = items.length()
    if count == 0 then { return Option.none }
    let top = items[0]
    let last = items.pop()
    let remaining = count - 1
    if remaining > 0 then {
        let mutable parent = 0
        let mutable done = false
        while not done {
            let left = parent * 2 + 1
            if left >= remaining then { done = true }
            else {
                let right = left + 1
                let mutable child = left
                if right < remaining and items[right] > items[left] then { child = right }
                if items[child] > last then {
                    items[parent] = items[child]
                    parent = child
                } else { done = true }
            }
        }
        items[parent] = last
    }
    return Option.some(value: top)
}

function coll2x_heap_peekmut_refresh<T>(entry: BinaryHeapPeekMut<T>) {
    // Restore max-heap order after the peeked top element was mutated.
    let mutable items = entry.items
    let n = items.length()
    let mutable parent = 0
    let mutable done = false
    while not done {
        let left = parent * 2 + 1
        if left >= n then { done = true }
        else {
            let right = left + 1
            let mutable child = left
            if right < n and items[right] > items[left] then { child = right }
            if items[child] > items[parent] then {
                let tmp = items[parent]
                items[parent] = items[child]
                items[child] = tmp
                parent = child
            } else { done = true }
        }
    }
}

function coll2x_heap_drain_allocator<T>(drain: BinaryHeapDrain<T>) -> integer { return 0 }

// ---- BTree/Hash map and set helpers ----

function coll2x_map_capacity<K, V>(map: {K: V}) -> integer {
    return maps.length(map)
}

function coll2x_map_hasher<K, V>(map: {K: V}) -> integer { return 0 }

function coll2x_map_reserve<K, V>(map: {K: V}, additional: integer) {
    if additional < 0 or maps.length(map) > 9223372036854775807 - additional then {
        _runtime_fail("coll2x.map_reserve: capacity overflow")
    }
}

function coll2x_map_shrink_to_fit<K, V>(map: {K: V}) {
    let ignored = maps.length(map)
}

function coll2x_map_shrink_to<K, V>(map: {K: V}, min_capacity: integer) {
    if min_capacity < 0 then { _runtime_fail("coll2x.map_shrink_to: negative min capacity") }
}

function coll2x_map_try_reserve<K, V>(map: {K: V}, additional: integer) -> Result<unit, TryReserveError> {
    if additional < 0 or maps.length(map) > 9223372036854775807 - additional then {
        return Result.error(problem: TryReserveError(kind_value: TryReserveErrorKind.capacity_overflow, message: "capacity overflow"))
    }
    return Result.ok(value: ())
}

function coll2x_map_get_disjoint_mut<K, V>(map: {K: V}, keys: [K]) -> [Option<V>] {
    let mutable out: [Option<V>] = []
    let mutable i = 0
    while i < keys.length() {
        out.push(maps.get(map, keys[i]))
        i += 1
    }
    return out
}

function coll2x_map_entry<K, V>(map: {K: V}, key: K) -> Option<V> {
    return maps.get(map, key)
}

function coll2x_map_extract_if<K, V>(map: {K: V}, predicate: function(K, V) -> boolean) -> [{K: V}] {
    let mutable removed: [{K: V}] = []
    let entries = maps.entries(map)
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        if predicate(entry.key, entry.value) then {
            let mutable one: {K: V} = {}
            one[entry.key] = entry.value
            removed.push(one)
        }
        i += 1
    }
    maps.delete_if(map, predicate)
    return removed
}

function coll2x_set_capacity<T>(set: Set<T>) -> integer {
    return set.members.length()
}

function coll2x_set_hasher<T>(set: Set<T>) -> integer { return 0 }

function coll2x_set_reserve<T>(set: Set<T>, additional: integer) {
    if additional < 0 or collections.set_length(set) > 9223372036854775807 - additional then {
        _runtime_fail("coll2x.set_reserve: capacity overflow")
    }
}

function coll2x_set_shrink_to_fit<T>(set: Set<T>) {
    let ignored = collections.set_length(set)
}

function coll2x_set_shrink_to<T>(set: Set<T>, min_capacity: integer) {
    if min_capacity < 0 then { _runtime_fail("coll2x.set_shrink_to: negative min capacity") }
}

function coll2x_set_try_reserve<T>(set: Set<T>, additional: integer) -> Result<unit, TryReserveError> {
    if additional < 0 or collections.set_length(set) > 9223372036854775807 - additional then {
        return Result.error(problem: TryReserveError(kind_value: TryReserveErrorKind.capacity_overflow, message: "capacity overflow"))
    }
    return Result.ok(value: ())
}

function coll2x_set_entry<T>(set: Set<T>, value: T) -> boolean {
    return collections.set_contains(set, value)
}

function coll2x_cursor_mut_with_mutable_key<K, V>(cursor: CursorMut<K, V>, key: K) -> CursorMut<K, V> {
    return CursorMut(key: key)
}

function coll2x_occupied_new<K, V>(key: K, value: V) -> OccupiedEntry<K, V> {
    return OccupiedEntry(key: key, value: value)
}

function coll2x_vacant_new<K, V>(key: K) -> VacantEntry<K, V> {
    return VacantEntry(key: key)
}

// ---- Vec iterator wrappers ----

function coll2x_vec_drain_as_slice<T>(drain: VecDrain<T>) -> [T] {
    return drain.items
}

function coll2x_vec_drain_keep_rest<T>(drain: VecDrain<T>) {
    // VecDrain holds the un-drained remainder; keeping it is the default state.
    let ignored = drain.items.length()
}

function coll2x_vec_into_iter_as_slice<T>(iter: VecIntoIter<T>) -> [T] {
    return iter.items
}

function coll2x_vec_into_iter_as_mut_slice<T>(iter: VecIntoIter<T>) -> [T] {
    return iter.items
}

function coll2x_vec_peekmut_pop<T>(entry: VecPeekMut<T>) -> Option<T> {
    if entry.items.length() == 0 then { return Option.none }
    return Option.some(value: entry.items[entry.items.length() - 1])
}

function coll2x_default_hasher_new() -> DefaultHasher { return hash2x.default_hasher_new() }
function coll2x_random_state_new() -> RandomState { return hash2x.random_state_new() }

// ---- VecEx allocator/parts helpers ----

function coll2x_vec_allocator<T>(vec: VecEx<T>) -> integer { return 0 }

function coll2x_vec_drain_allocator<T>(drain: VecDrain<T>) -> integer { return 0 }

function coll2x_vec_into_iter_allocator<T>(iter: VecIntoIter<T>) -> integer { return 0 }

function coll2x_vec_from_parts_in<T>(items: [T], capacity: integer) -> VecEx<T> {
    let mutable caps: [integer] = [capacity]
    return VecEx(items: items, capacity: caps)
}

function coll2x_vec_into_parts<T>(vec: VecEx<T>) -> ([T], integer) {
    return (vec.items, vec.capacity[0])
}

function coll2x_vec_spare_capacity_mut<T>(vec: VecEx<T>) -> [T] {
    let mutable empty: [T] = []
    return empty
}

function coll2x_vec_split_at_spare_mut<T>(vec: VecEx<T>) -> ([T], VecEx<T>) {
    return (vec.items, vec)
}
