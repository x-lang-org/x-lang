// X standard library: algorithmic container wrappers (module zalgwrap)
//
// Implements ArrayList capacity/lock/print helpers and array-hash-map index
// helpers on top of core lists/maps.

module zalgwrap

import format
import lists
import maps
import sort

record ZigAlgList<T> {
    items: [T],
    capacity: integer,
    locked: boolean,
}

function zalgwrap_list_from_items<T>(items: [T], capacity: integer) -> ZigAlgList<T> {
    let mutable cap = capacity
    if cap < items.length() then { cap = items.length() }
    return ZigAlgList(items: items, capacity: cap, locked: false)
}
function zalgwrap_list_init_capacity<T>(capacity: integer) -> ZigAlgList<T> {
    let mutable mut_empty: [T] = []
    return ZigAlgList(items: mut_empty, capacity: capacity, locked: false)
}
function zalgwrap_list_init_buffer<T>(buffer: [T]) -> ZigAlgList<T> {
    return ZigAlgList(items: buffer, capacity: buffer.length(), locked: false)
}
function zalgwrap_list_ensure_total_capacity<T>(state: ZigAlgList<T>, capacity: integer) -> ZigAlgList<T> {
    let mutable mut_cap = state.capacity
    if capacity > mut_cap then { mut_cap = capacity }
    return ZigAlgList(items: state.items, capacity: mut_cap, locked: state.locked)
}
function zalgwrap_list_ensure_total_capacity_precise<T>(state: ZigAlgList<T>, capacity: integer) -> ZigAlgList<T> {
    let mutable mut_cap = capacity
    if mut_cap < state.items.length() then { mut_cap = state.items.length() }
    return ZigAlgList(items: state.items, capacity: mut_cap, locked: state.locked)
}
function zalgwrap_list_ensure_unused_capacity<T>(state: ZigAlgList<T>, additional: integer) -> ZigAlgList<T> {
    let need = state.items.length() + additional
    return zalgwrap_list_ensure_total_capacity(state, need)
}
function zalgwrap_list_expand_to_capacity<T>(state: ZigAlgList<T>) -> ZigAlgList<T> {
    return ZigAlgList(items: state.items, capacity: state.capacity, locked: state.locked)
}
function zalgwrap_list_grow_capacity<T>(state: ZigAlgList<T>, minimum: integer) -> ZigAlgList<T> {
    let mutable mut_cap = state.capacity * 2
    if mut_cap < 8 then { mut_cap = 8 }
    if mut_cap < minimum then { mut_cap = minimum }
    return ZigAlgList(items: state.items, capacity: mut_cap, locked: state.locked)
}
function zalgwrap_list_lock_pointers<T>(state: ZigAlgList<T>) -> ZigAlgList<T> {
    return ZigAlgList(items: state.items, capacity: state.capacity, locked: true)
}
function zalgwrap_list_unlock_pointers<T>(state: ZigAlgList<T>) -> ZigAlgList<T> {
    return ZigAlgList(items: state.items, capacity: state.capacity, locked: false)
}
function zalgwrap_list_unused_capacity_slice<T>(state: ZigAlgList<T>) -> integer {
    let unused = state.capacity - state.items.length()
    if unused < 0 then { return 0 }
    return unused
}
function zalgwrap_list_print(state: ZigAlgList<string>, text: string) -> ZigAlgList<string> {
    let mutable mut_items = state.items
    let mutable mut_cap = state.capacity
    if mut_items.length() >= mut_cap then {
        mut_cap = mut_cap * 2
        if mut_cap < 8 then { mut_cap = 8 }
    }
    mut_items.push(text)
    return ZigAlgList(items: mut_items, capacity: mut_cap, locked: state.locked)
}
function zalgwrap_list_print_assume_capacity(state: ZigAlgList<string>, text: string) -> ZigAlgList<string> {
    let mutable mut_items = state.items
    mut_items.push(text)
    return ZigAlgList(items: mut_items, capacity: state.capacity, locked: state.locked)
}
function zalgwrap_list_print_bounded(state: ZigAlgList<string>, text: string, limit: integer) -> ZigAlgList<string> {
    let mutable mut_text = text
    if limit >= 0 and mut_text.length() > limit then { mut_text = mut_text[from 0 until limit] }
    return zalgwrap_list_print(state, mut_text)
}

function zalgwrap_map_get_index<K, V>(map: {K: V}, key: K) -> integer {
    let keys = maps.keys(map)
    let mutable i = 0
    while i < keys.length() {
        if keys[i] == key then { return i }
        i = i + 1
    }
    return -1
}
function zalgwrap_map_get_key<K, V>(map: {K: V}, key: K) -> Option<K> {
    if maps.contains_key(map, key) then { return Option.some(value: key) }
    return Option.none
}
function zalgwrap_map_get_ptr<K, V>(map: {K: V}, key: K) -> Option<V> {
    return maps.get(map, key)
}
function zalgwrap_map_get_or_put<K, V>(map: {K: V}, key: K, fallback: V) -> ({K: V}, V) {
    let mutable mut_out = maps.copy(map)
    if maps.contains_key(mut_out, key) then {
        return (mut_out, mut_out[key])
    }
    maps.set(mut_out, key, fallback)
    return (mut_out, fallback)
}

function zalgwrap_list_init<T>() -> ZigAlgList<T> {
    let mutable mut_empty: [T] = []
    return ZigAlgList(items: mut_empty, capacity: 0, locked: false)
}

function zalgwrap_map_init<K, V>() -> {K: V} {
    let mutable mut_out: {K: V} = {}
    return mut_out
}
function zalgwrap_map_get_entry<K, V>(map: {K: V}, key: K) -> Option<MapEntry<K, V>> {
    let es = maps.entries(map)
    let mutable i = 0
    while i < es.length() {
        if es[i].key == key then { return Option.some(value: es[i]) }
        i = i + 1
    }
    return Option.none
}
function zalgwrap_map_remove_at<K, V>(map: {K: V}, index: integer) -> {K: V} {
    let mutable mut_out = maps.copy(map)
    let keys = maps.keys(map)
    if index >= 0 and index < keys.length() then {
        let ignored = maps.remove(mut_out, keys[index])
    }
    return mut_out
}
function zalgwrap_map_remove_at_many<K, V>(map: {K: V}, indices: [integer]) -> {K: V} {
    let mutable mut_out = maps.copy(map)
    let keys = maps.keys(map)
    let mutable i = 0
    while i < indices.length() {
        let idx = indices[i]
        if idx >= 0 and idx < keys.length() then {
            let ignored = maps.remove(mut_out, keys[idx])
        }
        i = i + 1
    }
    return mut_out
}
function zalgwrap_map_pop<K, V>(map: {K: V}) -> ({K: V}, Option<V>) {
    let mutable mut_out = maps.copy(map)
    let keys = maps.keys(map)
    if keys.length() == 0 then { return (mut_out, Option.none) }
    let last_key = keys[keys.length() - 1]
    let removed = maps.remove(mut_out, last_key)
    return (mut_out, removed)
}
function zalgwrap_map_set_key<K, V>(map: {K: V}, old_key: K, new_key: K) -> {K: V} {
    let mutable mut_out = maps.copy(map)
    if maps.contains_key(mut_out, old_key) then {
        let value = mut_out[old_key]
        let ignored = maps.remove(mut_out, old_key)
        maps.set(mut_out, new_key, value)
    }
    return mut_out
}
function zalgwrap_map_reinit<K, V>(map: {K: V}) -> {K: V} {
    let mutable mut_out: {K: V} = {}
    return mut_out
}
function zalgwrap_string_eql(a: string, b: string) -> boolean { return a == b }
function zalgwrap_hash_string(text: string) -> integer {
    let mutable mut_h = 2166136261
    let mutable i = 0
    while i < text.length() {
        mut_h = ((mut_h ^ (text[i] as integer)) * 16777619) & 0xffffffff
        i = i + 1
    }
    return mut_h
}
function zalgwrap_auto_eql_is_cheap() -> boolean { return true }
function zalgwrap_get_auto_eql_fn() -> string { return "eql" }
function zalgwrap_get_auto_hash_fn() -> string { return "hash" }
function zalgwrap_get_auto_hash_strat_fn() -> string { return "hashWithStrategy" }
function zalgwrap_get_hash_ptr_addr_fn() -> string { return "hashPtrAddr" }
function zalgwrap_get_trivial_eql_fn() -> string { return "eql" }

function zalgwrap_map_iterator_next<K, V>(entries: [MapEntry<K, V>], index: integer) -> Option<MapEntry<K, V>> {
    if index < 0 or index >= entries.length() then { return Option.none }
    return Option.some(value: entries[index])
}
function zalgwrap_map_iterator_reset() -> integer { return 0 }
function zalgwrap_map_sort_keys(map: {string: string}) -> [string] {
    let keys = maps.keys(map)
    return sort.strings(keys)
}
function zalgwrap_map_capacity<K, V>(map: {K: V}) -> integer {
    return maps.length(map)
}
function zalgwrap_map_reserve<K, V>(map: {K: V}) -> {K: V} {
    return maps.copy(map)
}
