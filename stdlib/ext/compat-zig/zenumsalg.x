// X standard library: remaining std.enums data-structure helpers (module zenumsalg)
// X has no compile-time enum field reflection; these helpers model enum-keyed
// containers explicitly with integer enum tags and arrays.

module zenumsalg

import errors

record ZigEnumArray<T> {
    values: [T],
}

record ZigEnumIterator<T> {
    items: [T],
    index: integer,
}

record ZigEnumField<T> {
    key: integer,
    value: T,
}

record ZigEnumMap<T> {
    entries: [ZigEnumField<T>],
}

record ZigEnumBoundedMultiset {
    keys: [integer],
    counts: [integer],
}

function zenumsalg_enum_array_init<T>(values: [T]) -> ZigEnumArray<T> {
    return ZigEnumArray(values: values)
}
function zenumsalg_enum_array_init_default<T>(default: T, count: integer) -> ZigEnumArray<T> {
    let mutable mut_values: [T] = []
    let mutable i = 0
    while i < count {
        mut_values.push(default)
        i = i + 1
    }
    return ZigEnumArray(values: mut_values)
}
function zenumsalg_enum_array_init_undefined<T>() -> ZigEnumArray<T> {
    let values: [T] = []
    return ZigEnumArray(values: values)
}
function zenumsalg_enum_array_get_ptr<T>(arr: ZigEnumArray<T>, key: integer) -> Option<T> {
    if key < 0 or key >= arr.values.length() then { return Option.none }
    return Option.some(value: arr.values[key])
}
function zenumsalg_enum_array_get_ptr_const<T>(arr: ZigEnumArray<T>, key: integer) -> Option<T> {
    return zenumsalg_enum_array_get_ptr(arr, key)
}
function zenumsalg_enum_array_iterator<T>(arr: ZigEnumArray<T>) -> ZigEnumIterator<T> {
    return ZigEnumIterator(items: arr.values, index: 0)
}
function zenumsalg_enum_iterator_next<T>(iter: ZigEnumIterator<T>) -> (Option<T>, ZigEnumIterator<T>) {
    if iter.index < 0 or iter.index >= iter.items.length() then { return (Option.none, iter) }
    let value = iter.items[iter.index]
    return (Option.some(value: value), ZigEnumIterator(items: iter.items, index: iter.index + 1))
}

function zenumsalg_enum_map_init<T>(entries: [ZigEnumField<T>]) -> ZigEnumMap<T> {
    return ZigEnumMap(entries: entries)
}
function zenumsalg_enum_map_init_full<T>(keys: [integer], default: T) -> ZigEnumMap<T> {
    let mutable mut_entries: [ZigEnumField<T>] = []
    let mutable i = 0
    while i < keys.length() {
        mut_entries.push(ZigEnumField(key: keys[i], value: default))
        i = i + 1
    }
    return ZigEnumMap(entries: mut_entries)
}
function zenumsalg_enum_map_init_full_with<T>(keys: [integer], entries: [ZigEnumField<T>], default: T) -> ZigEnumMap<T> {
    let mutable mut_result: [ZigEnumField<T>] = []
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        let mutable mut_found = false
        let mutable found_value = default
        let mutable j = 0
        while j < entries.length() {
            if entries[j].key == key then {
                found_value = entries[j].value
                mut_found = true
            }
            j = j + 1
        }
        mut_result.push(ZigEnumField(key: key, value: found_value))
        i = i + 1
    }
    return ZigEnumMap(entries: mut_result)
}
function zenumsalg_enum_map_init_full_with_default<T>(keys: [integer], entries: [ZigEnumField<T>], default: T) -> ZigEnumMap<T> {
    return zenumsalg_enum_map_init_full_with(keys, entries, default)
}
function zenumsalg_enum_map_get<T>(map: ZigEnumMap<T>, key: integer) -> Option<T> {
    let mutable i = 0
    while i < map.entries.length() {
        if map.entries[i].key == key then { return Option.some(value: map.entries[i].value) }
        i = i + 1
    }
    return Option.none
}

function zenumsalg_bounded_multiset_init(keys: [integer], counts: [integer]) -> ZigEnumBoundedMultiset {
    return ZigEnumBoundedMultiset(keys: keys, counts: counts)
}
function zenumsalg_bounded_multiset_init_with_count(keys: [integer], count: integer) -> ZigEnumBoundedMultiset {
    let mutable mut_counts: [integer] = []
    let mutable i = 0
    while i < keys.length() {
        mut_counts.push(count)
        i = i + 1
    }
    return ZigEnumBoundedMultiset(keys: keys, counts: mut_counts)
}
function zenumsalg_bounded_multiset_get(multiset: ZigEnumBoundedMultiset, key: integer) -> integer {
    let mutable i = 0
    while i < multiset.keys.length() {
        if multiset.keys[i] == key then { return multiset.counts[i] }
        i = i + 1
    }
    return 0
}
