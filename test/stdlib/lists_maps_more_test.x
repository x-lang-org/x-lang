import lists
import maps
import sort
import iterators
import testing

function is_even(x: integer) -> boolean { return x % 2 == 0 }
function double_it(x: integer) -> integer { return x * 2 }
function maybe_positive(x: integer) -> Option<integer> {
    if x > 0 then { return Option.some(value: x) }
    return Option.none
}
function less_int(a: integer, b: integer) -> boolean { return a < b }
function cmp_ten(x: integer) -> integer {
    if x < 5 then { return -1 }
    if x > 5 then { return 1 }
    return 0
}
function add_acc(a: integer, b: integer) -> integer { return a + b }
function log_value(v: integer) { print(string(v)) }
function key_ok(k: string, v: integer) -> boolean { return v > 1 }
function doubled(v: integer) -> integer { return v * 2 }
function expect_int(value: Option<integer>) -> integer {
    when value is {
        Option.some(value: inner) => { return inner }
        Option.none => { return -1 }
    }
}

function main() {
    let mutable xs = [3, 1, 2]
    testing.equal(expect_int(lists.first(xs)), 3)
    testing.equal(expect_int(lists.last(xs)), 2)
    testing.equal(expect_int(lists.get(xs, 1)), 1)
    testing.equal(lists.get_or(xs, 9, -1), -1)
    lists.push(xs, 4)
    testing.equal(expect_int(lists.pop(xs)), 4)
    lists.insert(xs, 0, 9)
    testing.equal(xs.length(), 4)
    testing.equal(expect_int(lists.remove(xs, 0)), 9)
    lists.extend(xs, [5, 6])
    testing.equal(xs.length(), 5)
    lists.truncate(xs, 3)
    testing.equal(xs.length(), 3)
    lists.resize(xs, 5, 7)
    testing.equal(xs.length(), 5)
    testing.equal(expect_int(lists.swap_remove(xs, 0)), 3)
    lists.retain(xs, is_even)
    testing.equal(lists.equal(xs, [2, 7, 7]), false)
    let ys = [1, 1, 2, 2, 2, 3]
    lists.dedup(ys)
    testing.equal(lists.equal(ys, [1, 2, 3]), true)
    testing.equal(lists.equal(lists.compact([1, 1, 2, 1]), [1, 2, 1]), true)
    testing.equal(lists.chunk([1, 2, 3, 4, 5], 2).length(), 3)
    testing.equal(lists.windows([1, 2, 3, 4], 2).length(), 3)
    testing.equal(lists.sum_integers([1, 2, 3]), 6)
    testing.equal(expect_int(lists.min_integers([3, 1, 2])), 1)
    testing.equal(expect_int(lists.max_integers([3, 1, 2])), 3)
    let mut = [1, 2, 3, 4]
    lists.rotate_left(mut, 1)
    testing.equal(lists.equal(mut, [2, 3, 4, 1]), true)
    lists.rotate_right(mut, 1)
    testing.equal(lists.equal(mut, [1, 2, 3, 4]), true)
    let drained = lists.drain(mut, 1, 3)
    testing.equal(lists.equal(drained, [2, 3]), true)
    testing.equal(lists.equal(mut, [1, 4]), true)
    let tail = lists.split_off(mut, 1)
    testing.equal(lists.equal(tail, [4]), true)
    testing.equal(lists.equal(mut, [1]), true)
    testing.equal(lists.equal(lists.repeat_items([1, 2], 2), [1, 2, 1, 2]), true)

    let mutable m = maps.from_entries([MapEntry(key: "a", value: 1), MapEntry(key: "b", value: 2)])
    testing.equal(maps.get_or(m, "a", 0), 1)
    testing.is_true(maps.equal(m, maps.merge(maps.copy(m), {})))
    maps.copy_into(m, maps.from_entries([MapEntry(key: "c", value: 3)]))
    testing.is_true(maps.contains_key(m, "c"))
    maps.insert(m, [MapEntry(key: "d", value: 4)])
    testing.equal(maps.or_insert(m, "a", 9), 1)
    testing.equal(maps.or_insert(m, "e", 5), 5)
    maps.retain(m, key_ok)
    testing.is_false(maps.contains_key(m, "a"))
    maps.delete_if(m, key_ok)
    testing.is_true(maps.is_empty(m))
    let mapped = maps.map_values(maps.from_entries([MapEntry(key: "x", value: 3)]), doubled)
    testing.equal(maps.get_or(mapped, "x", 0), 6)

    let mutable zs = [5, 2, 9, 1]
    sort.by(zs, less_int)
    testing.equal(lists.equal(zs, [1, 2, 5, 9]), true)
    testing.is_true(sort.is_sorted_integers(zs))
    testing.is_true(sort.is_sorted_by(zs, less_int))
    testing.equal(expect_int(sort.binary_search_by(zs, cmp_ten)), 2)
    testing.equal(expect_int(sort.binary_search_floats([1.0, 2.5, 4.0], 2.5)), 1)

    let it = iterators.from_list([-2, 0, 3, 4])
    let fm = iterators.filter_map(it, maybe_positive)
    testing.equal(lists.equal(iterators.collect_list(fm), [3, 4]), true)
    let it2 = iterators.from_list([2, 3, 4])
    testing.equal(iterators.product_integers(it2), 24)
    testing.equal(expect_int(iterators.min_integers(iterators.from_list([5, 2, 8]))), 2)
    testing.equal(expect_int(iterators.max_integers(iterators.from_list([5, 2, 8]))), 8)
    let it3 = iterators.from_list([1, 2, 3])
    testing.equal(iterators.fold(it3, 0, add_acc), 6)
    print("lists/maps/sort/iterators extra ok")
}
