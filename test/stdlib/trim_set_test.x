import strings
import testing
import unicode

function main() {
    testing.equal(strings.trim_set("  xyhello worldyx  ", " xy"), "hello world")
    testing.equal(strings.trim_left_set("xxabcxx", "x"), "abcxx")
    testing.equal(strings.trim_right_set("xxabcxx", "x"), "xxabc")
    testing.equal(strings.trim_start_set("123abc", "0123456789"), "abc")
    testing.equal(strings.trim_end_set("abc123", "0123456789"), "abc")
    testing.equal(strings.trim_set("", "x"), "")
    testing.equal(strings.trim_set("xxxx", "x"), "")
    testing.equal(strings.trim_set("abc", ""), "abc")
    testing.is_true(unicode.is_blank(' '))
    testing.is_true(unicode.is_blank('\t'))
    testing.is_false(unicode.is_blank('x'))
    testing.is_true(unicode.is_blank('\u00A0'))
    let found = strings.find_ignore_ascii_case_from("AbCdEf", "cd", 1)
    when found is {
        Option.some(value: at) => { testing.equal(at, 2) }
        Option.none => { testing.fail("expected cd") }
    }
    print("trim set ok")
}
