import collections
import errors
import iterators
import testing

function main() {
    // Set
    let mutable set = collections.set()
    testing.is_true(collections.set_add(set, "a"))
    testing.is_false(collections.set_add(set, "a"))
    collections.set_add(set, "b")
    testing.equal(collections.set_length(set), 2)
    testing.is_true(collections.set_contains(set, "a"))
    testing.is_true(collections.set_remove(set, "a"))
    testing.is_false(collections.set_contains(set, "a"))
    testing.is_false(collections.set_remove(set, "missing"))
    testing.equal(collections.set_to_list(set).length(), 1)
    collections.set_clear(set)
    testing.is_true(collections.set_is_empty(set))
    let mutable from_list = collections.set_from_list([1, 2, 2, 3])
    testing.equal(collections.set_length(from_list), 3)

    // Deque
    let mutable deque = collections.deque()
    collections.deque_push_back(deque, 2)
    collections.deque_push_front(deque, 1)
    collections.deque_push_back(deque, 3)
    testing.equal(collections.deque_length(deque), 3)
    when collections.deque_peek_front(deque) is {
        Option.some(value: v) => { testing.equal(v, 1) }
        Option.none => { testing.fail("deque peek front") }
    }
    when collections.deque_peek_back(deque) is {
        Option.some(value: v) => { testing.equal(v, 3) }
        Option.none => { testing.fail("deque peek back") }
    }
    when collections.deque_pop_front(deque) is {
        Option.some(value: v) => { testing.equal(v, 1) }
        Option.none => { testing.fail("deque pop front") }
    }
    when collections.deque_pop_back(deque) is {
        Option.some(value: v) => { testing.equal(v, 3) }
        Option.none => { testing.fail("deque pop back") }
    }
    testing.equal(collections.deque_length(deque), 1)
    collections.deque_clear(deque)
    testing.is_true(collections.deque_is_empty(deque))
    when collections.deque_pop_front(deque) is {
        Option.some(value: ignored) => { testing.fail("expected empty deque") }
        Option.none => { }
    }
    let mutable copy = collections.deque_from_list([4, 5])
    testing.equal(collections.deque_length(copy), 2)

    // PriorityQueue (min-heap)
    let mutable queue = collections.priority_queue()
    collections.priority_queue_push(queue, 5)
    collections.priority_queue_push(queue, 1)
    collections.priority_queue_push(queue, 3)
    collections.priority_queue_push(queue, 2)
    testing.equal(collections.priority_queue_length(queue), 4)
    when collections.priority_queue_peek(queue) is {
        Option.some(value: v) => { testing.equal(v, 1) }
        Option.none => { testing.fail("queue peek") }
    }
    let expected_order = [1, 2, 3, 5]
    let mutable order_index = 0
    while order_index < expected_order.length() {
        when collections.priority_queue_pop(queue) is {
            Option.some(value: v) => { testing.equal(v, expected_order[order_index]) }
            Option.none => { testing.fail("queue pop missing") }
        }
        order_index += 1
    }
    testing.is_true(collections.priority_queue_is_empty(queue))
    when collections.priority_queue_pop(queue) is {
        Option.some(value: ignored) => { testing.fail("expected empty queue") }
        Option.none => { }
    }

    // SortedMap
    let mutable sorted = collections.sorted_map()
    collections.sorted_map_set(sorted, "b", 2)
    collections.sorted_map_set(sorted, "a", 1)
    collections.sorted_map_set(sorted, "c", 3)
    testing.equal(collections.sorted_map_length(sorted), 3)
    testing.is_true(collections.sorted_map_contains_key(sorted, "b"))
    let keys = collections.sorted_map_keys(sorted)
    testing.equal(keys.length(), 3)
    testing.equal(keys[0], "a")
    testing.equal(keys[1], "b")
    testing.equal(keys[2], "c")
    when collections.sorted_map_get(sorted, "b") is {
        Option.some(value: v) => { testing.equal(v, 2) }
        Option.none => { testing.fail("sorted get") }
    }
    collections.sorted_map_set(sorted, "b", 20)
    testing.equal(collections.sorted_map_length(sorted), 3)
    when collections.sorted_map_get(sorted, "b") is {
        Option.some(value: v) => { testing.equal(v, 20) }
        Option.none => { testing.fail("sorted update") }
    }
    when collections.sorted_map_remove(sorted, "b") is {
        Option.some(value: v) => { testing.equal(v, 20) }
        Option.none => { testing.fail("sorted remove") }
    }
    testing.equal(collections.sorted_map_length(sorted), 2)
    let values = collections.sorted_map_values(sorted)
    testing.equal(values[0], 1)
    testing.equal(values[1], 3)

    // BitSet
    let mutable bits = collections.bit_set()
    testing.is_true(collections.bit_set_is_empty(bits))
    collections.bit_set_set(bits, 5)
    collections.bit_set_set(bits, 2)
    testing.equal(collections.bit_set_count(bits), 2)
    testing.equal(collections.bit_set_length(bits), 6)
    testing.is_true(collections.bit_set_test(bits, 5))
    testing.is_false(collections.bit_set_test(bits, 9))
    collections.bit_set_clear(bits, 5)
    testing.equal(collections.bit_set_count(bits), 1)
    testing.equal(collections.bit_set_length(bits), 3)
    collections.bit_set_clear_all(bits)
    testing.is_true(collections.bit_set_is_empty(bits))

    // Iterators
    let mutable list_iterator = iterators.from_list([1, 2, 3, 4])
    let taken = iterators.take(iterators.skip(list_iterator, 1), 2)
    let collected = iterators.collect_list(taken)
    testing.equal(collected.length(), 2)
    testing.equal(collected[0], 2)
    testing.equal(collected[1], 3)
    // take/skip return views and do not consume the source iterator.
    let remaining = iterators.collect_list(list_iterator)
    testing.equal(remaining.length(), 4)
    testing.equal(remaining[3], 4)
    let empty_iterator = iterators.empty()
    when iterators.next(empty_iterator) is {
        Option.some(value: ignored) => { testing.fail("expected empty iterator") }
        Option.none => { }
    }
    let chained = iterators.chain(iterators.from_list([1, 2]), iterators.from_list([3]))
    let chained_items = iterators.collect_list(chained)
    testing.equal(chained_items.length(), 3)
    testing.equal(chained_items[2], 3)
    let enumerated = iterators.enumerate(iterators.from_list(["a", "b"]))
    let pairs = iterators.collect_enumerated(enumerated)
    testing.equal(pairs.length(), 2)
    let (first_pos, first_value) = pairs[0]
    testing.equal(first_pos, 0)
    testing.equal(first_value, "a")
    let (second_pos, second_value) = pairs[1]
    testing.equal(second_pos, 1)
    testing.equal(second_value, "b")
    let zipped = iterators.zip(iterators.from_list([1, 2]), iterators.from_list(["x", "y"]))
    let zipped_items = iterators.collect_zipped(zipped)
    testing.equal(zipped_items.length(), 2)
    let (zip_number, zip_text) = zipped_items[1]
    testing.equal(zip_number, 2)
    testing.equal(zip_text, "y")
    let range = iterators.from_range(0, 10, 2)
    let range_taken = iterators.take_range(range, 3)
    let range_items = iterators.collect_range(range_taken)
    testing.equal(range_items.length(), 3)
    testing.equal(range_items[2], 4)
    let mutable count_iterator = iterators.from_list([7, 8, 9])
    testing.equal(iterators.count(count_iterator), 3)
    let mutable sum_iterator = iterators.from_list([1, 2, 3])
    testing.equal(iterators.sum_integers(sum_iterator), 6)
    let mutable float_iterator = iterators.from_list([1.5, 2.5])
    testing.close_enough(iterators.sum_floats(float_iterator), 4.0, 1.0e-9)
    print("collections_iterators ok")
}
