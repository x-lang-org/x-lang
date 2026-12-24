import bytes
import goregexp
import regexcap
import testing
function main() {
    let r = goregexp.compile("(a+)(b)?")
    let m = regexcap.find_string_submatch(r, "xxaaabb")
    testing.equal(m.length(), 3)
    testing.equal(m[0], "aaab")
    testing.equal(m[1], "aaa")
    testing.equal(m[2], "b")
    let idx = regexcap.find_string_submatch_index(r, "xxaaabb")
    testing.equal(idx[0], 2)
    testing.equal(idx[1], 6)
    testing.equal(idx[2], 2)
    testing.equal(idx[3], 5)
    let m2 = regexcap.find_string_submatch(goregexp.compile("(x)|(y)"), "y")
    testing.equal(m2[0], "y")
    testing.equal(m2[1], "")
    testing.equal(m2[2], "y")
    let all = regexcap.find_all_string_submatch(goregexp.compile("(\\d+)-(\\w+)"), "a12-b c3-d", -1)
    testing.equal(all.length(), 2)
    testing.equal(all[0][1], "12")
    testing.equal(all[1][2], "d")
    let b = regexcap.find_submatch(goregexp.compile("(b)"), bytes.from_string("abc"))
    testing.equal(b.length(), 2)
    let bidx = regexcap.find_all_string_submatch_index(goregexp.compile("a*"), "aba", -1)
    testing.is_true(bidx.length() >= 2)
    let wb = regexcap.find_string_submatch(goregexp.compile("\\bcat\\b"), "a cat!")
    testing.equal(wb[0], "cat")
    print("regexcap ok")
}
