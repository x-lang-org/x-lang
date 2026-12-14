// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strconv/example_test.go
module strconv_test

import fmt
import log
import strconv

export function example_append_bool() {
    let mutable b = "bool:" as [byte]
    b = strconv::append_bool(b, true)
    fmt::println(b as string)
}

export function example_append_float() {
    let mutable b32 = "float32:" as [byte]
    b32 = strconv::append_float(b32, 3.1415926535, 'E', -1, 32)
    fmt::println(b32 as string)
    let mutable b64 = "float64:" as [byte]
    b64 = strconv::append_float(b64, 3.1415926535, 'E', -1, 64)
    fmt::println(b64 as string)
}

export function example_append_int() {
    let mutable b10 = "int (base 10):" as [byte]
    b10 = strconv::append_int(b10, -42, 10)
    fmt::println(b10 as string)
    let mutable b16 = "int (base 16):" as [byte]
    b16 = strconv::append_int(b16, -42, 16)
    fmt::println(b16 as string)
}

export function example_append_quote() {
    let mutable b = "quote:" as [byte]
    b = strconv::append_quote(b, "\"Fran & Freddie's Diner\"")
    fmt::println(b as string)
}

export function example_append_quote_rune() {
    let mutable b = "rune:" as [byte]
    b = strconv::append_quote_rune(b, '☺')
    fmt::println(b as string)
}

export function example_append_quote_rune_to_ascii() {
    let mutable b = "rune (ascii):" as [byte]
    b = strconv::append_quote_rune_to_ascii(b, '☺')
    fmt::println(b as string)
}

export function example_append_quote_to_ascii() {
    let mutable b = "quote (ascii):" as [byte]
    b = strconv::append_quote_to_ascii(b, "\"Fran & Freddie's Diner\"")
    fmt::println(b as string)
}

export function example_append_uint() {
    let mutable b10 = "uint (base 10):" as [byte]
    b10 = strconv::append_uint(b10, 42, 10)
    fmt::println(b10 as string)
    let mutable b16 = "uint (base 16):" as [byte]
    b16 = strconv::append_uint(b16, 42, 16)
    fmt::println(b16 as string)
}

export function example_atoi() {
    let v = "10"
    {
        let (s, err) = strconv::atoi(v)
        if err == nil {
            fmt::printf("%T, %v", s, s)
        }
    }
}

export function example_can_backquote() {
    fmt::println(strconv::can_backquote("Fran & Freddie's Diner ☺"))
    fmt::println(strconv::can_backquote("`can't backquote this`"))
}

export function example_format_bool() {
    let v = true
    let s = strconv::format_bool(v)
    fmt::printf("%T, %v\n", s, s)
}

export function example_format_float() {
    let v = 3.1415926535
    let s32 = strconv::format_float(v, 'E', -1, 32)
    fmt::printf("%T, %v\n", s32, s32)
    let s64 = strconv::format_float(v, 'E', -1, 64)
    fmt::printf("%T, %v\n", s64, s64)
    let fmt64 = strconv::format_float(v, 'g', -1, 64)
    fmt::printf("%T, %v\n", fmt64, fmt64)
}

export function example_format_int() {
    let v = (-42) as int64
    let s10 = strconv::format_int(v, 10)
    fmt::printf("%T, %v\n", s10, s10)
    let s16 = strconv::format_int(v, 16)
    fmt::printf("%T, %v\n", s16, s16)
}

export function example_format_uint() {
    let v = 42 as uint64
    let s10 = strconv::format_uint(v, 10)
    fmt::printf("%T, %v\n", s10, s10)
    let s16 = strconv::format_uint(v, 16)
    fmt::printf("%T, %v\n", s16, s16)
}

export function example_is_graphic() {
    let shamrock = strconv::is_graphic('☘')
    fmt::println(shamrock)
    let a = strconv::is_graphic('a')
    fmt::println(a)
    let bel = strconv::is_graphic('\007')
    fmt::println(bel)
}

export function example_is_print() {
    let c = strconv::is_print('\u263a')
    fmt::println(c)
    let bel = strconv::is_print('\007')
    fmt::println(bel)
}

export function example_itoa() {
    let i = 10
    let s = strconv::itoa(i)
    fmt::printf("%T, %v\n", s, s)
}

export function example_parse_bool() {
    let v = "true"
    {
        let (s, err) = strconv::parse_bool(v)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
}

export function example_parse_float() {
    let v = "3.1415926535"
    {
        let (s, err) = strconv::parse_float(v, 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float(v, 64)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("NaN", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("nan", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("inf", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("+Inf", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("-Inf", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("-0", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_float("+0", 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
}

export function example_parse_int() {
    let v32 = "-354634382"
    {
        let (s, err) = strconv::parse_int(v32, 10, 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_int(v32, 16, 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    let v64 = "-3546343826724305832"
    {
        let (s, err) = strconv::parse_int(v64, 10, 64)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_int(v64, 16, 64)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
}

export function example_parse_uint() {
    let v = "42"
    {
        let (s, err) = strconv::parse_uint(v, 10, 32)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
    {
        let (s, err) = strconv::parse_uint(v, 10, 64)
        if err == nil {
            fmt::printf("%T, %v\n", s, s)
        }
    }
}

export function example_quote() {
    let s = strconv::quote("\"Fran & Freddie's Diner\t☺\"")
    fmt::println(s)
}

export function example_quote_rune() {
    let s = strconv::quote_rune('☺')
    fmt::println(s)
}

export function example_quote_rune_to_ascii() {
    let s = strconv::quote_rune_to_ascii('☺')
    fmt::println(s)
}

export function example_quote_rune_to_graphic() {
    let mutable s = strconv::quote_rune_to_graphic('☺')
    fmt::println(s)
    s = strconv::quote_rune_to_graphic('\u263a')
    fmt::println(s)
    s = strconv::quote_rune_to_graphic('\u000a')
    fmt::println(s)
    s = strconv::quote_rune_to_graphic('	')
    fmt::println(s)
}

export function example_quote_to_ascii() {
    let s = strconv::quote_to_ascii("\"Fran & Freddie's Diner\t☺\"")
    fmt::println(s)
}

export function example_quote_to_graphic() {
    let mutable s = strconv::quote_to_graphic("☺")
    fmt::println(s)
    s = strconv::quote_to_graphic("This is a \u263a	\u000a")
    fmt::println(s)
    s = strconv::quote_to_graphic("\" This is a ☺ \\n \"")
    fmt::println(s)
}

export function example_quoted_prefix() {
    let (mutable s, mutable err) = strconv::quoted_prefix("not a quoted string")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::quoted_prefix("\"double-quoted string\" with trailing text")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::quoted_prefix("`or backquoted` with more trailing text")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::quoted_prefix("'\u263a' is also okay")
    fmt::printf("%q, %v\n", s, err)
}

export function example_unquote() {
    let (mutable s, mutable err) = strconv::unquote("You can't unquote a string without quotes")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::unquote("\"The string must be either double-quoted\"")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::unquote("`or backquoted.`")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::unquote("'\u263a'")
    fmt::printf("%q, %v\n", s, err)
    (s, err) = strconv::unquote("'\u2639\u2639'")
    fmt::printf("%q, %v\n", s, err)
}

export function example_unquote_char() {
    let (v, mb, t, err) = strconv::unquote_char("\\\"Fran & Freddie's Diner\\\"", '"')
    if err != nil {
        log::fatal(err)
    }
    fmt::println("value:", v as string)
    fmt::println("multibyte:", mb)
    fmt::println("tail:", t)
}

export function example_num_error() {
    let str = "Not a number"
    {
        let (_, err) = strconv::parse_float(str, 64)
        if err != nil {
            let e = assert_as<&strconv::NumError>(err)
            fmt::println("Func:", e.func)
            fmt::println("Num:", e.num)
            fmt::println("Err:", e.err)
            fmt::println(err)
        }
    }
}
