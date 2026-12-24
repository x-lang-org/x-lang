import errors
import math
import lists
import maps
import sort
import random
import testing

function main() {
    let mutable numbers = [3, 1, 2, 1]
    testing.is_false(lists.is_empty(numbers))
    testing.is_true(lists.is_empty([]))
    testing.is_true(lists.contains(numbers, 2))
    testing.is_false(lists.contains(numbers, 9))
    let index = lists.index_of(numbers, 1)
    when index is {
        Option.some(value: i) => { testing.equal(i, 1) }
        Option.none => { testing.fail("index_of failed") }
    }
    let last = lists.last_index_of(numbers, 1)
    when last is {
        Option.some(value: i) => { testing.equal(i, 3) }
        Option.none => { testing.fail("last_index_of failed") }
    }
    let mutable copy = lists.copy(numbers)
    copy[0] = 99
    testing.equal(numbers[0], 3)
    let reversed = lists.reversed(numbers)
    testing.equal(reversed[0], 1)
    testing.equal(reversed[3], 3)
    lists.reverse_in_place(reversed)
    testing.equal(reversed[0], 3)
    testing.equal(reversed[3], 1)
    testing.equal(strings_length_helper(lists.concat([1, 2], [3])), 3)
    let repeated = lists.repeat("x", 3)
    testing.equal(repeated.length(), 3)
    let zipped = lists.zip([1, 2, 3], ["a", "b"])
    testing.equal(zipped.length(), 2)
    let (pair_number, pair_text) = zipped[0]
    testing.equal(pair_number, 1)
    testing.equal(pair_text, "a")
    let flat = lists.flatten([[1, 2], [], [3]])
    testing.equal(flat.length(), 3)
    let unique = lists.unique([1, 2, 1, 3, 2])
    testing.equal(unique.length(), 3)
    let mutable filled = [1, 2, 3]
    lists.fill(filled, 7)
    testing.equal(filled[0], 7)
    testing.equal(filled[2], 7)
    lists.swap(filled, 0, 2)
    testing.equal(filled[0], 7)

    let mutable m: {string: integer} = {"a": 1, "b": 2}
    testing.equal(maps.length(m), 2)
    testing.is_false(maps.is_empty(m))
    testing.is_true(maps.contains_key(m, "a"))
    testing.is_false(maps.contains_key(m, "z"))
    testing.equal(maps.get_or(m, "z", 9), 9)
    maps.set(m, "c", 3)
    testing.equal(maps.get_or(m, "c", 0), 3)
    let entries = maps.entries(m)
    testing.equal(entries.length(), 3)
    let inverted = maps.invert(m)
    let key = maps.get(inverted, 2)
    when key is {
        Option.some(value: name) => { testing.equal(name, "b") }
        Option.none => { testing.fail("invert failed") }
    }
    let merged = maps.merge(m, {"b": 20, "d": 4})
    testing.equal(merged["b"], 20)
    testing.equal(merged["d"], 4)
    let mutable copied = maps.copy(m)
    copied["a"] = 50
    testing.equal(m["a"], 1)
    maps.clear(m)
    testing.equal(m.length(), 0)

    let mutable ints = [3, 1, 2, 1]
    sort.integers(ints)
    testing.equal(ints[0], 1)
    testing.equal(ints[1], 1)
    testing.equal(ints[2], 2)
    testing.equal(ints[3], 3)
    let searched = sort.binary_search_integers(ints, 2)
    when searched is {
        Option.some(value: i) => { testing.equal(i, 2) }
        Option.none => { testing.fail("binary search failed") }
    }
    testing.is_none(sort.binary_search_integers(ints, 9))
    let mutable words = ["pear", "apple", "fig"]
    sort.strings(words)
    testing.equal(words[0], "apple")
    testing.equal(words[2], "pear")
    let mutable floats = [2.5, -1.0, 3.25, 0.0]
    sort.floats(floats)
    testing.equal(floats[0], -1.0)
    testing.equal(floats[3], 3.25)
    let nan = math.sqrt(-1.0)
    let mutable with_nan = [nan, 2.0, nan, 1.0]
    sort.floats(with_nan)
    testing.equal(with_nan[0], 1.0)
    testing.equal(with_nan[1], 2.0)
    testing.is_true(with_nan[2] != with_nan[2])

    let mutable first = random.from_seed(42)
    let mutable second = random.from_seed(42)
    testing.equal(random.next_integer(first), random.next_integer(second))
    testing.equal(random.next_integer(first), random.next_integer(second))
    let mutable rng = random.from_seed(7)
    let mutable i = 0
    while i < 100 {
        let value = random.next_below(rng, 10)
        testing.is_true(value >= 0 and value < 10)
        let range = random.range(rng, -5, 6)
        testing.is_true(range >= -5 and range < 6)
        let unit = random.next_float(rng)
        testing.is_true(unit >= 0.0 and unit < 1.0)
        i += 1
    }
    let picked = random.choose(rng, [])
    testing.is_none(picked)
    let chosen = random.choose(rng, [11])
    when chosen is {
        Option.some(value: v) => { testing.equal(v, 11) }
        Option.none => { testing.fail("choose failed") }
    }
    let mutable deck = [1, 2, 3, 4, 5]
    random.shuffle(rng, deck)
    testing.equal(lists.unique(deck).length(), 5)
    print("collections ok")
}

function strings_length_helper<T>(value: T) -> integer {
    return length(value)
}
