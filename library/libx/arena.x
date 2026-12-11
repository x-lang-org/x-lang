import memory

const ARENA_CHUNK_SIZE = 1048576
let mutable arena_cursor: *()
let mutable arena_remaining: integer

// Arena blocks are process-lived; only the bump state needs synchronization.
export function x_alloc_bytes(size: integer) -> *() {
    if size < 0 || size > 9223372036854775792 {
        x_libx_rc_out_of_memory()
        return null
    }
    let rounded = (size + 15) & -16
    let capacity = if rounded == 0 { 16 } else { rounded }
    libx_arena_lock()
    if capacity > arena_remaining {
        let chunk = if capacity > ARENA_CHUNK_SIZE { capacity } else { ARENA_CHUNK_SIZE }
        let storage = libx_rc_allocate_aligned(chunk)
        if storage == null {
            libx_arena_unlock()
            x_libx_rc_out_of_memory()
            return null
        }
        arena_cursor = storage
        arena_remaining = chunk
    }
    let result = arena_cursor
    arena_cursor = libx_offset(arena_cursor, capacity)
    arena_remaining = arena_remaining - capacity
    libx_arena_unlock()
    return result
}

export function x_reuse_bytes(object: *(), size: integer) -> *() {
    xrt_try_release(object)
    return x_alloc_bytes(size)
}
