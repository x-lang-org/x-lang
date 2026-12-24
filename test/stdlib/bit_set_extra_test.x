import collections
import testing

function positive(value: integer) -> boolean {
    return value > 0
}

function main() {
    let mutable a = collections.bit_set()
    collections.bit_set_set(a, 1)
    collections.bit_set_set(a, 3)
    collections.bit_set_set(a, 5)
    let mutable b = collections.bit_set()
    collections.bit_set_set(b, 3)
    collections.bit_set_set(b, 7)
    testing.equal(collections.bit_set_count(a), 3)
    let first = collections.bit_set_find_first(a)
    when first is {
        Option.some(value: index) => { testing.equal(index, 1) }
        Option.none => { testing.fail("expected first set bit") }
    }
    let last = collections.bit_set_find_last(a)
    when last is {
        Option.some(value: index) => { testing.equal(index, 5) }
        Option.none => { testing.fail("expected last set bit") }
    }
    let items = collections.bit_set_to_list(a)
    testing.equal(items.length(), 3)
    testing.equal(items[0], 1)
    testing.equal(items[2], 5)
    let union_set = collections.bit_set_union(a, b)
    testing.is_true(collections.bit_set_equal(union_set, collections.bit_set_union(b, a)))
    testing.equal(collections.bit_set_count(union_set), 4)
    let intersection = collections.bit_set_intersection(a, b)
    testing.equal(collections.bit_set_count(intersection), 1)
    testing.is_true(collections.bit_set_test(intersection, 3))
    let difference = collections.bit_set_difference(a, b)
    testing.equal(collections.bit_set_count(difference), 2)
    testing.is_false(collections.bit_set_test(difference, 3))
    let symmetric = collections.bit_set_symmetric_difference(a, b)
    testing.equal(collections.bit_set_count(symmetric), 3)
    testing.is_true(collections.bit_set_test(symmetric, 1))
    testing.is_true(collections.bit_set_test(symmetric, 7))
    testing.is_false(collections.bit_set_test(symmetric, 3))
    testing.is_true(collections.bit_set_subset_of(intersection, a))
    testing.is_false(collections.bit_set_subset_of(a, b))
    testing.is_true(collections.bit_set_superset_of(union_set, a))
    let mutable working = collections.bit_set_clone(a)
    collections.bit_set_union_with(working, b)
    testing.equal(collections.bit_set_count(working), 4)
    collections.bit_set_intersection_with(working, a)
    testing.is_true(collections.bit_set_equal(working, a))
    collections.bit_set_difference_with(working, b)
    testing.equal(collections.bit_set_count(working), 2)
    collections.bit_set_xor_with(working, a)
    testing.equal(collections.bit_set_count(working), 1)
    testing.is_true(collections.bit_set_test(working, 3))
    testing.is_false(collections.bit_set_test(working, 5))
    collections.bit_set_toggle(working, 3)
    testing.is_false(collections.bit_set_test(working, 3))
    collections.bit_set_toggle(working, 9)
    testing.is_true(collections.bit_set_test(working, 9))
    let mutable ordered = collections.sorted_set()
    testing.is_true(collections.sorted_set_add(ordered, 5))
    testing.is_true(collections.sorted_set_add(ordered, 1))
    testing.is_true(collections.sorted_set_add(ordered, 3))
    testing.is_false(collections.sorted_set_add(ordered, 3))
    let ordered_list = collections.sorted_set_to_list(ordered)
    testing.equal(ordered_list[0], 1)
    testing.equal(ordered_list[1], 3)
    testing.equal(ordered_list[2], 5)
    testing.is_true(collections.sorted_set_contains(ordered, 3))
    testing.is_false(collections.sorted_set_contains(ordered, 4))
    let set_first = collections.sorted_set_first(ordered)
    when set_first is {
        Option.some(value: first_value) => { testing.equal(first_value, 1) }
        Option.none => { testing.fail("expected first") }
    }
    let set_last = collections.sorted_set_last(ordered)
    when set_last is {
        Option.some(value: last_value) => { testing.equal(last_value, 5) }
        Option.none => { testing.fail("expected last") }
    }
    let popped_first = collections.sorted_set_pop_first(ordered)
    when popped_first is {
        Option.some(value: first_value) => { testing.equal(first_value, 1) }
        Option.none => { testing.fail("expected popped first") }
    }
    let popped_last = collections.sorted_set_pop_last(ordered)
    when popped_last is {
        Option.some(value: last_value) => { testing.equal(last_value, 5) }
        Option.none => { testing.fail("expected popped last") }
    }
    testing.equal(collections.sorted_set_length(ordered), 1)
    let replaced = collections.sorted_set_replace(ordered, 3)
    when replaced is {
        Option.some(value: old_value) => { testing.equal(old_value, 3) }
        Option.none => { testing.fail("expected replaced value") }
    }
    let missing_replace = collections.sorted_set_replace(ordered, 9)
    when missing_replace is {
        Option.some(value: old_value) => { testing.fail("expected none") }
        Option.none => { }
    }
    testing.equal(collections.sorted_set_length(ordered), 2)
    let taken = collections.sorted_set_take(ordered, 9)
    when taken is {
        Option.some(value: taken_value) => { testing.equal(taken_value, 9) }
        Option.none => { testing.fail("expected take") }
    }
    let other = collections.sorted_set_from_list([3, 7, 9])
    let joined = collections.sorted_set_union(ordered, other)
    testing.equal(collections.sorted_set_length(joined), 3)
    let common = collections.sorted_set_intersection(ordered, other)
    testing.equal(collections.sorted_set_length(common), 1)
    let remaining = collections.sorted_set_difference(ordered, other)
    testing.equal(collections.sorted_set_length(remaining), 0)
    testing.is_true(collections.sorted_set_is_subset(common, ordered))
    testing.is_true(collections.sorted_set_is_disjoint(remaining, other))
    testing.is_false(collections.sorted_set_is_superset(ordered, other))
    let mutable split_source = collections.sorted_set_from_list([1, 2, 3, 4, 5])
    let upper = collections.sorted_set_split_off(split_source, 3)
    testing.equal(collections.sorted_set_length(split_source), 2)
    testing.equal(collections.sorted_set_length(upper), 3)
    let window = collections.sorted_set_range(upper, 3, 5)
    testing.equal(window.length(), 2)
    testing.equal(window[0], 3)
    testing.equal(window[1], 4)
    let cloned = collections.sorted_set_clone(ordered)
    testing.is_true(collections.sorted_set_contains(cloned, 3))
    collections.sorted_set_retain(cloned, positive)
    testing.equal(collections.sorted_set_length(cloned), 1)
    print("bit set extra ok")
}
