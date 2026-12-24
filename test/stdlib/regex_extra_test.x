import regex
import testing

function main() {
    testing.is_true(regex.full_match("[0-9]+", "12345"))
    testing.is_false(regex.full_match("[0-9]+", "123a"))
    let parts = regex.split("[,;]", "a,b;c")
    testing.equal(parts.length(), 3)
    testing.equal(parts[0], "a")
    testing.equal(parts[1], "b")
    testing.equal(parts[2], "c")
    let quoted = regex.quote("a.b*c")
    testing.equal(quoted, "a\\.b\\*c")
    testing.is_true(regex.full_match(quoted, "a.b*c"))
    testing.is_false(regex.full_match(quoted, "axbxc"))
    let found = regex.find_all("ab", "ababab")
    testing.equal(found.length(), 3)
    testing.equal(found[0].start, 0)
    testing.equal(found[0].end, 2)
    testing.equal(found[2].start, 4)
    print("regex extra ok")
}
