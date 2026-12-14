// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/format_test.go
module time_test

import bytes
import fmt
import math
import strconv
import strings
import testing
import testing.quick
import time as .
import unsafe as _

//go:linkname next_std_chunk_tests time.nextStdChunkTests
let next_std_chunk_tests = [
    "(2006)-(01)-(02)T(15):(04):(05)(Z07:00)", "(2006)-(01)-(02) (002) (15):(04):(05)",
    "(2006)-(01) (002) (15):(04):(05)", "(2006)-(002) (15):(04):(05)",
    "(2006)(002)(01) (15):(04):(05)", "(2006)(002)(04) (15):(04):(05)"
]

//go:linkname test_next_std_chunk time.TestNextStdChunk
export function test_next_std_chunk(mutable t: &testing::T) {
    let mark_chunks = function(format: string) -> string {
        let mutable out = ""
        {
            let mutable s = format
            while s != "" {
                let (prefix, std, suffix) = next_std_chunk(s)
                out += prefix
                if std > 0 {
                    out += "(" + std_chunk_names[std] + ")"
                }
                s = suffix
            }
        }
        return out
    }
    let no_parens = function(r: character) -> character {
        if r == '(' or r == ')' {
            return -1
        }
        return r
    }
    for marked in next_std_chunk_tests {
        let format = strings::map(no_parens, marked)
        let out = mark_chunks(format)
        if out != marked {
            t.errorf("nextStdChunk parses %q as %q, want %q", format, out, marked)
        }
    }
}

export struct TimeFormatTest {
    time: Time,
    formatted_value: string,
}

//go:linkname rfc3339_formats time.rfc3339Formats
let rfc3339_formats: [TimeFormatTest] = [TimeFormatTest { time: date(2008, 9, 17, 20, 4, 26, 0, utc), formatted_value: "2008-09-17T20:04:26Z" }, TimeFormatTest { time: date(1994, 9, 17, 20, 4, 26, 0, fixed_zone("EST", -18000)), formatted_value: "1994-09-17T20:04:26-05:00" }, TimeFormatTest { time: date(2000, 12, 26, 1, 15, 6, 0, fixed_zone("OTO", 15600)), formatted_value: "2000-12-26T01:15:06+04:20" }]

//go:linkname test_rfc3339_conversion time.TestRFC3339Conversion
export function test_rfc3339_conversion(mutable t: &testing::T) {
    for f in rfc3339_formats {
        if f.time.format(RFC3339) != f.formatted_value {
            t.error("RFC3339:")
            t.errorf("  want=%+v", f.formatted_value)
            t.errorf("  have=%+v", f.time.format(RFC3339))
        }
    }
}

//go:linkname test_append_int time.TestAppendInt
export function test_append_int(mutable t: &testing::T) {
    let tests: [struct { in: integer, width: integer, want: string }] = [
        struct { in: integer, width: integer, want: string } { in: 0, width: 0, want: "0" },
        struct { in: integer, width: integer, want: string } { in: 0, width: 1, want: "0" },
        struct { in: integer, width: integer, want: string } { in: 0, width: 2, want: "00" },
        struct { in: integer, width: integer, want: string } { in: 0, width: 3, want: "000" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 0, want: "1" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 1, want: "1" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 2, want: "01" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 3, want: "001" },
        struct { in: integer, width: integer, want: string } { in: -1, width: 0, want: "-1" },
        struct { in: integer, width: integer, want: string } { in: -1, width: 1, want: "-1" },
        struct { in: integer, width: integer, want: string } { in: -1, width: 2, want: "-01" },
        struct { in: integer, width: integer, want: string } { in: -1, width: 3, want: "-001" },
        struct { in: integer, width: integer, want: string } { in: 99, width: 2, want: "99" },
        struct { in: integer, width: integer, want: string } { in: 100, width: 2, want: "100" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 4, want: "0001" },
        struct { in: integer, width: integer, want: string } { in: 12, width: 4, want: "0012" },
        struct { in: integer, width: integer, want: string } { in: 123, width: 4, want: "0123" },
        struct { in: integer, width: integer, want: string } { in: 1234, width: 4, want: "1234" },
        struct { in: integer, width: integer, want: string } { in: 12345, width: 4, want: "12345" },
        struct { in: integer, width: integer, want: string } { in: 1, width: 5, want: "00001" },
        struct { in: integer, width: integer, want: string } { in: 12, width: 5, want: "00012" },
        struct { in: integer, width: integer, want: string } { in: 123, width: 5, want: "00123" },
        struct { in: integer, width: integer, want: string } { in: 1234, width: 5, want: "01234" },
        struct { in: integer, width: integer, want: string } { in: 12345, width: 5, want: "12345" },
        struct { in: integer, width: integer, want: string } { in: 123456, width: 5, want: "123456" },
        struct { in: integer, width: integer, want: string } { in: 0, width: 9, want: "000000000" },
        struct { in: integer, width: integer, want: string } { in: 123, width: 9, want: "000000123" },
        struct { in: integer, width: integer, want: string } { in: 123456, width: 9, want: "000123456" },
        struct { in: integer, width: integer, want: string } { in: 123456789, width: 9, want: "123456789" }
    ]
    let mutable got: [byte] = nil
    for tt in tests {
        got = append_int(got[..<0], tt.in, tt.width)
        if got as string != tt.want {
            t.errorf("appendInt(%d, %d) = %s, want %s", tt.in, tt.width, got, tt.want)
        }
    }
}

export struct FormatTest {
    name: string,
    format: string,
    result: string,
}

//go:linkname format_tests time.formatTests
let format_tests: [FormatTest] = [
    FormatTest { name: "ANSIC", format: ANSIC, result: "Wed Feb  4 21:00:57 2009" },
    FormatTest { name: "UnixDate", format: UNIX_DATE, result: "Wed Feb  4 21:00:57 PST 2009" },
    FormatTest { name: "RubyDate", format: RUBY_DATE, result: "Wed Feb 04 21:00:57 -0800 2009" },
    FormatTest { name: "RFC822", format: RFC822, result: "04 Feb 09 21:00 PST" },
    FormatTest { name: "RFC850", format: RFC850, result: "Wednesday, 04-Feb-09 21:00:57 PST" },
    FormatTest { name: "RFC1123", format: RFC1123, result: "Wed, 04 Feb 2009 21:00:57 PST" },
    FormatTest { name: "RFC1123Z", format: RFC1123_Z, result: "Wed, 04 Feb 2009 21:00:57 -0800" },
    FormatTest { name: "RFC3339", format: RFC3339, result: "2009-02-04T21:00:57-08:00" },
    FormatTest { name: "RFC3339Nano", format: RFC3339_NANO, result: "2009-02-04T21:00:57.0123456-08:00" },
    FormatTest { name: "Kitchen", format: KITCHEN, result: "9:00PM" },
    FormatTest { name: "am/pm", format: "3pm", result: "9pm" },
    FormatTest { name: "AM/PM", format: "3PM", result: "9PM" },
    FormatTest { name: "two-digit year", format: "06 01 02", result: "09 02 04" },
    FormatTest { name: "Janet", format: "Hi Janet, the Month is January", result: "Hi Janet, the Month is February" },
    FormatTest { name: "Stamp", format: STAMP, result: "Feb  4 21:00:57" },
    FormatTest { name: "StampMilli", format: STAMP_MILLI, result: "Feb  4 21:00:57.012" },
    FormatTest { name: "StampMicro", format: STAMP_MICRO, result: "Feb  4 21:00:57.012345" },
    FormatTest { name: "StampNano", format: STAMP_NANO, result: "Feb  4 21:00:57.012345600" },
    FormatTest { name: "DateTime", format: DATE_TIME, result: "2009-02-04 21:00:57" },
    FormatTest { name: "DateOnly", format: DATE_ONLY, result: "2009-02-04" },
    FormatTest { name: "TimeOnly", format: TIME_ONLY, result: "21:00:57" },
    FormatTest { name: "YearDay", format: "Jan  2 002 __2 2", result: "Feb  4 035  35 4" },
    FormatTest { name: "Year", format: "2006 6 06 _6 __6 ___6", result: "2009 6 09 _6 __6 ___6" },
    FormatTest { name: "Month", format: "Jan January 1 01 _1", result: "Feb February 2 02 _2" },
    FormatTest { name: "DayOfMonth", format: "2 02 _2 __2", result: "4 04  4  35" },
    FormatTest { name: "DayOfWeek", format: "Mon Monday", result: "Wed Wednesday" },
    FormatTest { name: "Hour", format: "15 3 03 _3", result: "21 9 09 _9" },
    FormatTest { name: "Minute", format: "4 04 _4", result: "0 00 _0" },
    FormatTest { name: "Second", format: "5 05 _5", result: "57 57 _57" }
]

//go:linkname test_format time.TestFormat
export function test_format(mutable t: &testing::T) {
    let time = unix(0, 1233810057012345600)
    for test in format_tests {
        let result = time.format(test.format)
        if result != test.result {
            t.errorf("%s expected %q got %q", test.name, test.result, result)
        }
    }
}

//go:linkname go_string_tests time.goStringTests
let go_string_tests: [struct { in: Time, want: string }] = [struct { in: time::Time, want: string } { in: date(2009, FEBRUARY, 5, 5, 0, 57, 12345600, utc), want: "time.Date(2009, time.February, 5, 5, 0, 57, 12345600, time.UTC)" }, struct { in: time::Time, want: string } { in: date(2009, FEBRUARY, 5, 5, 0, 57, 12345600, local), want: "time.Date(2009, time.February, 5, 5, 0, 57, 12345600, time.Local)" }, struct { in: time::Time, want: string } { in: date(2009, FEBRUARY, 5, 5, 0, 57, 12345600, fixed_zone("Europe/Berlin", 3 * 60 * 60)), want: "time.Date(2009, time.February, 5, 5, 0, 57, 12345600, time.Location(\"Europe/Berlin\"))" }, struct { in: time::Time, want: string } { in: date(2009, FEBRUARY, 5, 5, 0, 57, 12345600, fixed_zone("Non-ASCII character ⏰", 3 * 60 * 60)), want: "time.Date(2009, time.February, 5, 5, 0, 57, 12345600, time.Location(\"Non-ASCII character \\xe2\\x8f\\xb0\"))" }]

//go:linkname test_go_string time.TestGoString
export function test_go_string(mutable t: &testing::T) {
    for tt in go_string_tests {
        if tt.in.go_string() != tt.want {
            t.errorf("GoString (%q): got %q want %q", tt.in, tt.in.go_string(), tt.want)
        }
    }
}

//go:linkname test_format_single_digits time.TestFormatSingleDigits
// issue 12440.
export function test_format_single_digits(mutable t: &testing::T) {
    let time = date(2001, 2, 3, 4, 5, 6, 700000000, utc)
    let test = FormatTest { name: "single digit format", format: "3:4:5", result: "4:5:6" }
    let result = time.format(test.format)
    if result != test.result {
        t.errorf("%s expected %q got %q", test.name, test.result, result)
    }
}

//go:linkname test_format_short_year time.TestFormatShortYear
export function test_format_short_year(mutable t: &testing::T) {
    let years = [
        -100001, -100000, -99999, -10001, -10000, -9999, -1001, -1000, -999, -101, -100, -99, -11,
        -10, -9, -1, 0, 1, 9, 10, 11, 99, 100, 101, 999, 1000, 1001, 9999, 10000, 10001, 99999,
        100000, 100001
    ]
    for y in years {
        let time = date(y, JANUARY, 1, 0, 0, 0, 0, utc)
        let result = time.format("2006.01.02")
        let mutable want: string = ""
        if y < 0 {
            want = fmt::sprintf("-%04d.%02d.%02d", -y, 1, 1)
        } else {
            want = fmt::sprintf("%04d.%02d.%02d", y, 1, 1)
        }
        if result != want {
            t.errorf("(jan 1 %d).Format(\"2006.01.02\") = %q, want %q", y, result, want)
        }
    }
}

export struct ParseTest {
    name: string,
    format: string,
    value: string,
    has_tz: boolean,
    has_wd: boolean,
    year_sign: integer,
    frac_digits: integer,
}

//go:linkname parse_tests time.parseTests
let parse_tests: [ParseTest] = [ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "Thu Feb  4 21:00:57 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "UnixDate",
    format: UNIX_DATE,
    value: "Thu Feb  4 21:00:57 PST 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57 -0800 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RFC850",
    format: RFC850,
    value: "Thursday, 04-Feb-10 21:00:57 PST",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RFC1123",
    format: RFC1123,
    value: "Thu, 04 Feb 2010 21:00:57 PST",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RFC1123",
    format: RFC1123,
    value: "Thu, 04 Feb 2010 22:00:57 PDT",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RFC1123Z",
    format: RFC1123_Z,
    value: "Thu, 04 Feb 2010 21:00:57 -0800",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RFC3339",
    format: RFC3339,
    value: "2010-02-04T21:00:57-08:00",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "custom: \"2006-01-02 15:04:05-07\"",
    format: "2006-01-02 15:04:05-07",
    value: "2010-02-04 21:00:57-08",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "Thu Feb  4 21:00:57.0 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 1,
}, ParseTest {
    name: "UnixDate",
    format: UNIX_DATE,
    value: "Thu Feb  4 21:00:57.01 PST 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 2,
}, ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57.012 -0800 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 3,
}, ParseTest {
    name: "RFC850",
    format: RFC850,
    value: "Thursday, 04-Feb-10 21:00:57.0123 PST",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 4,
}, ParseTest {
    name: "RFC1123",
    format: RFC1123,
    value: "Thu, 04 Feb 2010 21:00:57.01234 PST",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 5,
}, ParseTest {
    name: "RFC1123Z",
    format: RFC1123_Z,
    value: "Thu, 04 Feb 2010 21:00:57.01234 -0800",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 5,
}, ParseTest {
    name: "RFC3339",
    format: RFC3339,
    value: "2010-02-04T21:00:57.012345678-08:00",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "custom: \"2006-01-02 15:04:05\"",
    format: "2006-01-02 15:04:05",
    value: "2010-02-04 21:00:57.0",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "Thu Feb 4 21:00:57 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "Thu      Feb     4     21:00:57     2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "THU FEB 4 21:00:57 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "ANSIC",
    format: ANSIC,
    value: "thu feb 4 21:00:57 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "millisecond:: dot separator",
    format: "Mon Jan _2 15:04:05.000 2006",
    value: "Thu Feb  4 21:00:57.012 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 3,
}, ParseTest {
    name: "microsecond:: dot separator",
    format: "Mon Jan _2 15:04:05.000000 2006",
    value: "Thu Feb  4 21:00:57.012345 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 6,
}, ParseTest {
    name: "nanosecond:: dot separator",
    format: "Mon Jan _2 15:04:05.000000000 2006",
    value: "Thu Feb  4 21:00:57.012345678 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "millisecond:: comma separator",
    format: "Mon Jan _2 15:04:05,000 2006",
    value: "Thu Feb  4 21:00:57.012 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 3,
}, ParseTest {
    name: "microsecond:: comma separator",
    format: "Mon Jan _2 15:04:05,000000 2006",
    value: "Thu Feb  4 21:00:57.012345 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 6,
}, ParseTest {
    name: "nanosecond:: comma separator",
    format: "Mon Jan _2 15:04:05,000000000 2006",
    value: "Thu Feb  4 21:00:57.012345678 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "zero1",
    format: "2006.01.02.15.04.05.0",
    value: "2010.02.04.21.00.57.0",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 1,
}, ParseTest {
    name: "zero2",
    format: "2006.01.02.15.04.05.00",
    value: "2010.02.04.21.00.57.01",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 2,
}, ParseTest {
    name: "Janet",
    format: "Hi Janet, the Month is January: Jan _2 15:04:05 2006",
    value: "Hi Janet, the Month is February: Feb  4 21:00:57 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "GMT-8",
    format: UNIX_DATE,
    value: "Fri Feb  5 05:00:57 GMT-8 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.9999 -0700 MST",
    value: "2010-02-04 21:00:57 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.999999999 -0700 MST",
    value: "2010-02-04 21:00:57 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.9999 -0700 MST",
    value: "2010-02-04 21:00:57.0123 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.999999999 -0700 MST",
    value: "2010-02-04 21:00:57.0123 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.9999 -0700 MST",
    value: "2010-02-04 21:00:57.012345678 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05.999999999 -0700 MST",
    value: "2010-02-04 21:00:57.012345678 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,9999 -0700 MST",
    value: "2010-02-04 21:00:57 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,999999999 -0700 MST",
    value: "2010-02-04 21:00:57 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,9999 -0700 MST",
    value: "2010-02-04 21:00:57.0123 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,999999999 -0700 MST",
    value: "2010-02-04 21:00:57.0123 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,9999 -0700 MST",
    value: "2010-02-04 21:00:57.012345678 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "2006-01-02 15:04:05,999999999 -0700 MST",
    value: "2010-02-04 21:00:57.012345678 -0800 PST",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: STAMP_NANO,
    value: "Feb  4 21:00:57.012345678",
    has_tz: false,
    has_wd: false,
    year_sign: -1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "Jan _2 15:04:05.999",
    value: "Feb  4 21:00:57.012300000",
    has_tz: false,
    has_wd: false,
    year_sign: -1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "Jan _2 15:04:05.999",
    value: "Feb  4 21:00:57.012345678",
    has_tz: false,
    has_wd: false,
    year_sign: -1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "Jan _2 15:04:05.999999999",
    value: "Feb  4 21:00:57.0123",
    has_tz: false,
    has_wd: false,
    year_sign: -1,
    frac_digits: 4,
}, ParseTest {
    name: "",
    format: "Jan _2 15:04:05.999999999",
    value: "Feb  4 21:00:57.012345678",
    has_tz: false,
    has_wd: false,
    year_sign: -1,
    frac_digits: 9,
}, ParseTest {
    name: "",
    format: "2006-01-02 002 15:04:05",
    value: "2010-02-04 035 21:00:57",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01 002 15:04:05",
    value: "2010-02 035 21:00:57",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-002 15:04:05",
    value: "2010-035 21:00:57",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "200600201 15:04:05",
    value: "201003502 21:00:57",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "200600204 15:04:05",
    value: "201003504 21:00:57",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07",
    value: "2010-02-04T21:00:57Z",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07",
    value: "2010-02-04T21:00:57+08",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07",
    value: "2010-02-04T21:00:57-08",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z0700",
    value: "2010-02-04T21:00:57Z",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z0700",
    value: "2010-02-04T21:00:57+0800",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z0700",
    value: "2010-02-04T21:00:57-0800",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00",
    value: "2010-02-04T21:00:57Z",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00",
    value: "2010-02-04T21:00:57+08:00",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00",
    value: "2010-02-04T21:00:57-08:00",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z070000",
    value: "2010-02-04T21:00:57Z",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z070000",
    value: "2010-02-04T21:00:57+080000",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z070000",
    value: "2010-02-04T21:00:57-080000",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00:00",
    value: "2010-02-04T21:00:57Z",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00:00",
    value: "2010-02-04T21:00:57+08:00:00",
    has_tz: false,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "",
    format: "2006-01-02T15:04:05Z07:00:00",
    value: "2010-02-04T21:00:57-08:00:00",
    has_tz: true,
    has_wd: false,
    year_sign: 1,
    frac_digits: 0,
}]

//go:linkname test_parse time.TestParse
export function test_parse(mutable t: &testing::T) {
    for test in parse_tests {
        let (time, err) = parse(test.format, test.value)
        if err != nil {
            t.errorf("%s error: %v", test.name, err)
        } else {
            check_time(time, &test, t)
        }
    }
}

//go:linkname day_out_of_range_tests time.dayOutOfRangeTests
// All parsed with ANSIC.
let day_out_of_range_tests: [struct { date: string, ok: boolean }] = [
    struct { date: string, ok: boolean } { date: "Thu Jan 99 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Jan 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Jan 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Feb 28 21:00:57 2012", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Feb 29 21:00:57 2012", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Feb 29 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Mar 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Mar 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Apr 30 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Apr 31 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu May 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu May 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Jun 30 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Jun 31 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Jul 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Jul 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Aug 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Aug 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Sep 30 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Sep 31 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Oct 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Oct 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Nov 30 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Nov 31 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Dec 31 21:00:57 2010", ok: true },
    struct { date: string, ok: boolean } { date: "Thu Dec 32 21:00:57 2010", ok: false },
    struct { date: string, ok: boolean } { date: "Thu Dec 00 21:00:57 2010", ok: false }
]

//go:linkname test_parse_day_out_of_range time.TestParseDayOutOfRange
export function test_parse_day_out_of_range(mutable t: &testing::T) {
    for test in day_out_of_range_tests {
        let (_, err) = parse(ANSIC, test.date)
        when {
            test.ok and err == nil => {
            }
            not test.ok and err != nil => {
                if not strings::contains(err.error(), "day out of range") {
                    t.errorf("%q: expected 'day' error, got %v", test.date, err)
                }
            }
            test.ok and err != nil => {
                t.errorf("%q: unexpected error: %v", test.date, err)
            }
            not test.ok and err == nil => {
                t.errorf("%q: expected 'day' error, got none", test.date)
            }
        }
    }
}

//go:linkname test_parse_in_location time.TestParseInLocation
// test_parse_in_location checks that the Parse and ParseInLocation
// functions do not get confused by the fact that AST (Arabia Standard
// Time) and AST (Atlantic Standard Time) are different time zones,
// even though they have the same abbreviation.
// ICANN has been slowly phasing out invented abbreviation in favor of
// numeric time zones (for example, the Asia/Baghdad time zone
// abbreviation got changed from AST to +03 in the 2017a tzdata
// release); but we still want to make sure that the time package does
// not get confused on systems with slightly older tzdata packages.
export function test_parse_in_location(mutable t: &testing::T) {
    let (baghdad, mutable err) = load_location("Asia/Baghdad")
    if err != nil {
        t.fatal(err)
    }
    let mutable t1: Time = time::Time {}
    let mutable t2: Time = time::Time {}
    (t1, err) = parse_in_location("Jan 02 2006 MST", "Feb 01 2013 AST", baghdad)
    if err != nil {
        t.fatal(err)
    }
    let (_, mutable offset) = t1.zone()
    if offset != 0 {
        t2 = date(2013, FEBRUARY, 1, 0o0, 0o0, 0o0, 0, baghdad)
        if t1 != t2 {
            t.fatalf("ParseInLocation(Feb 01 2013 AST, Baghdad) = %v, want %v", t1, t2)
        }
        if offset != 3 * 60 * 60 {
            t.fatalf("ParseInLocation(Feb 01 2013 AST, Baghdad).Zone = _, %d, want _, %d", offset, 3 * 60 * 60)
        }
    }
    let mutable blanc_sablon: &time::Location = nil
    (blanc_sablon, err) = load_location("America/Blanc-Sablon")
    if err != nil {
        t.fatal(err)
    }
    (t1, err) = parse_in_location("Jan 02 2006 MST", "Feb 01 2013 AST", blanc_sablon)
    if err != nil {
        t.fatal(err)
    }
    t2 = date(2013, FEBRUARY, 1, 0o0, 0o0, 0o0, 0, blanc_sablon)
    if t1 != t2 {
        t.fatalf("ParseInLocation(Feb 01 2013 AST, Blanc-Sablon) = %v, want %v", t1, t2)
    }
    (_, offset) = t1.zone()
    if offset != -4 * 60 * 60 {
        t.fatalf("ParseInLocation(Feb 01 2013 AST, Blanc-Sablon).Zone = _, %d, want _, %d", offset, -4 * 60 * 60)
    }
}

//go:linkname test_load_location_zip_file time.TestLoadLocationZipFile
export function test_load_location_zip_file(mutable t: &testing::T) {
    let undo = disable_platform_sources()
    defer undo()
    let (_, err) = load_location("Australia/Sydney")
    if err != nil {
        t.fatal(err)
    }
}

//go:linkname ruby_tests time.rubyTests
let ruby_tests: [ParseTest] = [ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57 -0800 2010",
    has_tz: true,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57 -0000 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57 +0000 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}, ParseTest {
    name: "RubyDate",
    format: RUBY_DATE,
    value: "Thu Feb 04 21:00:57 +1130 2010",
    has_tz: false,
    has_wd: true,
    year_sign: 1,
    frac_digits: 0,
}]

//go:linkname test_ruby_parse time.TestRubyParse
// Problematic time zone format needs special tests.
export function test_ruby_parse(mutable t: &testing::T) {
    for test in ruby_tests {
        let (time, err) = parse(test.format, test.value)
        if err != nil {
            t.errorf("%s error: %v", test.name, err)
        } else {
            check_time(time, &test, t)
        }
    }
}

//go:linkname check_time time.checkTime
function check_time(time: Time, test: &ParseTest, mutable t: &testing::T) {
    if test.year_sign >= 0 and test.year_sign * time.year() != 2010 {
        t.errorf("%s: bad year: %d not %d", test.name, time.year(), 2010)
    }
    if time.month() != FEBRUARY {
        t.errorf("%s: bad month: %s not %s", test.name, time.month(), FEBRUARY)
    }
    if time.day() != 4 {
        t.errorf("%s: bad day: %d not %d", test.name, time.day(), 4)
    }
    if time.hour() != 21 {
        t.errorf("%s: bad hour: %d not %d", test.name, time.hour(), 21)
    }
    if time.minute() != 0 {
        t.errorf("%s: bad minute: %d not %d", test.name, time.minute(), 0)
    }
    if time.second() != 57 {
        t.errorf("%s: bad second: %d not %d", test.name, time.second(), 57)
    }
    let (nanosec, err) = strconv::parse_uint("012345678"[..<test.frac_digits] + "000000000"[..<9 - test.frac_digits], 10, 0)
    if err != nil {
        panic(err)
    }
    if time.nanosecond() != nanosec as integer {
        t.errorf("%s: bad nanosecond: %d not %d", test.name, time.nanosecond(), nanosec)
    }
    let (name, offset) = time.zone()
    if test.has_tz and offset != -28800 {
        t.errorf("%s: bad tz offset: %s %d not %d", test.name, name, offset, -28800)
    }
    if test.has_wd and time.weekday() != THURSDAY {
        t.errorf("%s: bad weekday: %s not %s", test.name, time.weekday(), THURSDAY)
    }
}

//go:linkname test_format_and_parse time.TestFormatAndParse
export function test_format_and_parse(mutable t: &testing::T) {
    const FMT = "Mon MST " + RFC3339
    let f = function(sec: int64) -> boolean {
        let t1 = unix(sec / 2, 0)
        if t1.year() < 1000 or t1.year() > 9999 or t1.unix() != sec {
            return true
        }
        let (t2, err) = parse(FMT, t1.format(FMT))
        if err != nil {
            t.errorf("error: %s", err)
            return false
        }
        if t1.unix() != t2.unix() or t1.nanosecond() != t2.nanosecond() {
            t.errorf("FormatAndParse %d: %q(%d) %q(%d)", sec, t1, t1.unix(), t2, t2.unix())
            return false
        }
        return true
    }
    let f32 = function(sec: int32) -> boolean {
        return f(sec as int64)
    }
    let cfg = &quick::Config { max_count: 10000 }
    {
        let err = quick::check(f32, cfg)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = quick::check(f, cfg)
        if err != nil {
            t.fatal(err)
        }
    }
}

export struct ParseTimeZoneTest {
    value: string,
    length: integer,
    ok: boolean,
}

//go:linkname parse_time_zone_tests time.parseTimeZoneTests
let parse_time_zone_tests: [ParseTimeZoneTest] = [
    ParseTimeZoneTest { value: "gmt hi there", length: 0, ok: false },
    ParseTimeZoneTest { value: "GMT hi there", length: 3, ok: true },
    ParseTimeZoneTest { value: "GMT+12 hi there", length: 6, ok: true },
    ParseTimeZoneTest { value: "GMT+00 hi there", length: 6, ok: true },
    ParseTimeZoneTest { value: "GMT+", length: 3, ok: true },
    ParseTimeZoneTest { value: "GMT+3", length: 5, ok: true },
    ParseTimeZoneTest { value: "GMT+a", length: 3, ok: true },
    ParseTimeZoneTest { value: "GMT+3a", length: 5, ok: true },
    ParseTimeZoneTest { value: "GMT-5 hi there", length: 5, ok: true },
    ParseTimeZoneTest { value: "GMT-51 hi there", length: 3, ok: true },
    ParseTimeZoneTest { value: "ChST hi there", length: 4, ok: true },
    ParseTimeZoneTest { value: "MeST hi there", length: 4, ok: true },
    ParseTimeZoneTest { value: "MSDx", length: 3, ok: true },
    ParseTimeZoneTest { value: "MSDY", length: 0, ok: false },
    ParseTimeZoneTest { value: "ESAST hi", length: 5, ok: true },
    ParseTimeZoneTest { value: "ESASTT hi", length: 0, ok: false },
    ParseTimeZoneTest { value: "ESATY hi", length: 0, ok: false },
    ParseTimeZoneTest { value: "WITA hi", length: 4, ok: true },
    ParseTimeZoneTest { value: "+03 hi", length: 3, ok: true },
    ParseTimeZoneTest { value: "-04 hi", length: 3, ok: true },
    ParseTimeZoneTest { value: "+00", length: 3, ok: true },
    ParseTimeZoneTest { value: "-11", length: 3, ok: true },
    ParseTimeZoneTest { value: "-12", length: 3, ok: true },
    ParseTimeZoneTest { value: "-23", length: 3, ok: true },
    ParseTimeZoneTest { value: "-24", length: 0, ok: false },
    ParseTimeZoneTest { value: "+13", length: 3, ok: true },
    ParseTimeZoneTest { value: "+14", length: 3, ok: true },
    ParseTimeZoneTest { value: "+23", length: 3, ok: true },
    ParseTimeZoneTest { value: "+24", length: 0, ok: false }
]

//go:linkname test_parse_time_zone time.TestParseTimeZone
export function test_parse_time_zone(mutable t: &testing::T) {
    for test in parse_time_zone_tests {
        let (length, ok) = parse_time_zone(test.value)
        if ok != test.ok {
            t.errorf("expected %t for %q got %t", test.ok, test.value, ok)
        } else if length != test.length {
            t.errorf("expected %d for %q got %d", test.length, test.value, length)
        }
    }
}

export struct ParseErrorTest {
    format: string,
    value: string,
    expect: string,
}

//go:linkname parse_error_tests time.parseErrorTests
let parse_error_tests: [ParseErrorTest] = [
    ParseErrorTest { format: ANSIC, value: "Feb  4 21:00:60 2010", expect: "cannot parse \"Feb  4 21:00:60 2010\" as \"Mon\"" },
    ParseErrorTest { format: ANSIC, value: "Thu Feb  4 21:00:57 @2010", expect: "cannot parse \"@2010\" as \"2006\"" },
    ParseErrorTest { format: ANSIC, value: "Thu Feb  4 21:00:60 2010", expect: "second out of range" },
    ParseErrorTest { format: ANSIC, value: "Thu Feb  4 21:61:57 2010", expect: "minute out of range" },
    ParseErrorTest { format: ANSIC, value: "Thu Feb  4 24:00:60 2010", expect: "hour out of range" },
    ParseErrorTest { format: "Mon Jan _2 15:04:05.000 2006", value: "Thu Feb  4 23:00:59x01 2010", expect: "cannot parse \"x01 2010\" as \".000\"" },
    ParseErrorTest { format: "Mon Jan _2 15:04:05.000 2006", value: "Thu Feb  4 23:00:59.xxx 2010", expect: "cannot parse \".xxx 2010\" as \".000\"" },
    ParseErrorTest { format: "Mon Jan _2 15:04:05.000 2006", value: "Thu Feb  4 23:00:59.-123 2010", expect: "fractional second out of range" },
    ParseErrorTest { format: STAMP_NANO, value: "Dec  7 11:22:01.000000", expect: "cannot parse \".000000\" as \".000000000\"" },
    ParseErrorTest { format: STAMP_NANO, value: "Dec  7 11:22:01.0000000000", expect: "extra text: \"0\"" },
    ParseErrorTest { format: RFC3339, value: "2006-01-02T15:04:05Z07:00", expect: "parsing time \"2006-01-02T15:04:05Z07:00\": extra text: \"07:00\"" },
    ParseErrorTest { format: RFC3339, value: "2006-01-02T15:04_abc", expect: "parsing time \"2006-01-02T15:04_abc\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"_abc\" as \":\"" },
    ParseErrorTest { format: RFC3339, value: "2006-01-02T15:04:05_abc", expect: "parsing time \"2006-01-02T15:04:05_abc\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"_abc\" as \"Z07:00\"" },
    ParseErrorTest { format: RFC3339, value: "2006-01-02T15:04:05Z_abc", expect: "parsing time \"2006-01-02T15:04:05Z_abc\": extra text: \"_abc\"" },
    ParseErrorTest { format: RFC3339, value: "2010-02-04T21:00:67.012345678-08:00", expect: "second out of range" },
    ParseErrorTest { format: RFC3339, value: "0000-01-01T00:00:.0+00:00", expect: "parsing time \"0000-01-01T00:00:.0+00:00\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \".0+00:00\" as \"05\"" },
    ParseErrorTest { format: "_2 Jan 06 15:04 MST", value: "4 --- 00 00:00 GMT", expect: "cannot parse \"--- 00 00:00 GMT\" as \"Jan\"" },
    ParseErrorTest { format: "_2 January 06 15:04 MST", value: "4 --- 00 00:00 GMT", expect: "cannot parse \"--- 00 00:00 GMT\" as \"January\"" },
    ParseErrorTest { format: "Jan _2 002 2006", value: "Feb  4 034 2006", expect: "day-of-year does not match day" },
    ParseErrorTest { format: "Jan _2 002 2006", value: "Feb  4 004 2006", expect: "day-of-year does not match month" },
    ParseErrorTest { format: "\"2006-01-02T15:04:05Z07:00\"", value: "0", expect: "parsing time \"0\" as \"\\\"2006-01-02T15:04:05Z07:00\\\"\": cannot parse \"0\" as \"\\\"\"" },
    ParseErrorTest { format: RFC3339, value: "\"", expect: "parsing time \"\\\"\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"\\\"\" as \"2006\"" },
    ParseErrorTest { format: RFC3339, value: "0000-01-01T00:00:00+00:+0", expect: "parsing time \"0000-01-01T00:00:00+00:+0\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"+00:+0\" as \"Z07:00\"" },
    ParseErrorTest { format: RFC3339, value: "0000-01-01T00:00:00+-0:00", expect: "parsing time \"0000-01-01T00:00:00+-0:00\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"+-0:00\" as \"Z07:00\"" },
    ParseErrorTest { format: "2006-01-02", value: "22-10-25", expect: "parsing time \"22-10-25\" as \"2006-01-02\": cannot parse \"22-10-25\" as \"2006\"" },
    ParseErrorTest { format: "06-01-02", value: "a2-10-25", expect: "parsing time \"a2-10-25\" as \"06-01-02\": cannot parse \"a2-10-25\" as \"06\"" },
    ParseErrorTest { format: "03:04PM", value: "12:03pM", expect: "parsing time \"12:03pM\" as \"03:04PM\": cannot parse \"pM\" as \"PM\"" },
    ParseErrorTest { format: "03:04pm", value: "12:03pM", expect: "parsing time \"12:03pM\" as \"03:04pm\": cannot parse \"pM\" as \"pm\"" },
    ParseErrorTest { format: "-07", value: "-25", expect: "time zone offset hour out of range" },
    ParseErrorTest { format: "-07:00", value: "+25:00", expect: "time zone offset hour out of range" },
    ParseErrorTest { format: "-07:00", value: "-23:61", expect: "time zone offset minute out of range" },
    ParseErrorTest { format: "-07:00:00", value: "+23:59:61", expect: "time zone offset second out of range" },
    ParseErrorTest { format: "Z07", value: "-25", expect: "time zone offset hour out of range" },
    ParseErrorTest { format: "Z07:00", value: "+25:00", expect: "time zone offset hour out of range" },
    ParseErrorTest { format: "Z07:00", value: "-23:61", expect: "time zone offset minute out of range" },
    ParseErrorTest { format: "Z07:00:00", value: "+23:59:61", expect: "time zone offset second out of range" }
]

//go:linkname test_parse_errors time.TestParseErrors
export function test_parse_errors(mutable t: &testing::T) {
    for test in parse_error_tests {
        let (_, err) = parse(test.format, test.value)
        if err == nil {
            t.errorf("expected error for %q %q", test.format, test.value)
        } else if not strings::contains(err.error(), test.expect) {
            t.errorf("expected error with %q for %q %q; got %s", test.expect, test.format, test.value, err)
        }
    }
}

//go:linkname test_noon_is12_pm time.TestNoonIs12PM
export function test_noon_is12_pm(mutable t: &testing::T) {
    let noon = date(0, JANUARY, 1, 12, 0, 0, 0, utc)
    const EXPECT = "12:00PM"
    let mutable got = noon.format("3:04PM")
    if got != EXPECT {
        t.errorf("got %q; expect %q", got, EXPECT)
    }
    got = noon.format("03:04PM")
    if got != EXPECT {
        t.errorf("got %q; expect %q", got, EXPECT)
    }
}

//go:linkname test_midnight_is12_am time.TestMidnightIs12AM
export function test_midnight_is12_am(mutable t: &testing::T) {
    let midnight = date(0, JANUARY, 1, 0, 0, 0, 0, utc)
    let expect = "12:00AM"
    let mutable got = midnight.format("3:04PM")
    if got != expect {
        t.errorf("got %q; expect %q", got, expect)
    }
    got = midnight.format("03:04PM")
    if got != expect {
        t.errorf("got %q; expect %q", got, expect)
    }
}

//go:linkname test12_pm_is_noon time.Test12PMIsNoon
export function test12_pm_is_noon(mutable t: &testing::T) {
    let (mutable noon, mutable err) = parse("3:04PM", "12:00PM")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    if noon.hour() != 12 {
        t.errorf("got %d; expect 12", noon.hour())
    }
    (noon, err) = parse("03:04PM", "12:00PM")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    if noon.hour() != 12 {
        t.errorf("got %d; expect 12", noon.hour())
    }
}

//go:linkname test12_am_is_midnight time.Test12AMIsMidnight
export function test12_am_is_midnight(mutable t: &testing::T) {
    let (mutable midnight, mutable err) = parse("3:04PM", "12:00AM")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    if midnight.hour() != 0 {
        t.errorf("got %d; expect 0", midnight.hour())
    }
    (midnight, err) = parse("03:04PM", "12:00AM")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    if midnight.hour() != 0 {
        t.errorf("got %d; expect 0", midnight.hour())
    }
}

//go:linkname test_missing_zone time.TestMissingZone
// Check that a time without a Zone still produces a (numeric) time zone
// when formatted with MST as a requested zone.
export function test_missing_zone(mutable t: &testing::T) {
    let (time, err) = parse(RUBY_DATE, "Thu Feb 02 16:10:03 -0500 2006")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    let expect = "Thu Feb  2 16:10:03 -0500 2006"
    let str = time.format(UNIX_DATE)
    if str != expect {
        t.errorf("got %s; expect %s", str, expect)
    }
}

//go:linkname test_minutes_in_time_zone time.TestMinutesInTimeZone
export function test_minutes_in_time_zone(mutable t: &testing::T) {
    let (time, err) = parse(RUBY_DATE, "Mon Jan 02 15:04:05 +0123 2006")
    if err != nil {
        t.fatal("error parsing date:", err)
    }
    let expected = (1 * 60 + 23) * 60
    let (_, offset) = time.zone()
    if offset != expected {
        t.errorf("ZoneOffset = %d, want %d", offset, expected)
    }
}

export struct SecondsTimeZoneOffsetTest {
    format: string,
    value: string,
    expectedoffset: integer,
}

//go:linkname seconds_time_zone_offset_tests time.secondsTimeZoneOffsetTests
let seconds_time_zone_offset_tests: [SecondsTimeZoneOffsetTest] = [
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-070000", value: "1871-01-01T05:33:02-003408", expectedoffset: -(34 * 60 + 8) },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-07:00:00", value: "1871-01-01T05:33:02-00:34:08", expectedoffset: -(34 * 60 + 8) },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-070000", value: "1871-01-01T05:33:02+003408", expectedoffset: 34 * 60 + 8 },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-07:00:00", value: "1871-01-01T05:33:02+00:34:08", expectedoffset: 34 * 60 + 8 },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05Z070000", value: "1871-01-01T05:33:02-003408", expectedoffset: -(34 * 60 + 8) },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05Z07:00:00", value: "1871-01-01T05:33:02+00:34:08", expectedoffset: 34 * 60 + 8 },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-07", value: "1871-01-01T05:33:02+01", expectedoffset: 1 * 60 * 60 },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05-07", value: "1871-01-01T05:33:02-02", expectedoffset: -2 * 60 * 60 },
    SecondsTimeZoneOffsetTest { format: "2006-01-02T15:04:05Z07", value: "1871-01-01T05:33:02-02", expectedoffset: -2 * 60 * 60 }
]

//go:linkname test_parse_seconds_in_time_zone time.TestParseSecondsInTimeZone
export function test_parse_seconds_in_time_zone(mutable t: &testing::T) {
    for test in seconds_time_zone_offset_tests {
        let (time, err) = parse(test.format, test.value)
        if err != nil {
            t.fatal("error parsing date:", err)
        }
        let (_, offset) = time.zone()
        if offset != test.expectedoffset {
            t.errorf("ZoneOffset = %d, want %d", offset, test.expectedoffset)
        }
    }
}

//go:linkname test_format_seconds_in_time_zone time.TestFormatSecondsInTimeZone
export function test_format_seconds_in_time_zone(mutable t: &testing::T) {
    for test in seconds_time_zone_offset_tests {
        let d = date(1871, 1, 1, 5, 33, 2, 0, fixed_zone("LMT", test.expectedoffset))
        let timestr = d.format(test.format)
        if timestr != test.value {
            t.errorf("Format = %s, want %s", timestr, test.value)
        }
    }
}

//go:linkname test_underscore_two_thousand time.TestUnderscoreTwoThousand
// Issue 11334.
export function test_underscore_two_thousand(mutable t: &testing::T) {
    let format = "15:04_20060102"
    let input = "14:38_20150618"
    let (time, err) = parse(format, input)
    if err != nil {
        t.error(err)
    }
    {
        let (y, m, d) = time.date()
        if y != 2015 or m != 6 or d != 18 {
            t.errorf("Incorrect y/m/d, got %d/%d/%d", y, m, d)
        }
    }
    {
        let h = time.hour()
        if h != 14 {
            t.errorf("Incorrect hour, got %d", h)
        }
    }
    {
        let m = time.minute()
        if m != 38 {
            t.errorf("Incorrect minute, got %d", m)
        }
    }
}

//go:linkname test_std0x_parse_error time.TestStd0xParseError
// Issue 29918, 29916
export function test_std0x_parse_error(mutable t: &testing::T) {
    let tests: [struct { format: string, value: string, value_elem_prefix: string }] = [struct { format: string, value: string, value_elem_prefix: string } { format: "01 MST", value: "0 MST", value_elem_prefix: "0" }, struct { format: string, value: string, value_elem_prefix: string } { format: "01 MST", value: "1 MST", value_elem_prefix: "1" }, struct { format: string, value: string, value_elem_prefix: string } { format: RFC850, value: "Thursday, 04-Feb-1 21:00:57 PST", value_elem_prefix: "1" }]
    for tt in tests {
        let (_, err) = parse(tt.format, tt.value)
        if err == nil {
            t.errorf("Parse(%q, %q) did not fail as expected", tt.format, tt.value)
        } else {
            {
                let (mutable perr, ok) = try_as<&ParseError>(err)
                if not ok {
                    t.errorf("Parse(%q, %q) returned error type %T, expected ParseError", tt.format, tt.value, perr)
                } else if not strings::contains(perr.error(), "cannot parse") or not strings::has_prefix(perr.value_elem, tt.value_elem_prefix) {
                    t.errorf("Parse(%q, %q) returned wrong parsing error message: %v", tt.format, tt.value, perr)
                }
            }
        }
    }
}

//go:linkname month_out_of_range_tests time.monthOutOfRangeTests
let month_out_of_range_tests: [struct { value: string, ok: boolean }] = [struct { value: string, ok: boolean } { value: "00-01", ok: false }, struct { value: string, ok: boolean } { value: "13-01", ok: false }, struct { value: string, ok: boolean } { value: "01-01", ok: true }]

//go:linkname test_parse_month_out_of_range time.TestParseMonthOutOfRange
export function test_parse_month_out_of_range(mutable t: &testing::T) {
    for test in month_out_of_range_tests {
        let (_, err) = parse("01-02", test.value)
        when {
            not test.ok and err != nil => {
                if not strings::contains(err.error(), "month out of range") {
                    t.errorf("%q: expected 'month' error, got %v", test.value, err)
                }
            }
            test.ok and err != nil => {
                t.errorf("%q: unexpected error: %v", test.value, err)
            }
            not test.ok and err == nil => {
                t.errorf("%q: expected 'month' error, got none", test.value)
            }
        }
    }
}

//go:linkname test_parse_yday time.TestParseYday
// Issue 37387.
export function test_parse_yday(mutable t: &testing::T) {
    t.parallel()
    {
        let mutable i = 1
        while i <= 365 {
            let d = fmt::sprintf("2020-%03d", i)
            let (tm, err) = parse("2006-002", d)
            if err != nil {
                t.errorf("unexpected error for %s: %v", d, err)
            } else if tm.year() != 2020 or tm.year_day() != i {
                t.errorf("got year %d yearday %d, want %d %d", tm.year(), tm.year_day(), 2020, i)
            }
            i += 1
        }
    }
}

//go:linkname test_quote time.TestQuote
// Issue 45391.
export function test_quote(mutable t: &testing::T) {
    let tests: [struct { s: string, want: string }] = [
        struct { s: string, want: string } { s: "\"", want: "\"\\\"\"" },
        struct { s: string, want: string } { s: "abc\"xyz\"", want: "\"abc\\\"xyz\\\"\"" },
        struct { s: string, want: string } { s: "", want: "\"\"" },
        struct { s: string, want: string } { s: "abc", want: "\"abc\"" },
        struct { s: string, want: string } { s: "☺", want: "\"\\xe2\\x98\\xba\"" },
        struct { s: string, want: string } { s: "☺ hello ☺ hello", want: "\"\\xe2\\x98\\xba hello \\xe2\\x98\\xba hello\"" },
        struct { s: string, want: string } { s: "\x04", want: "\"\\x04\"" }
    ]
    for tt in tests {
        {
            let q = quote(tt.s)
            if q != tt.want {
                t.errorf("Quote(%q) = got %q, want %q", tt.s, q, tt.want)
            }
        }
    }
}

//go:linkname test_format_fractional_second_separators time.TestFormatFractionalSecondSeparators
// Issue 48037
export function test_format_fractional_second_separators(mutable t: &testing::T) {
    let tests: [struct { s: string, want: string }] = [struct { s: string, want: string } { s: "15:04:05.000", want: "21:00:57.012" }, struct { s: string, want: string } { s: "15:04:05.999", want: "21:00:57.012" }, struct { s: string, want: string } { s: "15:04:05,000", want: "21:00:57,012" }, struct { s: string, want: string } { s: "15:04:05,999", want: "21:00:57,012" }]
    let time = unix(0, 1233810057012345600)
    for tt in tests {
        {
            let q = time.format(tt.s)
            if q != tt.want {
                t.errorf("Format(%q) = got %q, want %q", tt.s, q, tt.want)
            }
        }
    }
}

//go:linkname long_fractional_digits_tests time.longFractionalDigitsTests
let long_fractional_digits_tests: [struct { value: string, want: integer }] = [
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.000000000Z", want: 0 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.000000001Z", want: 1 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.100000000Z", want: 100_000_000 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.100000001Z", want: 100_000_001 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.999999999Z", want: 999_999_999 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.012345678Z", want: 12_345_678 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.0000000000Z", want: 0 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.0000000001Z", want: 0 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.1000000000Z", want: 100_000_000 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.1000000009Z", want: 100_000_000 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.9999999999Z", want: 999_999_999 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.0123456789Z", want: 12_345_678 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.10000000000Z", want: 100_000_000 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.00123456789Z", want: 1_234_567 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.000123456789Z", want: 123_456 },
    struct { value: string, want: integer } { value: "2021-09-29T16:04:33.9999999999999999Z", want: 999_999_999 }
]

//go:linkname test_parse_fractional_seconds_longer_than_nine_digits time.TestParseFractionalSecondsLongerThanNineDigits
// Issue 48685 and 54567.
export function test_parse_fractional_seconds_longer_than_nine_digits(mutable t: &testing::T) {
    for tt in long_fractional_digits_tests {
        for format in [RFC3339, RFC3339_NANO] {
            let (tm, err) = parse(format, tt.value)
            if err != nil {
                t.errorf("Parse(%q, %q) error: %v", format, tt.value, err)
                continue
            }
            {
                let got = tm.nanosecond()
                if got != tt.want {
                    t.errorf("Parse(%q, %q) = got %d, want %d", format, tt.value, got, tt.want)
                }
            }
        }
    }
}

//go:linkname fuzz_format_rfc3339 time.FuzzFormatRFC3339
export function fuzz_format_rfc3339(mutable f: &testing::F) {
    for ts in [
        ([int64; 2]) { math::MIN_INT64, math::MIN_INT64 }, ([int64; 2]) { -62167219200, 0 },
        ([int64; 2]) { 1661201140, 676836973 }, ([int64; 2]) { 253402300799, 999999999 },
        ([int64; 2]) { math::MAX_INT64, math::MAX_INT64 }
    ] {
        f.add(ts[0], ts[1], true, false, 0)
        f.add(ts[0], ts[1], false, true, 0)
        for offset in [0, 60, 60 * 60, 99 * 60 * 60 + 99 * 60, 123456789] {
            f.add(ts[0], ts[1], false, false, -offset)
            f.add(ts[0], ts[1], false, false, +offset)
        }
    }
    f.fuzz(function(mutable t: &testing::T, sec: int64, nsec: int64, use_utc: boolean, use_local: boolean, tz_offset: integer) {
        let mutable loc: &Location = nil
        when {
            use_utc => {
                loc = utc
            }
            use_local => {
                loc = local
            }
            _ => {
                loc = fixed_zone("", tz_offset)
            }
        }
        let ts = unix(sec, nsec).in(loc)
        let got = append_format_rfc3339(ts, nil, false)
        let want = append_format_any(ts, nil, RFC3339)
        if not bytes::equal(got, want) {
            t.errorf("Format(%s, RFC3339) mismatch:\n\tgot:  %s\n\twant: %s", ts, got, want)
        }
        let got_nanos = append_format_rfc3339(ts, nil, true)
        let want_nanos = append_format_any(ts, nil, RFC3339_NANO)
        if not bytes::equal(got_nanos, want_nanos) {
            t.errorf("Format(%s, RFC3339Nano) mismatch:\n\tgot:  %s\n\twant: %s", ts, got_nanos, want_nanos)
        }
    })
}

//go:linkname fuzz_parse_rfc3339 time.FuzzParseRFC3339
export function fuzz_parse_rfc3339(mutable f: &testing::F) {
    for tt in format_tests {
        f.add(tt.result)
    }
    for tt in parse_tests {
        f.add(tt.value)
    }
    for tt in parse_error_tests {
        f.add(tt.value)
    }
    for tt in long_fractional_digits_tests {
        f.add(tt.value)
    }
    f.fuzz(function(mutable t: &testing::T, s: string) {
        let equal_time = function(t1: Time, t2: Time) -> boolean {
            let (name1, offset1) = t1.zone()
            let (name2, offset2) = t2.zone()
            return t1.equal(t2) and name1 == name2 and offset1 == offset2
        }
        for tz in [utc, local] {
            let (t1, err1) = parse_any(RFC3339, s, utc, tz)
            let (t2, err2) = parse_any(RFC3339_NANO, s, utc, tz)
            when {
                (err1 == nil) != (err2 == nil) => {
                    t.fatalf("ParseAny(%q) error mismatch:\n\tgot:  %v\n\twant: %v", s, err1, err2)
                }
                not equal_time(t1, t2) => {
                    t.fatalf("ParseAny(%q) value mismatch:\n\tgot:  %v\n\twant: %v", s, t1, t2)
                }
            }
            if err1 == nil {
                let num2 = function(s: string) -> byte {
                    return 10 * (s[0] - '0') + s[1] - '0'
                }
                when {
                    s.length() > 12 and s[12] == ':' => {
                        t.skipf("ParseAny(%q) incorrectly allows single-digit hour fields", s)
                    }
                    s.length() > 19 and s[19] == ',' => {
                        t.skipf("ParseAny(%q) incorrectly allows comma as sub-second separator", s)
                    }
                    not strings::has_suffix(s, "Z") and s.length() > 4 and (num2(s[s.length() - 5..]) >= 24 or num2(s[s.length() - 2..]) >= 60) => {
                        t.skipf("ParseAny(%q) incorrectly allows out-of-range zone offset", s)
                    }
                }
            }
            {
                let (got, ok) = parse_rfc3339(s, tz)
                when {
                    ok != (err1 == nil) => {
                        t.fatalf("ParseRFC3339(%q) error mismatch:\n\tgot:  %v\n\twant: %v", s, ok, err1 == nil)
                    }
                    not equal_time(got, t1) => {
                        t.fatalf("ParseRFC3339(%q) value mismatch:\n\tgot:  %v\n\twant: %v", s, got, t2)
                    }
                }
            }
        }
    })
}
