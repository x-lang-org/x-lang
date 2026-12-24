// X standard library: map helpers (module maps).
// Maps are unordered; keys and values returned by helpers are snapshots.

module maps

import errors

record MapEntry<K, V> {
    key: K,
    value: V,
}

function maps_length<K, V>(map: {K: V}) -> integer {
    return map.length()
}

function maps_is_empty<K, V>(map: {K: V}) -> boolean {
    return map.length() == 0
}

function maps_contains_key<K, V>(map: {K: V}, key: K) -> boolean {
    return key in map
}

function maps_get<K, V>(map: {K: V}, key: K) -> Option<V> {
    if key in map then {
        return Option.some(value: map[key])
    }
    return Option.none
}

function maps_get_or<K, V>(map: {K: V}, key: K, fallback: V) -> V {
    if key in map then {
        return map[key]
    }
    return fallback
}

function maps_set<K, V>(mutable map: {K: V}, key: K, value: V) {
    map[key] = value
}

function maps_remove<K, V>(mutable map: {K: V}, key: K) -> Option<V> {
    if not (key in map) then {
        return Option.none
    }
    let removed = map[key]
    let saved = maps_copy(map)
    map.clear()
    let ks = saved.keys()
    let mutable i = 0
    while i < ks.length() {
        let current_key = ks[i]
        if current_key != key then {
            map[current_key] = saved[current_key]
        }
        i += 1
    }
    return Option.some(value: removed)
}

function maps_clear<K, V>(mutable map: {K: V}) {
    map.clear()
}

function maps_keys<K, V>(map: {K: V}) -> [K] {
    return map.keys()
}

function maps_values<K, V>(map: {K: V}) -> [V] {
    return map.values()
}

function maps_entries<K, V>(map: {K: V}) -> [MapEntry<K, V>] {
    let ks = map.keys()
    let mutable out: [MapEntry<K, V>] = []
    let mutable i = 0
    while i < ks.length() {
        out.push(MapEntry(key: ks[i], value: map[ks[i]]))
        i += 1
    }
    return out
}

function maps_copy<K, V>(map: {K: V}) -> {K: V} {
    let mutable out: {K: V} = {}
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        out[ks[i]] = map[ks[i]]
        i += 1
    }
    return out
}

function maps_merge<K, V>(a: {K: V}, b: {K: V}) -> {K: V} {
    let mutable out: {K: V} = {}
    let a_keys = a.keys()
    let mutable i = 0
    while i < a_keys.length() {
        out[a_keys[i]] = a[a_keys[i]]
        i += 1
    }
    let b_keys = b.keys()
    i = 0
    while i < b_keys.length() {
        out[b_keys[i]] = b[b_keys[i]]
        i += 1
    }
    return out
}

function maps_invert<K, V>(map: {K: V}) -> {V: K} {
    let mutable out: {V: K} = {}
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        out[map[ks[i]]] = ks[i]
        i += 1
    }
    return out
}

function maps_from_entries<K, V>(entries: [MapEntry<K, V>]) -> {K: V} {
    let mutable out: {K: V} = {}
    let mutable i = 0
    while i < entries.length() {
        out[entries[i].key] = entries[i].value
        i += 1
    }
    return out
}

function maps_equal<K, V>(a: {K: V}, b: {K: V}) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let ks = a.keys()
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        if not (key in b) then {
            return false
        }
        if a[key] != b[key] then {
            return false
        }
        i += 1
    }
    return true
}

function maps_copy_into<K, V>(mutable target: {K: V}, source: {K: V}) {
    let ks = source.keys()
    let mutable i = 0
    while i < ks.length() {
        target[ks[i]] = source[ks[i]]
        i += 1
    }
}

function maps_insert<K, V>(mutable map: {K: V}, entries: [MapEntry<K, V>]) {
    let mutable i = 0
    while i < entries.length() {
        map[entries[i].key] = entries[i].value
        i += 1
    }
}

function maps_or_insert<K, V>(mutable map: {K: V}, key: K, value: V) -> V {
    if key in map then {
        return map[key]
    }
    map[key] = value
    return value
}

function maps_retain<K, V>(mutable map: {K: V}, predicate: function(K, V) -> boolean) {
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        if not predicate(key, map[key]) then {
            maps_remove(map, key)
        }
        i += 1
    }
}

function maps_delete_if<K, V>(mutable map: {K: V}, predicate: function(K, V) -> boolean) {
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        if key in map and predicate(key, map[key]) then {
            maps_remove(map, key)
        }
        i += 1
    }
}

function maps_filter<K, V>(map: {K: V}, predicate: function(K, V) -> boolean) -> {K: V} {
    let mutable out: {K: V} = {}
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        if predicate(key, map[key]) then {
            out[key] = map[key]
        }
        i += 1
    }
    return out
}

function maps_map_values<K, V, W>(map: {K: V}, transform: function(V) -> W) -> {K: W} {
    let mutable out: {K: W} = {}
    let ks = map.keys()
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        out[key] = transform(map[key])
        i += 1
    }
    return out
}

// Compares two maps using a caller-provided value equality predicate.
function maps_equal_func<K, V>(a: {K: V}, b: {K: V}, equal: function(V, V) -> boolean) -> boolean {
    let ks = a.keys()
    if ks.length() != b.keys().length() then {
        return false
    }
    let mutable i = 0
    while i < ks.length() {
        let key = ks[i]
        if not (key in b) then {
            return false
        }
        if not equal(a[key], b[key]) then {
            return false
        }
        i += 1
    }
    return true
}
