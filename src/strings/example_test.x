// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/example_test.go
module strings_test

import fmt
import strings
import unicode
import unsafe

export function example_clone() {
    let s = "abc"
    let clone = strings::clone(s)
    fmt::println(s == clone)
    fmt::println(unsafe::string_data(s) == unsafe::string_data(clone))
}

export function example_builder() {
    let mutable b = strings::Builder {}
    {
        let mutable i = 3
        while i >= 1 {
            fmt::fprintf(&b, "%d...", i)
            i -= 1
        }
    }
    b.write_string("ignition")
    fmt::println(b.string())
}

export function example_compare() {
    fmt::println(strings::compare("a", "b"))
    fmt::println(strings::compare("a", "a"))
    fmt::println(strings::compare("b", "a"))
}

export function example_contains() {
    fmt::println(strings::contains("seafood", "foo"))
    fmt::println(strings::contains("seafood", "bar"))
    fmt::println(strings::contains("seafood", ""))
    fmt::println(strings::contains("", ""))
}

export function example_contains_any() {
    fmt::println(strings::contains_any("team", "i"))
    fmt::println(strings::contains_any("fail", "ui"))
    fmt::println(strings::contains_any("ure", "ui"))
    fmt::println(strings::contains_any("failure", "ui"))
    fmt::println(strings::contains_any("foo", ""))
    fmt::println(strings::contains_any("", ""))
}

export function example_contains_rune() {
    fmt::println(strings::contains_rune("aardvark", 97))
    fmt::println(strings::contains_rune("timeout", 97))
}

export function example_contains_func() {
    let f = function(r: character) -> boolean {
        return r == 'a' or r == 'e' or r == 'i' or r == 'o' or r == 'u'
    }
    fmt::println(strings::contains_func("hello", f))
    fmt::println(strings::contains_func("rhythms", f))
}

export function example_count() {
    fmt::println(strings::count("cheese", "e"))
    fmt::println(strings::count("five", ""))
}

export function example_cut() {
    let show = function(s: string, sep: string) {
        let (before, after, found) = strings::cut(s, sep)
        fmt::printf("Cut(%q, %q) = %q, %q, %v\n", s, sep, before, after, found)
    }
    show("Gopher", "Go")
    show("Gopher", "ph")
    show("Gopher", "er")
    show("Gopher", "Badger")
}

export function example_cut_prefix() {
    let show = function(s: string, prefix: string) {
        let (after, found) = strings::cut_prefix(s, prefix)
        fmt::printf("CutPrefix(%q, %q) = %q, %v\n", s, prefix, after, found)
    }
    show("Gopher", "Go")
    show("Gopher", "ph")
}

export function example_cut_suffix() {
    let show = function(s: string, suffix: string) {
        let (before, found) = strings::cut_suffix(s, suffix)
        fmt::printf("CutSuffix(%q, %q) = %q, %v\n", s, suffix, before, found)
    }
    show("Gopher", "Go")
    show("Gopher", "er")
}

export function example_equal_fold() {
    fmt::println(strings::equal_fold("Go", "go"))
    fmt::println(strings::equal_fold("AB", "ab"))
    fmt::println(strings::equal_fold("ß", "ss"))
}

export function example_fields() {
    fmt::printf("Fields are: %q", strings::fields("  foo bar  baz   "))
}

export function example_fields_func() {
    let f = function(c: character) -> boolean {
        return not unicode::is_letter(c) and not unicode::is_number(c)
    }
    fmt::printf("Fields are: %q", strings::fields_func("  foo1;bar2,baz3...", f))
}

export function example_has_prefix() {
    fmt::println(strings::has_prefix("Gopher", "Go"))
    fmt::println(strings::has_prefix("Gopher", "C"))
    fmt::println(strings::has_prefix("Gopher", ""))
}

export function example_has_suffix() {
    fmt::println(strings::has_suffix("Amigo", "go"))
    fmt::println(strings::has_suffix("Amigo", "O"))
    fmt::println(strings::has_suffix("Amigo", "Ami"))
    fmt::println(strings::has_suffix("Amigo", ""))
}

export function example_index() {
    fmt::println(strings::index("chicken", "ken"))
    fmt::println(strings::index("chicken", "dmr"))
}

export function example_index_func() {
    let f = function(c: character) -> boolean {
        return unicode::is(unicode::han, c)
    }
    fmt::println(strings::index_func("Hello, 世界", f))
    fmt::println(strings::index_func("Hello, world", f))
}

export function example_index_any() {
    fmt::println(strings::index_any("chicken", "aeiouy"))
    fmt::println(strings::index_any("crwth", "aeiouy"))
}

export function example_index_byte() {
    fmt::println(strings::index_byte("golang", 'g'))
    fmt::println(strings::index_byte("gophers", 'h'))
    fmt::println(strings::index_byte("golang", 'x'))
}

export function example_index_rune() {
    fmt::println(strings::index_rune("chicken", 'k'))
    fmt::println(strings::index_rune("chicken", 'd'))
}

export function example_last_index() {
    fmt::println(strings::index("go gopher", "go"))
    fmt::println(strings::last_index("go gopher", "go"))
    fmt::println(strings::last_index("go gopher", "rodent"))
}

export function example_last_index_any() {
    fmt::println(strings::last_index_any("go gopher", "go"))
    fmt::println(strings::last_index_any("go gopher", "rodent"))
    fmt::println(strings::last_index_any("go gopher", "fail"))
}

export function example_last_index_byte() {
    fmt::println(strings::last_index_byte("Hello, world", 'l'))
    fmt::println(strings::last_index_byte("Hello, world", 'o'))
    fmt::println(strings::last_index_byte("Hello, world", 'x'))
}

export function example_last_index_func() {
    fmt::println(strings::last_index_func("go 123", unicode::is_number))
    fmt::println(strings::last_index_func("123 go", unicode::is_number))
    fmt::println(strings::last_index_func("go", unicode::is_number))
}

export function example_join() {
    let s = ["foo", "bar", "baz"]
    fmt::println(strings::join(s, ", "))
}

export function example_repeat() {
    fmt::println("ba" + strings::repeat("na", 2))
}

export function example_replace() {
    fmt::println(strings::replace("oink oink oink", "k", "ky", 2))
    fmt::println(strings::replace("oink oink oink", "oink", "moo", -1))
}

export function example_replace_all() {
    fmt::println(strings::replace_all("oink oink oink", "oink", "moo"))
}

export function example_split() {
    fmt::printf("%q\n", strings::split("a,b,c", ","))
    fmt::printf("%q\n", strings::split("a man a plan a canal panama", "a "))
    fmt::printf("%q\n", strings::split(" xyz ", ""))
    fmt::printf("%q\n", strings::split("", "Bernardo O'Higgins"))
}

export function example_split_n() {
    fmt::printf("%q\n", strings::split_n("a,b,c", ",", 2))
    let z = strings::split_n("a,b,c", ",", 0)
    fmt::printf("%q (nil = %v)\n", z, z == nil)
}

export function example_split_after() {
    fmt::printf("%q\n", strings::split_after("a,b,c", ","))
}

export function example_split_after_n() {
    fmt::printf("%q\n", strings::split_after_n("a,b,c", ",", 2))
}

export function example_title() {
    fmt::println(strings::title("her royal highness"))
    fmt::println(strings::title("loud noises"))
    fmt::println(strings::title("брат"))
}

export function example_to_title() {
    fmt::println(strings::to_title("her royal highness"))
    fmt::println(strings::to_title("loud noises"))
    fmt::println(strings::to_title("брат"))
}

export function example_to_title_special() {
    fmt::println(strings::to_title_special(unicode::turkish_case, "dünyanın ilk borsa yapısı Aizonai kabul edilir"))
}

export function example_map() {
    let rot13 = function(r: character) -> character {
        when {
            r >= 'A' and r <= 'Z' => {
                return 'A' + (r - 'A' + 13) % 26
            }
            r >= 'a' and r <= 'z' => {
                return 'a' + (r - 'a' + 13) % 26
            }
        }
        return r
    }
    fmt::println(strings::map(rot13, "'Twas brillig and the slithy gopher..."))
}

export function example_new_replacer() {
    let mutable r = strings::new_replacer("<", "&lt;", ">", "&gt;")
    fmt::println(r.replace("This is <b>HTML</b>!"))
}

export function example_to_upper() {
    fmt::println(strings::to_upper("Gopher"))
}

export function example_to_upper_special() {
    fmt::println(strings::to_upper_special(unicode::turkish_case, "örnek iş"))
}

export function example_to_lower() {
    fmt::println(strings::to_lower("Gopher"))
}

export function example_to_lower_special() {
    fmt::println(strings::to_lower_special(unicode::turkish_case, "Örnek İş"))
}

export function example_trim() {
    fmt::print(strings::trim("¡¡¡Hello, Gophers!!!", "!¡"))
}

export function example_trim_space() {
    fmt::println(strings::trim_space(" \t\n Hello, Gophers \n\t\r\n"))
}

export function example_trim_prefix() {
    let mutable s = "¡¡¡Hello, Gophers!!!"
    s = strings::trim_prefix(s, "¡¡¡Hello, ")
    s = strings::trim_prefix(s, "¡¡¡Howdy, ")
    fmt::print(s)
}

export function example_trim_suffix() {
    let mutable s = "¡¡¡Hello, Gophers!!!"
    s = strings::trim_suffix(s, ", Gophers!!!")
    s = strings::trim_suffix(s, ", Marmots!!!")
    fmt::print(s)
}

export function example_trim_func() {
    fmt::print(strings::trim_func("¡¡¡Hello, Gophers!!!", function(r: character) -> boolean {
        return not unicode::is_letter(r) and not unicode::is_number(r)
    }))
}

export function example_trim_left() {
    fmt::print(strings::trim_left("¡¡¡Hello, Gophers!!!", "!¡"))
}

export function example_trim_left_func() {
    fmt::print(strings::trim_left_func("¡¡¡Hello, Gophers!!!", function(r: character) -> boolean {
        return not unicode::is_letter(r) and not unicode::is_number(r)
    }))
}

export function example_trim_right() {
    fmt::print(strings::trim_right("¡¡¡Hello, Gophers!!!", "!¡"))
}

export function example_trim_right_func() {
    fmt::print(strings::trim_right_func("¡¡¡Hello, Gophers!!!", function(r: character) -> boolean {
        return not unicode::is_letter(r) and not unicode::is_number(r)
    }))
}

export function example_to_valid_utf8() {
    fmt::printf("%s\n", strings::to_valid_utf8("abc", "\uFFFD"))
    fmt::printf("%s\n", strings::to_valid_utf8("a\xffb\xC0\xAFc\xff", ""))
    fmt::printf("%s\n", strings::to_valid_utf8("\xed\xa0\x80", "abc"))
}

export function example_lines() {
    let text = "Hello\nWorld\nGo Programming\n"
    for line in strings::lines(text) {
        fmt::printf("%q\n", line)
    }
}

export function example_split_seq() {
    let s = "a,b,c,d"
    for part in strings::split_seq(s, ",") {
        fmt::printf("%q\n", part)
    }
}

export function example_split_after_seq() {
    let s = "a,b,c,d"
    for part in strings::split_after_seq(s, ",") {
        fmt::printf("%q\n", part)
    }
}

export function example_fields_seq() {
    let text = "The quick brown fox"
    fmt::println("Split string into fields:")
    for word in strings::fields_seq(text) {
        fmt::printf("%q\n", word)
    }
    let text_with_spaces = "  lots   of   spaces  "
    fmt::println("\nSplit string with multiple spaces:")
    for word in strings::fields_seq(text_with_spaces) {
        fmt::printf("%q\n", word)
    }
}

export function example_fields_func_seq() {
    let text = "The quick brown fox"
    fmt::println("Split on whitespace(similar to FieldsSeq):")
    for word in strings::fields_func_seq(text, unicode::is_space) {
        fmt::printf("%q\n", word)
    }
    let mixed_text = "abc123def456ghi"
    fmt::println("\nSplit on digits:")
    for word in strings::fields_func_seq(mixed_text, unicode::is_digit) {
        fmt::printf("%q\n", word)
    }
}
