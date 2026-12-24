import asctab
import testing
import strings

function main() {
    testing.equal(asctab.LETTERS.length(), 52)
    testing.is_true(strings.contains(asctab.LETTERS, "Q"))
    testing.equal(asctab.LOWERCASE.length(), 26)
    testing.equal(asctab.UPPERCASE.length(), 26)
    testing.equal(asctab.WHITESPACE.length(), 6)
    testing.is_true(strings.contains(asctab.WHITESPACE, " "))
    testing.is_true(strings.contains(asctab.WHITESPACE, "\n"))
    testing.equal(asctab.hex_escape(10), "\\x0a")
    testing.equal(asctab.hex_escape(255, true), "\\xFF")
    print("asctab ok")
}
