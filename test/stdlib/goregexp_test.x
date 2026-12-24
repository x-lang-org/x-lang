import goregexp
import testing
function main() {
    let r = goregexp.compile("a(b+)c")
    testing.is_true(goregexp.match_string(r, "xxabbbcyy"))
    testing.equal(goregexp.find_string(r, "xxabbbcyy"), "abbbc")
    let idx = goregexp.find_string_index(r, "xxabbbcyy")
    testing.equal(idx[0], 2)
    testing.equal(idx[1], 7)
    let all = goregexp.find_all_string(goregexp.compile("[0-9]+"), "a1b22c333")
    testing.equal(all.length(), 3)
    testing.equal(all[2], "333")
    testing.equal(goregexp.replace_all_string(goregexp.compile("[0-9]+"), "a1b22", "X"), "aXbX")
    testing.equal(goregexp.num_subexp(r), 1)
    testing.equal(goregexp.string(r), "a(b+)c")
    testing.equal(goregexp.marshal_text(r), "a(b+)c")
    print("goregexp ok")
}
