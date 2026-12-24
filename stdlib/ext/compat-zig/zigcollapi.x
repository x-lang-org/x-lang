// X standard library compatibility layer: Zig collection helpers (module zigcollapi)
//
// Bit sets over X Bytes (bit index i is byte i/8 bit i%8), integer bit-set
// operations, generic map helpers over X maps, string-keyed lookup helpers and
// enum/value-set utilities used by the Zig collection declaration surface.

module zigcollapi

import bytes
import maps
import lists
import strings
import errors

// ---------------------------------------------------------------------------
// Byte-backed bit set operations
// ---------------------------------------------------------------------------

function zigcollapi_bitset_bytes(capacity: integer) -> integer {
    if capacity <= 0 then { return 0 }
    return (capacity + 7) / 8
}

function zigcollapi_bitset_init(capacity: integer) -> Bytes {
    let count = zigcollapi_bitset_bytes(capacity)
    let out = bytes.new(count)
    if count > 0 then { bytes.append_byte_times(out, 0, count) }
    return out
}

function zigcollapi_bitset_capacity(bits: Bytes) -> integer {
    return bytes.length(bits) * 8
}


function zigcollapi_bitset_byte(bits: Bytes, byte_index: integer) -> integer {
    let mutable result = 0
    let current = bytes.get(bits, byte_index)
    when current is {
        Option.some(value: v) => { result = v }
        Option.none => { result = 0 }
    }
    return result
}

function zigcollapi_bitset_is_set(bits: Bytes, index: integer) -> boolean {
    let byte_index = index / 8
    if index < 0 or byte_index >= bytes.length(bits) then { return false }
    let value = zigcollapi_bitset_byte(bits, byte_index)
    return (value & (1 << (index % 8))) != 0
}

function zigcollapi_bitset_set(bits: Bytes, index: integer) {
    let byte_index = index / 8
    if index < 0 or byte_index >= bytes.length(bits) then { return }
    let value = zigcollapi_bitset_byte(bits, byte_index)
    bytes.set(bits, byte_index, value | (1 << (index % 8)))
}

function zigcollapi_bitset_unset(bits: Bytes, index: integer) {
    let byte_index = index / 8
    if index < 0 or byte_index >= bytes.length(bits) then { return }
    let value = zigcollapi_bitset_byte(bits, byte_index)
    bytes.set(bits, byte_index, value & ~(1 << (index % 8)))
}

function zigcollapi_bitset_toggle(bits: Bytes, index: integer) {
    let byte_index = index / 8
    if index < 0 or byte_index >= bytes.length(bits) then { return }
    let value = zigcollapi_bitset_byte(bits, byte_index)
    bytes.set(bits, byte_index, value ^ (1 << (index % 8)))
}

function zigcollapi_bitset_set_value(bits: Bytes, index: integer, value: boolean) {
    if value then { zigcollapi_bitset_set(bits, index) } else { zigcollapi_bitset_unset(bits, index) }
}

function zigcollapi_bitset_set_all(bits: Bytes) {
    bytes_fill(bits, 255)
}

function zigcollapi_bitset_unset_all(bits: Bytes) {
    bytes_fill(bits, 0)
}

function zigcollapi_bitset_toggle_all(bits: Bytes) {
    let mutable i = 0
    while i < bytes.length(bits) {
        let v = zigcollapi_bitset_byte(bits, i)
        bytes.set(bits, i, (~v) & 255)
        i = i + 1
    }
}

function zigcollapi_bitset_complement(bits: Bytes) {
    zigcollapi_bitset_toggle_all(bits)
}

function zigcollapi_bitset_count(bits: Bytes) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < bytes.length(bits) {
        let v = zigcollapi_bitset_byte(bits, i)
        let mutable b = v
        while b != 0 {
            b = b & (b - 1)
            total = total + 1
        }
        i = i + 1
    }
    return total
}

function zigcollapi_bitset_find_first_set(bits: Bytes) -> integer {
    let mutable i = 0
    while i < bytes.length(bits) * 8 {
        if zigcollapi_bitset_is_set(bits, i) then { return i }
        i = i + 1
    }
    return -1
}

function zigcollapi_bitset_find_last_set(bits: Bytes) -> integer {
    let mutable i = bytes.length(bits) * 8 - 1
    while i >= 0 {
        if zigcollapi_bitset_is_set(bits, i) then { return i }
        i = i - 1
    }
    return -1
}

function zigcollapi_bitset_toggle_first_set(bits: Bytes) -> integer {
    let index = zigcollapi_bitset_find_first_set(bits)
    if index >= 0 then { zigcollapi_bitset_unset(bits, index) }
    return index
}

function zigcollapi_bitset_eql(a: Bytes, b: Bytes) -> boolean {
    return bytes.equal(a, b)
}

function zigcollapi_bitset_union_with(a: Bytes, b: Bytes) {
    let mutable i = 0
    while i < bytes.length(a) {
        bytes.set(a, i, zigcollapi_bitset_byte(a, i) | zigcollapi_bitset_byte(b, i))
        i = i + 1
    }
}

function zigcollapi_bitset_intersect_with(a: Bytes, b: Bytes) {
    let mutable i = 0
    while i < bytes.length(a) {
        bytes.set(a, i, zigcollapi_bitset_byte(a, i) & zigcollapi_bitset_byte(b, i))
        i = i + 1
    }
}

function zigcollapi_bitset_difference_with(a: Bytes, b: Bytes) {
    let mutable i = 0
    while i < bytes.length(a) {
        bytes.set(a, i, zigcollapi_bitset_byte(a, i) & (~zigcollapi_bitset_byte(b, i)))
        i = i + 1
    }
}

function zigcollapi_bitset_xor_with(a: Bytes, b: Bytes) {
    let mutable i = 0
    while i < bytes.length(a) {
        bytes.set(a, i, zigcollapi_bitset_byte(a, i) ^ zigcollapi_bitset_byte(b, i))
        i = i + 1
    }
}

function zigcollapi_bitset_subset_of(a: Bytes, b: Bytes) -> boolean {
    let mutable i = 0
    while i < bytes.length(a) {
        let av = bytes.get(a, i)
        let bv = bytes.get(b, i)
        let mutable x = 0
        let mutable y = 0
        when av is {
            Option.some(value: ax) => { x = ax }
            Option.none => { x = 0 }
        }
        when bv is {
            Option.some(value: bz) => { y = bz }
            Option.none => { y = 0 }
        }
        if (x & (~y)) != 0 then { return false }
        i = i + 1
    }
    return true
}

function zigcollapi_bitset_superset_of(a: Bytes, b: Bytes) -> boolean {
    return zigcollapi_bitset_subset_of(b, a)
}

// ---------------------------------------------------------------------------
// Integer bit-set operations (fit within a 63-bit non-negative integer)
// ---------------------------------------------------------------------------

function zigcollapi_int_is_set(value: integer, index: integer) -> boolean {
    if index < 0 or index >= 63 then { return false }
    return (value & (1 << index)) != 0
}

function zigcollapi_int_set(value: integer, index: integer) -> integer {
    if index < 0 or index >= 63 then { return value }
    return value | (1 << index)
}

function zigcollapi_int_unset(value: integer, index: integer) -> integer {
    if index < 0 or index >= 63 then { return value }
    return value & ~(1 << index)
}

function zigcollapi_int_toggle(value: integer, index: integer) -> integer {
    if index < 0 or index >= 63 then { return value }
    return value ^ (1 << index)
}

function zigcollapi_int_count(value: integer) -> integer {
    let mutable v = value
    let mutable total = 0
    while v != 0 {
        v = v & (v - 1)
        total = total + 1
    }
    return total
}

function zigcollapi_int_find_first_set(value: integer) -> integer {
    if value == 0 then { return -1 }
    let mutable i = 0
    while i < 63 {
        if (value & (1 << i)) != 0 then { return i }
        i = i + 1
    }
    return -1
}

function zigcollapi_int_find_last_set(value: integer) -> integer {
    if value == 0 then { return -1 }
    let mutable i = 62
    while i >= 0 {
        if (value & (1 << i)) != 0 then { return i }
        i = i - 1
    }
    return -1
}

function zigcollapi_int_toggle_first_set(value: integer) -> integer {
    let index = zigcollapi_int_find_first_set(value)
    if index < 0 then { return value }
    return value & ~(1 << index)
}

function zigcollapi_int_complement(value: integer, capacity: integer) -> integer {
    let mut_placeholder = 0
    let mutable mask = (1 << capacity) - 1
    if capacity >= 63 then { mask = 9223372036854775807 }
    if capacity <= 0 then { mask = 0 }
    return (~value) & mask
}

function zigcollapi_int_eql(a: integer, b: integer) -> boolean { return a == b }
function zigcollapi_int_union_with(a: integer, b: integer) -> integer { return a | b }
function zigcollapi_int_intersect_with(a: integer, b: integer) -> integer { return a & b }
function zigcollapi_int_difference_with(a: integer, b: integer) -> integer { return a & (~b) }
function zigcollapi_int_xor_with(a: integer, b: integer) -> integer { return a ^ b }

function zigcollapi_int_subset_of(a: integer, b: integer) -> boolean {
    return (a & (~b)) == 0
}

function zigcollapi_int_superset_of(a: integer, b: integer) -> boolean {
    return (b & (~a)) == 0
}

function zigcollapi_int_set_all(capacity: integer) -> integer {
    if capacity <= 0 then { return 0 }
    if capacity >= 63 then { return 9223372036854775807 }
    return (1 << capacity) - 1
}

// ---------------------------------------------------------------------------
// Generic map helpers over X's built-in maps
// ---------------------------------------------------------------------------

function zigcollapi_map_get_or_insert<K, V>(mutable map: {K: V}, key: K, fallback: V) -> V {
    if key in map then { return map[key] }
    map[key] = fallback
    return fallback
}

function zigcollapi_map_fetch_put<K, V>(mutable map: {K: V}, key: K, value: V) -> Option<V> {
    if key in map then {
        let old = map[key]
        map[key] = value
        return Option.some(value: old)
    }
    map[key] = value
    return Option.none
}

function zigcollapi_map_put_no_clobber<K, V>(mutable map: {K: V}, key: K, value: V) -> boolean {
    if key in map then { return false }
    map[key] = value
    return true
}

function zigcollapi_map_replace<K, V>(mutable map: {K: V}, key: K, value: V) -> Option<V> {
    return zigcollapi_map_fetch_put(map, key, value)
}

function zigcollapi_map_get_entry<V>(mutable map: {string: V}, key: string) -> Option<V> {
    return maps.get(map, key)
}

// ---------------------------------------------------------------------------
// String-keyed lookup / longest-prefix helpers
// ---------------------------------------------------------------------------

function zigcollapi_strmap_get<V>(map: {string: V}, key: string) -> Option<V> {
    return maps.get(map, key)
}

function zigcollapi_strmap_has<V>(map: {string: V}, key: string) -> boolean {
    return maps.contains_key(map, key)
}

function zigcollapi_strmap_index(keys: [string], key: string) -> integer {
    let found = strings_index_of(keys, key)
    when found is {
        Option.some(value: index) => { return index }
        Option.none => { return -1 }
    }
    return -1
}

function strings_index_of(items: [string], value: string) -> Option<integer> {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then { return Option.some(value: i) }
        i = i + 1
    }
    return Option.none
}

function zigcollapi_strmap_longest_prefix(keys: [string], text: string) -> string {
    let mutable best = ""
    let mutable i = 0
    while i < keys.length() {
        let key = keys[i]
        if key.length() > best.length() and strings.starts_with(text, key) then {
            best = key
        }
        i = i + 1
    }
    return best
}

function zigcollapi_strmap_longest_prefix_index(keys: [string], text: string) -> integer {
    let best = zigcollapi_strmap_longest_prefix(keys, text)
    if best.length() == 0 then { return -1 }
    return zigcollapi_strmap_index(keys, best)
}

function zigcollapi_strmap_less_than(a: string, b: string) -> boolean {
    return a < b
}

function zigcollapi_strmap_eql_ignore_case(a: string, b: string) -> boolean {
    return strings_equal_ignore_ascii_case(a, b)
}

// ---------------------------------------------------------------------------
// Enum representations over names/counts
// ---------------------------------------------------------------------------

function zigcollapi_enum_tag_name(names: [string], value: integer) -> string {
    if value < 0 or value >= names.length() then { return "" }
    return names[value]
}

function zigcollapi_enum_from_int(names: [string], value: integer) -> integer {
    if value < 0 or value >= names.length() then { return -1 }
    return value
}

function zigcollapi_enum_values(names: [string]) -> [string] {
    return lists.copy(names)
}

function zigcollapi_enum_set_present(bits: Bytes, index: integer) {
    zigcollapi_bitset_set(bits, index)
}

function zigcollapi_enum_set_toggle(bits: Bytes, index: integer) {
    zigcollapi_bitset_toggle(bits, index)
}

function zigcollapi_enum_multiset_add(mutable counts: [integer], index: integer) {
    if index >= 0 and index < counts.length() then { counts[index] = counts[index] + 1 }
}

function zigcollapi_enum_multiset_remove(mutable counts: [integer], index: integer) {
    if index >= 0 and index < counts.length() and counts[index] > 0 then { counts[index] = counts[index] - 1 }
}

function zigcollapi_enum_multiset_set_count(mutable counts: [integer], index: integer, value: integer) {
    if index >= 0 and index < counts.length() then { counts[index] = value }
}

function zigcollapi_enum_multiset_subset_of(a: [integer], b: [integer]) -> boolean {
    let mutable i = 0
    while i < a.length() {
        let mutable bv = 0
        if i < b.length() then { bv = b[i] }
        if a[i] > bv then { return false }
        i = i + 1
    }
    return true
}

function zigcollapi_enum_multiset_superset_of(a: [integer], b: [integer]) -> boolean {
    return zigcollapi_enum_multiset_subset_of(b, a)
}

function zigcollapi_enum_multiset_eql(a: [integer], b: [integer]) -> boolean {
    return zigcollapi_enum_multiset_subset_of(a, b) and zigcollapi_enum_multiset_subset_of(b, a)
}

function zigcollapi_enum_multiset_plus(a: [integer], b: [integer]) -> [integer] {
    let mutable out = lists.copy(a)
    let mutable i = 0
    while i < b.length() {
        if i >= out.length() then { out.push(0) }
        out[i] = out[i] + b[i]
        i = i + 1
    }
    return out
}

function zigcollapi_enum_multiset_minus(a: [integer], b: [integer]) -> [integer] {
    let mutable out = lists.copy(a)
    let mutable i = 0
    while i < b.length() and i < out.length() {
        out[i] = out[i] - b[i]
        if out[i] < 0 then { out[i] = 0 }
        i = i + 1
    }
    return out
}

function zigcollapi_bitstack_init() -> [integer] {
    let out: [integer] = []
    return out
}

// ---------------------------------------------------------------------------
// Bit-set iterators and generic sort callback helpers
// ---------------------------------------------------------------------------

function zigcollapi_bitset_iterator(bits: Bytes) -> integer {
    return zigcollapi_bitset_find_first_set(bits)
}

function zigcollapi_int_iterator(value: integer) -> integer {
    return zigcollapi_int_find_first_set(value)
}

function zigcollapi_int_set_value(value: integer, index: integer, flag: boolean) -> integer {
    if flag then { return zigcollapi_int_set(value, index) }
    return zigcollapi_int_unset(value, index)
}

function zigcollapi_sort_less_than(a: integer, b: integer) -> boolean {
    return a < b
}

function zigcollapi_sort_swap<T>(mutable items: [T], i: integer, j: integer) {
    if i < 0 or j < 0 or i >= items.length() or j >= items.length() then { return }
    let temporary = items[i]
    items[i] = items[j]
    items[j] = temporary
}

function zigcollapi_bitstack_ensure_capacity(mutable bits: [integer], capacity: integer) {
    while bits.length() < capacity {
        bits.push(0)
    }
}
