// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/time/format_rfc3339.x
module time

import errors
import unsafe as _

function (t: Time).append_format_rfc3339(mutable b: [byte], nanos: boolean) -> [byte] {
    let (_, offset, abs) = t.locabs()
    let (year, month, day) = abs.days().date()
    b = append_int_inner(b, year, 4)
    b = b.appending('-')
    b = append_int_inner(b, month as integer, 2)
    b = b.appending('-')
    b = append_int_inner(b, day, 2)
    b = b.appending('T')
    let (hour, min, sec) = abs.clock()
    b = append_int_inner(b, hour, 2)
    b = b.appending(':')
    b = append_int_inner(b, min, 2)
    b = b.appending(':')
    b = append_int_inner(b, sec, 2)
    if nanos {
        let std = std_frac_second(STD_FRAC_SECOND9, 9, '.')
        b = append_nano(b, t.nanosecond(), std)
    }
    if offset == 0 {
        return b.appending('Z')
    }
    let mutable zone = offset / 60
    if zone < 0 {
        b = b.appending('-')
        zone = -zone
    } else {
        b = b.appending('+')
    }
    b = append_int_inner(b, zone / 60, 2)
    b = b.appending(':')
    b = append_int_inner(b, zone % 60, 2)
    return b
}

function (t: Time).append_strict_rfc3339(mutable b: [byte]) -> ([byte], Error) {
    let n0 = b.length()
    b = t.append_format_rfc3339(b, true)
    let num2 = function(b: [byte]) -> byte {
        return 10 * (b[0] - '0') + (b[1] - '0')
    }
    when {
        b[n0 + "9999".length()] != '-' => {
            return (b, errors::new("year outside of range [0,9999]"))
        }
        b[b.length() - 1] != 'Z' => {
            let c = b[b.length() - "Z07:00".length()]
            if ('0' <= c and c <= '9') or num2(b[b.length() - "07:00".length()..]) >= 24 {
                return (b, errors::new("timezone hour outside of range [0,23]"))
            }
        }
    }
    return (b, nil)
}

function parse_rfc3339_inner<Bytes: [byte] | string>(mutable s: Bytes, mutable local: &Location) -> (Time, boolean) {
    let mutable ok = true
    let parse_uint = function(s: Bytes, min: integer, max: integer) -> integer {
        let mutable x: integer = 0
        for c in s as [byte] {
            if c < '0' or '9' < c {
                ok = false
                return min
            }
            x = x * 10 + (c as integer) - '0'
        }
        if x < min or max < x {
            ok = false
            return min
        }
        return x
    }
    if s.length() < "2006-01-02T15:04:05".length() {
        return (Time {}, false)
    }
    let year = parse_uint(s[0..<4], 0, 9999)
    let month = parse_uint(s[5..<7], 1, 12)
    let day = parse_uint(s[8..<10], 1, days_in_inner(month as Month, year))
    let hour = parse_uint(s[11..<13], 0, 23)
    let min = parse_uint(s[14..<16], 0, 59)
    let sec = parse_uint(s[17..<19], 0, 59)
    if not ok or not (s[4] == '-' and s[7] == '-' and s[10] == 'T' and s[13] == ':' and s[16] == ':') {
        return (Time {}, false)
    }
    s = s[19..]
    let mutable nsec: integer = 0
    if s.length() >= 2 and s[0] == '.' and is_digit(s, 1) {
        let mutable n = 2
        while n < s.length() and is_digit(s, n) {
            n += 1
        }
        (nsec, _, _) = parse_nanoseconds(s, n)
        s = s[n..]
    }
    let mutable t = date(year, month as Month, day, hour, min, sec, nsec, utc)
    if s.length() != 1 or s[0] != 'Z' {
        if s.length() != "-07:00".length() {
            return (Time {}, false)
        }
        let hr = parse_uint(s[1..<3], 0, 23)
        let mm = parse_uint(s[4..<6], 0, 59)
        if not ok or not ((s[0] == '-' or s[0] == '+') and s[3] == ':') {
            return (Time {}, false)
        }
        let mutable zone_offset = (hr * 60 + mm) * 60
        if s[0] == '-' {
            zone_offset *= -1
        }
        t.add_sec(-(zone_offset as int64))
        {
            let (_, offset, _, _, _) = local.lookup(t.unix_sec())
            if offset == zone_offset {
                t.set_loc(local)
            } else {
                t.set_loc(fixed_zone("", zone_offset))
            }
        }
    }
    return (t, true)
}

//x:linkname parse_strict_rfc3339 time.parseStrictRFC3339
function parse_strict_rfc3339(b: [byte]) -> (Time, Error) {
    let (t, ok) = parse_rfc3339_inner(b, local)
    if not ok {
        let (t, err) = parse(RFC3339, b as string)
        if err != nil {
            return (Time {}, err)
        }
        let num2 = function(b: [byte]) -> byte {
            return 10 * (b[0] - '0') + (b[1] - '0')
        }
        when {
            true => {
                return (t, nil)
            }
            b["2006-01-02T".length() + 1] == ':' => {
                return (Time {}, &ParseError {
                    layout: RFC3339,
                    value: b as string,
                    layout_elem: "15",
                    value_elem: b["2006-01-02T".length()..][..<1] as string,
                    message: "",
                })
            }
            b["2006-01-02T15:04:05".length()] == ',' => {
                return (Time {}, &ParseError { layout: RFC3339, value: b as string, layout_elem: ".", value_elem: ",", message: "" })
            }
            b[b.length() - 1] != 'Z' => {
                when {
                    num2(b[b.length() - "07:00".length()..]) >= 24 => {
                        return (Time {}, &ParseError {
                            layout: RFC3339,
                            value: b as string,
                            layout_elem: "Z07:00",
                            value_elem: b[b.length() - "Z07:00".length()..] as string,
                            message: ": timezone hour out of range",
                        })
                    }
                    num2(b[b.length() - "00".length()..]) >= 60 => {
                        return (Time {}, &ParseError {
                            layout: RFC3339,
                            value: b as string,
                            layout_elem: "Z07:00",
                            value_elem: b[b.length() - "Z07:00".length()..] as string,
                            message: ": timezone minute out of range",
                        })
                    }
                }
            }
            _ => {
                return (Time {}, &ParseError { layout: RFC3339, value: b as string, layout_elem: RFC3339, value_elem: b as string, message: "" })
            }
        }
    }
    return (t, nil)
}
