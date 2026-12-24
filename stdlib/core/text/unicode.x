// X standard library: Unicode scalar properties and case mapping (module unicode)
//
// Data tables are fixed to Unicode 16.0.0 and do not depend on the operating
// system locale.  Character classification is defined for Unicode scalar
// values; lone surrogates are not valid X character values.

module unicode

import errors
import unicode_data16

// Unicode version of the bundled data tables.
constant UNICODE_VERSION = "16.0.0"
constant UNICODE_REPLACEMENT_CHARACTER = '\uFFFD'
constant UNICODE_MAX_ASCII = 127
constant UNICODE_MAX_LATIN1 = 255

choice UnicodeCategory {
    uppercase_letter,
    lowercase_letter,
    titlecase_letter,
    modifier_letter,
    other_letter,
    nonspacing_mark,
    spacing_mark,
    enclosing_mark,
    decimal_number,
    letter_number,
    other_number,
    connector_punctuation,
    dash_punctuation,
    open_punctuation,
    close_punctuation,
    initial_punctuation,
    final_punctuation,
    other_punctuation,
    math_symbol,
    currency_symbol,
    modifier_symbol,
    other_symbol,
    space_separator,
    line_separator,
    paragraph_separator,
    control,
    format,
    surrogate,
    private_use,
    unassigned,
}

function unicode_category_code(ch: character) -> integer {
    return unicode_data16_category_code(ch as integer)
}

function unicode_category(ch: character) -> UnicodeCategory {
    let code = unicode_data16_category_code(ch as integer)
    if code == 0 then { return UnicodeCategory.uppercase_letter }
    if code == 1 then { return UnicodeCategory.lowercase_letter }
    if code == 2 then { return UnicodeCategory.titlecase_letter }
    if code == 3 then { return UnicodeCategory.modifier_letter }
    if code == 4 then { return UnicodeCategory.other_letter }
    if code == 5 then { return UnicodeCategory.nonspacing_mark }
    if code == 6 then { return UnicodeCategory.spacing_mark }
    if code == 7 then { return UnicodeCategory.enclosing_mark }
    if code == 8 then { return UnicodeCategory.decimal_number }
    if code == 9 then { return UnicodeCategory.letter_number }
    if code == 10 then { return UnicodeCategory.other_number }
    if code == 11 then { return UnicodeCategory.connector_punctuation }
    if code == 12 then { return UnicodeCategory.dash_punctuation }
    if code == 13 then { return UnicodeCategory.open_punctuation }
    if code == 14 then { return UnicodeCategory.close_punctuation }
    if code == 15 then { return UnicodeCategory.initial_punctuation }
    if code == 16 then { return UnicodeCategory.final_punctuation }
    if code == 17 then { return UnicodeCategory.other_punctuation }
    if code == 18 then { return UnicodeCategory.math_symbol }
    if code == 19 then { return UnicodeCategory.currency_symbol }
    if code == 20 then { return UnicodeCategory.modifier_symbol }
    if code == 21 then { return UnicodeCategory.other_symbol }
    if code == 22 then { return UnicodeCategory.space_separator }
    if code == 23 then { return UnicodeCategory.line_separator }
    if code == 24 then { return UnicodeCategory.paragraph_separator }
    if code == 25 then { return UnicodeCategory.control }
    if code == 26 then { return UnicodeCategory.format }
    if code == 27 then { return UnicodeCategory.surrogate }
    if code == 28 then { return UnicodeCategory.private_use }
    return UnicodeCategory.unassigned
}

function unicode_category_name(ch: character) -> string {
    let code = unicode_data16_category_code(ch as integer)
    if code == 0 then { return "Lu" }
    if code == 1 then { return "Ll" }
    if code == 2 then { return "Lt" }
    if code == 3 then { return "Lm" }
    if code == 4 then { return "Lo" }
    if code == 5 then { return "Mn" }
    if code == 6 then { return "Mc" }
    if code == 7 then { return "Me" }
    if code == 8 then { return "Nd" }
    if code == 9 then { return "Nl" }
    if code == 10 then { return "No" }
    if code == 11 then { return "Pc" }
    if code == 12 then { return "Pd" }
    if code == 13 then { return "Ps" }
    if code == 14 then { return "Pe" }
    if code == 15 then { return "Pi" }
    if code == 16 then { return "Pf" }
    if code == 17 then { return "Po" }
    if code == 18 then { return "Sm" }
    if code == 19 then { return "Sc" }
    if code == 20 then { return "Sk" }
    if code == 21 then { return "So" }
    if code == 22 then { return "Zs" }
    if code == 23 then { return "Zl" }
    if code == 24 then { return "Zp" }
    if code == 25 then { return "Cc" }
    if code == 26 then { return "Cf" }
    if code == 27 then { return "Cs" }
    if code == 28 then { return "Co" }
    return "Cn"
}

function unicode_is_letter(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 0 and code <= 4
}

function unicode_is_mark(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 5 and code <= 7
}

function unicode_is_number(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 8 and code <= 10
}

function unicode_is_decimal_digit(ch: character) -> boolean {
    return unicode_data16_category_code(ch as integer) == 8
}

function unicode_is_punctuation(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 11 and code <= 17
}

function unicode_is_symbol(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 18 and code <= 21
}

function unicode_is_separator(ch: character) -> boolean {
    let code = unicode_data16_category_code(ch as integer)
    return code >= 22 and code <= 24
}

function unicode_is_control(ch: character) -> boolean {
    return unicode_data16_category_code(ch as integer) == 25
}

function unicode_is_whitespace(ch: character) -> boolean {
    return unicode_data16_is_whitespace(ch as integer)
}

function unicode_is_upper(ch: character) -> boolean {
    return unicode_data16_category_code(ch as integer) == 0
}

function unicode_is_lower(ch: character) -> boolean {
    return unicode_data16_category_code(ch as integer) == 1
}

function unicode_is_titlecase(ch: character) -> boolean {
    return unicode_data16_category_code(ch as integer) == 2
}

function unicode_to_upper(ch: character) -> character {
    return unicode_data16_simple_upper(ch as integer) as character
}

function unicode_to_lower(ch: character) -> character {
    return unicode_data16_simple_lower(ch as integer) as character
}

function unicode_to_upper_text(text: string) -> string {
    return unicode_data16_map_text("upper", text)
}

function unicode_to_lower_text(text: string) -> string {
    return unicode_data16_map_text("lower", text)
}

function unicode_case_fold(text: string) -> string {
    return unicode_data16_map_text("fold", text)
}

// Reports whether ch is a Unicode printable character (Go unicode.IsPrint /
// C iswprint): letters, marks, numbers, punctuation, symbols and space
// separators are printable; control characters, format characters,
// surrogates, private-use and unassigned code points are not.
function unicode_is_printable(ch: character) -> boolean {
    let cat = unicode_category_code(ch)
    return (cat >= 0 and cat <= 24)
}

// Reports whether ch is a Unicode graphic character (Go unicode.IsGraphic /
// C iswgraph): printable characters except the space separators (Zs).  Line
// and paragraph separators (Zl, Zp) are not graphic either.
function unicode_is_graphic(ch: character) -> boolean {
    let cat = unicode_category_code(ch)
    return (cat >= 0 and cat <= 21) or cat == 23 or cat == 24
}

// Reports whether ch lies in the ASCII range U+0000..U+007F.
function unicode_is_ascii(ch: character) -> boolean {
    return (ch as integer) <= 127
}

// Reports whether ch is an ASCII letter A-Z or a-z.
function unicode_is_ascii_letter(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

// Reports whether ch is an ASCII uppercase letter A-Z.
function unicode_is_ascii_upper(ch: character) -> boolean {
    let code = ch as integer
    return code >= 65 and code <= 90
}

// Reports whether ch is an ASCII lowercase letter a-z.
function unicode_is_ascii_lower(ch: character) -> boolean {
    let code = ch as integer
    return code >= 97 and code <= 122
}

// Reports whether ch is an ASCII decimal digit 0-9.
function unicode_is_ascii_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

// Reports whether ch is an ASCII hexadecimal digit 0-9, A-F or a-f.
function unicode_is_ascii_hex_digit(ch: character) -> boolean {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 70 then { return true }
    if code >= 97 and code <= 102 then { return true }
    return false
}

// Reports whether ch is an ASCII letter or decimal digit.
function unicode_is_ascii_alphanumeric(ch: character) -> boolean {
    return unicode_is_ascii_letter(ch) or unicode_is_ascii_digit(ch)
}

// Reports whether ch is an ASCII white-space character: tab, LF, VT, FF, CR
// or space (U+0009..U+000D or U+0020).  Non-ASCII Unicode spaces are not
// included.
function unicode_is_ascii_whitespace(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or (code >= 9 and code <= 13)
}

// Alias for unicode.is_whitespace, matching Go's unicode.IsSpace name.
function unicode_is_space(ch: character) -> boolean {
    return unicode_is_whitespace(ch)
}

// Alias for unicode.is_punctuation, matching Go's unicode.IsPunct name.
function unicode_is_punct(ch: character) -> boolean {
    return unicode_is_punctuation(ch)
}

// Alias for unicode.is_decimal_digit, matching Go's unicode.IsDigit name.
function unicode_is_digit(ch: character) -> boolean {
    return unicode_is_decimal_digit(ch)
}

// Reports whether ch is a letter (general categories Lu, Ll, Lt, Lm, Lo) or
// a number (Nd, Nl, No).
function unicode_is_alphanumeric(ch: character) -> boolean {
    return unicode_is_letter(ch) or unicode_is_number(ch)
}

// Reports whether code is a valid Unicode scalar value: an integer in
// 0..0x10FFFF excluding the surrogate range 0xD800..0xDFFF.
function unicode_is_valid_scalar(code: integer) -> boolean {
    if code < 0 or code > 1114111 then {
        return false
    }
    if code >= 55296 and code <= 57343 then {
        return false
    }
    return true
}

// Returns a single-scalar simple case folding of ch.  If full case folding
// would expand the character to several scalars (for example 'ß' -> "ss"),
// the simple lowercase mapping is used instead; characters without a
// single-scalar mapping are returned unchanged.
function unicode_simple_fold(ch: character) -> character {
    let code = ch as integer
    if code < 128 then {
        if code >= 65 and code <= 90 then {
            return (code + 32) as character
        }
        return ch
    }
    let mutable single = new_string_builder()
    single.append_char(ch)
    let folded = unicode_case_fold(single.to_string())
    if folded.length() == 1 then {
        return folded[0]
    }
    return unicode_to_lower(ch)
}

// Reports whether a and b are equal under Unicode simple case folding.
// Unlike a comparison of unicode.case_fold results, multi-scalar expansions
// are not equated: "Straße" and "STRASSE" are not equal, while "ß" and "ẞ"
// are.  Both strings must have the same number of Unicode scalars.
function unicode_equal_fold(a: string, b: string) -> boolean {
    let text_length = a.length()
    if text_length != b.length() then {
        return false
    }
    let mutable i = 0
    while i < text_length {
        if unicode_simple_fold(a[i]) != unicode_simple_fold(b[i]) then {
            return false
        }
        i += 1
    }
    return true
}

// Maps ch to its Unicode 16.0.0 simple titlecase character.  This is the
// single-scalar titlecase mapping: it differs from unicode.to_upper for the
// Latin titlecase digraphs (for example 'ǆ' -> 'ǅ') and keeps Georgian
// Mkhedruli lowercase letters unchanged.
function unicode_to_title(ch: character) -> character {
    let code = ch as integer
    if code >= 0x1C4 and code <= 0x1C6 then { return 0x1C5 as character }
    if code >= 0x1C7 and code <= 0x1C9 then { return 0x1C8 as character }
    if code >= 0x1CA and code <= 0x1CC then { return 0x1CB as character }
    if code >= 0x1F1 and code <= 0x1F3 then { return 0x1F2 as character }
    if (code >= 0x10D0 and code <= 0x10FA) or (code >= 0x10FD and code <= 0x10FF) then {
        return ch
    }
    if code >= 0x1F80 and code <= 0x1F87 then { return (code + 8) as character }
    if code >= 0x1F90 and code <= 0x1F97 then { return (code + 8) as character }
    if code >= 0x1FA0 and code <= 0x1FA7 then { return (code + 8) as character }
    if code == 0x1FB3 then { return 0x1FBC as character }
    if code == 0x1FC3 then { return 0x1FCC as character }
    if code == 0x1FF3 then { return 0x1FFC as character }
    return unicode_to_upper(ch)
}

// Applies unicode.to_title to every Unicode scalar of text.  This is a
// per-scalar mapping and does not perform word segmentation.
function unicode_to_title_text(text: string) -> string {
    let text_length = text.length()
    if text_length == 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text_length {
        out.append_char(unicode_to_title(text[i]))
        i += 1
    }
    return out.to_string()
}

// Reports whether ch is an ASCII control character (U+0000..U+001F or
// U+007F).
function unicode_is_ascii_control(ch: character) -> boolean {
    let code = ch as integer
    return code <= 31 or code == 127
}

// Reports whether ch is an ASCII graphic character (U+0021..U+007E).
function unicode_is_ascii_graphic(ch: character) -> boolean {
    let code = ch as integer
    return code >= 33 and code <= 126
}

// Reports whether ch is an ASCII printable character (space or graphic,
// U+0020..U+007E).
function unicode_is_ascii_printable(ch: character) -> boolean {
    let code = ch as integer
    return code >= 32 and code <= 126
}

// Reports whether ch is an ASCII punctuation character: a graphic ASCII
// character that is neither a letter nor a digit.
function unicode_is_ascii_punctuation(ch: character) -> boolean {
    return unicode_is_ascii_graphic(ch) and not unicode_is_ascii_alphanumeric(ch)
}

// Reports whether ch is an ASCII octal digit 0-7.
function unicode_is_ascii_octal_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 55
}

// Maps an ASCII uppercase letter A-Z to lowercase; other characters are
// returned unchanged.
function unicode_ascii_to_lower(ch: character) -> character {
    let code = ch as integer
    if code >= 65 and code <= 90 then {
        return (code + 32) as character
    }
    return ch
}

// Maps an ASCII lowercase letter a-z to uppercase; other characters are
// returned unchanged.
function unicode_ascii_to_upper(ch: character) -> character {
    let code = ch as integer
    if code >= 97 and code <= 122 then {
        return (code - 32) as character
    }
    return ch
}

// Returns the scalar value (code point) of ch.
function unicode_to_code(ch: character) -> integer {
    return ch as integer
}

// Converts a code point to a character when it is a Unicode scalar value,
// returning none for surrogate values or out-of-range integers.
function unicode_from_code(code: integer) -> Option<character> {
    if not unicode_is_valid_scalar(code) then {
        return Option.none
    }
    return Option.some(value: code as character)
}

// Reports whether ch is a blank character: horizontal tab or a Unicode
// space separator (matches C iswblank/isblank on the C locale plus Unicode Zs).
function unicode_is_blank(ch: character) -> boolean {
    if ch == '\t' or ch == ' ' then {
        return true
    }
    return unicode_category_code(ch) == 22
}
