// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/example_test.go
module unicode_test

import fmt
import unicode

// Functions starting with "Is" can be used to inspect which table of range a
// character belongs to. Note that characters may fit into more than one range.
export function example_is() {
    // constant with mixed type characters
    const MIXED = "\b5Ὂg̀9! ℃ᾭG"
    for c in MIXED {
        fmt::printf("For %q:\n", c)
        if unicode::is_control(c) {
            fmt::println("\tis control rune")
        }
        if unicode::is_digit(c) {
            fmt::println("\tis digit rune")
        }
        if unicode::is_graphic(c) {
            fmt::println("\tis graphic rune")
        }
        if unicode::is_letter(c) {
            fmt::println("\tis letter rune")
        }
        if unicode::is_lower(c) {
            fmt::println("\tis lower case rune")
        }
        if unicode::is_mark(c) {
            fmt::println("\tis mark rune")
        }
        if unicode::is_number(c) {
            fmt::println("\tis number rune")
        }
        if unicode::is_print(c) {
            fmt::println("\tis printable rune")
        }
        if not unicode::is_print(c) {
            fmt::println("\tis not printable rune")
        }
        if unicode::is_punct(c) {
            fmt::println("\tis punct rune")
        }
        if unicode::is_space(c) {
            fmt::println("\tis space rune")
        }
        if unicode::is_symbol(c) {
            fmt::println("\tis symbol rune")
        }
        if unicode::is_title(c) {
            fmt::println("\tis title case rune")
        }
        if unicode::is_upper(c) {
            fmt::println("\tis upper case rune")
        }
    }
}

export function example_simple_fold() {
    fmt::printf("%#U\n", unicode::simple_fold('A'))
    fmt::printf("%#U\n", unicode::simple_fold('a'))
    fmt::printf("%#U\n", unicode::simple_fold('K'))
    fmt::printf("%#U\n", unicode::simple_fold('k'))
    fmt::printf("%#U\n", unicode::simple_fold('\u212A'))
    fmt::printf("%#U\n", unicode::simple_fold('1'))
}

export function example_to() {
    const LC_G = 'g'
    fmt::printf("%#U\n", unicode::to(unicode::UPPER_CASE, LC_G))
    fmt::printf("%#U\n", unicode::to(unicode::LOWER_CASE, LC_G))
    fmt::printf("%#U\n", unicode::to(unicode::TITLE_CASE, LC_G))
    const UC_G = 'G'
    fmt::printf("%#U\n", unicode::to(unicode::UPPER_CASE, UC_G))
    fmt::printf("%#U\n", unicode::to(unicode::LOWER_CASE, UC_G))
    fmt::printf("%#U\n", unicode::to(unicode::TITLE_CASE, UC_G))
}

export function example_to_lower() {
    const UC_G = 'G'
    fmt::printf("%#U\n", unicode::to_lower(UC_G))
}

export function example_to_title() {
    const UC_G = 'g'
    fmt::printf("%#U\n", unicode::to_title(UC_G))
}

export function example_to_upper() {
    const UC_G = 'g'
    fmt::printf("%#U\n", unicode::to_upper(UC_G))
}

export function example_special_case() {
    let t = unicode::turkish_case
    const LCI = 'i'
    fmt::printf("%#U\n", t.to_lower(LCI))
    fmt::printf("%#U\n", t.to_title(LCI))
    fmt::printf("%#U\n", t.to_upper(LCI))
    const UCI = 'İ'
    fmt::printf("%#U\n", t.to_lower(UCI))
    fmt::printf("%#U\n", t.to_title(UCI))
    fmt::printf("%#U\n", t.to_upper(UCI))
}

export function example_is_digit() {
    fmt::printf("%t\n", unicode::is_digit('৩'))
    fmt::printf("%t\n", unicode::is_digit('A'))
}

export function example_is_number() {
    fmt::printf("%t\n", unicode::is_number('Ⅷ'))
    fmt::printf("%t\n", unicode::is_number('A'))
}

export function example_is_letter() {
    fmt::printf("%t\n", unicode::is_letter('A'))
    fmt::printf("%t\n", unicode::is_letter('7'))
}

export function example_is_lower() {
    fmt::printf("%t\n", unicode::is_lower('a'))
    fmt::printf("%t\n", unicode::is_lower('A'))
}

export function example_is_upper() {
    fmt::printf("%t\n", unicode::is_upper('A'))
    fmt::printf("%t\n", unicode::is_upper('a'))
}

export function example_is_title() {
    fmt::printf("%t\n", unicode::is_title('ǅ'))
    fmt::printf("%t\n", unicode::is_title('a'))
}

export function example_is_space() {
    fmt::printf("%t\n", unicode::is_space(' '))
    fmt::printf("%t\n", unicode::is_space('\n'))
    fmt::printf("%t\n", unicode::is_space('\t'))
    fmt::printf("%t\n", unicode::is_space('a'))
}
