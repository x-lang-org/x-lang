// X standard library compatibility layer: Zig allocator helpers (module zigheapapi)
//
// Fixed-buffer, arena, page, safe and memory-pool allocators implemented over
// X's managed Bytes buffers.  Allocation advances an internal offset, reset
// reclaims the region and page allocator operations return/zero real buffers.

module zigheapapi

import bytes
import lists
import errors
import format

record ZigHeapFixedBuffer {
    buffer: Bytes,
    offset: integer,
    last_offset: integer,
    last_size: integer,
}

record ZigHeapArena {
    buffer: Bytes,
    offset: integer,
}

record ZigHeapPool {
    buffer: Bytes,
    item_size: integer,
    used: integer,
}

function zigheapapi_zero_bytes(size: integer) -> Bytes {
    let count = if_fix_size(size)
    let out = bytes.new(count)
    if count > 0 then { bytes.append_byte_times(out, 0, count) }
    return out
}

function if_fix_size(size: integer) -> integer {
    if size > 0 then { return size }
    return 0
}

function zigheapapi_fixed_buffer_init(buffer: Bytes) -> ZigHeapFixedBuffer {
    return ZigHeapFixedBuffer(buffer: buffer, offset: 0, last_offset: 0, last_size: 0)
}

function zigheapapi_fixed_buffer_alloc(mutable heap: ZigHeapFixedBuffer, size: integer) -> Result<Bytes, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: negative allocation size"))
    }
    let capacity = bytes.length(heap.buffer)
    if heap.offset + size > capacity then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "zigheapapi: fixed buffer exhausted"))
    }
    let start = heap.offset
    let slice = bytes.slice(heap.buffer, start, start + size)
    heap.last_offset = start
    heap.last_size = size
    heap.offset = start + size
    return Result.ok(value: slice)
}

function zigheapapi_fixed_buffer_free(mutable heap: ZigHeapFixedBuffer, size: integer) {
    if size <= 0 then { return }
    if heap.last_offset + heap.last_size == heap.offset and heap.last_size == size then {
        heap.offset = heap.last_offset
        heap.last_size = 0
        return
    }
    if heap.offset >= size then {
        heap.offset = heap.offset - size
    }
}

function zigheapapi_fixed_buffer_is_last_allocation(heap: ZigHeapFixedBuffer) -> boolean {
    return heap.last_size > 0 and heap.last_offset + heap.last_size == heap.offset
}

function zigheapapi_fixed_buffer_resize(mutable heap: ZigHeapFixedBuffer, new_size: integer) -> boolean {
    if new_size < 0 then { return false }
    let end = heap.last_offset + new_size
    if end > bytes.length(heap.buffer) then { return false }
    if heap.offset != heap.last_offset + heap.last_size then { return false }
    heap.last_size = new_size
    heap.offset = end
    return true
}

function zigheapapi_fixed_buffer_reset(mutable heap: ZigHeapFixedBuffer) {
    heap.offset = 0
    heap.last_offset = 0
    heap.last_size = 0
}

function zigheapapi_fixed_buffer_allocator(heap: ZigHeapFixedBuffer) -> ZigHeapFixedBuffer {
    return heap
}

function zigheapapi_fixed_buffer_thread_safe_allocator(heap: ZigHeapFixedBuffer) -> ZigHeapFixedBuffer {
    return heap
}

function zigheapapi_arena_init(capacity: integer) -> ZigHeapArena {
    return ZigHeapArena(buffer: zigheapapi_zero_bytes(capacity), offset: 0)
}

function zigheapapi_arena_alloc(mutable arena: ZigHeapArena, size: integer) -> Result<Bytes, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: negative arena size"))
    }
    let capacity = bytes.length(arena.buffer)
    if arena.offset + size > capacity then {
        let extra = arena.offset + size - capacity
        bytes.append_byte_times(arena.buffer, 0, extra)
    }
    let start = arena.offset
    let slice = bytes.slice(arena.buffer, start, start + size)
    arena.offset = start + size
    return Result.ok(value: slice)
}

function zigheapapi_arena_query_capacity(arena: ZigHeapArena) -> integer {
    return bytes.length(arena.buffer)
}

function zigheapapi_arena_reset(mutable arena: ZigHeapArena) {
    arena.offset = 0
    bytes.fill(arena.buffer, 0)
}

function zigheapapi_arena_allocator(arena: ZigHeapArena) -> ZigHeapArena {
    return arena
}

function zigheapapi_arena_promote(state: ZigHeapArena) -> ZigHeapArena {
    return state
}

function zigheapapi_arena_deinit(mutable arena: ZigHeapArena) {
    arena.offset = 0
    bytes.clear(arena.buffer)
}

function zigheapapi_buffer_first_init(buffer: Bytes) -> ZigHeapFixedBuffer {
    return zigheapapi_fixed_buffer_init(buffer)
}

function zigheapapi_buffer_first_allocator(heap: ZigHeapFixedBuffer) -> ZigHeapFixedBuffer {
    return heap
}

function zigheapapi_page_map(size: integer) -> Result<Bytes, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: negative page size"))
    }
    return Result.ok(value: zigheapapi_zero_bytes(size))
}

function zigheapapi_page_unmap(data: Bytes) {
    bytes.fill(data, 0)
}

function zigheapapi_page_realloc(data: Bytes, new_size: integer) -> Result<Bytes, Error> {
    if new_size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: negative page size"))
    }
    let current = bytes.length(data)
    if new_size < current then {
        bytes.truncate(data, new_size)
        return Result.ok(value: data)
    }
    if new_size > current then {
        bytes.append_byte_times(data, 0, new_size - current)
    }
    return Result.ok(value: data)
}

function zigheapapi_safe_init(capacity: integer) -> ZigHeapArena {
    return zigheapapi_arena_init(capacity)
}

function zigheapapi_safe_allocator(arena: ZigHeapArena) -> ZigHeapArena {
    return arena
}

function zigheapapi_safe_deinit(mutable arena: ZigHeapArena) {
    zigheapapi_arena_deinit(arena)
}

function zigheapapi_pool_init(item_size: integer, capacity: integer) -> ZigHeapPool {
    let total = if_fix_size(item_size) * if_fix_size(capacity)
    let buffer = zigheapapi_zero_bytes(total)
    return ZigHeapPool(buffer: buffer, item_size: item_size, used: 0)
}

function zigheapapi_pool_create(mutable pool: ZigHeapPool) -> Result<Bytes, Error> {
    if pool.item_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: invalid pool item size"))
    }
    let capacity = bytes.length(pool.buffer) / pool.item_size
    if pool.used >= capacity then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "zigheapapi: pool exhausted"))
    }
    let start = pool.used * pool.item_size
    let slice = bytes.slice(pool.buffer, start, start + pool.item_size)
    pool.used = pool.used + 1
    return Result.ok(value: slice)
}

function zigheapapi_pool_destroy(mutable pool: ZigHeapPool) {
    if pool.used > 0 then { pool.used = pool.used - 1 }
}

function zigheapapi_pool_add_capacity(mutable pool: ZigHeapPool, additional: integer) -> Result<unit, Error> {
    if additional < 0 or pool.item_size <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigheapapi: invalid pool capacity"))
    }
    bytes.append_byte_times(pool.buffer, 0, pool.item_size * additional)
    return Result.ok(value: ())
}

function zigheapapi_pool_reset(mutable pool: ZigHeapPool) {
    pool.used = 0
    bytes.fill(pool.buffer, 0)
}

function zigheapapi_pool_deinit(mutable pool: ZigHeapPool) {
    pool.used = 0
    bytes.clear(pool.buffer)
}

function zigheapapi_fixed_owns_ptr(heap: ZigHeapFixedBuffer, offset: integer) -> boolean {
    return offset >= 0 and offset < heap.offset
}

function zigheapapi_fixed_owns_slice(heap: ZigHeapFixedBuffer, start: integer, length: integer) -> boolean {
    if start < 0 or length < 0 then { return false }
    return start + length <= heap.offset
}

function zigheapapi_safe_format(arena: ZigHeapArena) -> string {
    return "SafeAllocator(used=" + format_integer(arena.offset) + ")"
}
