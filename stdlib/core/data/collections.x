// X standard library: core container types (module collections)
//
// Set, Deque, PriorityQueue, SortedMap and BitSet are implemented in X on top
// of the core list/map types.  PriorityQueue and SortedMap use the core `<`
// ordering, which is well defined for integers, floats and strings.  The
// callback-based constructors (custom comparators / hash functions) are not
// yet exposed in this module subset, although the language now supports
// first-class function values; see stdlib/README.md.

module collections

import errors
import maps

record Set<T> {
    members: {T: boolean},
}

record Deque<T> {
    items: [T],
}

record PriorityQueue<T> {
    items: [T],
}

record SortedMapEntry<K, V> {
    key: K,
    value: V,
}

record SortedMap<K, V> {
    entries: [SortedMapEntry<K, V>],
}

record BitSet {
    flags: [boolean],
}

record SortedSet<T> {
    items: [T],
}

function collections_set<T>() -> Set<T> {
    return Set(members: {})
}

function collections_set_from_list<T>(items: [T]) -> Set<T> {
    let mutable result = collections_set()
    let mutable index = 0
    while index < items.length() {
        result.members[items[index]] = true
        index += 1
    }
    return result
}

function collections_set_add<T>(mutable set: Set<T>, value: T) -> boolean {
    if value in set.members then {
        return false
    }
    set.members[value] = true
    return true
}

function collections_set_remove<T>(mutable set: Set<T>, value: T) -> boolean {
    if not (value in set.members) then {
        return false
    }
    let mutable removed = maps.remove(set.members, value)
    when removed is {
        Option.some(value: old) => { return true }
        Option.none => { return false }
    }
}

function collections_set_contains<T>(set: Set<T>, value: T) -> boolean {
    return value in set.members
}

function collections_set_length<T>(set: Set<T>) -> integer {
    return set.members.length()
}

function collections_set_is_empty<T>(set: Set<T>) -> boolean {
    return set.members.length() == 0
}

function collections_set_clear<T>(mutable set: Set<T>) {
    set.members.clear()
}

function collections_set_to_list<T>(set: Set<T>) -> [T] {
    return set.members.keys()
}

function collections_set_clone<T>(set: Set<T>) -> Set<T> {
    let mutable result = collections_set()
    let keys = set.members.keys()
    let mutable index = 0
    while index < keys.length() {
        result.members[keys[index]] = true
        index += 1
    }
    return result
}

function collections_set_extend<T>(mutable set: Set<T>, other: Set<T>) {
    let keys = other.members.keys()
    let mutable index = 0
    while index < keys.length() {
        set.members[keys[index]] = true
        index += 1
    }
}

function collections_set_union<T>(first: Set<T>, second: Set<T>) -> Set<T> {
    let mutable result = collections_set_clone(first)
    collections_set_extend(result, second)
    return result
}

function collections_set_intersection<T>(first: Set<T>, second: Set<T>) -> Set<T> {
    let mutable result = collections_set()
    let keys = first.members.keys()
    let mutable index = 0
    while index < keys.length() {
        if keys[index] in second.members then {
            result.members[keys[index]] = true
        }
        index += 1
    }
    return result
}

function collections_set_difference<T>(first: Set<T>, second: Set<T>) -> Set<T> {
    let mutable result = collections_set()
    let keys = first.members.keys()
    let mutable index = 0
    while index < keys.length() {
        if not (keys[index] in second.members) then {
            result.members[keys[index]] = true
        }
        index += 1
    }
    return result
}

function collections_set_symmetric_difference<T>(first: Set<T>, second: Set<T>) -> Set<T> {
    let mutable result = collections_set_difference(first, second)
    let other = collections_set_difference(second, first)
    collections_set_extend(result, other)
    return result
}

function collections_set_is_subset<T>(first: Set<T>, second: Set<T>) -> boolean {
    let keys = first.members.keys()
    let mutable index = 0
    while index < keys.length() {
        if not (keys[index] in second.members) then {
            return false
        }
        index += 1
    }
    return true
}

function collections_set_is_superset<T>(first: Set<T>, second: Set<T>) -> boolean {
    return collections_set_is_subset(second, first)
}

function collections_set_is_disjoint<T>(first: Set<T>, second: Set<T>) -> boolean {
    let keys = first.members.keys()
    let mutable index = 0
    while index < keys.length() {
        if keys[index] in second.members then {
            return false
        }
        index += 1
    }
    return true
}

function collections_set_retain<T>(mutable set: Set<T>, predicate: function(T) -> boolean) {
    let keys = set.members.keys()
    let mutable index = 0
    while index < keys.length() {
        let value = keys[index]
        if not predicate(value) then {
            let ignored = collections_set_remove(set, value)
        }
        index += 1
    }
}

function collections_deque<T>() -> Deque<T> {
    return Deque(items: [])
}

function collections_deque_from_list<T>(items: [T]) -> Deque<T> {
    let mutable copy: [T] = []
    let mutable index = 0
    while index < items.length() {
        copy.push(items[index])
        index += 1
    }
    return Deque(items: copy)
}

function collections_deque_push_front<T>(mutable deque: Deque<T>, value: T) {
    let mutable out: [T] = []
    out.push(value)
    let mutable index = 0
    while index < deque.items.length() {
        out.push(deque.items[index])
        index += 1
    }
    deque.items = out
}

function collections_deque_push_back<T>(mutable deque: Deque<T>, value: T) {
    let mutable items = deque.items
    items.push(value)
    deque.items = items
}

function collections_deque_pop_front<T>(mutable deque: Deque<T>) -> Option<T> {
    let count = deque.items.length()
    if count == 0 then {
        return Option.none
    }
    let first = deque.items[0]
    deque.items = deque.items[from 1 until count]
    return Option.some(value: first)
}

function collections_deque_pop_back<T>(mutable deque: Deque<T>) -> Option<T> {
    let count = deque.items.length()
    if count == 0 then {
        return Option.none
    }
    let last = deque.items[count - 1]
    deque.items = deque.items[from 0 until count - 1]
    return Option.some(value: last)
}

function collections_deque_peek_front<T>(deque: Deque<T>) -> Option<T> {
    if deque.items.length() == 0 then {
        return Option.none
    }
    return Option.some(value: deque.items[0])
}

function collections_deque_peek_back<T>(deque: Deque<T>) -> Option<T> {
    let count = deque.items.length()
    if count == 0 then {
        return Option.none
    }
    return Option.some(value: deque.items[count - 1])
}

function collections_deque_length<T>(deque: Deque<T>) -> integer {
    return deque.items.length()
}

function collections_deque_is_empty<T>(deque: Deque<T>) -> boolean {
    return deque.items.length() == 0
}

function collections_deque_clear<T>(mutable deque: Deque<T>) {
    deque.items = []
}

function collections_priority_queue<T>() -> PriorityQueue<T> {
    return PriorityQueue(items: [])
}

function collections_priority_queue_push<T>(mutable queue: PriorityQueue<T>, value: T) {
    let mutable items = queue.items
    items.push(value)
    let mutable child = items.length() - 1
    while child > 0 {
        let parent = (child - 1) / 2
        if value < items[parent] then {
            items[child] = items[parent]
            child = parent
        } else {
            break
        }
    }
    items[child] = value
    queue.items = items
}

function collections_priority_queue_pop<T>(mutable queue: PriorityQueue<T>) -> Option<T> {
    let mutable items = queue.items
    let count = items.length()
    if count == 0 then {
        return Option.none
    }
    let top = items[0]
    let last = items.pop()
    let remaining = count - 1
    if remaining > 0 then {
        let mutable parent = 0
        let mutable done = false
        while not done {
            let left = parent * 2 + 1
            if left >= remaining then {
                done = true
            } else {
                let right = left + 1
                let mutable child = left
                if right < remaining and items[right] < items[left] then {
                    child = right
                }
                if items[child] < last then {
                    items[parent] = items[child]
                    parent = child
                } else {
                    done = true
                }
            }
        }
        items[parent] = last
    }
    queue.items = items
    return Option.some(value: top)
}

function collections_priority_queue_peek<T>(queue: PriorityQueue<T>) -> Option<T> {
    if queue.items.length() == 0 then {
        return Option.none
    }
    return Option.some(value: queue.items[0])
}

function collections_priority_queue_length<T>(queue: PriorityQueue<T>) -> integer {
    return queue.items.length()
}

function collections_priority_queue_is_empty<T>(queue: PriorityQueue<T>) -> boolean {
    return queue.items.length() == 0
}

function collections_priority_queue_clear<T>(mutable queue: PriorityQueue<T>) {
    queue.items = []
}

function collections_sorted_map<K, V>() -> SortedMap<K, V> {
    return SortedMap(entries: [])
}

function collections_sorted_map_set<K, V>(mutable map: SortedMap<K, V>, key: K, value: V) {
    let entries = map.entries
    let count = entries.length()
    let mutable position = 0
    let mutable found = false
    while position < count {
        if entries[position].key == key then {
            found = true
            break
        }
        if key < entries[position].key then {
            break
        }
        position += 1
    }
    let entry = SortedMapEntry(key: key, value: value)
    let mutable out: [SortedMapEntry<K, V>] = []
    if found then {
        let mutable index = 0
        while index < count {
            if index == position then {
                out.push(entry)
            } else {
                out.push(entries[index])
            }
            index += 1
        }
    } else {
        let mutable index = 0
        while index <= count {
            if index == position then {
                out.push(entry)
            }
            if index < count then {
                out.push(entries[index])
            }
            index += 1
        }
    }
    map.entries = out
}

function collections_sorted_map_get<K, V>(map: SortedMap<K, V>, key: K) -> Option<V> {
    let entries = map.entries
    let mutable index = 0
    while index < entries.length() {
        if entries[index].key == key then {
            return Option.some(value: entries[index].value)
        }
        index += 1
    }
    return Option.none
}

function collections_sorted_map_contains_key<K, V>(map: SortedMap<K, V>, key: K) -> boolean {
    return collections_sorted_map_index_of(map, key) >= 0
}

function collections_sorted_map_index_of<K, V>(map: SortedMap<K, V>, key: K) -> integer {
    let entries = map.entries
    let mutable index = 0
    while index < entries.length() {
        if entries[index].key == key then {
            return index
        }
        index += 1
    }
    return -1
}

function collections_sorted_map_remove<K, V>(mutable map: SortedMap<K, V>, key: K) -> Option<V> {
    let entries = map.entries
    let position = collections_sorted_map_index_of(map, key)
    if position < 0 then {
        return Option.none
    }
    let removed = entries[position].value
    let mutable out: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < entries.length() {
        if index != position then {
            out.push(entries[index])
        }
        index += 1
    }
    map.entries = out
    return Option.some(value: removed)
}

function collections_sorted_map_keys<K, V>(map: SortedMap<K, V>) -> [K] {
    let mutable out: [K] = []
    let mutable index = 0
    while index < map.entries.length() {
        out.push(map.entries[index].key)
        index += 1
    }
    return out
}

function collections_sorted_map_values<K, V>(map: SortedMap<K, V>) -> [V] {
    let mutable out: [V] = []
    let mutable index = 0
    while index < map.entries.length() {
        out.push(map.entries[index].value)
        index += 1
    }
    return out
}

function collections_sorted_map_entries<K, V>(map: SortedMap<K, V>) -> [SortedMapEntry<K, V>] {
    let mutable out: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < map.entries.length() {
        let current = map.entries[index]
        out.push(SortedMapEntry(key: current.key, value: current.value))
        index += 1
    }
    return out
}

function collections_sorted_map_length<K, V>(map: SortedMap<K, V>) -> integer {
    return map.entries.length()
}

function collections_sorted_map_is_empty<K, V>(map: SortedMap<K, V>) -> boolean {
    return map.entries.length() == 0
}

function collections_sorted_map_clear<K, V>(mutable map: SortedMap<K, V>) {
    map.entries = []
}

function collections_bit_set() -> BitSet {
    return BitSet(flags: [])
}

function collections_bit_set_index_arg(index: integer, context: string) -> integer {
    if index < 0 then {
        _runtime_fail(context + ": bit index must not be negative")
    }
    return index
}

function collections_bit_set_set(mutable bits: BitSet, index: integer) {
    let position = collections_bit_set_index_arg(index, "collections.bit_set.set")
    let mutable flags = bits.flags
    while flags.length() <= position {
        flags.push(false)
    }
    flags[position] = true
    bits.flags = flags
}

function collections_bit_set_clear(mutable bits: BitSet, index: integer) {
    let position = collections_bit_set_index_arg(index, "collections.bit_set.clear")
    let mutable flags = bits.flags
    if position < flags.length() then {
        flags[position] = false
        bits.flags = flags
    }
}

function collections_bit_set_test(bits: BitSet, index: integer) -> boolean {
    if index < 0 or index >= bits.flags.length() then {
        return false
    }
    return bits.flags[index]
}

function collections_bit_set_count(bits: BitSet) -> integer {
    let mutable count = 0
    let mutable index = 0
    while index < bits.flags.length() {
        if bits.flags[index] then {
            count += 1
        }
        index += 1
    }
    return count
}

function collections_bit_set_length(bits: BitSet) -> integer {
    let mutable index = bits.flags.length() - 1
    while index >= 0 {
        if bits.flags[index] then {
            return index + 1
        }
        index -= 1
    }
    return 0
}

function collections_bit_set_is_empty(bits: BitSet) -> boolean {
    return collections_bit_set_count(bits) == 0
}

function collections_bit_set_clear_all(mutable bits: BitSet) {
    bits.flags = []
}

function collections_deque_clone<T>(deque: Deque<T>) -> Deque<T> {
    return collections_deque_from_list(deque.items)
}

function collections_deque_to_list<T>(deque: Deque<T>) -> [T] {
    let mutable out: [T] = []
    let mutable index = 0
    while index < deque.items.length() {
        out.push(deque.items[index])
        index += 1
    }
    return out
}

function collections_deque_get<T>(deque: Deque<T>, index: integer) -> Option<T> {
    if index < 0 or index >= deque.items.length() then {
        return Option.none
    }
    return Option.some(value: deque.items[index])
}

function collections_deque_get_or<T>(deque: Deque<T>, index: integer, fallback: T) -> T {
    if index < 0 or index >= deque.items.length() then {
        return fallback
    }
    return deque.items[index]
}

function collections_deque_set<T>(mutable deque: Deque<T>, index: integer, value: T) -> boolean {
    if index < 0 or index >= deque.items.length() then {
        return false
    }
    deque.items[index] = value
    return true
}

function collections_deque_contains<T>(deque: Deque<T>, value: T) -> boolean {
    let mutable index = 0
    while index < deque.items.length() {
        if deque.items[index] == value then {
            return true
        }
        index += 1
    }
    return false
}

function collections_deque_insert<T>(mutable deque: Deque<T>, index: integer, value: T) -> boolean {
    let count = deque.items.length()
    if index < 0 or index > count then {
        return false
    }
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        if i == index then {
            out.push(value)
        }
        out.push(deque.items[i])
        i += 1
    }
    if index == count then {
        out.push(value)
    }
    deque.items = out
    return true
}

function collections_deque_remove<T>(mutable deque: Deque<T>, index: integer) -> Option<T> {
    let count = deque.items.length()
    if index < 0 or index >= count then {
        return Option.none
    }
    let removed = deque.items[index]
    let mutable out: [T] = []
    let mutable i = 0
    while i < count {
        if i != index then {
            out.push(deque.items[i])
        }
        i += 1
    }
    deque.items = out
    return Option.some(value: removed)
}

function collections_deque_swap<T>(mutable deque: Deque<T>, first: integer, second: integer) -> boolean {
    let count = deque.items.length()
    if first < 0 or second < 0 or first >= count or second >= count then {
        return false
    }
    let saved = deque.items[first]
    deque.items[first] = deque.items[second]
    deque.items[second] = saved
    return true
}

function collections_deque_truncate<T>(mutable deque: Deque<T>, length: integer) {
    let count = deque.items.length()
    if length >= count then {
        return
    }
    if length <= 0 then {
        deque.items = []
        return
    }
    deque.items = deque.items[from 0 until length]
}

function collections_deque_rotate_left<T>(mutable deque: Deque<T>, count: integer) {
    let length = deque.items.length()
    if length <= 1 then {
        return
    }
    let mutable shift = count % length
    if shift < 0 then {
        shift += length
    }
    if shift == 0 then {
        return
    }
    let mutable out: [T] = []
    let mutable i = shift
    while i < length {
        out.push(deque.items[i])
        i += 1
    }
    i = 0
    while i < shift {
        out.push(deque.items[i])
        i += 1
    }
    deque.items = out
}

function collections_deque_rotate_right<T>(mutable deque: Deque<T>, count: integer) {
    let length = deque.items.length()
    if length <= 1 then {
        return
    }
    let mutable shift = count % length
    if shift < 0 then {
        shift += length
    }
    if shift != 0 then {
        collections_deque_rotate_left(deque, length - shift)
    }
}

function collections_deque_extend<T>(mutable deque: Deque<T>, other: Deque<T>) {
    let mutable index = 0
    while index < other.items.length() {
        let mutable items = deque.items
        items.push(other.items[index])
        deque.items = items
        index += 1
    }
}

function collections_deque_retain<T>(mutable deque: Deque<T>, predicate: function(T) -> boolean) {
    let mutable out: [T] = []
    let mutable index = 0
    while index < deque.items.length() {
        if predicate(deque.items[index]) then {
            out.push(deque.items[index])
        }
        index += 1
    }
    deque.items = out
}

function collections_deque_split_off<T>(mutable deque: Deque<T>, at: integer) -> Deque<T> {
    let count = deque.items.length()
    let mutable position = at
    if position < 0 then {
        position = 0
    }
    if position > count then {
        position = count
    }
    let mutable right: [T] = []
    let mutable index = position
    while index < count {
        right.push(deque.items[index])
        index += 1
    }
    collections_deque_truncate(deque, position)
    return Deque(items: right)
}

function collections_sorted_map_clone<K, V>(map: SortedMap<K, V>) -> SortedMap<K, V> {
    let mutable entries: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < map.entries.length() {
        let current = map.entries[index]
        entries.push(SortedMapEntry(key: current.key, value: current.value))
        index += 1
    }
    return SortedMap(entries: entries)
}

function collections_sorted_map_get_key_value<K, V>(map: SortedMap<K, V>, key: K) -> Option<SortedMapEntry<K, V>> {
    let position = collections_sorted_map_index_of(map, key)
    if position < 0 then {
        return Option.none
    }
    let entry = map.entries[position]
    return Option.some(value: SortedMapEntry(key: entry.key, value: entry.value))
}

function collections_sorted_map_first_entry<K, V>(map: SortedMap<K, V>) -> Option<SortedMapEntry<K, V>> {
    if map.entries.length() == 0 then {
        return Option.none
    }
    let entry = map.entries[0]
    return Option.some(value: SortedMapEntry(key: entry.key, value: entry.value))
}

function collections_sorted_map_last_entry<K, V>(map: SortedMap<K, V>) -> Option<SortedMapEntry<K, V>> {
    let count = map.entries.length()
    if count == 0 then {
        return Option.none
    }
    let entry = map.entries[count - 1]
    return Option.some(value: SortedMapEntry(key: entry.key, value: entry.value))
}

function collections_sorted_map_first_key<K, V>(map: SortedMap<K, V>) -> Option<K> {
    if map.entries.length() == 0 then {
        return Option.none
    }
    return Option.some(value: map.entries[0].key)
}

function collections_sorted_map_first_value<K, V>(map: SortedMap<K, V>) -> Option<V> {
    if map.entries.length() == 0 then {
        return Option.none
    }
    return Option.some(value: map.entries[0].value)
}

function collections_sorted_map_last_key<K, V>(map: SortedMap<K, V>) -> Option<K> {
    let count = map.entries.length()
    if count == 0 then {
        return Option.none
    }
    return Option.some(value: map.entries[count - 1].key)
}

function collections_sorted_map_last_value<K, V>(map: SortedMap<K, V>) -> Option<V> {
    let count = map.entries.length()
    if count == 0 then {
        return Option.none
    }
    return Option.some(value: map.entries[count - 1].value)
}

function collections_sorted_map_pop_first<K, V>(mutable map: SortedMap<K, V>) -> Option<SortedMapEntry<K, V>> {
    let count = map.entries.length()
    if count == 0 then {
        return Option.none
    }
    let entry = map.entries[0]
    map.entries = map.entries[from 1 until count]
    return Option.some(value: SortedMapEntry(key: entry.key, value: entry.value))
}

function collections_sorted_map_pop_last<K, V>(mutable map: SortedMap<K, V>) -> Option<SortedMapEntry<K, V>> {
    let count = map.entries.length()
    if count == 0 then {
        return Option.none
    }
    let entry = map.entries[count - 1]
    map.entries = map.entries[from 0 until count - 1]
    return Option.some(value: SortedMapEntry(key: entry.key, value: entry.value))
}

function collections_sorted_map_retain<K, V>(mutable map: SortedMap<K, V>, predicate: function(SortedMapEntry<K, V>) -> boolean) {
    let mutable out: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < map.entries.length() {
        let entry = map.entries[index]
        let copy = SortedMapEntry(key: entry.key, value: entry.value)
        if predicate(copy) then {
            out.push(copy)
        }
        index += 1
    }
    map.entries = out
}

// --- BitSet extensions: queries, set algebra and in-place operations ---

function collections_bit_set_clone(bits: BitSet) -> BitSet {
    let mutable flags: [boolean] = []
    let mutable index = 0
    while index < bits.flags.length() {
        flags.push(bits.flags[index])
        index += 1
    }
    return BitSet(flags: flags)
}

function collections_bit_set_to_list(bits: BitSet) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < bits.flags.length() {
        if bits.flags[index] then {
            out.push(index)
        }
        index += 1
    }
    return out
}

function collections_bit_set_find_first(bits: BitSet) -> Option<integer> {
    let mutable index = 0
    while index < bits.flags.length() {
        if bits.flags[index] then {
            return Option.some(value: index)
        }
        index += 1
    }
    return Option.none
}

function collections_bit_set_find_last(bits: BitSet) -> Option<integer> {
    let mutable index = bits.flags.length() - 1
    while index >= 0 {
        if bits.flags[index] then {
            return Option.some(value: index)
        }
        index -= 1
    }
    return Option.none
}

function collections_bit_set_toggle(mutable bits: BitSet, index: integer) {
    let position = collections_bit_set_index_arg(index, "collections.bit_set.toggle")
    if collections_bit_set_test(bits, position) then {
        collections_bit_set_clear(bits, position)
    } else {
        collections_bit_set_set(bits, position)
    }
}

function collections_bit_set_equal(a: BitSet, b: BitSet) -> boolean {
    let mutable count = a.flags.length()
    if b.flags.length() > count then {
        count = b.flags.length()
    }
    let mutable index = 0
    while index < count {
        if collections_bit_set_test(a, index) != collections_bit_set_test(b, index) then {
            return false
        }
        index += 1
    }
    return true
}

function collections_bit_set_subset_of(a: BitSet, b: BitSet) -> boolean {
    let mutable index = 0
    while index < a.flags.length() {
        if a.flags[index] and not collections_bit_set_test(b, index) then {
            return false
        }
        index += 1
    }
    return true
}

function collections_bit_set_superset_of(a: BitSet, b: BitSet) -> boolean {
    return collections_bit_set_subset_of(b, a)
}

function collections_bit_set_union(a: BitSet, b: BitSet) -> BitSet {
    let mutable out = collections_bit_set_clone(a)
    let items = collections_bit_set_to_list(b)
    let mutable index = 0
    while index < items.length() {
        collections_bit_set_set(out, items[index])
        index += 1
    }
    return out
}

function collections_bit_set_intersection(a: BitSet, b: BitSet) -> BitSet {
    let mutable out = collections_bit_set()
    let items = collections_bit_set_to_list(a)
    let mutable index = 0
    while index < items.length() {
        if collections_bit_set_test(b, items[index]) then {
            collections_bit_set_set(out, items[index])
        }
        index += 1
    }
    return out
}

function collections_bit_set_difference(a: BitSet, b: BitSet) -> BitSet {
    let mutable out = collections_bit_set()
    let items = collections_bit_set_to_list(a)
    let mutable index = 0
    while index < items.length() {
        if not collections_bit_set_test(b, items[index]) then {
            collections_bit_set_set(out, items[index])
        }
        index += 1
    }
    return out
}

function collections_bit_set_symmetric_difference(a: BitSet, b: BitSet) -> BitSet {
    return collections_bit_set_difference(collections_bit_set_union(a, b), collections_bit_set_intersection(a, b))
}

function collections_bit_set_union_with(mutable a: BitSet, b: BitSet) {
    let items = collections_bit_set_to_list(b)
    let mutable index = 0
    while index < items.length() {
        collections_bit_set_set(a, items[index])
        index += 1
    }
}

function collections_bit_set_intersection_with(mutable a: BitSet, b: BitSet) {
    let items = collections_bit_set_to_list(a)
    let mutable index = 0
    while index < items.length() {
        if not collections_bit_set_test(b, items[index]) then {
            collections_bit_set_clear(a, items[index])
        }
        index += 1
    }
}

function collections_bit_set_difference_with(mutable a: BitSet, b: BitSet) {
    let items = collections_bit_set_to_list(b)
    let mutable index = 0
    while index < items.length() {
        collections_bit_set_clear(a, items[index])
        index += 1
    }
}

function collections_bit_set_xor_with(mutable a: BitSet, b: BitSet) {
    let items = collections_bit_set_to_list(b)
    let mutable index = 0
    while index < items.length() {
        collections_bit_set_toggle(a, items[index])
        index += 1
    }
}

// --- SortedSet: ordered unique container backed by a sorted list ---

function collections_sorted_set<T>() -> SortedSet<T> {
    return SortedSet(items: [])
}

function collections_sorted_set_index_of<T>(set: SortedSet<T>, value: T) -> integer {
    let items = set.items
    let mutable index = 0
    while index < items.length() {
        if items[index] == value then {
            return index
        }
        if value < items[index] then {
            return -1
        }
        index += 1
    }
    return -1
}

function collections_sorted_set_contains<T>(set: SortedSet<T>, value: T) -> boolean {
    return collections_sorted_set_index_of(set, value) >= 0
}

function collections_sorted_set_add<T>(mutable set: SortedSet<T>, value: T) -> boolean {
    let items = set.items
    let mutable position = 0
    while position < items.length() {
        if items[position] == value then {
            return false
        }
        if value < items[position] then {
            break
        }
        position += 1
    }
    let mutable out: [T] = []
    let mutable index = 0
    while index <= items.length() {
        if index == position then {
            out.push(value)
        }
        if index < items.length() then {
            out.push(items[index])
        }
        index += 1
    }
    set.items = out
    return true
}

function collections_sorted_set_remove<T>(mutable set: SortedSet<T>, value: T) -> boolean {
    let position = collections_sorted_set_index_of(set, value)
    if position < 0 then {
        return false
    }
    let items = set.items
    let mutable out: [T] = []
    let mutable index = 0
    while index < items.length() {
        if index != position then {
            out.push(items[index])
        }
        index += 1
    }
    set.items = out
    return true
}

function collections_sorted_set_length<T>(set: SortedSet<T>) -> integer {
    return set.items.length()
}

function collections_sorted_set_is_empty<T>(set: SortedSet<T>) -> boolean {
    return set.items.length() == 0
}

function collections_sorted_set_clear<T>(mutable set: SortedSet<T>) {
    set.items = []
}

function collections_sorted_set_first<T>(set: SortedSet<T>) -> Option<T> {
    if set.items.length() == 0 then {
        return Option.none
    }
    return Option.some(value: set.items[0])
}

function collections_sorted_set_last<T>(set: SortedSet<T>) -> Option<T> {
    let count = set.items.length()
    if count == 0 then {
        return Option.none
    }
    return Option.some(value: set.items[count - 1])
}

function collections_sorted_set_pop_first<T>(mutable set: SortedSet<T>) -> Option<T> {
    if set.items.length() == 0 then {
        return Option.none
    }
    let value = set.items[0]
    let mutable out: [T] = []
    let mutable index = 1
    while index < set.items.length() {
        out.push(set.items[index])
        index += 1
    }
    set.items = out
    return Option.some(value: value)
}

function collections_sorted_set_pop_last<T>(mutable set: SortedSet<T>) -> Option<T> {
    let count = set.items.length()
    if count == 0 then {
        return Option.none
    }
    let value = set.items[count - 1]
    let mutable out: [T] = []
    let mutable index = 0
    while index < count - 1 {
        out.push(set.items[index])
        index += 1
    }
    set.items = out
    return Option.some(value: value)
}

function collections_sorted_set_get<T>(set: SortedSet<T>, value: T) -> Option<T> {
    let position = collections_sorted_set_index_of(set, value)
    if position < 0 then {
        return Option.none
    }
    return Option.some(value: set.items[position])
}

function collections_sorted_set_take<T>(mutable set: SortedSet<T>, value: T) -> Option<T> {
    let found = collections_sorted_set_get(set, value)
    when found is {
        Option.some(value: stored) => {
            let ignored = collections_sorted_set_remove(set, value)
            return Option.some(value: stored)
        }
        Option.none => {
            return Option.none
        }
    }
    return Option.none
}

function collections_sorted_set_replace<T>(mutable set: SortedSet<T>, value: T) -> Option<T> {
    let position = collections_sorted_set_index_of(set, value)
    if position < 0 then {
        let inserted = collections_sorted_set_add(set, value)
        return Option.none
    }
    let old = set.items[position]
    let items = set.items
    let mutable out: [T] = []
    let mutable index = 0
    while index < items.length() {
        if index == position then {
            out.push(value)
        } else {
            out.push(items[index])
        }
        index += 1
    }
    set.items = out
    return Option.some(value: old)
}

function collections_sorted_set_to_list<T>(set: SortedSet<T>) -> [T] {
    let items = set.items
    let mutable out: [T] = []
    let mutable index = 0
    while index < items.length() {
        out.push(items[index])
        index += 1
    }
    return out
}

function collections_sorted_set_clone<T>(set: SortedSet<T>) -> SortedSet<T> {
    return SortedSet(items: collections_sorted_set_to_list(set))
}

function collections_sorted_set_from_list<T>(items: [T]) -> SortedSet<T> {
    let mutable result = collections_sorted_set()
    let mutable index = 0
    while index < items.length() {
        let inserted = collections_sorted_set_add(result, items[index])
        index += 1
    }
    return result
}

function collections_sorted_set_extend<T>(mutable set: SortedSet<T>, items: [T]) {
    let mutable index = 0
    while index < items.length() {
        let inserted = collections_sorted_set_add(set, items[index])
        index += 1
    }
}

function collections_sorted_set_retain<T>(mutable set: SortedSet<T>, predicate: function(T) -> boolean) {
    let items = set.items
    let mutable out: [T] = []
    let mutable index = 0
    while index < items.length() {
        if predicate(items[index]) then {
            out.push(items[index])
        }
        index += 1
    }
    set.items = out
}

function collections_sorted_set_union<T>(a: SortedSet<T>, b: SortedSet<T>) -> SortedSet<T> {
    let mutable out = collections_sorted_set_clone(a)
    collections_sorted_set_extend(out, b.items)
    return out
}

function collections_sorted_set_intersection<T>(a: SortedSet<T>, b: SortedSet<T>) -> SortedSet<T> {
    let mutable out = collections_sorted_set()
    let mutable index = 0
    while index < a.items.length() {
        if collections_sorted_set_contains(b, a.items[index]) then {
            let inserted = collections_sorted_set_add(out, a.items[index])
        }
        index += 1
    }
    return out
}

function collections_sorted_set_difference<T>(a: SortedSet<T>, b: SortedSet<T>) -> SortedSet<T> {
    let mutable out = collections_sorted_set()
    let mutable index = 0
    while index < a.items.length() {
        if not collections_sorted_set_contains(b, a.items[index]) then {
            let inserted = collections_sorted_set_add(out, a.items[index])
        }
        index += 1
    }
    return out
}

function collections_sorted_set_symmetric_difference<T>(a: SortedSet<T>, b: SortedSet<T>) -> SortedSet<T> {
    let union_set = collections_sorted_set_union(a, b)
    let common = collections_sorted_set_intersection(a, b)
    return collections_sorted_set_difference(union_set, common)
}

function collections_sorted_set_is_subset<T>(a: SortedSet<T>, b: SortedSet<T>) -> boolean {
    let mutable index = 0
    while index < a.items.length() {
        if not collections_sorted_set_contains(b, a.items[index]) then {
            return false
        }
        index += 1
    }
    return true
}

function collections_sorted_set_is_superset<T>(a: SortedSet<T>, b: SortedSet<T>) -> boolean {
    return collections_sorted_set_is_subset(b, a)
}

function collections_sorted_set_is_disjoint<T>(a: SortedSet<T>, b: SortedSet<T>) -> boolean {
    let mutable index = 0
    while index < a.items.length() {
        if collections_sorted_set_contains(b, a.items[index]) then {
            return false
        }
        index += 1
    }
    return true
}

function collections_sorted_set_split_off<T>(mutable set: SortedSet<T>, value: T) -> SortedSet<T> {
    let items = set.items
    let mutable left: [T] = []
    let mutable right: [T] = []
    let mutable index = 0
    while index < items.length() {
        if items[index] < value then {
            left.push(items[index])
        } else {
            right.push(items[index])
        }
        index += 1
    }
    set.items = left
    return SortedSet(items: right)
}

function collections_sorted_set_range<T>(set: SortedSet<T>, low: T, high: T) -> [T] {
    let items = set.items
    let mutable out: [T] = []
    let mutable index = 0
    while index < items.length() {
        let item = items[index]
        if not (item < low) then {
            if item < high then {
                out.push(item)
            }
        }
        index += 1
    }
    return out
}
