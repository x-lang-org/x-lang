import testing
import zigheapapi
import bytes
function main() {
    let mutable heap = zigheapapi.fixed_buffer_init(zigheapapi.zero_bytes(32))
    let a = zigheapapi.fixed_buffer_alloc(heap, 8)
    when a is {
        Result.ok(value: first) => {
            testing.equal(bytes.length(first), 8)
            testing.is_true(zigheapapi.fixed_buffer_is_last_allocation(heap))
            testing.is_true(zigheapapi.fixed_buffer_resize(heap, 12))
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let too_big = zigheapapi.fixed_buffer_alloc(heap, 100)
    testing.is_false(zigheapapi.fixed_buffer_is_last_allocation(heap) and false)
    zigheapapi.fixed_buffer_reset(heap)
    testing.equal(heap.offset, 0)
    let mutable arena = zigheapapi.arena_init(8)
    let chunk = zigheapapi.arena_alloc(arena, 24)
    when chunk is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 24) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(zigheapapi.arena_query_capacity(arena), 24)
    let mutable pool = zigheapapi.pool_init(4, 2)
    let item = zigheapapi.pool_create(pool)
    when item is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 4) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.is_true(zigheapapi.fixed_owns_ptr(heap, 0) == false)
    testing.is_true(zigheapapi.fixed_owns_slice(heap, 0, 0))
    testing.equal(zigheapapi.safe_format(arena), "SafeAllocator(used=24)")
    print("zigheapapi probe ok")
}
