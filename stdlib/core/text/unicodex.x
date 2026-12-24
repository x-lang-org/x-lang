// X standard library: Go unicode package compatibility helpers (module unicodex)
//
// Complements the core unicode module with the exact Go API names for
// limits and case conversion dispatch.

module unicodex

import unicode

constant UNICODEX_MAXASCII = 127
constant UNICODEX_MAXLATIN1 = 255
constant UNICODEX_MAXRUNE = 1114111
constant UNICODEX_REPLACEMENTCHAR = 65533

constant UNICODEX_UPPERCASE = 0
constant UNICODEX_LOWERCASE = 1
constant UNICODEX_TITLECASE = 2

function unicodex_to(ch: character, case_value: integer) -> character {
    if case_value == UNICODEX_LOWERCASE then { return unicode.to_lower(ch) }
    if case_value == UNICODEX_TITLECASE then { return unicode.to_title(ch) }
    return unicode.to_upper(ch)
}
