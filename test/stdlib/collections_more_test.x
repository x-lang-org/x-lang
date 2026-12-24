import collections
import testing

function is_even_value(v: integer) -> boolean { return v % 2 == 0 }
function keep_small_entry(entry: SortedMapEntry<string, integer>) -> boolean {
    return entry.value < 10
}

function main() {
    let mutable d = collections.deque_from_list([1, 2, 3])
    testing.equal(collections.deque_length(d), 3)
    testing.equal(collections.deque_get_or(d, 1, 0), 2)
    testing.equal(collections.deque_get_or(d, 9, 7), 7)
    testing.is_true(collections.deque_set(d, 0, 9))
    testing.is_false(collections.deque_set(d, 9, 0))
    testing.is_true(collections.deque_contains(d, 9))
    testing.is_false(collections.deque_contains(d, 5))
    testing.is_true(collections.deque_insert(d, 1, 8))
    testing.is_false(collections.deque_insert(d, 99, 8))
    testing.equal(collections.deque_length(d), 4)
    let removed = collections.deque_remove(d, 2)
    when removed is {
        Option.some(value: v) => { testing.equal(v, 2) }
        Option.none => { testing.fail("expected value") }
    }
    testing.is_true(collections.deque_swap(d, 0, 2))
    testing.is_false(collections.deque_swap(d, 0, 99))
    collections.deque_extend(d, collections.deque_from_list([4, 5]))
    testing.equal(collections.deque_length(d), 5)
    collections.deque_retain(d, is_even_value)
    testing.equal(collections.deque_length(d), 2)
    collections.deque_rotate_left(d, 1)
    collections.deque_rotate_right(d, 1)
    let right = collections.deque_split_off(d, 1)
    testing.equal(collections.deque_length(d), 1)
    testing.equal(collections.deque_length(right), 1)
    collections.deque_truncate(d, 0)
    testing.is_true(collections.deque_is_empty(d))
    let copied = collections.deque_clone(right)
    testing.equal(collections.deque_to_list(copied).length(), 1)

    let mutable m = collections.sorted_map()
    collections.sorted_map_set(m, "a", 1)
    collections.sorted_map_set(m, "b", 20)
    collections.sorted_map_set(m, "c", 3)
    when collections.sorted_map_get_key_value(m, "b") is {
        Option.some(value: e) => { testing.equal(e.value, 20) }
        Option.none => { testing.fail("missing entry") }
    }
    when collections.sorted_map_first_entry(m) is {
        Option.some(value: e) => { testing.equal(e.key, "a") }
        Option.none => { testing.fail("missing first") }
    }
    when collections.sorted_map_last_key(m) is {
        Option.some(value: k) => { testing.equal(k, "c") }
        Option.none => { testing.fail("missing last") }
    }
    collections.sorted_map_retain(m, keep_small_entry)
    testing.equal(collections.sorted_map_length(m), 2)
    let first = collections.sorted_map_pop_first(m)
    when first is {
        Option.some(value: e) => { testing.equal(e.key, "a") }
        Option.none => { testing.fail("pop failed") }
    }
    let last = collections.sorted_map_pop_last(m)
    when last is {
        Option.some(value: e) => { testing.equal(e.key, "c") }
        Option.none => { testing.fail("pop last failed") }
    }
    testing.is_true(collections.sorted_map_is_empty(m))
    let cloned = collections.sorted_map_clone(m)
    testing.is_true(collections.sorted_map_is_empty(cloned))
    print("collections extras ok")
}
