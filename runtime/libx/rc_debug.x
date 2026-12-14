import memory

external "c" function abort() -> unit
external "c" function getenv(name: string) -> string
external "c" function atexit(handler: () -> unit) -> c_int
external "c" function strlen(text: string) -> integer

// Zero denotes uninitialized; one and two denote disabled and enabled.
let mutable rc_debug_state: c_int
let mutable rc_trace_state: c_int

function libx_rc_flag(name: string) -> boolean {
    let value = getenv(name)
    return (value as *()) != null && value[0] != 0 && value[0] != 48
}

function xrt_debug_enabled() -> c_int {
    let address = address_of(rc_debug_state)
    let state = atomic_load_i32(address) as integer
    if state != 0 { return (state - 1) as c_int }
    x_libx_rc_debug_lock()
    let mut initialized = atomic_load_i32(address) as integer
    if initialized == 0 {
        initialized = if libx_rc_flag("XRT_DEBUG_ALLOC") { 2 } else { 1 }
        if initialized == 2 { atexit(xrt_debug_report) }
        atomic_fetch_add_i32(address, initialized as c_int)
    }
    x_libx_rc_debug_unlock()
    return (initialized - 1) as c_int
}

function libx_rc_trace_enabled() -> boolean {
    let address = address_of(rc_trace_state)
    let state = atomic_load_i32(address) as integer
    if state != 0 { return state == 2 }
    x_libx_rc_debug_lock()
    let mut initialized = atomic_load_i32(address) as integer
    if initialized == 0 {
        initialized = if libx_rc_flag("XRT_DEBUG_TRACE") { 2 } else { 1 }
        atomic_fetch_add_i32(address, initialized as c_int)
    }
    x_libx_rc_debug_unlock()
    return initialized == 2
}

function libx_rc_write_literal(text: string) -> unit {
    libx_rc_stderr(text as *(), strlen(text))
}

function libx_rc_write_message(buffer: *(), size: integer) -> unit {
    if size > 0 {
        libx_rc_stderr(buffer, if size < 256 { size } else { 255 })
    }
}

function xrt_debug_invalid(operation: string, base: *()) -> unit {
    let buffer: [integer; 32]
    let ptr = address_of(buffer)
    let length = snprintf(ptr, 256, "xrt: debug allocator: %s of untracked or already freed object 0x%llx\n", operation, base as integer)
    libx_rc_write_message(ptr, length)
    abort()
}

class LibxRcDebugEntry {
    public let mutable base: *()
    public let mutable size: integer
    public let mutable dead: integer
    public let mutable next: *()
}

let mutable rc_debug_entries: *()
let mutable rc_debug_count: integer
let mutable rc_debug_bytes: integer

function libx_rc_debug_find(base: *()) -> *() {
    let mut pointer = rc_debug_entries
    while pointer != null {
        let entry = pointer as LibxRcDebugEntry
        if entry.base == base { return pointer }
        pointer = entry.next
    }
    return null
}

export function xrt_debug_track_alloc(base: *(), size: integer) -> unit {
    let pointer = malloc(32)
    if pointer == null { abort(); return }
    let entry = pointer as LibxRcDebugEntry
    entry.base = base
    entry.size = size
    entry.dead = 0
    x_libx_rc_debug_lock()
    entry.next = rc_debug_entries
    rc_debug_entries = pointer
    rc_debug_count = rc_debug_count + 1
    rc_debug_bytes = rc_debug_bytes + size
    x_libx_rc_debug_unlock()
}

export function xrt_debug_is_live(base: *()) -> c_int {
    x_libx_rc_debug_lock()
    let pointer = libx_rc_debug_find(base)
    let live = pointer != null && (pointer as LibxRcDebugEntry).dead == 0
    x_libx_rc_debug_unlock()
    return (if live { 1 } else { 0 }) as c_int
}

export function xrt_debug_mark_dead(base: *()) -> unit {
    x_libx_rc_debug_lock()
    let pointer = libx_rc_debug_find(base)
    if pointer == null || (pointer as LibxRcDebugEntry).dead != 0 {
        x_libx_rc_debug_unlock()
        xrt_debug_invalid("release", base)
        return
    }
    let entry = pointer as LibxRcDebugEntry
    entry.dead = 1
    rc_debug_count = rc_debug_count - 1
    rc_debug_bytes = rc_debug_bytes - entry.size
    x_libx_rc_debug_unlock()
}

export function xrt_live_allocations() -> integer {
    if (xrt_debug_enabled() as integer) == 0 { return 0 }
    x_libx_rc_debug_lock()
    let count = rc_debug_count
    x_libx_rc_debug_unlock()
    return count
}

export function xrt_live_bytes() -> integer {
    if (xrt_debug_enabled() as integer) == 0 { return 0 }
    x_libx_rc_debug_lock()
    let bytes = rc_debug_bytes
    x_libx_rc_debug_unlock()
    return bytes
}

export function xrt_debug_report() -> unit {
    if (xrt_debug_enabled() as integer) == 0 { return }
    x_libx_rc_debug_lock()
    let count = rc_debug_count
    let bytes = rc_debug_bytes
    x_libx_rc_debug_unlock()
    if count == 0 {
        libx_rc_write_literal("xrt: debug allocator: 0 live allocation(s), 0 byte(s)\n")
    } else {
        let buffer: [integer; 32]
        let ptr = address_of(buffer)
        let length = snprintf(ptr, 256, "xrt: debug allocator: %lld live allocation(s), %lld byte(s) leaked\n", count, bytes)
        libx_rc_write_message(ptr, length)
    }
}
