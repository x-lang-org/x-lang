module std.slices_test

import std.slices
import testing

export function test_slices_ops(t: &testing::T) {
    let xs = [5, 1, 4, 2, 3]
    slices::sort(xs)
    if not slices::is_sorted(xs) or not slices::equal(xs, [1, 2, 3, 4, 5]) {
        t.Errorf("sort failed: %v", xs)
    }

    let (idx, found) = slices::binary_search(xs, 3)
    if not found or idx != 2 {
        t.Errorf("binary_search(3) = (%d, %v)", idx, found)
    }
    if not slices::contains(xs, 4) or slices::index(xs, 5) != 4 {
        t.Errorf("contains/index failed")
    }
    if slices::min(xs) != 1 or slices::max(xs) != 5 {
        t.Errorf("min/max failed")
    }

    let c = slices::clone(xs)
    slices::reverse(c)
    if not slices::equal(c, [5, 4, 3, 2, 1]) {
        t.Errorf("reverse failed: %v", c)
    }

    let dup = [1, 1, 2, 2, 2, 3, 1]
    let comp = slices::compact(dup)
    if not slices::equal(comp, [1, 2, 3, 1]) {
        t.Errorf("compact failed: %v", comp)
    }

    let ins = slices::insert([1, 4], 1, 2, 3)
    if not slices::equal(ins, [1, 2, 3, 4]) {
        t.Errorf("insert failed: %v", ins)
    }
    let del = slices::delete(ins, 1, 3)
    if not slices::equal(del, [1, 4]) {
        t.Errorf("delete failed: %v", del)
    }
    let rep = slices::replace(del, 1, 2, 9, 10)
    let cat = slices::concat([1], [2, 3])
    if not slices::equal(rep, [1, 9, 10]) or not slices::equal(cat, [1, 2, 3]) {
        t.Errorf("replace/concat failed: rep=%v cat=%v", rep, cat)
    }

    let mutable chunk_count = 0
    for ch in slices::chunk([1, 2, 3, 4, 5], 2) {
        _ = ch
        chunk_count += 1
    }
    if chunk_count != 3 {
        t.Errorf("chunk_count = %d, want 3", chunk_count)
    }
}
