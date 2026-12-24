import testing
import zigcollapi
function main() {
    let bits = zigcollapi.bitset_init(64)
    zigcollapi.bitset_set(bits, 3)
    zigcollapi.bitset_set(bits, 40)
    testing.is_true(zigcollapi.bitset_is_set(bits, 3))
    testing.equal(zigcollapi.bitset_count(bits), 2)
    testing.equal(zigcollapi.bitset_find_first_set(bits), 3)
    testing.equal(zigcollapi.bitset_find_last_set(bits), 40)
    let other = zigcollapi.bitset_init(64)
    zigcollapi.bitset_set(other, 40)
    testing.is_true(zigcollapi.bitset_subset_of(other, bits))
    zigcollapi.bitset_union_with(other, bits)
    testing.equal(zigcollapi.bitset_count(other), 2)
    testing.equal(zigcollapi.int_count(7), 3)
    testing.equal(zigcollapi.int_set(0, 5), 32)
    let mutable m: {string: integer} = {}
    let got = zigcollapi.map_get_or_insert(m, "a", 7)
    testing.equal(got, 7)
    let cached = zigcollapi.strmap_get(m, "a")
    when cached is {
        Option.some(value: v) => { testing.equal(v, 7) }
        Option.none => { testing.is_true(false) }
    }
    testing.equal(zigcollapi.strmap_longest_prefix(["ab", "abc", "z"], "abcdef"), "abc")
    testing.equal(zigcollapi.bitset_iterator(bits), 3)
    testing.equal(zigcollapi.int_iterator(8), 3)
    testing.equal(zigcollapi.int_set_value(0, 2, true), 4)
    testing.equal(zigcollapi.int_set_value(4, 2, false), 0)
    let mutable values = [1, 2]
    zigcollapi.sort_swap(values, 0, 1)
    testing.equal(values[0], 2)
    let mutable stack: [integer] = []
    zigcollapi.bitstack_ensure_capacity(stack, 3)
    testing.equal(stack.length(), 3)
    print("zigcollapi probe ok")
}
