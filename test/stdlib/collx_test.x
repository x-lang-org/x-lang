import collections
import collx
import errors
import testing

function main() {
    let empty = collx.empty_map()
    testing.equal(empty.length(), 0)
    let empty_list = collx.empty_list()
    testing.equal(empty_list.length(), 0)
    let mutable map = collections.sorted_map()
    collections.sorted_map_set(map, 1, "a")
    collections.sorted_map_set(map, 3, "c")
    collections.sorted_map_set(map, 5, "e")
    let lower = collx.sorted_map_lower_bound(map, 2)
    when lower is {
        Option.some(value: e) => {
            testing.equal(e.key, 3)
            testing.equal(e.value, "c")
        }
        Option.none => { testing.fail("lower bound expected") }
    }
    let upper = collx.sorted_map_upper_bound(map, 3)
    when upper is {
        Option.some(value: e) => { testing.equal(e.key, 5) }
        Option.none => { testing.fail("upper bound expected") }
    }
    let in_range = collx.sorted_map_keys_in_range(map, 2, 4)
    testing.equal(in_range.length(), 1)
    let right = collx.sorted_map_split_off(map, 3)
    testing.equal(collections.sorted_map_length(map), 1)
    testing.equal(collections.sorted_map_length(right), 2)
    let mutable set = collections.sorted_set()
    collections.sorted_set_add(set, 2)
    let found = collx.sorted_set_get_or_insert(set, 2)
    testing.equal(found, 2)
    testing.equal(collections.sorted_set_length(set), 1)
    let step = collx.sorted_map_try_insert(map, 1, "z")
    when step is {
        Option.some(value: old) => { testing.equal(old, "a") }
        Option.none => { testing.fail("existing expected") }
    }
}
