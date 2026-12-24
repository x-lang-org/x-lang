// X standard library: remaining std.heap ownership/formatting helpers (module zheapalg)

module zheapalg

import bytes
import format
import zigheapapi

function zheapalg_fixed_buffer_owns_ptr(heap: ZigHeapFixedBuffer, offset: integer, size: integer) -> boolean {
    if offset < 0 or size < 0 then { return false }
    let end = offset + size
    return end <= heap.offset and end <= bytes.length(heap.buffer)
}
function zheapalg_fixed_buffer_owns_slice(heap: ZigHeapFixedBuffer, offset: integer, size: integer) -> boolean {
    return zheapalg_fixed_buffer_owns_ptr(heap, offset, size)
}
function zheapalg_safe_allocator_format(arena: ZigHeapArena) -> string {
    return "SafeAllocator(capacity=" + format.integer(bytes.length(arena.buffer)) + ", used=" + format.integer(arena.offset) + ")"
}
