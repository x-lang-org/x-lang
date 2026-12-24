import testing
import bytes
import zigheapapi
import zheapalg

function main() {
    let buf = bytes.new(capacity: 16)
    bytes.append_byte_times(buf, 0, 16)
    let mut_heap = zigheapapi.fixed_buffer_init(buf)
    let res = zigheapapi.fixed_buffer_alloc(mut_heap, 8)
    when res is {
        Result.ok(value: slice) => {
            testing.is_true(zheapalg.fixed_buffer_owns_ptr(mut_heap, 0, 8))
            testing.is_false(zheapalg.fixed_buffer_owns_ptr(mut_heap, 8, 8))
        }
        Result.error(problem: e) => { testing.fail("alloc failed") }
    }
    let arena = zigheapapi.arena_init(32)
    let s = zheapalg.safe_allocator_format(arena)
    testing.equal(s, "SafeAllocator(capacity=32, used=0)")
    print("zheapalg ok")
}
