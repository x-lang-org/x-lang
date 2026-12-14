// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/example_test.go
module bytes_test

import bytes
import encoding.base64
import fmt
import io
import os
import slices
import strconv
import unicode

export function example_buffer() {
    let mutable b = bytes::Buffer {}
    b.write("Hello " as [byte])
    fmt::fprintf(&b, "world!")
    b.write_to(os::stdout)
}

export function example_buffer_reader() {
    let buf = bytes::new_buffer_string("R29waGVycyBydWxlIQ==")
    let dec = base64::new_decoder(base64::std_encoding, buf)
    io::copy(os::stdout, dec)
}

export function example_buffer_bytes() {
    let mutable buf = bytes::Buffer {}
    buf.write(['h', 'e', 'l', 'l', 'o', ' ', 'w', 'o', 'r', 'l', 'd'])
    os::stdout.write(buf.bytes())
}

export function example_buffer_available_buffer() {
    let mutable buf = bytes::Buffer {}
    {
        let mutable i = 0
        while i < 4 {
            let mutable b = buf.available_buffer()
            b = strconv::append_int(b, i as int64, 10)
            b = b.appending(' ')
            buf.write(b)
            i += 1
        }
    }
    os::stdout.write(buf.bytes())
}

export function example_buffer_cap() {
    let mutable buf1 = bytes::new_buffer(([byte])::with_length(10))
    let mutable buf2 = bytes::new_buffer(([byte])::with_capacity(10))
    fmt::println(buf1.cap())
    fmt::println(buf2.cap())
}

export function example_buffer_grow() {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    let bb = b.bytes()
    b.write("64 bytes or fewer" as [byte])
    fmt::printf("%q", bb[..<b.len()])
}

export function example_buffer_len() {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    b.write("abcde" as [byte])
    fmt::printf("%d", b.len())
}

export function example_buffer_next() {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    b.write("abcde" as [byte])
    fmt::printf("%s\n", b.next(2))
    fmt::printf("%s\n", b.next(2))
    fmt::printf("%s", b.next(2))
}

export function example_buffer_read() {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    b.write("abcde" as [byte])
    let rdbuf = ([byte])::with_length(1)
    let (n, err) = b.read(rdbuf)
    if err != nil {
        panic(err)
    }
    fmt::println(n)
    fmt::println(b.string())
    fmt::println(rdbuf as string)
}

export function example_buffer_read_byte() {
    let mutable b = bytes::Buffer {}
    b.grow(64)
    b.write("abcde" as [byte])
    let (c, err) = b.read_byte()
    if err != nil {
        panic(err)
    }
    fmt::println(c)
    fmt::println(b.string())
}

export function example_clone() {
    let b = "abc" as [byte]
    let mutable clone = bytes::clone(b)
    fmt::printf("%s\n", clone)
    clone[0] = 'd'
    fmt::printf("%s\n", b)
    fmt::printf("%s\n", clone)
}

export function example_compare() {
    let a: [byte] = nil
    let b: [byte] = nil
    if bytes::compare(a, b) < 0 {
    }
    if bytes::compare(a, b) <= 0 {
    }
    if bytes::compare(a, b) > 0 {
    }
    if bytes::compare(a, b) >= 0 {
    }
    if bytes::equal(a, b) {
    }
    if not bytes::equal(a, b) {
    }
}

export function example_compare_search() {
    let needle: [byte] = nil
    let haystack: [[byte]] = nil
    let (_, found) = slices::binary_search_func(haystack, needle, bytes::compare)
    if found {
    }
}

export function example_contains() {
    fmt::println(bytes::contains("seafood" as [byte], "foo" as [byte]))
    fmt::println(bytes::contains("seafood" as [byte], "bar" as [byte]))
    fmt::println(bytes::contains("seafood" as [byte], "" as [byte]))
    fmt::println(bytes::contains("" as [byte], "" as [byte]))
}

export function example_contains_any() {
    fmt::println(bytes::contains_any("I like seafood." as [byte], "fÄo!"))
    fmt::println(bytes::contains_any("I like seafood." as [byte], "去是伟大的."))
    fmt::println(bytes::contains_any("I like seafood." as [byte], ""))
    fmt::println(bytes::contains_any("" as [byte], ""))
}

export function example_contains_rune() {
    fmt::println(bytes::contains_rune("I like seafood." as [byte], 'f'))
    fmt::println(bytes::contains_rune("I like seafood." as [byte], 'ö'))
    fmt::println(bytes::contains_rune("去是伟大的!" as [byte], '大'))
    fmt::println(bytes::contains_rune("去是伟大的!" as [byte], '!'))
    fmt::println(bytes::contains_rune("" as [byte], '@'))
}

export function example_contains_func() {
    let f = function(r: character) -> boolean {
        return r >= 'a' and r <= 'z'
    }
    fmt::println(bytes::contains_func("HELLO" as [byte], f))
    fmt::println(bytes::contains_func("World" as [byte], f))
}

export function example_count() {
    fmt::println(bytes::count("cheese" as [byte], "e" as [byte]))
    fmt::println(bytes::count("five" as [byte], "" as [byte]))
}

export function example_cut() {
    let show = function(s: string, sep: string) {
        let (before, after, found) = bytes::cut(s as [byte], sep as [byte])
        fmt::printf("Cut(%q, %q) = %q, %q, %v\n", s, sep, before, after, found)
    }
    show("Gopher", "Go")
    show("Gopher", "ph")
    show("Gopher", "er")
    show("Gopher", "Badger")
}

export function example_cut_prefix() {
    let show = function(s: string, prefix: string) {
        let (after, found) = bytes::cut_prefix(s as [byte], prefix as [byte])
        fmt::printf("CutPrefix(%q, %q) = %q, %v\n", s, prefix, after, found)
    }
    show("Gopher", "Go")
    show("Gopher", "ph")
}

export function example_cut_suffix() {
    let show = function(s: string, suffix: string) {
        let (before, found) = bytes::cut_suffix(s as [byte], suffix as [byte])
        fmt::printf("CutSuffix(%q, %q) = %q, %v\n", s, suffix, before, found)
    }
    show("Gopher", "Go")
    show("Gopher", "er")
}

export function example_equal() {
    fmt::println(bytes::equal("Go" as [byte], "Go" as [byte]))
    fmt::println(bytes::equal("Go" as [byte], "C++" as [byte]))
}

export function example_equal_fold() {
    fmt::println(bytes::equal_fold("Go" as [byte], "go" as [byte]))
}

export function example_fields() {
    fmt::printf("Fields are: %q", bytes::fields("  foo bar  baz   " as [byte]))
}

export function example_fields_func() {
    let f = function(c: character) -> boolean {
        return not unicode::is_letter(c) and not unicode::is_number(c)
    }
    fmt::printf("Fields are: %q", bytes::fields_func("  foo1;bar2,baz3..." as [byte], f))
}

export function example_has_prefix() {
    fmt::println(bytes::has_prefix("Gopher" as [byte], "Go" as [byte]))
    fmt::println(bytes::has_prefix("Gopher" as [byte], "C" as [byte]))
    fmt::println(bytes::has_prefix("Gopher" as [byte], "" as [byte]))
}

export function example_has_suffix() {
    fmt::println(bytes::has_suffix("Amigo" as [byte], "go" as [byte]))
    fmt::println(bytes::has_suffix("Amigo" as [byte], "O" as [byte]))
    fmt::println(bytes::has_suffix("Amigo" as [byte], "Ami" as [byte]))
    fmt::println(bytes::has_suffix("Amigo" as [byte], "" as [byte]))
}

export function example_index() {
    fmt::println(bytes::index("chicken" as [byte], "ken" as [byte]))
    fmt::println(bytes::index("chicken" as [byte], "dmr" as [byte]))
}

export function example_index_byte() {
    fmt::println(bytes::index_byte("chicken" as [byte], 'k' as byte))
    fmt::println(bytes::index_byte("chicken" as [byte], 'g' as byte))
}

export function example_index_func() {
    let f = function(c: character) -> boolean {
        return unicode::is(unicode::han, c)
    }
    fmt::println(bytes::index_func("Hello, 世界" as [byte], f))
    fmt::println(bytes::index_func("Hello, world" as [byte], f))
}

export function example_index_any() {
    fmt::println(bytes::index_any("chicken" as [byte], "aeiouy"))
    fmt::println(bytes::index_any("crwth" as [byte], "aeiouy"))
}

export function example_index_rune() {
    fmt::println(bytes::index_rune("chicken" as [byte], 'k'))
    fmt::println(bytes::index_rune("chicken" as [byte], 'd'))
}

export function example_join() {
    let s: [[byte]] = ["foo" as [byte], "bar" as [byte], "baz" as [byte]]
    fmt::printf("%s", bytes::join(s, ", " as [byte]))
}

export function example_last_index() {
    fmt::println(bytes::index("go gopher" as [byte], "go" as [byte]))
    fmt::println(bytes::last_index("go gopher" as [byte], "go" as [byte]))
    fmt::println(bytes::last_index("go gopher" as [byte], "rodent" as [byte]))
}

export function example_last_index_any() {
    fmt::println(bytes::last_index_any("go gopher" as [byte], "MüQp"))
    fmt::println(bytes::last_index_any("go 地鼠" as [byte], "地大"))
    fmt::println(bytes::last_index_any("go gopher" as [byte], "z,!."))
}

export function example_last_index_byte() {
    fmt::println(bytes::last_index_byte("go gopher" as [byte], 'g' as byte))
    fmt::println(bytes::last_index_byte("go gopher" as [byte], 'r' as byte))
    fmt::println(bytes::last_index_byte("go gopher" as [byte], 'z' as byte))
}

export function example_last_index_func() {
    fmt::println(bytes::last_index_func("go gopher!" as [byte], unicode::is_letter))
    fmt::println(bytes::last_index_func("go gopher!" as [byte], unicode::is_punct))
    fmt::println(bytes::last_index_func("go gopher!" as [byte], unicode::is_number))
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
    fmt::printf("%s\n", bytes::map(rot13, "'Twas brillig and the slithy gopher..." as [byte]))
}

export function example_reader_len() {
    fmt::println(bytes::new_reader("Hi!" as [byte]).len())
    fmt::println(bytes::new_reader("こんにちは!" as [byte]).len())
}

export function example_repeat() {
    fmt::printf("ba%s", bytes::repeat("na" as [byte], 2))
}

export function example_replace() {
    fmt::printf("%s\n", bytes::replace("oink oink oink" as [byte], "k" as [byte], "ky" as [byte], 2))
    fmt::printf("%s\n", bytes::replace("oink oink oink" as [byte], "oink" as [byte], "moo" as [byte], -1))
}

export function example_replace_all() {
    fmt::printf("%s\n", bytes::replace_all("oink oink oink" as [byte], "oink" as [byte], "moo" as [byte]))
}

export function example_runes() {
    let rs = bytes::runes("go gopher" as [byte])
    for r in rs {
        fmt::printf("%#U\n", r)
    }
}

export function example_split() {
    fmt::printf("%q\n", bytes::split("a,b,c" as [byte], "," as [byte]))
    fmt::printf("%q\n", bytes::split("a man a plan a canal panama" as [byte], "a " as [byte]))
    fmt::printf("%q\n", bytes::split(" xyz " as [byte], "" as [byte]))
    fmt::printf("%q\n", bytes::split("" as [byte], "Bernardo O'Higgins" as [byte]))
}

export function example_split_n() {
    fmt::printf("%q\n", bytes::split_n("a,b,c" as [byte], "," as [byte], 2))
    let z = bytes::split_n("a,b,c" as [byte], "," as [byte], 0)
    fmt::printf("%q (nil = %v)\n", z, z == nil)
}

export function example_split_after() {
    fmt::printf("%q\n", bytes::split_after("a,b,c" as [byte], "," as [byte]))
}

export function example_split_after_n() {
    fmt::printf("%q\n", bytes::split_after_n("a,b,c" as [byte], "," as [byte], 2))
}

export function example_title() {
    fmt::printf("%s", bytes::title("her royal highness" as [byte]))
}

export function example_to_title() {
    fmt::printf("%s\n", bytes::to_title("loud noises" as [byte]))
    fmt::printf("%s\n", bytes::to_title("брат" as [byte]))
}

export function example_to_title_special() {
    let str = "ahoj vývojári golang" as [byte]
    let totitle = bytes::to_title_special(unicode::azeri_case, str)
    fmt::println("Original : " + (str as string))
    fmt::println("ToTitle : " + (totitle as string))
}

export function example_to_valid_utf8() {
    fmt::printf("%s\n", bytes::to_valid_utf8("abc" as [byte], "\uFFFD" as [byte]))
    fmt::printf("%s\n", bytes::to_valid_utf8("a\xffb\xC0\xAFc\xff" as [byte], "" as [byte]))
    fmt::printf("%s\n", bytes::to_valid_utf8("\xed\xa0\x80" as [byte], "abc" as [byte]))
}

export function example_trim() {
    fmt::printf("[%q]", bytes::trim(" !!! Achtung! Achtung! !!! " as [byte], "! "))
}

export function example_trim_func() {
    fmt::println(bytes::trim_func("go-gopher!" as [byte], unicode::is_letter) as string)
    fmt::println(bytes::trim_func("\"go-gopher!\"" as [byte], unicode::is_letter) as string)
    fmt::println(bytes::trim_func("go-gopher!" as [byte], unicode::is_punct) as string)
    fmt::println(bytes::trim_func("1234go-gopher!567" as [byte], unicode::is_number) as string)
}

export function example_trim_left() {
    fmt::print(bytes::trim_left("453gopher8257" as [byte], "0123456789") as string)
}

export function example_trim_left_func() {
    fmt::println(bytes::trim_left_func("go-gopher" as [byte], unicode::is_letter) as string)
    fmt::println(bytes::trim_left_func("go-gopher!" as [byte], unicode::is_punct) as string)
    fmt::println(bytes::trim_left_func("1234go-gopher!567" as [byte], unicode::is_number) as string)
}

export function example_trim_prefix() {
    let mutable b = "Goodbye,, world!" as [byte]
    b = bytes::trim_prefix(b, "Goodbye," as [byte])
    b = bytes::trim_prefix(b, "See ya," as [byte])
    fmt::printf("Hello%s", b)
}

export function example_trim_space() {
    fmt::printf("%s", bytes::trim_space(" \t\n a lone gopher \n\t\r\n" as [byte]))
}

export function example_trim_suffix() {
    let mutable b = "Hello, goodbye, etc!" as [byte]
    b = bytes::trim_suffix(b, "goodbye, etc!" as [byte])
    b = bytes::trim_suffix(b, "gopher" as [byte])
    b = b.extend(bytes::trim_suffix("world!" as [byte], "x!" as [byte]))
    os::stdout.write(b)
}

export function example_trim_right() {
    fmt::print(bytes::trim_right("453gopher8257" as [byte], "0123456789") as string)
}

export function example_trim_right_func() {
    fmt::println(bytes::trim_right_func("go-gopher" as [byte], unicode::is_letter) as string)
    fmt::println(bytes::trim_right_func("go-gopher!" as [byte], unicode::is_punct) as string)
    fmt::println(bytes::trim_right_func("1234go-gopher!567" as [byte], unicode::is_number) as string)
}

export function example_to_lower() {
    fmt::printf("%s", bytes::to_lower("Gopher" as [byte]))
}

export function example_to_lower_special() {
    let str = "AHOJ VÝVOJÁRİ GOLANG" as [byte]
    let totitle = bytes::to_lower_special(unicode::azeri_case, str)
    fmt::println("Original : " + (str as string))
    fmt::println("ToLower : " + (totitle as string))
}

export function example_to_upper() {
    fmt::printf("%s", bytes::to_upper("Gopher" as [byte]))
}

export function example_to_upper_special() {
    let str = "ahoj vývojári golang" as [byte]
    let totitle = bytes::to_upper_special(unicode::azeri_case, str)
    fmt::println("Original : " + (str as string))
    fmt::println("ToUpper : " + (totitle as string))
}

export function example_lines() {
    let text = "Hello\nWorld\nGo Programming\n" as [byte]
    for line in bytes::lines(text) {
        fmt::printf("%q\n", line)
    }
}

export function example_split_seq() {
    let s = "a,b,c,d" as [byte]
    for part in bytes::split_seq(s, "," as [byte]) {
        fmt::printf("%q\n", part)
    }
}

export function example_split_after_seq() {
    let s = "a,b,c,d" as [byte]
    for part in bytes::split_after_seq(s, "," as [byte]) {
        fmt::printf("%q\n", part)
    }
}

export function example_fields_seq() {
    let text = "The quick brown fox" as [byte]
    fmt::println("Split byte slice into fields:")
    for word in bytes::fields_seq(text) {
        fmt::printf("%q\n", word)
    }
    let text_with_spaces = "  lots   of   spaces  " as [byte]
    fmt::println("\nSplit byte slice with multiple spaces:")
    for word in bytes::fields_seq(text_with_spaces) {
        fmt::printf("%q\n", word)
    }
}

export function example_fields_func_seq() {
    let text = "The quick brown fox" as [byte]
    fmt::println("Split on whitespace(similar to FieldsSeq):")
    for word in bytes::fields_func_seq(text, unicode::is_space) {
        fmt::printf("%q\n", word)
    }
    let mixed_text = "abc123def456ghi" as [byte]
    fmt::println("\nSplit on digits:")
    for word in bytes::fields_func_seq(mixed_text, unicode::is_digit) {
        fmt::printf("%q\n", word)
    }
}
