import memory
import string_hash

external "c" function strcmp(left: string, right: string) -> c_int

const BOX_UNIT = 8

// Entries are two consecutive XValues followed by a cached 64-bit hash.
// The separate probe table stores entry indices plus one, preserving order.
class LibxRustMap {
    public let mutable entries: *()
    public let mutable length: integer
    public let mutable capacity: integer
    public let mutable slots: *()
    public let mutable slot_capacity: integer
}

function libx_rust_map_payload(value: *()) -> *() {
    if value == null || ((value as LibxBoxInteger).tag as integer) != BOX_MAP { return null }
    return (value as LibxBoxPointer).value
}

export function x_map_new() -> *() {
    let value = x_libx_value_alloc(BOX_MAP as c_int)
    let boxed = value as LibxBoxPointer
    boxed.value = LibxRustMap(null, 0, 0, null, 0) as *()
    return value
}

function libx_map_mix(value: integer) -> integer {
    let x = value + 0x9e3779b97f4a7c15
    let y = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9
    let z = (y ^ (y >> 27)) * 0x94d049bb133111eb
    return z ^ (z >> 31)
}

function libx_map_hash(value: *()) -> integer {
    let box = value as LibxBoxInteger
    let tag = box.tag as integer
    if tag == BOX_STRING {
        return x_string_hash((value as LibxBoxPointer).value as string)
    }
    if tag == BOX_UNIT { return 0x9e3779b97f4a7c15 }
    if tag == BOX_DOUBLE && (value as LibxBoxFloat).value == 0.0 {
        return libx_map_mix(0)
    }
    if tag >= BOX_INT && tag <= BOX_MAP { return libx_map_mix(box.value) }
    return 0
}

function libx_map_equal(first: *(), second: *()) -> boolean {
    if first == second { return true }
    let a = first as LibxBoxInteger
    let b = second as LibxBoxInteger
    let tag = a.tag as integer
    if tag != (b.tag as integer) { return false }
    if tag == BOX_INT || tag == BOX_BOOL || tag == BOX_CHAR || tag == BOX_POINTER {
        return a.value == b.value
    }
    if tag == BOX_DOUBLE { return (first as LibxBoxFloat).value == (second as LibxBoxFloat).value }
    if tag == BOX_STRING {
        let left = (first as LibxBoxPointer).value
        let right = (second as LibxBoxPointer).value
        let ls = if left == null { "" } else { left as string }
        let rs = if right == null { "" } else { right as string }
        return (strcmp(ls, rs) as integer) == 0
    }
    return tag == BOX_UNIT
}

function libx_map_entry(map: LibxRustMap, index: integer) -> *() {
    return libx_offset(map.entries, index * 40)
}

function libx_map_slot(slots: *(), index: integer) -> LibxListIntegerSlot {
    return libx_offset(slots, index * 8) as LibxListIntegerSlot
}

function libx_map_entry_hash(entry: *()) -> LibxListIntegerSlot {
    return libx_offset(entry, 32) as LibxListIntegerSlot
}

function libx_map_rehash(map: LibxRustMap, capacity: integer) -> unit {
    let size = capacity * 8
    let slots = x_alloc_bytes(size)
    memset(slots, 0 as c_int, size)
    let mask = capacity - 1
    for i in 0..map.length {
        let mut index = libx_map_entry_hash(libx_map_entry(map, i)).value & mask
        while libx_map_slot(slots, index).value != 0 {
            index = (index + 1) & mask
        }
        let slot = libx_map_slot(slots, index)
        slot.value = i + 1
    }
    map.slots = slots
    map.slot_capacity = capacity
}

function libx_map_find_slot(map: LibxRustMap, key: *(), hash: integer) -> LibxListIntegerSlot {
    let mask = map.slot_capacity - 1
    let mut index = hash & mask
    let mut slot = libx_map_slot(map.slots, index)
    while slot.value != 0 {
        let entry = libx_map_entry(map, slot.value - 1)
        if libx_map_entry_hash(entry).value == hash && libx_map_equal(entry, key) {
            break
        }
        index = (index + 1) & mask
        slot = libx_map_slot(map.slots, index)
    }
    return slot
}

export function x_map_put(value: *(), key: *(), item: *()) -> unit {
    let pointer = libx_rust_map_payload(value)
    if pointer == null || key == null || item == null { return }
    let map = pointer as LibxRustMap
    if map.slots == null { libx_map_rehash(map, 16) }
    let key_storage: [integer; 2]
    let value_storage: [integer; 2]
    let stable_key = address_of(key_storage)
    let stable_value = address_of(value_storage)
    memcpy(stable_key, key, 16)
    memcpy(stable_value, item, 16)
    let hash = libx_map_hash(stable_key)
    let slot = libx_map_find_slot(map, stable_key, hash)
    if slot.value != 0 {
        memcpy(libx_offset(libx_map_entry(map, slot.value - 1), 16), stable_value, 16)
        return
    }
    if map.length == map.capacity {
        let capacity = if map.capacity == 0 { 8 } else { map.capacity * 2 }
        let entries = realloc(map.entries, capacity * 40)
        if entries == null { x_libx_rc_out_of_memory(); return }
        map.entries = entries
        map.capacity = capacity
    }
    let entry = libx_map_entry(map, map.length)
    memcpy(entry, stable_key, 16)
    memcpy(libx_offset(entry, 16), stable_value, 16)
    let cached = libx_map_entry_hash(entry)
    cached.value = hash
    map.length = map.length + 1
    slot.value = map.length
    if map.length * 10 >= map.slot_capacity * 7 {
        libx_map_rehash(map, map.slot_capacity * 2)
    }
}

export function x_map_get(value: *(), key: *()) -> *() {
    let pointer = libx_rust_map_payload(value)
    if pointer == null || key == null { return x_from_int(0) }
    let map = pointer as LibxRustMap
    if map.slots == null { return x_from_int(0) }
    let slot = libx_map_find_slot(map, key, libx_map_hash(key))
    if slot.value == 0 { return x_from_int(0) }
    let copy = x_alloc_bytes(16)
    memcpy(copy, libx_offset(libx_map_entry(map, slot.value - 1), 16), 16)
    return copy
}
