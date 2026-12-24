import bytes
import testing

function text_of(data: Bytes) -> string {
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function is_upper(value: integer) -> boolean { return value >= 65 and value <= 90 }
function is_x(value: integer) -> boolean { return value == 120 }

function main() {
    let data = bytes.from_string("  Hello, world!  ")
    let needle = bytes.from_string("world")
    when bytes.index_byte(data, 72) is {
        Option.some(value: p) => { testing.equal(p, 2) }
        Option.none => { testing.fail("expected H") }
    }
    when bytes.last_index_byte(data, 72) is {
        Option.some(value: p) => { testing.equal(p, 2) }
        Option.none => { testing.fail("expected last H") }
    }
    when bytes.find(data, needle) is {
        Option.some(value: p) => { testing.equal(p, 9) }
        Option.none => { testing.fail("missing world") }
    }
    when bytes.last_index(data, bytes.from_string("l")) is {
        Option.some(value: p) => { testing.equal(p, 12) }
        Option.none => { testing.fail("missing last l") }
    }
    testing.is_false(bytes.contains_any(data, "xyz"))
    testing.is_false(bytes.contains_any(data, "xyz"))
    when bytes.index_func(data, is_x) is {
        Option.some(value: _) => { testing.fail("unexpected x") }
        Option.none => { }
    }
    testing.is_true(bytes.contains_func(data, is_upper))
    testing.equal(bytes.count(bytes.from_string("aaaa"), bytes.from_string("aa")), 2)
    testing.equal(bytes.count(bytes.from_string("abc"), bytes.from_string("")), 4)
    let cut_data = bytes.from_string("left:right")
    let sep = bytes.from_string(":")
    when bytes.cut(cut_data, sep) is {
        Option.some(value: pair) => {
            let (before, after) = pair
            testing.equal(text_of(before), "left")
            testing.equal(text_of(after), "right")
        }
        Option.none => { testing.fail("cut failed") }
    }
    when bytes.cut_last(cut_data, sep) is {
        Option.some(value: pair) => {
            let (before, after) = pair
            testing.equal(text_of(before), "left")
            testing.equal(text_of(after), "right")
        }
        Option.none => { testing.fail("cut_last failed") }
    }
    when bytes.cut_prefix(data, bytes.from_string("  ")) is {
        Option.some(value: rest) => { testing.equal(bytes.length(rest), 15) }
        Option.none => { testing.fail("cut_prefix failed") }
    }
    when bytes.cut_suffix(data, bytes.from_string("  ")) is {
        Option.some(value: rest) => { testing.equal(bytes.length(rest), 15) }
        Option.none => { testing.fail("cut_suffix failed") }
    }
    let trimmed = bytes.trim_space(data)
    testing.equal(text_of(trimmed), "Hello, world!")
    let cutset = bytes.from_string(" x")
    let set_data = bytes.from_string("xxabcxx")
    testing.equal(text_of(bytes.trim_set(set_data, cutset)), "abc")
    testing.equal(text_of(bytes.trim_left_set(set_data, bytes.from_string("x"))), "abcxx")
    testing.equal(text_of(bytes.trim_right_set(set_data, bytes.from_string("x"))), "xxabc")
    let repeated = bytes.repeat(bytes.from_string("ab"), 3)
    testing.equal(text_of(repeated), "ababab")
    let joined = bytes.join([bytes.from_string("a"), bytes.from_string("b"), bytes.from_string("c")], bytes.from_string("-"))
    testing.equal(text_of(joined), "a-b-c")
    let replaced = bytes.replace(bytes.from_string("a-b-c"), bytes.from_string("-"), bytes.from_string("::"))
    testing.equal(text_of(replaced), "a::b::c")
    let replaced_one = bytes.replace_n(bytes.from_string("a-b-c"), bytes.from_string("-"), bytes.from_string("::"), 1)
    testing.equal(text_of(replaced_one), "a::b-c")
    let parts = bytes.split(bytes.from_string("a,b,c"), bytes.from_string(","))
    testing.equal(parts.length(), 3)
    testing.equal(text_of(parts[1]), "b")
    let parts_two = bytes.split_n(bytes.from_string("a,b,c"), bytes.from_string(","), 2)
    testing.equal(parts_two.length(), 2)
    testing.equal(text_of(parts_two[1]), "b,c")
    let after = bytes.split_after(bytes.from_string("a,b,"), bytes.from_string(","))
    testing.equal(after.length(), 3)
    testing.equal(text_of(after[0]), "a,")
    let fields = bytes.fields(bytes.from_string("  one   two\tthree "))
    testing.equal(fields.length(), 3)
    testing.equal(text_of(fields[2]), "three")
    let lines = bytes.lines(bytes.from_string("a\r\nb\nc"))
    testing.equal(lines.length(), 3)
    testing.equal(text_of(lines[0]), "a")
    testing.equal(text_of(lines[2]), "c")
    testing.is_true(bytes.equal_fold(bytes.from_string("HeLLo"), bytes.from_string("hello")))
    testing.equal(text_of(bytes.to_lower(bytes.from_string("AbC"))), "abc")
    testing.equal(text_of(bytes.to_upper(bytes.from_string("AbC"))), "ABC")
    testing.equal(text_of(bytes.to_title(bytes.from_string("hello world"))), "Hello World")
    print("bytes extras ok")
}
