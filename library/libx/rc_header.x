import memory
import rc_registry
import rc_debug

// XRT_RC_HEADER_SIZE in the 64-bit Perceus object ABI.
const RC_HEADER_SIZE = 32

// A view of the first field at XRT_RC_OFFSET_RC. Use a 32-bit load.
class LibxRcHead {
    public let mutable count: c_int
}

export function xrt_header_of(payload: *()) -> *() {
    if payload == null { return null }
    return libx_offset(payload, -RC_HEADER_SIZE)
}

export function xrt_data(header: *()) -> *() {
    if header == null { return null }
    return libx_offset(header, RC_HEADER_SIZE)
}

export function xrt_rc(header: *()) -> c_int {
    if header == null { return 0 as c_int }
    return (header as LibxRcHead).count
}

// The legacy ABI increments for a positive delta and decrements otherwise.
export function xrt_rc_add(header: *(), delta: c_int) -> c_int {
    let flags = (libx_offset(header, 4) as LibxRcHead).count as integer
    let step = if (delta as integer) > 0 { 1 } else { -1 }
    if (flags & 1) != 0 {
        let previous = atomic_fetch_add_i32(header, step as c_int) as integer
        return (previous + step) as c_int
    }
    let head = header as LibxRcHead
    let previous = head.count as integer
    if previous == 0 && step < 0 { return 0 as c_int }
    let count = (previous + step) as c_int
    head.count = count
    return count
}

external "c" function abort() -> unit

// Same field offsets and alignment as the 64-bit Perceus object header.
class LibxRcHeader {
    public let mutable count: c_int
    public let mutable flags: c_int
    public let mutable kind: c_int
    public let mutable length: c_int
    public let mutable drop: *()
    public let mutable capacity: integer
}

function libx_rc_required_capacity(size: integer) -> integer {
    if size < 0 || size > 9223372036854775760 {
        abort()
        return 0
    }
    let rounded = (size + 15) & -16
    return if rounded == 0 { 16 } else { rounded }
}

function libx_rc_reset(header: LibxRcHeader, size: integer, kind: c_int, drop: *(), flags: c_int) -> unit {
    let length = if size > 4294967295 { 4294967295 } else { size }
    header.count = 1 as c_int
    header.flags = flags
    header.kind = kind
    header.length = length as c_int
    header.drop = drop
}

function libx_rc_allocate(size: integer, kind: c_int, drop: *(), flags: c_int, mask: integer) -> *() {
    let capacity = libx_rc_required_capacity(size)
    let total = RC_HEADER_SIZE + capacity
    let storage = libx_rc_allocate_aligned(total)
    if storage == null {
        x_libx_rc_out_of_memory()
        return null
    }
    let header = storage as LibxRcHeader
    libx_rc_reset(header, size, kind, drop, flags)
    header.capacity = capacity
    let payload = xrt_data(storage)
    // Masked fields must be null until the caller initializes them.
    memset(payload, 0 as c_int, capacity)
    if (xrt_debug_enabled() as integer) != 0 {
        xrt_debug_track_alloc(storage, total)
    }
    x_libx_rc_trace_alloc(payload, kind, size, mask)
    if ((flags as integer) & 4) == 0 {
        xrt_registry_insert(payload, storage, mask)
    }
    return payload
}

export function xrt_alloc(size: integer, kind: c_int, drop: *(), flags: c_int) -> *() {
    return libx_rc_allocate(size, kind, drop, flags, 0)
}

export function xrt_alloc_fields(size: integer, kind: c_int, mask: integer, flags: c_int) -> *() {
    return libx_rc_allocate(size, kind, null, flags, mask)
}


class LibxRcField {
    public let value: *()
}

class LibxRcDropSlot {
    public let callback: (*()) -> unit
}

export function xrt_drop_fields(payload: *(), mask: integer, kind: c_int) -> unit {
    if (kind as integer) != 4 { return }
    let mut remaining = mask
    let mut index = 0
    while remaining != 0 {
        if (remaining & 1) != 0 {
            let child = (libx_offset(payload, index * 8) as LibxRcField).value
            if child != null {
                xrt_try_release(child)
            }
        }
        remaining = remaining >> 1
        index = index + 1
    }
}

export function xrt_retain(header: *()) -> unit {
    if header == null { return }
    if (((header as LibxRcHeader).flags as integer) & 4) != 0 { return }
    if (xrt_debug_enabled() as integer) != 0 && (xrt_debug_is_live(header) as integer) == 0 {
        xrt_debug_invalid("retain", header)
    }
    xrt_rc_add(header, 1 as c_int)
}

export function xrt_try_retain(payload: *()) -> unit {
    if payload == null { return }
    let debug = (xrt_debug_enabled() as integer) != 0
    x_libx_rc_trace_retain(payload)
    x_libx_rc_lock()
    let node = xrt_registry_find_locked(payload)
    if node != null {
        xrt_rc_add((node as LibxRcRegistryEntry).header, 1 as c_int)
    } else if debug {
        let dead = xrt_dead_find_locked(payload)
        if dead != null {
            x_libx_rc_report_dead_retain(payload, dead)
            xrt_debug_invalid("retain", payload)
        }
    }
    x_libx_rc_unlock()
}

function libx_rc_take_final(payload: *(), debug: boolean) -> *() {
    x_libx_rc_lock()
    let node = xrt_registry_find_locked(payload)
    if node == null {
        if debug && xrt_dead_find_locked(payload) != null {
            xrt_debug_invalid("release", payload)
        }
        x_libx_rc_unlock()
        return null
    }
    let pointer = (node as LibxRcRegistryEntry).header
    let header = pointer as LibxRcHeader
    if ((header.flags as integer) & 4) != 0 || (xrt_rc_add(pointer, -1 as c_int) as integer) != 0 {
        x_libx_rc_unlock()
        return null
    }
    let removed = xrt_registry_take_locked(payload)
    x_libx_rc_unlock()
    x_libx_rc_trace_free(payload, pointer)
    return removed
}

export function xrt_try_release(payload: *()) -> unit {
    if payload == null { return }
    let debug = (xrt_debug_enabled() as integer) != 0
    let node = libx_rc_take_final(payload, debug)
    if node == null { return }
    let entry = node as LibxRcRegistryEntry
    let header = entry.header as LibxRcHeader
    let callback = (libx_offset(entry.header, 16) as LibxRcDropSlot).callback
    if callback != null {
        callback(entry.header)
    } else {
        xrt_drop_fields(payload, entry.mask, header.kind)
    }
    if debug {
        xrt_debug_mark_dead(entry.header)
        x_libx_rc_lock()
        xrt_dead_registry_insert_locked(payload, node)
        x_libx_rc_unlock()
    } else {
        libx_rc_free_aligned(entry.header)
        free(node)
    }
}

export function xrt_release(pointer: *()) -> unit {
    if pointer == null { return }
    let header = pointer as LibxRcHeader
    if ((header.flags as integer) & 4) != 0 { return }
    xrt_try_release(xrt_data(pointer))
}


class LibxRcReuseClaim {
    public let mutable header: *()
    public let mutable old_mask: integer
}

export function xrt_reuse(payload: *(), size: integer, kind: c_int, drop: *(), flags: c_int) -> *() {
    if payload == null { return xrt_alloc(size, kind, drop, flags) }
    let pointer = xrt_header_of(payload)
    let header = pointer as LibxRcHeader
    if ((header.flags as integer) & 4) != 0 {
        return xrt_alloc(size, kind, drop, flags)
    }
    if (xrt_debug_enabled() as integer) != 0 && (xrt_debug_is_live(pointer) as integer) == 0 {
        xrt_debug_invalid("reuse", pointer)
    }
    if (header.count as integer) != 1 || libx_rc_required_capacity(size) > header.capacity {
        xrt_try_release(payload)
        return xrt_alloc(size, kind, drop, flags)
    }
    let callback = (libx_offset(pointer, 16) as LibxRcDropSlot).callback
    if callback != null { callback(pointer) }
    libx_rc_reset(header, size, kind, drop, flags)
    x_libx_rc_lock()
    let node = xrt_registry_find_locked(payload)
    if node != null {
        let entry = node as LibxRcRegistryEntry
        entry.mask = 0
    }
    x_libx_rc_unlock()
    return payload
}

function libx_rc_claim_fields(payload: *(), capacity: integer, mask: integer, claim: LibxRcReuseClaim) -> unit {
    x_libx_rc_lock()
    let node = xrt_registry_find_locked(payload)
    if node == null {
        let dead = (xrt_debug_enabled() as integer) != 0 && xrt_dead_find_locked(payload) != null
        x_libx_rc_unlock()
        if dead { xrt_debug_invalid("reuse", payload) }
        return
    }
    let entry = node as LibxRcRegistryEntry
    let header = entry.header as LibxRcHeader
    if ((header.flags as integer) & 4) == 0 && (header.count as integer) == 1 && capacity <= header.capacity {
        claim.header = entry.header
        claim.old_mask = entry.mask
        entry.mask = mask
    }
    x_libx_rc_unlock()
}

export function xrt_reuse_fields(payload: *(), size: integer, kind: c_int, mask: integer, flags: c_int) -> *() {
    if payload == null { return xrt_alloc_fields(size, kind, mask, flags) }
    let capacity = libx_rc_required_capacity(size)
    let claim = LibxRcReuseClaim(null, 0)
    libx_rc_claim_fields(payload, capacity, mask, claim)
    let pointer = claim.header
    let old_mask = claim.old_mask
    free(claim as *())
    if pointer == null {
        xrt_try_release(payload)
        return xrt_alloc_fields(size, kind, mask, flags)
    }
    let header = pointer as LibxRcHeader
    let callback = (libx_offset(pointer, 16) as LibxRcDropSlot).callback
    if callback != null {
        callback(pointer)
    } else {
        xrt_drop_fields(payload, old_mask, header.kind)
    }
    x_libx_rc_trace_reuse(payload, size, kind, mask)
    libx_rc_reset(header, size, kind, null, flags)
    memset(payload, 0 as c_int, capacity)
    return payload
}

function x_libx_rc_out_of_memory() -> unit {
    libx_rc_write_literal("xrt: out of memory\n")
    abort()
}

function x_libx_rc_trace_alloc(payload: *(), kind: c_int, size: integer, mask: integer) -> unit {
    if !libx_rc_trace_enabled() { return }
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: alloc 0x%llx (kind=%u size=%llu mask=%llu)\n", payload as integer, kind, size, mask)
    libx_rc_write_message(ptr, length)
}

function x_libx_rc_trace_retain(payload: *()) -> unit {
    if !libx_rc_trace_enabled() { return }
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: retain 0x%llx\n", payload as integer)
    libx_rc_write_message(ptr, length)
}

function x_libx_rc_trace_free(payload: *(), pointer: *()) -> unit {
    if !libx_rc_trace_enabled() { return }
    let header = pointer as LibxRcHeader
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: free 0x%llx (kind=%u len=%u)\n", payload as integer, header.kind, header.length)
    libx_rc_write_message(ptr, length)
}

function x_libx_rc_report_dead_retain(payload: *(), node: *()) -> unit {
    let pointer = (node as LibxRcRegistryEntry).header
    let kind = if pointer == null { 0 as c_int } else { (pointer as LibxRcHeader).kind }
    let size = if pointer == null { 0 as c_int } else { (pointer as LibxRcHeader).length }
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: debug allocator: retain of freed object 0x%llx (kind=%u len=%u)\n", payload as integer, kind, size)
    libx_rc_write_message(ptr, length)
}

function x_libx_rc_trace_reuse(payload: *(), size: integer, kind: c_int, mask: integer) -> unit {
    if !libx_rc_trace_enabled() { return }
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: reuse 0x%llx (kind=%u size=%llu mask=%llu)\n", payload as integer, kind, size, mask)
    libx_rc_write_message(ptr, length)
}

export function x_perceus_retain(payload: *()) -> unit { xrt_try_retain(payload) }
export function x_perceus_release(payload: *()) -> unit { xrt_try_release(payload) }
