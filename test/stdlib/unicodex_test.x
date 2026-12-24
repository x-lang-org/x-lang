import unicode
import unicodex
import testing
function main() {
    testing.equal(unicodex.MAXASCII, 127)
    testing.equal(unicodex.MAXLATIN1, 255)
    testing.equal(unicodex.MAXRUNE, 1114111)
    testing.equal(unicodex.REPLACEMENTCHAR, 65533)
    testing.equal(unicodex.to('a', unicodex.UPPERCASE), 'A')
    testing.equal(unicodex.to('A', unicodex.LOWERCASE), 'a')
    testing.is_true(unicode.is_letter('x'))
    print("unicodex ok")
}
