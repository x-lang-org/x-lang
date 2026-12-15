// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/time/format.x
module time

import errors
import internal.stringslite
import unsafe as _

export const LAYOUT = "01/02 03:04:05PM '06 -0700"

export const ANSIC = "Mon Jan _2 15:04:05 2006"

export const UNIX_DATE = "Mon Jan _2 15:04:05 MST 2006"

export const RUBY_DATE = "Mon Jan 02 15:04:05 -0700 2006"

export const RFC822 = "02 Jan 06 15:04 MST"

export const RFC822_Z = "02 Jan 06 15:04 -0700"

export const RFC850 = "Monday, 02-Jan-06 15:04:05 MST"

export const RFC1123 = "Mon, 02 Jan 2006 15:04:05 MST"

export const RFC1123_Z = "Mon, 02 Jan 2006 15:04:05 -0700"

export const RFC3339 = "2006-01-02T15:04:05Z07:00"

export const RFC3339_NANO = "2006-01-02T15:04:05.999999999Z07:00"

export const KITCHEN = "3:04PM"

// Handy time stamps.
export const STAMP = "Jan _2 15:04:05"

export const STAMP_MILLI = "Jan _2 15:04:05.000"

export const STAMP_MICRO = "Jan _2 15:04:05.000000"

export const STAMP_NANO = "Jan _2 15:04:05.000000000"

export const DATE_TIME = "2006-01-02 15:04:05"

export const DATE_ONLY = "2006-01-02"

export const TIME_ONLY = "15:04:05"

const STD_LONG_MONTH = 257

const STD_MONTH = 258

const STD_NUM_MONTH = 259

const STD_ZERO_MONTH = 260

const STD_LONG_WEEK_DAY = 261

const STD_WEEK_DAY = 262

const STD_DAY = 263

const STD_UNDER_DAY = 264

const STD_ZERO_DAY = 265

const STD_UNDER_YEAR_DAY = 522

const STD_ZERO_YEAR_DAY = 523

const STD_HOUR = 1036

const STD_HOUR12 = 1037

const STD_ZERO_HOUR12 = 1038

const STD_MINUTE = 1039

const STD_ZERO_MINUTE = 1040

const STD_SECOND = 1041

const STD_ZERO_SECOND = 1042

const STD_LONG_YEAR = 275

const STD_YEAR = 276

const STD_PM = 1045

const STDPM = 1046

const STD_TZ = 23

const STD_ISO8601_TZ = 24

const STD_ISO8601_SECONDS_TZ = 25

const STD_ISO8601_SHORT_TZ = 26

const STD_ISO8601_COLON_TZ = 27

const STD_ISO8601_COLON_SECONDS_TZ = 28

const STD_NUM_TZ = 29

const STD_NUM_SECONDS_TZ = 30

const STD_NUM_SHORT_TZ = 31

const STD_NUM_COLON_TZ = 32

const STD_NUM_COLON_SECONDS_TZ = 33

const STD_FRAC_SECOND0 = 34

const STD_FRAC_SECOND9 = 35

const STD_NEED_DATE = 1 << 8

const STD_NEED_YDAY = 1 << 9

const STD_NEED_CLOCK = 1 << 10

const STD_ARG_SHIFT = 16

const STD_SEPARATOR_SHIFT = 28

const STD_MASK = (1 << STD_ARG_SHIFT) - 1

// std0x records the std values for "01", "02", ..., "06".
let std0x = ([integer; 6]) { STD_ZERO_MONTH, STD_ZERO_DAY, STD_ZERO_HOUR12, STD_ZERO_MINUTE, STD_ZERO_SECOND, STD_YEAR }

//x:linkname starts_with_lower_case time.startsWithLowerCase
// starts_with_lower_case reports whether the string has a lower-case letter at the beginning.
// Its purpose is to prevent matching strings like "Month" when looking for "Mon".
function starts_with_lower_case(str: string) -> boolean {
    if str.length() == 0 {
        return false
    }
    let c = str[0]
    return 'a' <= c and c <= 'z'
}

// next_std_chunk_inner finds the first occurrence of a std string in
// layout and returns the text before, the std string, and the text after.
// nextStdChunk should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang/go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname next_std_chunk_inner time.nextStdChunk
function next_std_chunk_inner(layout: string) -> (string, integer, string) {
    {
        let mutable i = 0
        while i < layout.length() {
            {
                let c = layout[i] as integer
                when c is {
                    'J' => {
                        if layout.length() >= i + 3 and layout[i..<i + 3] == "Jan" {
                            if layout.length() >= i + 7 and layout[i..<i + 7] == "January" {
                                return (layout[0..<i], STD_LONG_MONTH, layout[i + 7..])
                            }
                            if not starts_with_lower_case(layout[i + 3..]) {
                                return (layout[0..<i], STD_MONTH, layout[i + 3..])
                            }
                        }
                    }
                    'M' => {
                        if layout.length() >= i + 3 {
                            if layout[i..<i + 3] == "Mon" {
                                if layout.length() >= i + 6 and layout[i..<i + 6] == "Monday" {
                                    return (layout[0..<i], STD_LONG_WEEK_DAY, layout[i + 6..])
                                }
                                if not starts_with_lower_case(layout[i + 3..]) {
                                    return (layout[0..<i], STD_WEEK_DAY, layout[i + 3..])
                                }
                            }
                            if layout[i..<i + 3] == "MST" {
                                return (layout[0..<i], STD_TZ, layout[i + 3..])
                            }
                        }
                    }
                    '0' => {
                        if layout.length() >= i + 2 and '1' <= layout[i + 1] and layout[i + 1] <= '6' {
                            return (layout[0..<i], std0x[layout[i + 1] - '1'], layout[i + 2..])
                        }
                        if layout.length() >= i + 3 and layout[i + 1] == '0' and layout[i + 2] == '2' {
                            return (layout[0..<i], STD_ZERO_YEAR_DAY, layout[i + 3..])
                        }
                    }
                    '1' => {
                        if layout.length() >= i + 2 and layout[i + 1] == '5' {
                            return (layout[0..<i], STD_HOUR, layout[i + 2..])
                        }
                        return (layout[0..<i], STD_NUM_MONTH, layout[i + 1..])
                    }
                    '2' => {
                        if layout.length() >= i + 4 and layout[i..<i + 4] == "2006" {
                            return (layout[0..<i], STD_LONG_YEAR, layout[i + 4..])
                        }
                        return (layout[0..<i], STD_DAY, layout[i + 1..])
                    }
                    '_' => {
                        if layout.length() >= i + 2 and layout[i + 1] == '2' {
                            if layout.length() >= i + 5 and layout[i + 1..<i + 5] == "2006" {
                                return (layout[0..<i + 1], STD_LONG_YEAR, layout[i + 5..])
                            }
                            return (layout[0..<i], STD_UNDER_DAY, layout[i + 2..])
                        }
                        if layout.length() >= i + 3 and layout[i + 1] == '_' and layout[i + 2] == '2' {
                            return (layout[0..<i], STD_UNDER_YEAR_DAY, layout[i + 3..])
                        }
                    }
                    '3' => {
                        return (layout[0..<i], STD_HOUR12, layout[i + 1..])
                    }
                    '4' => {
                        return (layout[0..<i], STD_MINUTE, layout[i + 1..])
                    }
                    '5' => {
                        return (layout[0..<i], STD_SECOND, layout[i + 1..])
                    }
                    'P' => {
                        if layout.length() >= i + 2 and layout[i + 1] == 'M' {
                            return (layout[0..<i], STD_PM, layout[i + 2..])
                        }
                    }
                    'p' => {
                        if layout.length() >= i + 2 and layout[i + 1] == 'm' {
                            return (layout[0..<i], STDPM, layout[i + 2..])
                        }
                    }
                    '-' => {
                        if layout.length() >= i + 7 and layout[i..<i + 7] == "-070000" {
                            return (layout[0..<i], STD_NUM_SECONDS_TZ, layout[i + 7..])
                        }
                        if layout.length() >= i + 9 and layout[i..<i + 9] == "-07:00:00" {
                            return (layout[0..<i], STD_NUM_COLON_SECONDS_TZ, layout[i + 9..])
                        }
                        if layout.length() >= i + 5 and layout[i..<i + 5] == "-0700" {
                            return (layout[0..<i], STD_NUM_TZ, layout[i + 5..])
                        }
                        if layout.length() >= i + 6 and layout[i..<i + 6] == "-07:00" {
                            return (layout[0..<i], STD_NUM_COLON_TZ, layout[i + 6..])
                        }
                        if layout.length() >= i + 3 and layout[i..<i + 3] == "-07" {
                            return (layout[0..<i], STD_NUM_SHORT_TZ, layout[i + 3..])
                        }
                    }
                    'Z' => {
                        if layout.length() >= i + 7 and layout[i..<i + 7] == "Z070000" {
                            return (layout[0..<i], STD_ISO8601_SECONDS_TZ, layout[i + 7..])
                        }
                        if layout.length() >= i + 9 and layout[i..<i + 9] == "Z07:00:00" {
                            return (layout[0..<i], STD_ISO8601_COLON_SECONDS_TZ, layout[i + 9..])
                        }
                        if layout.length() >= i + 5 and layout[i..<i + 5] == "Z0700" {
                            return (layout[0..<i], STD_ISO8601_TZ, layout[i + 5..])
                        }
                        if layout.length() >= i + 6 and layout[i..<i + 6] == "Z07:00" {
                            return (layout[0..<i], STD_ISO8601_COLON_TZ, layout[i + 6..])
                        }
                        if layout.length() >= i + 3 and layout[i..<i + 3] == "Z07" {
                            return (layout[0..<i], STD_ISO8601_SHORT_TZ, layout[i + 3..])
                        }
                    }
                    '.' | ',' => {
                        if i + 1 < layout.length() and (layout[i + 1] == '0' or layout[i + 1] == '9') {
                            let ch = layout[i + 1]
                            let mutable j = i + 1
                            while j < layout.length() and layout[j] == ch {
                                j += 1
                            }
                            if not is_digit(layout, j) {
                                let mutable code = STD_FRAC_SECOND0
                                if layout[i + 1] == '9' {
                                    code = STD_FRAC_SECOND9
                                }
                                let std = std_frac_second(code, j - (i + 1), c)
                                return (layout[0..<i], std, layout[j..])
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
    return (layout, 0, "")
}

//x:linkname long_day_names time.longDayNames
let long_day_names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

//x:linkname short_day_names time.shortDayNames
let short_day_names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

//x:linkname short_month_names time.shortMonthNames
let short_month_names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

//x:linkname long_month_names time.longMonthNames
let long_month_names = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December"
]

// match reports whether s1 and s2 match ignoring case.
// It is assumed s1 and s2 are the same length.
function match(s1: string, s2: string) -> boolean {
    {
        let mutable i = 0
        while i < s1.length() {
            let mutable c1 = s1[i]
            let mutable c2 = s2[i]
            if c1 != c2 {
                c1 |= 'a' - 'A'
                c2 |= 'a' - 'A'
                if c1 != c2 or c1 < 'a' or c1 > 'z' {
                    return false
                }
            }
            i += 1
        }
    }
    return true
}

function lookup(tab: [string], val: string) -> (integer, string, Error) {
    for (i, v) in tab {
        if val.length() >= v.length() and match(val[..<v.length()], v) {
            return (i, val[v.length()..], nil)
        }
    }
    return (-1, val, err_bad)
}

//x:linkname append_int_inner time.appendInt
// append_int_inner appends the decimal form of x to b and returns the result.
// If the decimal form (excluding sign) is shorter than width, the result is padded with leading 0's.
// Duplicates functionality in strconv, but avoids dependency.
function append_int_inner(mutable b: [byte], x: integer, width: integer) -> [byte] {
    let mutable u = x as uint
    if x < 0 {
        b = b.appending('-')
        u = (-x) as uint
    }
    let utod = function(u: uint) -> byte {
        return '0' + (u as byte)
    }
    when {
        width == 2 and u < 1e2 => {
            return b.appending_all([utod(u / 1e1), utod(u % 1e1)])
        }
        width == 4 and u < 1e4 => {
            return b.appending_all([utod(u / 1e3), utod(u / 1e2 % 1e1), utod(u / 1e1 % 1e1), utod(u % 1e1)])
        }
    }
    let mutable n: integer = 0
    if u == 0 {
        n = 1
    }
    {
        let mutable u2 = u
        while u2 > 0 {
            n += 1
            u2 /= 10
        }
    }
    {
        let mutable pad = width - n
        while pad > 0 {
            b = b.appending('0')
            pad -= 1
        }
    }
    if b.length() + n <= b.capacity() {
        b = b[..<b.length() + n]
    } else {
        b = b.extend(([byte])::with_length(n))
    }
    let mutable i = b.length() - 1
    while u >= 10 and i > 0 {
        let q = u / 10
        b[i] = utod(u - q * 10)
        u = q
        i -= 1
    }
    b[i] = utod(u)
    return b
}

//x:linkname err_atoi time.errAtoi
// Never printed, just needs to be non-nil for return by atoi.
let err_atoi = errors::new("time: invalid number")

// Duplicates functionality in strconv, but avoids dependency.
function atoi<Bytes: [byte] | string>(mutable s: Bytes) -> (integer, Error) {
    let mutable x: integer = 0
    let mutable err: Error = nil
    let mutable neg = false
    if s.length() > 0 and (s[0] == '-' or s[0] == '+') {
        neg = s[0] == '-'
        s = s[1..]
    }
    let (q, rem, _re_0_2) = leading_int(s)
    err = _re_0_2
    x = q as integer
    if err != nil or rem.length() > 0 {
        return (0, err_atoi)
    }
    if neg {
        x = -x
    }
    return (x, nil)
}

//x:linkname std_frac_second time.stdFracSecond
// The "std" value passed to appendNano contains two packed fields: the number of
// digits after the decimal and the separator character (period or comma).
// These functions pack and unpack that variable.
function std_frac_second(code: integer, n: integer, c: integer) -> integer {
    if c == '.' {
        return code | ((n & 0xfff) << STD_ARG_SHIFT)
    }
    return code | ((n & 0xfff) << STD_ARG_SHIFT) | (1 << STD_SEPARATOR_SHIFT)
}

//x:linkname digits_len time.digitsLen
function digits_len(std: integer) -> integer {
    return (std >> STD_ARG_SHIFT) & 0xfff
}

function separator(std: integer) -> byte {
    if std >> STD_SEPARATOR_SHIFT == 0 {
        return '.'
    }
    return ','
}

//x:linkname append_nano time.appendNano
// append_nano appends a fractional second, as nanoseconds, to b
// and returns the result. The nanosec must be within [0, 999999999].
function append_nano(mutable b: [byte], nanosec: integer, std: integer) -> [byte] {
    let trim = std & STD_MASK == STD_FRAC_SECOND9
    let n = digits_len(std)
    if trim and (n == 0 or nanosec == 0) {
        return b
    }
    let dot = separator(std)
    b = b.appending(dot)
    b = append_int_inner(b, nanosec, 9)
    if n < 9 {
        b = b[..<b.length() - 9 + n]
    }
    if trim {
        while b.length() > 0 and b[b.length() - 1] == '0' {
            b = b[..<b.length() - 1]
        }
        if b.length() > 0 and b[b.length() - 1] == dot {
            b = b[..<b.length() - 1]
        }
    }
    return b
}

// Time.string returns the time formatted using the format string
// "2006-01-02 15:04:05.999999999 -0700 MST"
// If the time has a monotonic clock reading, the returned string
// includes a final field "m=±<value>", where value is the monotonic
// clock reading formatted as a decimal number of seconds.
// The returned string is meant for debugging; for a stable serialized
// representation, use t.MarshalText, t.MarshalBinary, or t.Format
// with an explicit format string.
export function (t: Time).string() -> string {
    let mutable s = t.format("2006-01-02 15:04:05.999999999 -0700 MST")
    if t.wall & HAS_MONOTONIC != 0 {
        let mutable m2 = t.ext as uint64
        let mutable sign = '+' as byte
        if t.ext < 0 {
            sign = '-'
            m2 = -m2
        }
        let mutable m1: uint64 = 0
        (m1, m2) = (m2 / 1e9, m2 % 1e9)
        let mutable m0: uint64 = 0
        (m0, m1) = (m1 / 1e9, m1 % 1e9)
        let mutable buf = ([byte])::with_capacity(24)
        buf = buf.extend(" m=")
        buf = buf.appending(sign)
        let mutable wid = 0
        if m0 != 0 {
            buf = append_int_inner(buf, m0 as integer, 0)
            wid = 9
        }
        buf = append_int_inner(buf, m1 as integer, wid)
        buf = buf.appending('.')
        buf = append_int_inner(buf, m2 as integer, 9)
        s += buf as string
    }
    return s
}

// Time.go_string implements [fmt.GoStringer] and formats t to be printed in Go source
// code.
export function (t: Time).go_string() -> string {
    let abs = t.abs_sec()
    let (year, month, day) = abs.days().date()
    let (hour, minute, second) = abs.clock()
    let mutable buf = ([byte])::with_capacity("time.Date(9999, time.September, 31, 23, 59, 59, 999999999, time.Local)".length())
    buf = buf.extend("time.Date(")
    buf = append_int_inner(buf, year, 0)
    if JANUARY <= month and month <= DECEMBER {
        buf = buf.extend(", time.")
        buf = buf.extend(long_month_names[month - 1])
    } else {
        buf = append_int_inner(buf, month as integer, 0)
    }
    buf = buf.extend(", ")
    buf = append_int_inner(buf, day, 0)
    buf = buf.extend(", ")
    buf = append_int_inner(buf, hour, 0)
    buf = buf.extend(", ")
    buf = append_int_inner(buf, minute, 0)
    buf = buf.extend(", ")
    buf = append_int_inner(buf, second, 0)
    buf = buf.extend(", ")
    buf = append_int_inner(buf, t.nanosecond(), 0)
    buf = buf.extend(", ")
    {
        let loc = t.location()
        when loc is {
            utc | nil => {
                buf = buf.extend("time.UTC")
            }
            local => {
                buf = buf.extend("time.Local")
            }
            _ => {
                buf = buf.extend("time.Location(")
                buf = buf.extend(quote_inner(loc.name))
                buf = buf.appending(')')
            }
        }
    }
    buf = buf.appending(')')
    return buf as string
}

// Time.format returns a textual representation of the time value formatted according
// to the layout defined by the argument. See the documentation for the
// constant called `LAYOUT` to see how to represent the layout format.
// The executable example for `Time.format` demonstrates the working
// of the layout string in detail and is a good reference.
export function (t: Time).format(layout: string) -> string {
    const BUF_SIZE = 64
    let mutable b: [byte] = nil
    let max = layout.length() + 10
    if max < BUF_SIZE {
        let buf: [byte; BUF_SIZE] = ([byte; 64])::zero()
        b = buf[..<0]
    } else {
        b = ([byte])::with_capacity(max)
    }
    b = t.append_format(b, layout)
    return b as string
}

// Time.append_format is like `Time.format` but appends the textual
// representation to b and returns the extended buffer.
export function (t: Time).append_format(b: [byte], layout: string) -> [byte] {
    when layout is {
        RFC3339 => {
            return t.append_format_rfc3339(b, false)
        }
        RFC3339_NANO => {
            return t.append_format_rfc3339(b, true)
        }
        _ => {
            return t.append_format_inner(b, layout)
        }
    }
}

function (t: Time).append_format_inner(mutable b: [byte], mutable layout: string) -> [byte] {
    let (name, offset, abs) = t.locabs()
    let days = abs.days()
    let mutable year: integer = -1
    let mutable month: Month = 0
    let mutable day: integer = 0
    let mutable yday: integer = -1
    let mutable hour: integer = -1
    let mutable min: integer = 0
    let mutable sec: integer = 0
    while layout != "" {
        let (prefix, std, suffix) = next_std_chunk_inner(layout)
        if prefix != "" {
            b = b.extend(prefix)
        }
        if std == 0 {
            break
        }
        layout = suffix
        if year < 0 and std & STD_NEED_DATE != 0 {
            (year, month, day) = days.date()
        }
        if yday < 0 and std & STD_NEED_YDAY != 0 {
            (_, yday) = days.year_yday()
        }
        if hour < 0 and std & STD_NEED_CLOCK != 0 {
            (hour, min, sec) = abs.clock()
        }
        when std & STD_MASK is {
            STD_YEAR => {
                let mutable y = year
                if y < 0 {
                    y = -y
                }
                b = append_int_inner(b, y % 100, 2)
            }
            STD_LONG_YEAR => {
                b = append_int_inner(b, year, 4)
            }
            STD_MONTH => {
                b = b.extend(month.string()[..<3])
            }
            STD_LONG_MONTH => {
                let m = month.string()
                b = b.extend(m)
            }
            STD_NUM_MONTH => {
                b = append_int_inner(b, month as integer, 0)
            }
            STD_ZERO_MONTH => {
                b = append_int_inner(b, month as integer, 2)
            }
            STD_WEEK_DAY => {
                b = b.extend(days.weekday().string()[..<3])
            }
            STD_LONG_WEEK_DAY => {
                let s = days.weekday().string()
                b = b.extend(s)
            }
            STD_DAY => {
                b = append_int_inner(b, day, 0)
            }
            STD_UNDER_DAY => {
                if day < 10 {
                    b = b.appending(' ')
                }
                b = append_int_inner(b, day, 0)
            }
            STD_ZERO_DAY => {
                b = append_int_inner(b, day, 2)
            }
            STD_UNDER_YEAR_DAY => {
                if yday < 100 {
                    b = b.appending(' ')
                    if yday < 10 {
                        b = b.appending(' ')
                    }
                }
                b = append_int_inner(b, yday, 0)
            }
            STD_ZERO_YEAR_DAY => {
                b = append_int_inner(b, yday, 3)
            }
            STD_HOUR => {
                b = append_int_inner(b, hour, 2)
            }
            STD_HOUR12 => {
                let mutable hr = hour % 12
                if hr == 0 {
                    hr = 12
                }
                b = append_int_inner(b, hr, 0)
            }
            STD_ZERO_HOUR12 => {
                let mutable hr = hour % 12
                if hr == 0 {
                    hr = 12
                }
                b = append_int_inner(b, hr, 2)
            }
            STD_MINUTE => {
                b = append_int_inner(b, min, 0)
            }
            STD_ZERO_MINUTE => {
                b = append_int_inner(b, min, 2)
            }
            STD_SECOND => {
                b = append_int_inner(b, sec, 0)
            }
            STD_ZERO_SECOND => {
                b = append_int_inner(b, sec, 2)
            }
            STD_PM => {
                if hour >= 12 {
                    b = b.extend("PM")
                } else {
                    b = b.extend("AM")
                }
            }
            STDPM => {
                if hour >= 12 {
                    b = b.extend("pm")
                } else {
                    b = b.extend("am")
                }
            }
            STD_ISO8601_TZ | STD_ISO8601_COLON_TZ | STD_ISO8601_SECONDS_TZ | STD_ISO8601_SHORT_TZ | STD_ISO8601_COLON_SECONDS_TZ | STD_NUM_TZ | STD_NUM_COLON_TZ | STD_NUM_SECONDS_TZ | STD_NUM_SHORT_TZ | STD_NUM_COLON_SECONDS_TZ => {
                if offset == 0 and (std == STD_ISO8601_TZ or std == STD_ISO8601_COLON_TZ or std == STD_ISO8601_SECONDS_TZ or std == STD_ISO8601_SHORT_TZ or std == STD_ISO8601_COLON_SECONDS_TZ) {
                    b = b.appending('Z')
                    break
                }
                let mutable zone = offset / 60
                let mutable absoffset = offset
                if zone < 0 {
                    b = b.appending('-')
                    zone = -zone
                    absoffset = -absoffset
                } else {
                    b = b.appending('+')
                }
                b = append_int_inner(b, zone / 60, 2)
                if std == STD_ISO8601_COLON_TZ or std == STD_NUM_COLON_TZ or std == STD_ISO8601_COLON_SECONDS_TZ or std == STD_NUM_COLON_SECONDS_TZ {
                    b = b.appending(':')
                }
                if std != STD_NUM_SHORT_TZ and std != STD_ISO8601_SHORT_TZ {
                    b = append_int_inner(b, zone % 60, 2)
                }
                if std == STD_ISO8601_SECONDS_TZ or std == STD_NUM_SECONDS_TZ or std == STD_NUM_COLON_SECONDS_TZ or std == STD_ISO8601_COLON_SECONDS_TZ {
                    if std == STD_NUM_COLON_SECONDS_TZ or std == STD_ISO8601_COLON_SECONDS_TZ {
                        b = b.appending(':')
                    }
                    b = append_int_inner(b, absoffset % 60, 2)
                }
            }
            STD_TZ => {
                if name != "" {
                    b = b.extend(name)
                    break
                }
                let mutable zone = offset / 60
                if zone < 0 {
                    b = b.appending('-')
                    zone = -zone
                } else {
                    b = b.appending('+')
                }
                b = append_int_inner(b, zone / 60, 2)
                b = append_int_inner(b, zone % 60, 2)
            }
            STD_FRAC_SECOND0 | STD_FRAC_SECOND9 => {
                b = append_nano(b, t.nanosecond(), std)
            }
        }
    }
    return b
}

//x:linkname err_bad time.errBad
let err_bad = errors::new("bad value for field")

// ParseError describes a problem parsing a time string.
export struct ParseError {
    export layout: string,
    export value: string,
    export layout_elem: string,
    export value_elem: string,
    export message: string,
}

//x:linkname new_parse_error time.newParseError
// new_parse_error creates a new ParseError.
// The provided value and valueElem are cloned to avoid escaping their values.
function new_parse_error(layout: string, value: string, layout_elem: string, value_elem: string, message: string) -> &ParseError {
    let value_copy = stringslite::clone(value)
    let value_elem_copy = stringslite::clone(value_elem)
    return &ParseError {
        layout: layout,
        value: value_copy,
        layout_elem: layout_elem,
        value_elem: value_elem_copy,
        message: message,
    }
}

const LOWERHEX = "0123456789abcdef"

const RUNE_SELF = 0x80

const RUNE_ERROR = '\uFFFD'

//x:linkname quote_inner time.quote
function quote_inner(s: string) -> string {
    let mutable buf = ([byte])::with_length_and_capacity(1, s.length() + 2)
    buf[0] = '"'
    for (i, c) in s {
        if c >= RUNE_SELF or c < ' ' {
            let mutable width: integer = 0
            if c == RUNE_ERROR {
                width = 1
                if i + 2 < s.length() and s[i..<i + 3] == RUNE_ERROR as string {
                    width = 3
                }
            } else {
                width = (c as string).length()
            }
            {
                let mutable j = 0
                while j < width {
                    buf = buf.extend("\\x")
                    buf = buf.appending(LOWERHEX[s[i + j] >> 4])
                    buf = buf.appending(LOWERHEX[s[i + j] & 0xF])
                    j += 1
                }
            }
        } else {
            if c == '"' or c == '\\' {
                buf = buf.appending('\\')
            }
            buf = buf.appending(c as byte)
        }
    }
    buf = buf.appending('"')
    return buf as string
}

// ParseError.error returns the string representation of a ParseError.
export function (e: &ParseError).error() -> string {
    if e.message == "" {
        return "parsing time " + quote_inner(e.value) + " as " + quote_inner(e.layout) + ": cannot parse " + quote_inner(e.value_elem) + " as " + quote_inner(e.layout_elem)
    }
    return "parsing time " + quote_inner(e.value) + e.message
}

// is_digit reports whether s[i] is in range and is a decimal digit.
function is_digit<Bytes: [byte] | string>(s: Bytes, i: integer) -> boolean {
    if s.length() <= i {
        return false
    }
    let c = s[i]
    return '0' <= c and c <= '9'
}

// getnum parses s[0:1] or s[0:2] (fixed forces s[0:2])
// as a decimal integer and returns the integer and the
// remainder of the string.
function getnum(s: string, fixed: boolean) -> (integer, string, Error) {
    if not is_digit(s, 0) {
        return (0, s, err_bad)
    }
    if not is_digit(s, 1) {
        if fixed {
            return (0, s, err_bad)
        }
        return ((s[0] - '0') as integer, s[1..], nil)
    }
    return (((s[0] - '0') as integer) * 10 + ((s[1] - '0') as integer), s[2..], nil)
}

// getnum3 parses s[0:1], s[0:2], or s[0:3] (fixed forces s[0:3])
// as a decimal integer and returns the integer and the remainder
// of the string.
function getnum3(s: string, fixed: boolean) -> (integer, string, Error) {
    let mutable n: integer = 0
    let mutable i: integer = 0
    {
        i = 0
        while i < 3 and is_digit(s, i) {
            n = n * 10 + ((s[i] - '0') as integer)
            i += 1
        }
    }
    if i == 0 or (fixed and i != 3) {
        return (0, s, err_bad)
    }
    return (n, s[i..], nil)
}

function cutspace(mutable s: string) -> string {
    while s.length() > 0 and s[0] == ' ' {
        s = s[1..]
    }
    return s
}

// skip removes the given prefix from value,
// treating runs of space characters as equivalent.
function skip(mutable value: string, mutable prefix: string) -> (string, Error) {
    while prefix.length() > 0 {
        if prefix[0] == ' ' {
            if value.length() > 0 and value[0] != ' ' {
                return (value, err_bad)
            }
            prefix = cutspace(prefix)
            value = cutspace(value)
            continue
        }
        if value.length() == 0 or value[0] != prefix[0] {
            return (value, err_bad)
        }
        prefix = prefix[1..]
        value = value[1..]
    }
    return (value, nil)
}

//x:linkname parse time.Parse
// parse parses a formatted string and returns the time value it represents.
// See the documentation for the constant called `LAYOUT` to see how to
// represent the format. The second argument must be parseable using
// the format string (layout) provided as the first argument.
// The example for `Time.format` demonstrates the working of the layout string
// in detail and is a good reference.
// When parsing (only), the input may contain a fractional second
// field immediately after the seconds field, even if the layout does not
// signify its presence. In that case either a comma or a decimal point
// followed by a maximal series of digits is parsed as a fractional second.
// Fractional seconds are truncated to nanosecond precision.
// Elements omitted from the layout are assumed to be zero or, when
// zero is impossible, one, so parsing "3:04pm" returns the time
// corresponding to Jan 1, year 0, 15:04:00 UTC (note that because the year is
// 0, this time is before the zero Time).
// Years must be in the range 0000..9999. The day of the week is checked
// for syntax but it is otherwise ignored.
// For layouts specifying the two-digit year 06, a value NN >= 69 will be treated
// as 19NN and a value NN < 69 will be treated as 20NN.
// Timestamps representing leap seconds (second 60) cannot be parsed.
// These are not representable by `Time`.
// The remainder of this comment describes the handling of time zones.
// In the absence of a time zone indicator, Parse returns a time in UTC.
// When parsing a time with a zone offset like -0700, if the offset corresponds
// to a time zone used by the current location (`local`), then Parse uses that
// location and zone in the returned time. Otherwise it records the time as
// being in a fabricated location with time fixed at the given zone offset.
// When parsing a time with a zone abbreviation like MST, if the zone abbreviation
// has a defined offset in the current location, then that offset is used.
// The zone abbreviation "UTC" is recognized as UTC regardless of location.
// If the zone abbreviation is unknown, Parse records the time as being
// in a fabricated location with the given zone abbreviation and a zero offset.
// This choice means that such a time can be parsed and reformatted with the
// same layout losslessly, but the exact instant used in the representation will
// differ by the actual zone offset. To avoid such problems, prefer time layouts
// that use a numeric zone offset, or use `parse_in_location`.
export function parse(layout: string, value: string) -> (Time, Error) {
    if layout == RFC3339 or layout == RFC3339_NANO {
        {
            let (t, ok) = parse_rfc3339_inner(value, local)
            if ok {
                return (t, nil)
            }
        }
    }
    return parse_inner(layout, value, utc, local)
}

//x:linkname parse_in_location time.ParseInLocation
// parse_in_location is like Parse but differs in two important ways.
// First, in the absence of time zone information, Parse interprets a time as UTC;
// ParseInLocation interprets the time as in the given location.
// Second, when given a zone offset or abbreviation, Parse tries to match it
// against the Local location; ParseInLocation uses the given location.
export function parse_in_location(layout: string, value: string, loc: &Location) -> (Time, Error) {
    if layout == RFC3339 or layout == RFC3339_NANO {
        {
            let (t, ok) = parse_rfc3339_inner(value, loc)
            if ok {
                return (t, nil)
            }
        }
    }
    return parse_inner(layout, value, loc, loc)
}

//x:linkname parse_inner time.parse
function parse_inner(mutable layout: string, mutable value: string, default_location: &Location, mutable local: &Location) -> (Time, Error) {
    let alayout = layout
    let avalue = value
    let mutable range_err_string = ""
    let mutable am_set = false
    let mutable pm_set = false
    let mutable year: integer = 0
    let mutable month: integer = -1
    let mutable day: integer = -1
    let mutable yday: integer = -1
    let mutable hour: integer = 0
    let mutable min: integer = 0
    let mutable sec: integer = 0
    let mutable nsec: integer = 0
    let mutable z: &Location = nil
    let mutable zone_offset: integer = -1
    let mutable zone_name: string = ""
    loop {
        let mutable err: Error = nil
        let (prefix, mutable std, suffix) = next_std_chunk_inner(layout)
        let stdstr = layout[prefix.length()..<layout.length() - suffix.length()]
        (value, err) = skip(value, prefix)
        if err != nil {
            return (Time {}, new_parse_error(alayout, avalue, prefix, value, ""))
        }
        if std == 0 {
            if value.length() != 0 {
                return (Time {}, new_parse_error(alayout, avalue, "", value, ": extra text: " + quote_inner(value)))
            }
            break
        }
        layout = suffix
        let mutable p: string = ""
        let hold = value
        when std & STD_MASK is {
            STD_YEAR => {
                if value.length() < 2 {
                    err = err_bad
                    break
                }
                (p, value) = (value[0..<2], value[2..])
                (year, err) = atoi(p)
                if err != nil {
                    break
                }
                if year >= 69 {
                    year += 1900
                } else {
                    year += 2000
                }
            }
            STD_LONG_YEAR => {
                if value.length() < 4 or not is_digit(value, 0) {
                    err = err_bad
                    break
                }
                (p, value) = (value[0..<4], value[4..])
                (year, err) = atoi(p)
            }
            STD_MONTH => {
                (month, value, err) = lookup(short_month_names, value)
                month += 1
            }
            STD_LONG_MONTH => {
                (month, value, err) = lookup(long_month_names, value)
                month += 1
            }
            STD_NUM_MONTH | STD_ZERO_MONTH => {
                (month, value, err) = getnum(value, std == STD_ZERO_MONTH)
                if err == nil and (month <= 0 or 12 < month) {
                    range_err_string = "month"
                }
            }
            STD_WEEK_DAY => {
                (_, value, err) = lookup(short_day_names, value)
            }
            STD_LONG_WEEK_DAY => {
                (_, value, err) = lookup(long_day_names, value)
            }
            STD_DAY | STD_UNDER_DAY | STD_ZERO_DAY => {
                if std == STD_UNDER_DAY and value.length() > 0 and value[0] == ' ' {
                    value = value[1..]
                }
                (day, value, err) = getnum(value, std == STD_ZERO_DAY)
            }
            STD_UNDER_YEAR_DAY | STD_ZERO_YEAR_DAY => {
                {
                    let mutable i = 0
                    while i < 2 {
                        if std == STD_UNDER_YEAR_DAY and value.length() > 0 and value[0] == ' ' {
                            value = value[1..]
                        }
                        i += 1
                    }
                }
                (yday, value, err) = getnum3(value, std == STD_ZERO_YEAR_DAY)
            }
            STD_HOUR => {
                (hour, value, err) = getnum(value, false)
                if hour < 0 or 24 <= hour {
                    range_err_string = "hour"
                }
            }
            STD_HOUR12 | STD_ZERO_HOUR12 => {
                (hour, value, err) = getnum(value, std == STD_ZERO_HOUR12)
                if hour < 0 or 12 < hour {
                    range_err_string = "hour"
                }
            }
            STD_MINUTE | STD_ZERO_MINUTE => {
                (min, value, err) = getnum(value, std == STD_ZERO_MINUTE)
                if min < 0 or 60 <= min {
                    range_err_string = "minute"
                }
            }
            STD_SECOND | STD_ZERO_SECOND => {
                (sec, value, err) = getnum(value, std == STD_ZERO_SECOND)
                if err != nil {
                    break
                }
                if sec < 0 or 60 <= sec {
                    range_err_string = "second"
                    break
                }
                if value.length() >= 2 and comma_or_period(value[0]) and is_digit(value, 1) {
                    (_, std, _) = next_std_chunk_inner(layout)
                    std &= STD_MASK
                    if std == STD_FRAC_SECOND0 or std == STD_FRAC_SECOND9 {
                        break
                    }
                    let mutable n = 2
                    while n < value.length() and is_digit(value, n) {
                        n += 1
                    }
                    (nsec, range_err_string, err) = parse_nanoseconds(value, n)
                    value = value[n..]
                }
            }
            STD_PM => {
                if value.length() < 2 {
                    err = err_bad
                    break
                }
                (p, value) = (value[0..<2], value[2..])
                when p is {
                    "PM" => {
                        pm_set = true
                    }
                    "AM" => {
                        am_set = true
                    }
                    _ => {
                        err = err_bad
                    }
                }
            }
            STDPM => {
                if value.length() < 2 {
                    err = err_bad
                    break
                }
                (p, value) = (value[0..<2], value[2..])
                when p is {
                    "pm" => {
                        pm_set = true
                    }
                    "am" => {
                        am_set = true
                    }
                    _ => {
                        err = err_bad
                    }
                }
            }
            STD_ISO8601_TZ | STD_ISO8601_SHORT_TZ | STD_ISO8601_COLON_TZ | STD_ISO8601_SECONDS_TZ | STD_ISO8601_COLON_SECONDS_TZ => {
                if value.length() >= 1 and value[0] == 'Z' {
                    value = value[1..]
                    z = utc
                    break
                }
                {
                    let mutable sign: string = ""
                    let mutable hour: string = ""
                    let mutable min: string = ""
                    let mutable seconds: string = ""
                    if std == STD_ISO8601_COLON_TZ or std == STD_NUM_COLON_TZ {
                        if value.length() < 6 {
                            err = err_bad
                            break
                        }
                        if value[3] != ':' {
                            err = err_bad
                            break
                        }
                        (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[4..<6], "00", value[6..])
                    } else if std == STD_NUM_SHORT_TZ or std == STD_ISO8601_SHORT_TZ {
                        if value.length() < 3 {
                            err = err_bad
                            break
                        }
                        (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], "00", "00", value[3..])
                    } else if std == STD_ISO8601_COLON_SECONDS_TZ or std == STD_NUM_COLON_SECONDS_TZ {
                        if value.length() < 9 {
                            err = err_bad
                            break
                        }
                        if value[3] != ':' or value[6] != ':' {
                            err = err_bad
                            break
                        }
                        (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[4..<6], value[7..<9], value[9..])
                    } else if std == STD_ISO8601_SECONDS_TZ or std == STD_NUM_SECONDS_TZ {
                        if value.length() < 7 {
                            err = err_bad
                            break
                        }
                        (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[3..<5], value[5..<7], value[7..])
                    } else {
                        if value.length() < 5 {
                            err = err_bad
                            break
                        }
                        (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[3..<5], "00", value[5..])
                    }
                    let mutable hr: integer = 0
                    let mutable mm: integer = 0
                    let mutable ss: integer = 0
                    (hr, _, err) = getnum(hour, true)
                    if err == nil {
                        (mm, _, err) = getnum(min, true)
                        if err == nil {
                            (ss, _, err) = getnum(seconds, true)
                        }
                    }
                    if hr > 24 {
                        range_err_string = "time zone offset hour"
                    }
                    if mm > 60 {
                        range_err_string = "time zone offset minute"
                    }
                    if ss > 60 {
                        range_err_string = "time zone offset second"
                    }
                    zone_offset = (hr * 60 + mm) * 60 + ss
                    when sign[0] is {
                        '+' => {
                        }
                        '-' => {
                            zone_offset = -zone_offset
                        }
                        _ => {
                            err = err_bad
                        }
                    }
                }
            }
            STD_NUM_TZ | STD_NUM_SHORT_TZ | STD_NUM_COLON_TZ | STD_NUM_SECONDS_TZ | STD_NUM_COLON_SECONDS_TZ => {
                let mutable sign: string = ""
                let mutable hour: string = ""
                let mutable min: string = ""
                let mutable seconds: string = ""
                if std == STD_ISO8601_COLON_TZ or std == STD_NUM_COLON_TZ {
                    if value.length() < 6 {
                        err = err_bad
                        break
                    }
                    if value[3] != ':' {
                        err = err_bad
                        break
                    }
                    (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[4..<6], "00", value[6..])
                } else if std == STD_NUM_SHORT_TZ or std == STD_ISO8601_SHORT_TZ {
                    if value.length() < 3 {
                        err = err_bad
                        break
                    }
                    (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], "00", "00", value[3..])
                } else if std == STD_ISO8601_COLON_SECONDS_TZ or std == STD_NUM_COLON_SECONDS_TZ {
                    if value.length() < 9 {
                        err = err_bad
                        break
                    }
                    if value[3] != ':' or value[6] != ':' {
                        err = err_bad
                        break
                    }
                    (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[4..<6], value[7..<9], value[9..])
                } else if std == STD_ISO8601_SECONDS_TZ or std == STD_NUM_SECONDS_TZ {
                    if value.length() < 7 {
                        err = err_bad
                        break
                    }
                    (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[3..<5], value[5..<7], value[7..])
                } else {
                    if value.length() < 5 {
                        err = err_bad
                        break
                    }
                    (sign, hour, min, seconds, value) = (value[0..<1], value[1..<3], value[3..<5], "00", value[5..])
                }
                let mutable hr: integer = 0
                let mutable mm: integer = 0
                let mutable ss: integer = 0
                (hr, _, err) = getnum(hour, true)
                if err == nil {
                    (mm, _, err) = getnum(min, true)
                    if err == nil {
                        (ss, _, err) = getnum(seconds, true)
                    }
                }
                if hr > 24 {
                    range_err_string = "time zone offset hour"
                }
                if mm > 60 {
                    range_err_string = "time zone offset minute"
                }
                if ss > 60 {
                    range_err_string = "time zone offset second"
                }
                zone_offset = (hr * 60 + mm) * 60 + ss
                when sign[0] is {
                    '+' => {
                    }
                    '-' => {
                        zone_offset = -zone_offset
                    }
                    _ => {
                        err = err_bad
                    }
                }
            }
            STD_TZ => {
                if value.length() >= 3 and value[0..<3] == "UTC" {
                    z = utc
                    value = value[3..]
                    break
                }
                let (n, ok) = parse_time_zone_inner(value)
                if not ok {
                    err = err_bad
                    break
                }
                (zone_name, value) = (value[..<n], value[n..])
            }
            STD_FRAC_SECOND0 => {
                let ndigit = 1 + digits_len(std)
                if value.length() < ndigit {
                    err = err_bad
                    break
                }
                (nsec, range_err_string, err) = parse_nanoseconds(value, ndigit)
                value = value[ndigit..]
            }
            STD_FRAC_SECOND9 => {
                if value.length() < 2 or not comma_or_period(value[0]) or value[1] < '0' or '9' < value[1] {
                    break
                }
                let mutable i = 0
                while i + 1 < value.length() and '0' <= value[i + 1] and value[i + 1] <= '9' {
                    i += 1
                }
                (nsec, range_err_string, err) = parse_nanoseconds(value, 1 + i)
                value = value[1 + i..]
            }
        }
        if range_err_string != "" {
            return (Time {}, new_parse_error(alayout, avalue, stdstr, value, ": " + range_err_string + " out of range"))
        }
        if err != nil {
            return (Time {}, new_parse_error(alayout, avalue, stdstr, hold, ""))
        }
    }
    if pm_set and hour < 12 {
        hour += 12
    } else if am_set and hour == 12 {
        hour = 0
    }
    if yday >= 0 {
        let mutable d: integer = 0
        let mutable m: integer = 0
        if is_leap(year) {
            if yday == 31 + 29 {
                m = FEBRUARY as integer
                d = 29
            } else if yday > 31 + 29 {
                yday -= 1
            }
        }
        if yday < 1 or yday > 365 {
            return (Time {}, new_parse_error(alayout, avalue, "", value, ": day-of-year out of range"))
        }
        if m == 0 {
            m = (yday - 1) / 31 + 1
            if days_before((m + 1) as Month) < yday {
                m += 1
            }
            d = yday - days_before(m as Month)
        }
        if month >= 0 and month != m {
            return (Time {}, new_parse_error(alayout, avalue, "", value, ": day-of-year does not match month"))
        }
        month = m
        if day >= 0 and day != d {
            return (Time {}, new_parse_error(alayout, avalue, "", value, ": day-of-year does not match day"))
        }
        day = d
    } else {
        if month < 0 {
            month = JANUARY as integer
        }
        if day < 0 {
            day = 1
        }
    }
    if day < 1 or day > days_in_inner(month as Month, year) {
        return (Time {}, new_parse_error(alayout, avalue, "", value, ": day out of range"))
    }
    if z != nil {
        return (date(year, month as Month, day, hour, min, sec, nsec, z), nil)
    }
    if zone_offset != -1 {
        let mutable t = date(year, month as Month, day, hour, min, sec, nsec, utc)
        t.add_sec(-(zone_offset as int64))
        let (name, offset, _, _, _) = local.lookup(t.unix_sec())
        if offset == zone_offset and (zone_name == "" or name == zone_name) {
            t.set_loc(local)
            return (t, nil)
        }
        let zone_name_copy = stringslite::clone(zone_name)
        t.set_loc(fixed_zone(zone_name_copy, zone_offset))
        return (t, nil)
    }
    if zone_name != "" {
        let mutable t = date(year, month as Month, day, hour, min, sec, nsec, utc)
        let (mutable offset, ok) = local.lookup_name(zone_name, t.unix_sec())
        if ok {
            t.add_sec(-(offset as int64))
            t.set_loc(local)
            return (t, nil)
        }
        if zone_name.length() > 3 and zone_name[..<3] == "GMT" {
            (offset, _) = atoi(zone_name[3..])
            offset *= 3600
        }
        let zone_name_copy = stringslite::clone(zone_name)
        t.set_loc(fixed_zone(zone_name_copy, offset))
        return (t, nil)
    }
    return (date(year, month as Month, day, hour, min, sec, nsec, default_location), nil)
}

//x:linkname parse_time_zone_inner time.parseTimeZone
// parse_time_zone_inner parses a time zone string and returns its length. Time zones
// are human-generated and unpredictable. We can't do precise error checking.
// On the other hand, for a correct parse there must be a time zone at the
// beginning of the string, so it's almost always true that there's one
// there. We look at the beginning of the string for a run of upper-case letters.
// If there are more than 5, it's an error.
// If there are 4 or 5 and the last is a T, it's a time zone.
// If there are 3, it's a time zone.
// Otherwise, other than special cases, it's not a time zone.
// GMT is special because it can have an hour offset.
function parse_time_zone_inner(value: string) -> (integer, boolean) {
    let mutable length: integer = 0
    if value.length() < 3 {
        return (0, false)
    }
    if value.length() >= 4 and (value[..<4] == "ChST" or value[..<4] == "MeST") {
        return (4, true)
    }
    if value[..<3] == "GMT" {
        length = parse_gmt(value)
        return (length, true)
    }
    if value[0] == '+' or value[0] == '-' {
        length = parse_signed_offset(value)
        let ok = length > 0
        return (length, ok)
    }
    let mutable n_upper: integer = 0
    {
        n_upper = 0
        while n_upper < 6 {
            if n_upper >= value.length() {
                break
            }
            {
                let c = value[n_upper]
                if c < 'A' or 'Z' < c {
                    break
                }
            }
            n_upper += 1
        }
    }
    when n_upper is {
        0 | 1 | 2 | 6 => {
            return (0, false)
        }
        5 => {
            if value[4] == 'T' {
                return (5, true)
            }
        }
        4 => {
            if value[3] == 'T' or value[..<4] == "WITA" {
                return (4, true)
            }
        }
        3 => {
            return (3, true)
        }
    }
    return (0, false)
}

//x:linkname parse_gmt time.parseGMT
// parse_gmt parses a GMT time zone. The input string is known to start "GMT".
// The function checks whether that is followed by a sign and a number in the
// range -23 through +23 excluding zero.
function parse_gmt(mutable value: string) -> integer {
    value = value[3..]
    if value.length() == 0 {
        return 3
    }
    return 3 + parse_signed_offset(value)
}

//x:linkname parse_signed_offset time.parseSignedOffset
// parse_signed_offset parses a signed timezone offset (e.g. "+03" or "-04").
// The function checks for a signed number in the range -23 through +23 excluding zero.
// Returns length of the found offset string or 0 otherwise.
function parse_signed_offset(value: string) -> integer {
    let sign = value[0]
    if sign != '-' and sign != '+' {
        return 0
    }
    let (x, rem, err) = leading_int(value[1..])
    if err != nil or value[1..] == rem {
        return 0
    }
    if x > 23 {
        return 0
    }
    return value.length() - rem.length()
}

//x:linkname comma_or_period time.commaOrPeriod
function comma_or_period(b: byte) -> boolean {
    return b == '.' or b == ','
}

function parse_nanoseconds<Bytes: [byte] | string>(mutable value: Bytes, mutable nbytes: integer) -> (integer, string, Error) {
    let mutable ns: integer = 0
    let mutable range_err_string: string = ""
    let mutable err: Error = nil
    if not comma_or_period(value[0]) {
        err = err_bad
        return (ns, range_err_string, err)
    }
    if nbytes > 10 {
        value = value[..<10]
        nbytes = 10
    }
    {
        (ns, err) = atoi(value[1..<nbytes])
        if err != nil {
            return (ns, range_err_string, err)
        }
    }
    if ns < 0 {
        range_err_string = "fractional second"
        return (ns, range_err_string, err)
    }
    let scale_digits = 10 - nbytes
    {
        let mutable i = 0
        while i < scale_digits {
            ns *= 10
            i += 1
        }
    }
    return (ns, range_err_string, err)
}

//x:linkname err_leading_int time.errLeadingInt
let err_leading_int = errors::new("time: bad [0-9]*")

// leading_int consumes the leading [0-9]* from s.
function leading_int<Bytes: [byte] | string>(s: Bytes) -> (uint64, Bytes, Error) {
    let mutable x: uint64 = 0
    let rem: Bytes = Bytes::zero()
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        if c < '0' or c > '9' {
            break
        }
        if x > (1 << 63) / 10 {
            return (0, rem, err_leading_int)
        }
        x = x * 10 + (c as uint64) - '0'
        if x > 1 << 63 {
            return (0, rem, err_leading_int)
        }
        i += 1
    }
    return (x, s[i..], nil)
}

//x:linkname leading_fraction time.leadingFraction
// leading_fraction consumes the leading [0-9]* from s.
// It is used only for fractions, so does not return an error on overflow,
// it just stops accumulating precision.
function leading_fraction(s: string) -> (uint64, float, string) {
    let mutable x: uint64 = 0
    let mutable scale: float = 0.0
    let mutable i = 0
    scale = 1
    let mutable overflow = false
    while i < s.length() {
        let c = s[i]
        if c < '0' or c > '9' {
            break
        }
        if overflow {
            i += 1
            continue
        }
        if x > ((1 << 63) - 1) / 10 {
            overflow = true
            i += 1
            continue
        }
        let y = x * 10 + (c as uint64) - '0'
        if y > 1 << 63 {
            overflow = true
            i += 1
            continue
        }
        x = y
        scale *= 10
        i += 1
    }
    return (x, scale, s[i..])
}

// ParseDurationError describes a problem parsing a duration string.
struct ParseDurationError {
    message: string,
    value: string,
}

export function (e: &ParseDurationError).error() -> string {
    return "time: " + e.message + " " + quote_inner(e.value)
}

//x:linkname unit_map time.unitMap
let unit_map: {string: uint64} = {
    "ns": NANOSECOND as uint64,
    "us": MICROSECOND as uint64,
    "µs": MICROSECOND as uint64,
    "μs": MICROSECOND as uint64,
    "ms": MILLISECOND as uint64,
    "s": SECOND as uint64,
    "m": MINUTE as uint64,
    "h": HOUR as uint64,
}

//x:linkname parse_duration time.ParseDuration
// parse_duration parses a duration string.
// A duration string is a possibly signed sequence of
// decimal numbers, each with optional fraction and a unit suffix,
// such as "300ms", "-1.5h" or "2h45m".
// Valid time units are "ns", "us" (or "µs"), "ms", "s", "m", "h".
export function parse_duration(mutable s: string) -> (Duration, Error) {
    let orig = s
    let mutable d: uint64 = 0
    let mutable neg = false
    if s != "" {
        let c = s[0]
        if c == '-' or c == '+' {
            neg = c == '-'
            s = s[1..]
        }
    }
    if s == "0" {
        return (0, nil)
    }
    if s == "" {
        return (0, &ParseDurationError { message: "invalid duration", value: orig })
    }
    while s != "" {
        let mutable v: uint64 = 0
        let mutable f: uint64 = 0
        let mutable scale: float = 1
        let mutable err: Error = nil
        if not (s[0] == '.' or ('0' <= s[0] and s[0] <= '9')) {
            return (0, &ParseDurationError { message: "invalid duration", value: orig })
        }
        let pl = s.length()
        (v, s, err) = leading_int(s)
        if err != nil {
            return (0, &ParseDurationError { message: "invalid duration", value: orig })
        }
        let pre = pl != s.length()
        let mutable post = false
        if s != "" and s[0] == '.' {
            s = s[1..]
            let pl = s.length()
            (f, scale, s) = leading_fraction(s)
            post = pl != s.length()
        }
        if not pre and not post {
            return (0, &ParseDurationError { message: "invalid duration", value: orig })
        }
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if c == '.' or ('0' <= c and c <= '9') {
                break
            }
            i += 1
        }
        if i == 0 {
            return (0, &ParseDurationError { message: "missing unit in duration", value: orig })
        }
        let u = s[..<i]
        s = s[i..]
        let (unit_val, ok) = unit_map[u]
        if not ok {
            return (0, &ParseDurationError { message: "unknown unit " + quote_inner(u) + " in duration", value: orig })
        }
        if v > (1 << 63) / unit_val {
            return (0, &ParseDurationError { message: "invalid duration", value: orig })
        }
        v *= unit_val
        if f > 0 {
            v += ((f as float) * ((unit_val as float) / scale)) as uint64
            if v > 1 << 63 {
                return (0, &ParseDurationError { message: "invalid duration", value: orig })
            }
        }
        d += v
        if d > 1 << 63 {
            return (0, &ParseDurationError { message: "invalid duration", value: orig })
        }
    }
    if neg {
        return (-(d as Duration), nil)
    }
    if d > (1 << 63) - 1 {
        return (0, &ParseDurationError { message: "invalid duration", value: orig })
    }
    return (d as Duration, nil)
}
