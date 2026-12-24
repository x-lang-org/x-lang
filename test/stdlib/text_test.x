import errors
import strings
import testing

function main() {
    let sample = "  Héllo, 世界!  "
    testing.equal(strings.length(sample), 14)
    testing.equal(strings.length(""), 0)
    testing.is_true(strings.is_empty(""))
    testing.is_false(strings.is_empty("a"))
    testing.is_true(strings.contains(sample, "llo"))
    testing.is_false(strings.contains(sample, "xyz"))
    testing.is_true(strings.contains("abc", ""))
    testing.is_true(strings.starts_with("hello", "he"))
    testing.is_false(strings.starts_with("he", "hello"))
    testing.is_true(strings.ends_with("hello", "lo"))
    testing.is_false(strings.ends_with("lo", "hello"))
    testing.is_true(strings.starts_with("世界", "世"))

    let found = strings.find("abcabc", "bc")
    when found is {
        Option.some(value: i) => { testing.equal(i, 1) }
        Option.none => { testing.fail("find should succeed") }
    }
    let missing = strings.find("abc", "z")
    testing.is_none(missing)
    let empty_find = strings.find("abc", "")
    when empty_find is {
        Option.some(value: i) => { testing.equal(i, 0) }
        Option.none => { testing.fail("empty find should succeed") }
    }
    let unicode_find = strings.find("a世b", "b")
    when unicode_find is {
        Option.some(value: i) => { testing.equal(i, 2) }
        Option.none => { testing.fail("unicode find should succeed") }
    }

    testing.equal(strings.join(strings.split("a,,b,", ","), "|"), "a||b|")
    testing.equal(strings.join(strings.split("a,b", ","), "/"), "a/b")
    testing.equal(strings.join(strings.lines("one\r\ntwo\nthree\n"), "/"), "one/two/three")
    testing.equal(strings.join(strings.lines(""), "/"), "")
    testing.equal(strings.trim(sample), "Héllo, 世界!")
    testing.equal(strings.trim_start(sample), "Héllo, 世界!  ")
    testing.equal(strings.trim_end(sample), "  Héllo, 世界!")
    testing.equal(strings.trim("　 x \t"), "x")
    testing.equal(strings.replace("a-b-c", "-", "::"), "a::b::c")
    testing.equal(strings.replace("aaa", "aa", "b"), "ba")
    testing.equal(strings.repeat("ab", 3), "ababab")
    testing.equal(strings.repeat("x", 0), "")
    testing.equal(strings.reverse("abc世界"), "界世cba")
    testing.equal(strings.pad_left("x", 5, "ab"), "ababx")
    testing.equal(strings.pad_right("x", 5, "ab"), "xabab")
    testing.equal(strings.center("x", 6, "-"), "--x---")
    testing.equal(strings.pad_left("世界", 2, "-"), "世界")
    testing.equal(strings.fixed(12.345, 2), "12.35")
    testing.equal(strings.length([1, 2, 3]), 3)
    testing.equal(strings.length({"a": 1, "b": 2}), 2)
    print("text ok")
}
