import bytes
import lists
import maps
import math
import strings
import testing
import utf8

function positive(value: integer) -> boolean {
    return value > 0
}

function same_mod_ten(a: integer, b: integer) -> boolean {
    return (a % 10) == (b % 10)
}

function compare_integer(a: integer, b: integer) -> integer {
    if a < b then {
        return -1
    }
    if a > b then {
        return 1
    }
    return 0
}

function double_byte(value: integer) -> integer {
    if value > 127 then {
        return value
    }
    return value * 2
}

function main() {
    let values = [-3, 4, 7]
    testing.is_true(lists.contains_func(values, positive))
    let found = lists.index_func(values, positive)
    when found is {
        Option.some(value: at) => { testing.equal(at, 1) }
        Option.none => { testing.fail("expected positive index") }
    }
    testing.is_false(lists.contains_func(values, positive) == false)
    testing.is_true(lists.equal_func([1, 2], [1, 22], same_mod_ten))
    testing.is_false(lists.equal_func([1, 2], [1, 2, 3], same_mod_ten))
    let compacted = lists.compact_func([1, 11, 2, 22, 3], same_mod_ten)
    testing.equal(compacted.length(), 3)
    testing.equal(compacted[0], 1)
    testing.equal(compacted[1], 2)
    testing.equal(compacted[2], 3)
    let mutable removable = [1, -2, 3, -4, 5]
    lists.delete_func(removable, positive)
    testing.equal(removable.length(), 2)
    testing.equal(removable[0], -2)
    testing.equal(removable[1], -4)
    let biggest = lists.max_with([3, 9, 4], compare_integer)
    when biggest is {
        Option.some(value: best) => { testing.equal(best, 9) }
        Option.none => { testing.fail("expected max") }
    }
    let smallest = lists.min_with([3, 9, 4], compare_integer)
    when smallest is {
        Option.some(value: least) => { testing.equal(least, 3) }
        Option.none => { testing.fail("expected min") }
    }
    testing.equal(lists.compare_integers([1, 2, 3], [1, 2]), 1)
    testing.equal(lists.compare_integers([1, 2], [1, 2]), 0)
    testing.equal(lists.compare_integers([1, 2], [1, 3]), -1)
    testing.equal(lists.compare_strings(["a", "b"], ["a", "c"]), -1)
    let checked = lists.split_at_checked([1, 2, 3], 2)
    when checked is {
        Option.some(value: pair) => {
            let (left, right) = pair
            testing.equal(left.length(), 2)
            testing.equal(right.length(), 1)
        }
        Option.none => { testing.fail("expected split") }
    }
    testing.is_false(lists.split_at_checked([1], 4) == Option.some(value: ([1], [])))
    let replaced = lists.replace([1, 2, 3, 4], 1, 3, [8, 9, 10])
    testing.equal(replaced.length(), 5)
    testing.equal(replaced[1], 8)
    testing.equal(replaced[3], 10)
    testing.equal(replaced[4], 4)

    let mutable first_map: {string: integer} = {"a": 1, "b": 2}
    let mutable second_map: {string: integer} = {"a": 11, "b": 12}
    testing.is_true(maps.equal_func(first_map, second_map, same_mod_ten))
    second_map["c"] = 13
    testing.is_false(maps.equal_func(first_map, second_map, same_mod_ten))

    testing.equal(strings.replace_first("a-b-a", "a", "X"), "X-b-a")
    testing.equal(strings.replace_last("a-b-a", "a", "X"), "a-b-X")
    testing.equal(strings.replace_last("abc", "z", "X"), "abc")
    let ascii_fields = strings.split_ascii_whitespace("  a\tb\nc\u00A0d ")
    testing.equal(ascii_fields.length(), 3)
    testing.equal(ascii_fields[2], "c\u00A0d")
    testing.equal(math.ilog(8, 2), 3)
    testing.equal(math.ilog(15, 2), 3)
    testing.equal(math.ilog(100, 10), 2)
    let checked_log = math.checked_ilog(8, 2)
    when checked_log is {
        Option.some(value: exponent) => { testing.equal(exponent, 3) }
        Option.none => { testing.fail("expected ilog") }
    }
    let no_log = math.checked_ilog(8, 1)
    when no_log is {
        Option.some(value: exponent) => { testing.fail("expected none") }
        Option.none => { }
    }
    let log2 = math.checked_ilog2(16)
    when log2 is {
        Option.some(value: exponent) => { testing.equal(exponent, 4) }
        Option.none => { testing.fail("expected ilog2") }
    }
    let log10 = math.checked_ilog10(1000)
    when log10 is {
        Option.some(value: exponent) => { testing.equal(exponent, 3) }
        Option.none => { testing.fail("expected ilog10") }
    }

    let data = bytes.from_string("a\u00E9z")
    let at = bytes.index_rune(data, '\u00E9')
    when at is {
        Option.some(value: offset) => { testing.equal(offset, 1) }
        Option.none => { testing.fail("expected rune") }
    }
    testing.is_true(bytes.contains_rune(data, 'z'))
    testing.is_false(bytes.contains_rune(data, 'q'))
    let mutable appended = bytes.new(0)
    bytes.append_char(appended, '\u00E9')
    bytes.append_char(appended, 128512 as character)
    testing.equal(bytes.length(appended), 6)
    let doubled = bytes.map(bytes.from_string("AB"), double_byte)
    let mutable doubled_expected = bytes.new(0)
    bytes.append(doubled_expected, 130)
    bytes.append(doubled_expected, 132)
    testing.is_true(bytes.equal(doubled, doubled_expected))
    let valid = utf8.to_valid_bytes(bytes.from_string("ok"))
    testing.is_true(bytes.equal(valid, bytes.from_string("ok")))
    let euclid_div = math.checked_euclid_div(-7, 4)
    when euclid_div is {
        Option.some(value: quotient) => {
            testing.equal(quotient, -2)
            let euclid_rem = math.checked_euclid_rem(-7, 4)
            when euclid_rem is {
                Option.some(value: remainder) => { testing.equal(remainder, 1) }
                Option.none => { testing.fail("expected euclid remainder") }
            }
        }
        Option.none => { testing.fail("expected euclid division") }
    }
    let zero_div = math.checked_euclid_div(1, 0)
    when zero_div is {
        Option.some(value: quotient) => { testing.fail("expected none for zero divisor") }
        Option.none => { }
    }
    testing.is_true(utf8.is_utf16_surrogate(0xD800))
    testing.is_true(utf8.is_utf16_surrogate(0xDFFF))
    testing.is_false(utf8.is_utf16_surrogate(0xD7FF))
    testing.equal(lists.compare_func([1, 2], [1, 3], compare_integer), -1)
    testing.equal(lists.compare_func([1, 2, 3], [1, 2], compare_integer), 1)
    testing.equal(lists.compare_func([2, 2], [2, 2], compare_integer), 0)
    testing.equal(lists.partition_point([2, 4, 6, 1, 3], positive), 5)
    testing.equal(lists.partition_point([2, 4, -1, -2], positive), 2)
    let stripped = lists.strip_prefix([1, 2, 3, 4], [1, 2])
    when stripped is {
        Option.some(value: tail) => { testing.equal(tail.length(), 2); testing.equal(tail[0], 3) }
        Option.none => { testing.fail("expected stripped prefix") }
    }
    let not_stripped = lists.strip_prefix([1, 2], [2])
    when not_stripped is {
        Option.some(value: tail) => { testing.fail("expected none") }
        Option.none => { }
    }
    let suffix_stripped = lists.strip_suffix([1, 2, 3], [2, 3])
    when suffix_stripped is {
        Option.some(value: head) => { testing.equal(head.length(), 1); testing.equal(head[0], 1) }
        Option.none => { testing.fail("expected stripped suffix") }
    }
    let mutable stack = [2, 4, 5]
    let odd_popped = lists.pop_if(stack, positive)
    when odd_popped is {
        Option.some(value: popped) => { testing.equal(popped, 5) }
        Option.none => { testing.fail("expected pop") }
    }
    testing.equal(stack.length(), 2)
    let even_checked = lists.pop_if(stack, positive)
    when even_checked is {
        Option.some(value: popped) => { testing.equal(popped, 4) }
        Option.none => { testing.fail("expected pop of positive") }
    }
    let first_popped = lists.pop_first(stack)
    when first_popped is {
        Option.some(value: popped) => { testing.equal(popped, 2) }
        Option.none => { testing.fail("expected first pop") }
    }
    testing.is_true(lists.is_empty(stack))
    let split_text = strings.split_at("hello", 2)
    let (left_text, right_text) = split_text
    testing.equal(left_text, "he")
    testing.equal(right_text, "llo")
    let checked_split = strings.split_at_checked("hello", 9)
    when checked_split is {
        Option.some(value: pair) => { testing.fail("expected none") }
        Option.none => { }
    }
    print("predicates more ok")
}
