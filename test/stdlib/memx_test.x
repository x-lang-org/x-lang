import memx
import testing

function main() {
    testing.equal(memx.align_forward(13, 8), 16)
    testing.equal(memx.align_forward(16, 8), 16)
    testing.equal(memx.align_backward(13, 8), 8)
    testing.equal(memx.align_forward_any_align(13, 8), 16)
    testing.equal(memx.align_backward_any_align(13, 8), 8)
    testing.equal(memx.align_forward_log2(13, 3), 16)
    testing.equal(memx.align_backward_log2(13, 3), 8)
    when memx.align_pointer(10, 4) is {
        Option.some(value: v) => { testing.equal(v, 12) }
        Option.none => { testing.fail("align_pointer returned none") }
    }
    when memx.align_pointer(10, 0) is {
        Option.some(value: ignored) => { testing.fail("zero alignment accepted") }
        Option.none => { }
    }
    let mutable dest = [0, 0, 0, 0]
    memx.copy_forwards(dest, [1, 2, 3])
    testing.equal(dest[0], 1)
    testing.equal(dest[2], 3)
    testing.equal(dest[3], 0)
    memx.copy_backwards(dest, [4, 5])
    testing.equal(dest[0], 4)
    testing.equal(dest[1], 5)
    testing.equal(dest[2], 3)
    when memx.find_diff([1, 2, 3], [1, 9, 3]) is {
        Option.some(value: at) => { testing.equal(at, 1) }
        Option.none => { testing.fail("find_diff missed difference") }
    }
    when memx.find_diff([1, 2], [1, 2]) is {
        Option.some(value: ignored) => { testing.fail("find_diff found diff in equal lists") }
        Option.none => { }
    }
    when memx.find_diff([1, 2], [1, 2, 3]) is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("find_diff missed length difference") }
    }
    let collapsed = memx.collapse_repeats([1, 1, 2, 2, 2, 1], 2)
    testing.equal(collapsed.length(), 4)
    testing.equal(collapsed[0], 1)
    testing.equal(collapsed[2], 2)
    testing.equal(collapsed[3], 1)
    testing.is_true(memx.contains_at_least_integers([1, 2, 1, 2, 1, 2], 3, [1, 2]))
    testing.is_false(memx.contains_at_least_integers([1, 2, 1], 2, [2, 1]))
    let joined = memx.concat_with_sentinel([[1, 2], [3]], 0)
    testing.equal(joined.length(), 4)
    testing.equal(joined[2], 3)
    testing.equal(joined[3], 0)
    testing.is_true(memx.is_valid_align(8))
    testing.is_false(memx.is_valid_align(6))
    testing.is_true(memx.is_aligned(16, 8))
    testing.is_false(memx.is_aligned(17, 8))
    testing.equal(memx.alignment_of(1), 1)
    testing.equal(memx.alignment_of(3), 4)
    testing.equal(memx.alignment_of(8), 8)
    print("memx ok")
}
