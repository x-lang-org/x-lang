import memory

external "c" function abort() -> unit

class LibxRcRegistryEntry {
    public let mutable payload: *()
    public let mutable header: *()
    public let mutable mask: integer
    public let mutable next: *()
}

class LibxRcRegistryLink {
    public let mutable node: *()
}

// Live buckets grow at 75% load. Dead buckets exist only in debug mode.
let mutable rc_live_table: *()
let mutable rc_live_buckets: integer
let mutable rc_live_count: integer
let mutable rc_dead_table: *()
let mutable rc_dead_buckets: integer

function libx_rc_bucket(table: *(), buckets: integer, payload: *()) -> LibxRcRegistryLink {
    let value = payload as integer
    let mixed = (value ^ (value >> 33)) * 0xff51afd7ed558ccd
    let bucket = (mixed ^ (mixed >> 33)) & (buckets - 1)
    return libx_offset(table, bucket * 8) as LibxRcRegistryLink
}

function libx_rc_lookup_link(table: *(), buckets: integer, payload: *()) -> LibxRcRegistryLink {
    let mut link = libx_rc_bucket(table, buckets, payload)
    while link.node != null {
        let node = link.node as LibxRcRegistryEntry
        if node.payload == payload { break }
        link = libx_offset(link.node, 24) as LibxRcRegistryLink
    }
    return link
}

function libx_rc_reserve() -> unit {
    if rc_live_buckets != 0 && rc_live_count + 1 <= rc_live_buckets * 3 / 4 {
        return
    }
    let capacity = if rc_live_buckets == 0 { 4096 } else { rc_live_buckets * 2 }
    let table = calloc(capacity, 8)
    if table == null { abort(); return }
    for index in 0..rc_live_buckets {
        let old_slot = libx_offset(rc_live_table, index * 8) as LibxRcRegistryLink
        let mut pointer = old_slot.node
        while pointer != null {
            let entry = pointer as LibxRcRegistryEntry
            let next = entry.next
            let slot = libx_rc_bucket(table, capacity, entry.payload)
            entry.next = slot.node
            slot.node = pointer
            pointer = next
        }
    }
    free(rc_live_table)
    rc_live_table = table
    rc_live_buckets = capacity
}

export function xrt_registry_insert(payload: *(), header: *(), mask: integer) -> unit {
    let pointer = malloc(32)
    if pointer == null { abort(); return }
    let node = pointer as LibxRcRegistryEntry
    node.payload = payload
    node.header = header
    node.mask = mask
    x_libx_rc_lock()
    libx_rc_reserve()
    let slot = libx_rc_bucket(rc_live_table, rc_live_buckets, payload)
    node.next = slot.node
    slot.node = pointer
    rc_live_count = rc_live_count + 1
    x_libx_rc_unlock()
}

export function xrt_registry_find_locked(payload: *()) -> *() {
    if rc_live_buckets == 0 { return null }
    return libx_rc_lookup_link(rc_live_table, rc_live_buckets, payload).node
}

export function xrt_dead_find_locked(payload: *()) -> *() {
    if rc_dead_buckets == 0 { return null }
    return libx_rc_lookup_link(rc_dead_table, rc_dead_buckets, payload).node
}

export function xrt_dead_registry_insert_locked(payload: *(), pointer: *()) -> unit {
    if rc_dead_table == null {
        rc_dead_buckets = if rc_live_buckets == 0 { 4096 } else { rc_live_buckets }
        rc_dead_table = calloc(rc_dead_buckets, 8)
        if rc_dead_table == null { abort(); return }
    }
    let slot = libx_rc_bucket(rc_dead_table, rc_dead_buckets, payload)
    let node = pointer as LibxRcRegistryEntry
    node.next = slot.node
    slot.node = pointer
}

export function xrt_registry_take_locked(payload: *()) -> *() {
    if rc_live_buckets == 0 { return null }
    let link = libx_rc_lookup_link(rc_live_table, rc_live_buckets, payload)
    let pointer = link.node
    if pointer != null {
        link.node = (pointer as LibxRcRegistryEntry).next
        rc_live_count = rc_live_count - 1
    }
    return pointer
}

export function xrt_live_objects() -> integer {
    x_libx_rc_lock()
    let count = rc_live_count
    x_libx_rc_unlock()
    return count
}
