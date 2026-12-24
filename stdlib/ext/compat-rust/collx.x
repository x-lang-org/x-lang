// X standard library: collection helpers (module collx)
//
// Companion helpers for the collections module that cover map/set operations
// Rust exposes on BTreeMap/BTreeSet and empty-collection constructors used by
// HashMap/HashSet/HashMap::new.  Entries keep the sorted-map entry order so
// range/lower-bound queries are straightforward scans over the sorted keys.

module collx

import collections
import maps

function collx_empty_map<K, V>() -> {K: V} {
    let out: {K: V} = {}
    return out
}

function collx_empty_list<T>() -> [T] {
    let out: [T] = []
    return out
}

function collx_sorted_map_keys_in_range(map: SortedMap<K, V>, low: K, high: K) -> [SortedMapEntry<K, V>] {
    let entries = collections.sorted_map_entries(map)
    let mutable out: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < entries.length() {
        let entry = entries[index]
        if entry.key >= low and entry.key <= high then {
            out.push(entry)
        }
        index += 1
    }
    return out
}

function collx_sorted_map_lower_bound(map: SortedMap<K, V>, key: K) -> Option<SortedMapEntry<K, V>> {
    let entries = collections.sorted_map_entries(map)
    let mutable index = 0
    while index < entries.length() {
        if entries[index].key >= key then {
            return Option.some(value: entries[index])
        }
        index += 1
    }
    return Option.none
}

function collx_sorted_map_upper_bound(map: SortedMap<K, V>, key: K) -> Option<SortedMapEntry<K, V>> {
    let entries = collections.sorted_map_entries(map)
    let mutable index = 0
    while index < entries.length() {
        if entries[index].key > key then {
            return Option.some(value: entries[index])
        }
        index += 1
    }
    return Option.none
}

function collx_sorted_map_split_off(mutable map: SortedMap<K, V>, key: K) -> SortedMap<K, V> {
    let entries = collections.sorted_map_entries(map)
    let mutable left: [SortedMapEntry<K, V>] = []
    let mutable right: [SortedMapEntry<K, V>] = []
    let mutable index = 0
    while index < entries.length() {
        if entries[index].key < key then {
            left.push(entries[index])
        } else {
            right.push(entries[index])
        }
        index += 1
    }
    collections.sorted_map_clear(map)
    index = 0
    while index < left.length() {
        collections.sorted_map_set(map, left[index].key, left[index].value)
        index += 1
    }
    return collx_sorted_map_from_entries(right)
}

function collx_sorted_map_from_entries<K, V>(entries: [SortedMapEntry<K, V>]) -> SortedMap<K, V> {
    let mutable out = collections.sorted_map()
    let mutable index = 0
    while index < entries.length() {
        collections.sorted_map_set(out, entries[index].key, entries[index].value)
        index += 1
    }
    return out
}

function collx_sorted_map_try_insert<K, V>(mutable map: SortedMap<K, V>, key: K, value: V) -> Option<V> {
    let previous = collections.sorted_map_get(map, key)
    when previous is {
        Option.some(value: old) => { return Option.some(value: old) }
        Option.none => {
            collections.sorted_map_set(map, key, value)
            return Option.none
        }
    }
}

function collx_sorted_map_append<K, V>(mutable map: SortedMap<K, V>, other: SortedMap<K, V>) {
    let entries = collections.sorted_map_entries(other)
    let mutable index = 0
    while index < entries.length() {
        collections.sorted_map_set(map, entries[index].key, entries[index].value)
        index += 1
    }
}

function collx_sorted_set_lower_bound(set: SortedSet<T>, value: T) -> Option<T> {
    let items = collections.sorted_set_to_list(set)
    let mutable index = 0
    while index < items.length() {
        if items[index] >= value then { return Option.some(value: items[index]) }
        index += 1
    }
    return Option.none
}

function collx_sorted_set_upper_bound(set: SortedSet<T>, value: T) -> Option<T> {
    let items = collections.sorted_set_to_list(set)
    let mutable index = 0
    while index < items.length() {
        if items[index] > value then { return Option.some(value: items[index]) }
        index += 1
    }
    return Option.none
}

function collx_sorted_set_get_or_insert(mutable set: SortedSet<T>, value: T) -> T {
    let existing = collections.sorted_set_get(set, value)
    when existing is {
        Option.some(value: found) => { return found }
        Option.none => {
            collections.sorted_set_add(set, value)
            return value
        }
    }
}

function collx_sorted_set_append(mutable set: SortedSet<T>, other: SortedSet<T>) -> boolean {
    let items = collections.sorted_set_to_list(other)
    let mutable changed = false
    let mutable index = 0
    while index < items.length() {
        if collections.sorted_set_add(set, items[index]) then { changed = true }
        index += 1
    }
    return changed
}

function collx_map_from_entries<K, V>(entries: [MapEntry<K, V>]) -> {K: V} {
    return maps.from_entries(entries)
}
