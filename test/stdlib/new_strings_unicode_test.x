import bytes
import errors
import lists
import strings
import testing
import unicode
import utf8

function make_bytes(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    let mutable i = 0
    while i < values.length() {
        bytes.append(out, values[i])
        i += 1
    }
    return out
}

function expect_text(result: Result<string, Error>) -> string {
    when result is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => {
            testing.fail("unexpected error: {e.message}")
            return ""
        }
    }
}

function expect_characters(result: Result<[character], Error>) -> [character] {
    when result is {
        Result.ok(value: items) => { return items }
        Result.error(problem: e) => {
            testing.fail("unexpected error: {e.message}")
            return []
        }
    }
}

function expect_option_text(value: Option<string>) -> string {
    when value is {
        Option.some(value: text) => { return text }
        Option.none => {
            testing.fail("expected a string result")
            return ""
        }
    }
}

function expect_index(value: Option<integer>) -> integer {
    when value is {
        Option.some(value: index) => { return index }
        Option.none => {
            testing.fail("expected a scalar index")
            return -1
        }
    }
}

function is_dash(ch: character) -> boolean {
    return ch == '-'
}

function is_digit_character(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function is_field_separator(ch: character) -> boolean {
    return ch == ',' or ch == ';'
}

function next_uppercase(ch: character) -> character {
    let code = ch as integer
    if code >= 97 and code <= 122 then {
        return (code - 32) as character
    }
    return ch
}

function main() {
    // strings.compare and strings.count
    testing.equal(strings.compare("abc", "abc"), 0)
    testing.equal(strings.compare("abc", "abd"), -1)
    testing.equal(strings.compare("abd", "abc"), 1)
    testing.equal(strings.compare("ab", "abc"), -1)
    testing.equal(strings.compare("abc", "ab"), 1)
    testing.equal(strings.compare("", ""), 0)
    testing.equal(strings.compare("z", "世"), -1)
    testing.equal(strings.compare("世", "z"), 1)
    testing.equal(strings.count("banana", "na"), 2)
    testing.equal(strings.count("aaaa", "aa"), 2)
    testing.equal(strings.count("abc", "z"), 0)
    testing.equal(strings.count("abc", ""), 4)
    testing.equal(strings.count("", ""), 1)
    testing.equal(strings.count("", "x"), 0)

    // Scalar and any-character searches
    testing.is_true(strings.contains_char("a世b", '世'))
    testing.is_false(strings.contains_char("a世b", 'z'))
    testing.is_true(strings.contains_any("hello", "lo"))
    testing.is_false(strings.contains_any("hello", "xyz"))
    testing.is_false(strings.contains_any("hello", ""))
    testing.equal(expect_index(strings.index_char("a世b世", '世')), 1)
    testing.is_none(strings.index_char("abc", 'z'))
    testing.equal(expect_index(strings.last_index_char("a世b世", '世')), 3)
    testing.is_none(strings.last_index_char("abc", 'z'))
    testing.equal(expect_index(strings.index_any("hello", "lo")), 2)
    testing.equal(expect_index(strings.index_any("a世b", "世b")), 1)
    testing.is_none(strings.index_any("hello", "xyz"))
    testing.is_none(strings.index_any("hello", ""))
    testing.equal(expect_index(strings.last_index_any("hello", "lo")), 4)
    testing.is_none(strings.last_index_any("hello", ""))
    testing.equal(expect_index(strings.last_index("banana", "ana")), 3)
    testing.equal(expect_index(strings.last_index("abc", "")), 3)
    testing.is_none(strings.last_index("abc", "z"))
    testing.is_none(strings.last_index("abc", "abcd"))

    // Cut family and prefix/suffix helpers
    when strings.cut("a=b=c", "=") is {
        Option.some(value: (before, after)) => {
            testing.equal(before, "a")
            testing.equal(after, "b=c")
        }
        Option.none => { testing.fail("cut should find separator") }
    }
    testing.is_none(strings.cut("abc", "-"))
    when strings.cut("abc", "") is {
        Option.some(value: (before, after)) => {
            testing.equal(before, "")
            testing.equal(after, "abc")
        }
        Option.none => { testing.fail("cut should handle empty separator") }
    }
    when strings.cut_last("a=b=c", "=") is {
        Option.some(value: (before, after)) => {
            testing.equal(before, "a=b")
            testing.equal(after, "c")
        }
        Option.none => { testing.fail("cut_last should find separator") }
    }
    testing.is_none(strings.cut_last("abc", "="))
    testing.equal(expect_option_text(strings.cut_prefix("hello", "he")), "llo")
    testing.is_none(strings.cut_prefix("hello", "xy"))
    testing.equal(expect_option_text(strings.cut_prefix("hello", "")), "hello")
    testing.equal(expect_option_text(strings.cut_suffix("hello", "lo")), "hel")
    testing.is_none(strings.cut_suffix("hello", "xy"))
    testing.equal(expect_option_text(strings.cut_suffix("hello", "")), "hello")
    testing.equal(strings.trim_prefix("hello", "he"), "llo")
    testing.equal(strings.trim_prefix("hello", "xy"), "hello")
    testing.equal(strings.trim_prefix("hello", ""), "hello")
    testing.equal(strings.trim_suffix("hello", "lo"), "hel")
    testing.equal(strings.trim_suffix("hello", "xy"), "hello")
    testing.equal(strings.trim_suffix("hello", ""), "hello")

    // split_n, split_after and split_after_n
    testing.equal(strings.join(strings.split_n("a,b,c", ",", 2), "|"), "a|b,c")
    testing.equal(strings.join(strings.split_n("a,b,c", ",", 1), "|"), "a,b,c")
    testing.equal(strings.split_n("a,b,c", ",", 0).length(), 0)
    testing.equal(strings.join(strings.split_n("a,b,c", ",", -1), "|"), "a|b|c")
    testing.equal(strings.join(strings.split_n("a,b,c", ",", 5), "|"), "a|b|c")
    testing.equal(strings.join(strings.split_n("a,b,", ",", 2), "|"), "a|b,")
    testing.equal(strings.join(strings.split_n("a,b,", ",", 3), "|"), "a|b|")
    testing.equal(strings.split_n("", ",", 2).length(), 1)
    testing.equal(strings.join(strings.split_after("a,b,c", ","), "|"), "a,|b,|c")
    testing.equal(strings.join(strings.split_after("a,", ","), "|"), "a,|")
    testing.equal(strings.join(strings.split_after_n("a,b,c", ",", 2), "|"), "a,|b,c")
    testing.equal(strings.split_after_n("a,b,c", ",", 0).length(), 0)
    testing.equal(strings.join(strings.split_after_n("a,b,c", ",", 1), "|"), "a,b,c")

    // Whitespace fields
    testing.equal(strings.join(strings.fields("  hello\t世界\n foo  "), "|"), "hello|世界|foo")
    testing.equal(strings.fields("").length(), 0)
    testing.equal(strings.fields(" \t\u3000 ").length(), 0)
    testing.equal(strings.join(strings.fields("solo"), "|"), "solo")
    testing.equal(strings.join(strings.fields_n("  a  b  c  ", 2), "|"), "a|b  c")
    testing.equal(strings.join(strings.fields_n("  a  b  c  ", 1), "|"), "a  b  c")
    testing.equal(strings.join(strings.fields_n("  a  b  c  ", -1), "|"), "a|b|c")
    testing.equal(strings.fields_n("  a  b  c  ", 0).length(), 0)
    testing.equal(strings.fields_n(" \t ", 2).length(), 0)

    // replace_n and truncate
    testing.equal(strings.replace_n("aaaa", "a", "b", 2), "bbaa")
    testing.equal(strings.replace_n("aaaa", "a", "b", -1), "bbbb")
    testing.equal(strings.replace_n("aaaa", "a", "b", 0), "aaaa")
    testing.equal(strings.replace_n("aaaa", "a", "b", 10), "bbbb")
    testing.equal(strings.replace_n("abc", "z", "x", 2), "abc")
    testing.equal(strings.replace_n("a-b-c", "-", "::", 1), "a::b-c")
    testing.equal(strings.replace_n("a-b-c", "-", "::", 2), "a::b::c")
    testing.equal(strings.truncate("hello", 3), "hel")
    testing.equal(strings.truncate("hello", 5), "hello")
    testing.equal(strings.truncate("hello", 9), "hello")
    testing.equal(strings.truncate("世界!", 2), "世界")
    testing.equal(strings.truncate("hello", 0), "")

    // Case folding and titlecase helpers
    testing.is_true(strings.equal_fold("Hello", "hELLo"))
    testing.is_true(strings.equal_fold("ß", "ẞ"))
    testing.is_true(strings.equal_fold("Σ", "ς"))
    testing.is_false(strings.equal_fold("Straße", "STRASSE"))
    testing.is_false(strings.equal_fold("abc", "abcd"))
    testing.equal(strings.to_title("ǆen"), "ǅEN")
    testing.equal(strings.to_title("ǆ"), "ǅ")
    testing.equal(strings.to_upper("ǆ"), "Ǆ")

    // Function-valued predicates and transforms
    testing.equal(expect_index(strings.index_func("abc123", is_digit_character)), 3)
    testing.is_none(strings.index_func("abcdef", is_digit_character))
    testing.equal(expect_index(strings.last_index_func("a1b23", is_digit_character)), 4)
    testing.is_true(strings.contains_func("abc123", is_digit_character))
    testing.is_false(strings.contains_func("abcdef", is_digit_character))
    testing.equal(strings.trim_func("--hello--", is_dash), "hello")
    testing.equal(strings.trim_start_func("--hello--", is_dash), "hello--")
    testing.equal(strings.trim_end_func("--hello--", is_dash), "--hello")
    testing.equal(strings.trim_func("---", is_dash), "")
    testing.equal(strings.trim_start_func("hello", is_dash), "hello")
    let target = 'x'
    let is_target = function (ch: character) -> boolean {
        return ch == target
    }
    testing.equal(expect_index(strings.index_func("abx", is_target)), 2)
    let has_dot = function (ch: character) -> boolean {
        return ch == '.'
    }
    testing.equal(strings.trim_func(".hi.", has_dot), "hi")
    testing.equal(strings.join(strings.fields_func("a,b;;c,", is_field_separator), "|"), "a|b|c")
    testing.equal(strings.fields_func(",,;", is_field_separator).length(), 0)
    testing.equal(strings.map("abcXYZ", next_uppercase), "ABCXYZ")
    testing.equal(strings.map("", next_uppercase), "")

    // utf8 scalar helpers and byte conversions
    testing.equal(utf8.MAX_BYTES, 4)
    testing.equal(utf8.REPLACEMENT_CHARACTER, '\uFFFD')
    testing.equal(utf8.replacement_character(), '\uFFFD')
    testing.equal(utf8.encoded_length('A'), 1)
    testing.equal(utf8.encoded_length('é'), 2)
    testing.equal(utf8.encoded_length('世'), 3)
    testing.equal(utf8.encoded_length('😀'), 4)
    testing.is_true(utf8.is_surrogate(55296))
    testing.is_true(utf8.is_surrogate(57343))
    testing.is_false(utf8.is_surrogate(55295))
    testing.is_false(utf8.is_surrogate(57344))
    testing.is_true(utf8.is_valid_scalar(0))
    testing.is_true(utf8.is_valid_scalar(1114111))
    testing.is_false(utf8.is_valid_scalar(-1))
    testing.is_false(utf8.is_valid_scalar(1114112))
    testing.is_false(utf8.is_valid_scalar(55296))
    testing.is_false(utf8.is_valid_scalar(57343))
    testing.equal(utf8.byte_length(""), 0)
    testing.equal(utf8.byte_length("Aé世😀"), 10)

    let encoded_bytes = utf8.encode_scalar_to_bytes('世')
    testing.equal(bytes.length(encoded_bytes), 3)
    testing.is_true(bytes.equal(encoded_bytes, bytes.from_string("世")))
    let mutable buffer = bytes.from_string("A")
    utf8.append_scalar(buffer, 'é')
    utf8.append_scalar(buffer, '😀')
    testing.equal(bytes.length(buffer), 7)
    testing.equal(expect_text(bytes.to_string(buffer)), "Aé😀")

    let decoded = expect_characters(utf8.decode_all(bytes.from_string("Aé世😀")))
    testing.equal(decoded.length(), 4)
    testing.equal(decoded[0], 'A')
    testing.equal(decoded[1], 'é')
    testing.equal(decoded[2], '世')
    testing.equal(decoded[3], '😀')
    testing.equal(expect_characters(utf8.decode_all(bytes.new())).length(), 0)
    testing.is_true(errors.is_kind(utf8.decode_all(make_bytes([65, 255])), ErrorKind.invalid_data))

    // UTF-16 conversions
    let units = utf8.to_utf16("A世😀")
    testing.equal(units.length(), 4)
    testing.equal(units[0], 65)
    testing.equal(units[1], 19990)
    testing.equal(units[2], 55357)
    testing.equal(units[3], 56832)
    testing.equal(utf8.utf16_length("A世😀"), 4)
    testing.equal(utf8.utf16_length("A世"), 2)
    testing.equal(utf8.utf16_length(""), 0)
    testing.equal(expect_text(utf8.from_utf16(units)), "A世😀")
    testing.equal(expect_text(utf8.from_utf16([])), "")
    let first_astral = expect_text(utf8.from_utf16([55296, 56320]))
    testing.equal(first_astral.length(), 1)
    testing.equal(first_astral[0], 0x10000 as character)
    let max_scalar = expect_text(utf8.from_utf16([56319, 57343]))
    testing.equal(max_scalar.length(), 1)
    testing.equal(max_scalar[0], 1114111 as character)
    testing.is_true(errors.is_kind(utf8.from_utf16([55296]), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.from_utf16([56320]), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.from_utf16([55296, 65]), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.from_utf16([65, 56320]), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.from_utf16([65536]), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.from_utf16([-1]), ErrorKind.invalid_data))

    // Lossy UTF-8 decoding
    let malformed = make_bytes([65, 195, 169, 255, 254, 66, 228, 184])
    testing.equal(utf8.to_valid_string(malformed), "Aé\uFFFD" + "B\uFFFD")
    testing.equal(utf8.to_valid_string(malformed, replacement: "<>"), "Aé<>B<>")
    testing.equal(utf8.to_valid_string(make_bytes([65, 255, 66]), replacement: ""), "AB")
    testing.equal(utf8.to_valid_string(make_bytes([192, 128])), "\uFFFD")
    testing.equal(utf8.to_valid_string(bytes.from_string("ok 世")), "ok 世")
    testing.equal(utf8.to_valid_string(make_bytes([239, 191, 189]), replacement: "!"), "\uFFFD")

    // Unicode constants, ASCII classes and aliases
    testing.equal(unicode.VERSION, "16.0.0")
    testing.equal(unicode.REPLACEMENT_CHARACTER, '\uFFFD')
    testing.is_true(unicode.is_ascii('A'))
    testing.is_true(unicode.is_ascii('\u007F'))
    testing.is_false(unicode.is_ascii('\u0080'))
    testing.is_false(unicode.is_ascii('é'))
    testing.is_true(unicode.is_ascii_letter('Z'))
    testing.is_true(unicode.is_ascii_letter('z'))
    testing.is_false(unicode.is_ascii_letter('0'))
    testing.is_false(unicode.is_ascii_letter('é'))
    testing.is_true(unicode.is_ascii_upper('A'))
    testing.is_false(unicode.is_ascii_upper('a'))
    testing.is_false(unicode.is_ascii_upper('É'))
    testing.is_true(unicode.is_ascii_lower('a'))
    testing.is_false(unicode.is_ascii_lower('A'))
    testing.is_true(unicode.is_ascii_digit('0'))
    testing.is_true(unicode.is_ascii_digit('9'))
    testing.is_false(unicode.is_ascii_digit('a'))
    testing.is_false(unicode.is_ascii_digit('\u0663'))
    testing.is_true(unicode.is_ascii_hex_digit('f'))
    testing.is_true(unicode.is_ascii_hex_digit('F'))
    testing.is_true(unicode.is_ascii_hex_digit('9'))
    testing.is_false(unicode.is_ascii_hex_digit('g'))
    testing.is_true(unicode.is_ascii_alphanumeric('a'))
    testing.is_true(unicode.is_ascii_alphanumeric('9'))
    testing.is_false(unicode.is_ascii_alphanumeric('_'))
    testing.is_true(unicode.is_ascii_whitespace(' '))
    testing.is_true(unicode.is_ascii_whitespace('\t'))
    testing.is_true(unicode.is_ascii_whitespace('\n'))
    testing.is_false(unicode.is_ascii_whitespace('\u00A0'))
    testing.is_false(unicode.is_ascii_whitespace('x'))
    testing.is_true(unicode.is_space('\u3000'))
    testing.is_true(unicode.is_space(' '))
    testing.is_false(unicode.is_space('x'))
    testing.is_true(unicode.is_punct('!'))
    testing.is_false(unicode.is_punct('a'))
    testing.is_true(unicode.is_digit('7'))
    testing.is_false(unicode.is_digit('a'))
    testing.is_true(unicode.is_alphanumeric('世'))
    testing.is_true(unicode.is_alphanumeric('7'))
    testing.is_false(unicode.is_alphanumeric(' '))
    testing.is_true(unicode.is_valid_scalar(0))
    testing.is_true(unicode.is_valid_scalar(1114111))
    testing.is_false(unicode.is_valid_scalar(-1))
    testing.is_false(unicode.is_valid_scalar(1114112))
    testing.is_false(unicode.is_valid_scalar(55296))
    testing.is_false(unicode.is_valid_scalar(57343))

    // Simple case folding, case-fold equality and titlecase mapping
    testing.equal(unicode.simple_fold('A'), 'a')
    testing.equal(unicode.simple_fold('a'), 'a')
    testing.equal(unicode.simple_fold('Σ'), 'σ')
    testing.equal(unicode.simple_fold('ς'), 'σ')
    testing.equal(unicode.simple_fold('K'), 'k')
    testing.equal(unicode.simple_fold('\u212A'), 'k')
    testing.equal(unicode.simple_fold('\u017F'), 's')
    testing.equal(unicode.simple_fold('ß'), 'ß')
    testing.equal(unicode.simple_fold('ẞ'), 'ß')
    testing.equal(unicode.simple_fold('İ'), 'İ')
    testing.equal(unicode.simple_fold('\u01C4'), '\u01C6')
    testing.is_true(unicode.equal_fold("Straße", "straße"))
    testing.is_false(unicode.equal_fold("Straße", "STRASSE"))
    testing.is_true(unicode.equal_fold("ß", "ẞ"))
    testing.is_true(unicode.equal_fold("Σ", "ς"))
    testing.is_true(unicode.equal_fold("K", "\u212A"))
    testing.is_false(unicode.equal_fold("İ", "i"))
    testing.is_false(unicode.equal_fold("abc", "abcd"))
    testing.equal(unicode.to_title('a'), 'A')
    testing.equal(unicode.to_title('A'), 'A')
    testing.equal(unicode.to_title('\u01C6'), '\u01C5')
    testing.equal(unicode.to_title('\u01C4'), '\u01C5')
    testing.equal(unicode.to_title('\u01C5'), '\u01C5')
    testing.equal(unicode.to_title('\u01F3'), '\u01F2')
    testing.equal(unicode.to_title('\u01F2'), '\u01F2')
    testing.equal(unicode.to_title('\u1F80'), '\u1F88')
    testing.equal(unicode.to_title('\u1FB3'), '\u1FBC')
    testing.equal(unicode.to_title('ß'), 'ß')
    testing.equal(unicode.to_title('\u10D0'), '\u10D0')
    testing.equal(unicode.to_upper('\u10D0'), '\u1C90')
    testing.equal(unicode.to_title_text("ǆab"), "ǅAB")
    testing.equal(unicode.to_title_text(""), "")

    // ASCII classification, case mapping, and ASCII-insensitive string helpers
    testing.is_true(unicode.is_ascii_control('\n'))
    testing.is_true(unicode.is_ascii_control('\u007F'))
    testing.is_false(unicode.is_ascii_control(' '))
    testing.is_true(unicode.is_ascii_graphic('!'))
    testing.is_false(unicode.is_ascii_graphic(' '))
    testing.is_true(unicode.is_ascii_printable(' '))
    testing.is_false(unicode.is_ascii_printable('\u0080'))
    testing.is_true(unicode.is_ascii_punctuation('!'))
    testing.is_false(unicode.is_ascii_punctuation('A'))
    testing.is_true(unicode.is_ascii_octal_digit('7'))
    testing.is_false(unicode.is_ascii_octal_digit('8'))
    testing.equal(unicode.ascii_to_lower('A'), 'a')
    testing.equal(unicode.ascii_to_lower('Ä'), 'Ä')
    testing.equal(unicode.ascii_to_upper('z'), 'Z')
    testing.equal(unicode.to_code('A'), 65)
    when unicode.from_code(65) is {
        Option.some(value: ch) => { testing.equal(ch, 'A') }
        Option.none => { testing.fail("from_code(65) returned none") }
    }
    testing.is_none(unicode.from_code(55296))
    testing.is_none(unicode.from_code(-1))
    testing.is_true(strings.is_ascii("hello 123"))
    testing.is_false(strings.is_ascii("café"))
    testing.equal(strings.to_ascii_lower("Hello ÄBC"), "hello Äbc")
    testing.equal(strings.to_ascii_upper("Hello äbc"), "HELLO äBC")
    testing.is_true(strings.equal_ignore_ascii_case("HeLLo", "hello"))
    testing.is_false(strings.equal_ignore_ascii_case("hello", "hell"))
    testing.equal(strings.compare_ignore_ascii_case("abc", "ABD"), -1)
    testing.equal(strings.compare_ignore_ascii_case("AbC", "aBc"), 0)
    testing.equal(strings.compare_ignore_ascii_case("abd", "abc"), 1)
    testing.is_true(strings.starts_with_ignore_ascii_case("HelloWorld", "hello"))
    testing.is_false(strings.starts_with_ignore_ascii_case("Hi", "hello"))
    testing.is_true(strings.ends_with_ignore_ascii_case("HelloWorld", "WORLD"))
    testing.is_false(strings.ends_with_ignore_ascii_case("Hello", "world"))
    testing.equal(expect_index(strings.find_ignore_ascii_case("Hello World", "world")), 6)
    testing.is_none(strings.find_ignore_ascii_case("Hello", "xyz"))
    testing.equal(strings.trim_ascii_start("  \t hi \n"), "hi \n")
    testing.equal(strings.trim_ascii_end(" \t hi \n"), " \t hi")
    testing.equal(strings.trim_ascii(" \t hi \n"), "hi")
    testing.equal(strings.trim_ascii(" \u00A0hi\u00A0 "), "\u00A0hi\u00A0")

    testing.is_true(lists.equal(strings.rsplit("a,b,c", ","), ["c", "b", "a"]))
    testing.is_true(lists.equal(strings.rsplit_n("a,b,c", ",", 2), ["c", "a,b"]))
    testing.is_true(lists.equal(strings.split_terminator("a,b,", ","), ["a", "b"]))
    testing.is_true(lists.equal(strings.rsplit_terminator("a,b,", ","), ["b", "a"]))
    testing.is_true(lists.equal(strings.split_inclusive("a,b,", ","), ["a,", "b,"]))

    print("new strings/utf8/unicode ok")
}
