// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/time_test.go
module time_test

import bytes
import encoding.gob
import encoding.json
import fmt
import internal.goexperiment
import math
import math.big
import math.rand
import os
import runtime
import slices
import strings
import sync
import testing
import testing.quick
import time as .
import unsafe as _

//go:linkname test_internal time.TestInternal
export function test_internal(mutable t: &testing::T) {
    for (_, tt) in internal_tests {
        t.run(tt.name, function(t: &testing::T) {
            tt.test(t)
        })
    }
}

//go:linkname test_zero_time time.TestZeroTime
export function test_zero_time(mutable t: &testing::T) {
    let zero: Time = time::Time {}
    let (year, month, day) = zero.date()
    let (hour, min, sec) = zero.clock()
    let nsec = zero.nanosecond()
    let yday = zero.year_day()
    let wday = zero.weekday()
    if year != 1 or month != JANUARY or day != 1 or hour != 0 or min != 0 or sec != 0 or nsec != 0 or yday != 1 or wday != MONDAY {
        t.errorf("zero time = %v %v %v year %v %02d:%02d:%02d.%09d yday %d want Monday Jan 1 year 1 00:00:00.000000000 yday 1", wday, month, day, year, hour, min, sec, nsec, yday)
    }
}

//go:linkname test_zone_data time.TestZoneData
// We should be in PST/PDT, but if the time zone files are missing we
// won't be. The purpose of this test is to at least explain why some of
// the subsequent tests fail.
export function test_zone_data(mutable t: &testing::T) {
    let lt = now()
    {
        let (name, off) = lt.zone()
        if off != -8 * 60 * 60 and off != -7 * 60 * 60 {
            t.errorf("Unable to find US Pacific time zone data for testing; time zone is %q offset %d", name, off)
            t.error("Likely problem: the time zone files have not been installed.")
        }
    }
}

// ParsedTime is the struct representing a parsed time value.
struct ParsedTime {
    export year: integer,
    export month: Month,
    export day: integer,
    export hour: integer,
    export minute: integer,
    export second: integer,
    export nanosecond: integer,
    export weekday: Weekday,
    export zone_offset: integer,
    export zone: string,
}

export struct TimeTest {
    seconds: int64,
    golden: ParsedTime,
}

let utctests: [TimeTest] = [TimeTest { seconds: 0, golden: ParsedTime {
    year: 1970,
    month: JANUARY,
    day: 1,
    hour: 0,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: THURSDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: 1221681866, golden: ParsedTime {
    year: 2008,
    month: SEPTEMBER,
    day: 17,
    hour: 20,
    minute: 4,
    second: 26,
    nanosecond: 0,
    weekday: WEDNESDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: -1221681866, golden: ParsedTime {
    year: 1931,
    month: APRIL,
    day: 16,
    hour: 3,
    minute: 55,
    second: 34,
    nanosecond: 0,
    weekday: THURSDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: -11644473600, golden: ParsedTime {
    year: 1601,
    month: JANUARY,
    day: 1,
    hour: 0,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: MONDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: 599529660, golden: ParsedTime {
    year: 1988,
    month: DECEMBER,
    day: 31,
    hour: 0,
    minute: 1,
    second: 0,
    nanosecond: 0,
    weekday: SATURDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: 978220860, golden: ParsedTime {
    year: 2000,
    month: DECEMBER,
    day: 31,
    hour: 0,
    minute: 1,
    second: 0,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: 0,
    zone: "UTC",
} }]

let nanoutctests: [TimeTest] = [TimeTest { seconds: 0, golden: ParsedTime {
    year: 1970,
    month: JANUARY,
    day: 1,
    hour: 0,
    minute: 0,
    second: 0,
    nanosecond: 1e8,
    weekday: THURSDAY,
    zone_offset: 0,
    zone: "UTC",
} }, TimeTest { seconds: 1221681866, golden: ParsedTime {
    year: 2008,
    month: SEPTEMBER,
    day: 17,
    hour: 20,
    minute: 4,
    second: 26,
    nanosecond: 2e8,
    weekday: WEDNESDAY,
    zone_offset: 0,
    zone: "UTC",
} }]

let localtests: [TimeTest] = [TimeTest { seconds: 0, golden: ParsedTime {
    year: 1969,
    month: DECEMBER,
    day: 31,
    hour: 16,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: WEDNESDAY,
    zone_offset: -8 * 60 * 60,
    zone: "PST",
} }, TimeTest { seconds: 1221681866, golden: ParsedTime {
    year: 2008,
    month: SEPTEMBER,
    day: 17,
    hour: 13,
    minute: 4,
    second: 26,
    nanosecond: 0,
    weekday: WEDNESDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }, TimeTest { seconds: 2159200800, golden: ParsedTime {
    year: 2038,
    month: JUNE,
    day: 3,
    hour: 11,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: THURSDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }, TimeTest { seconds: 2152173599, golden: ParsedTime {
    year: 2038,
    month: MARCH,
    day: 14,
    hour: 1,
    minute: 59,
    second: 59,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -8 * 60 * 60,
    zone: "PST",
} }, TimeTest { seconds: 2152173600, golden: ParsedTime {
    year: 2038,
    month: MARCH,
    day: 14,
    hour: 3,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }, TimeTest { seconds: 2152173601, golden: ParsedTime {
    year: 2038,
    month: MARCH,
    day: 14,
    hour: 3,
    minute: 0,
    second: 1,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }, TimeTest { seconds: 2172733199, golden: ParsedTime {
    year: 2038,
    month: NOVEMBER,
    day: 7,
    hour: 1,
    minute: 59,
    second: 59,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }, TimeTest { seconds: 2172733200, golden: ParsedTime {
    year: 2038,
    month: NOVEMBER,
    day: 7,
    hour: 1,
    minute: 0,
    second: 0,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -8 * 60 * 60,
    zone: "PST",
} }, TimeTest { seconds: 2172733201, golden: ParsedTime {
    year: 2038,
    month: NOVEMBER,
    day: 7,
    hour: 1,
    minute: 0,
    second: 1,
    nanosecond: 0,
    weekday: SUNDAY,
    zone_offset: -8 * 60 * 60,
    zone: "PST",
} }]

let nanolocaltests: [TimeTest] = [TimeTest { seconds: 0, golden: ParsedTime {
    year: 1969,
    month: DECEMBER,
    day: 31,
    hour: 16,
    minute: 0,
    second: 0,
    nanosecond: 1e8,
    weekday: WEDNESDAY,
    zone_offset: -8 * 60 * 60,
    zone: "PST",
} }, TimeTest { seconds: 1221681866, golden: ParsedTime {
    year: 2008,
    month: SEPTEMBER,
    day: 17,
    hour: 13,
    minute: 4,
    second: 26,
    nanosecond: 3e8,
    weekday: WEDNESDAY,
    zone_offset: -7 * 60 * 60,
    zone: "PDT",
} }]

function same(t: Time, u: &ParsedTime) -> boolean {
    let (year, month, day) = t.date()
    let (hour, min, sec) = t.clock()
    let (name, offset) = t.zone()
    if year != u.year or month != u.month or day != u.day or hour != u.hour or min != u.minute or sec != u.second or name != u.zone or offset != u.zone_offset {
        return false
    }
    return t.year() == u.year and t.month() == u.month and t.day() == u.day and t.hour() == u.hour and t.minute() == u.minute and t.second() == u.second and t.nanosecond() == u.nanosecond and t.weekday() == u.weekday
}

//go:linkname test_unix_utc time.TestUnixUTC
export function test_unix_utc(mutable t: &testing::T) {
    for test in utctests {
        let sec = test.seconds
        let golden = &test.golden
        let tm = unix(sec, 0).utc()
        let newsec = tm.unix()
        if newsec != sec {
            t.errorf("Unix(%d, 0).Unix() = %d", sec, newsec)
        }
        if not same(tm, golden) {
            t.errorf("Unix(%d, 0):  // %#v", sec, tm)
            t.errorf("  want=%+v", *golden)
            t.errorf("  have=%v", tm.format(RFC3339 + " MST"))
        }
    }
}

//go:linkname test_unix_nano_utc time.TestUnixNanoUTC
export function test_unix_nano_utc(mutable t: &testing::T) {
    for test in nanoutctests {
        let golden = &test.golden
        let nsec = test.seconds * 1e9 + (golden.nanosecond as int64)
        let tm = unix(0, nsec).utc()
        let newnsec = tm.unix() * 1e9 + (tm.nanosecond() as int64)
        if newnsec != nsec {
            t.errorf("Unix(0, %d).Nanoseconds() = %d", nsec, newnsec)
        }
        if not same(tm, golden) {
            t.errorf("Unix(0, %d):", nsec)
            t.errorf("  want=%+v", *golden)
            t.errorf("  have=%+v", tm.format(RFC3339 + " MST"))
        }
    }
}

//go:linkname test_unix time.TestUnix
export function test_unix(mutable t: &testing::T) {
    for test in localtests {
        let sec = test.seconds
        let golden = &test.golden
        let tm = unix(sec, 0)
        let newsec = tm.unix()
        if newsec != sec {
            t.errorf("Unix(%d, 0).Seconds() = %d", sec, newsec)
        }
        if not same(tm, golden) {
            t.errorf("Unix(%d, 0):", sec)
            t.errorf("  want=%+v", *golden)
            t.errorf("  have=%+v", tm.format(RFC3339 + " MST"))
        }
    }
}

//go:linkname test_unix_nano time.TestUnixNano
export function test_unix_nano(mutable t: &testing::T) {
    for test in nanolocaltests {
        let golden = &test.golden
        let nsec = test.seconds * 1e9 + (golden.nanosecond as int64)
        let tm = unix(0, nsec)
        let newnsec = tm.unix() * 1e9 + (tm.nanosecond() as int64)
        if newnsec != nsec {
            t.errorf("Unix(0, %d).Seconds() = %d", nsec, newnsec)
        }
        if not same(tm, golden) {
            t.errorf("Unix(0, %d):", nsec)
            t.errorf("  want=%+v", *golden)
            t.errorf("  have=%+v", tm.format(RFC3339 + " MST"))
        }
    }
}

//go:linkname test_unix_utc_and_back time.TestUnixUTCAndBack
export function test_unix_utc_and_back(mutable t: &testing::T) {
    let f = function(sec: int64) -> boolean {
        return unix(sec, 0).utc().unix() == sec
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

//go:linkname test_unix_nano_utc_and_back time.TestUnixNanoUTCAndBack
export function test_unix_nano_utc_and_back(mutable t: &testing::T) {
    let f = function(nsec: int64) -> boolean {
        let t = unix(0, nsec).utc()
        let ns = t.unix() * 1e9 + (t.nanosecond() as int64)
        return ns == nsec
    }
    let f32 = function(nsec: int32) -> boolean {
        return f(nsec as int64)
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

//go:linkname test_unix_milli time.TestUnixMilli
export function test_unix_milli(mutable t: &testing::T) {
    let f = function(msec: int64) -> boolean {
        let t = unix_milli(msec)
        return t.unix_milli() == msec
    }
    let cfg = &quick::Config { max_count: 10000 }
    {
        let err = quick::check(f, cfg)
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_unix_micro time.TestUnixMicro
export function test_unix_micro(mutable t: &testing::T) {
    let f = function(usec: int64) -> boolean {
        let t = unix_micro(usec)
        return t.unix_micro() == usec
    }
    let cfg = &quick::Config { max_count: 10000 }
    {
        let err = quick::check(f, cfg)
        if err != nil {
            t.fatal(err)
        }
    }
}

// The time routines provide no way to get absolute time
// (seconds since zero), but we need it to compute the right
// answer for bizarre roundings like "to the nearest 3 ns".
// Compute as t - year1 = (t - 1970) + (1970 - 2001) + (2001 - 1).
// t - 1970 is returned by Unix and Nanosecond.
// 1970 - 2001 is -(31*365+8)*86400 = -978307200 seconds.
// 2001 - 1 is 2000*365.2425*86400 = 63113904000 seconds.
const UNIX_TO_ZERO = -978307200 + 63113904000

// abs returns the absolute time stored in t, as seconds and nanoseconds.
function abs(t: Time) -> (int64, int64) {
    let unix = t.unix()
    let nano = t.nanosecond()
    return (unix + UNIX_TO_ZERO, nano as int64)
}

//go:linkname abs_string time.absString
// abs_string returns abs as a decimal string.
function abs_string(t: Time) -> string {
    let (mutable sec, mutable nsec) = abs(t)
    if sec < 0 {
        sec = -sec
        nsec = -nsec
        if nsec < 0 {
            nsec += 1e9
            sec -= 1
        }
        return fmt::sprintf("-%d%09d", sec, nsec)
    }
    return fmt::sprintf("%d%09d", sec, nsec)
}

//go:linkname truncate_round_tests time.truncateRoundTests
let truncate_round_tests: [struct { t: Time, d: Duration }] = [
    struct { t: time::Time, d: time::Duration } { t: date(-1, JANUARY, 1, 12, 15, 30, 5e8, utc), d: 3 },
    struct { t: time::Time, d: time::Duration } { t: date(-1, JANUARY, 1, 12, 15, 31, 5e8, utc), d: 3 },
    struct { t: time::Time, d: time::Duration } { t: date(2012, JANUARY, 1, 12, 15, 30, 5e8, utc), d: SECOND },
    struct { t: time::Time, d: time::Duration } { t: date(2012, JANUARY, 1, 12, 15, 31, 5e8, utc), d: SECOND },
    struct { t: time::Time, d: time::Duration } { t: unix(-19012425939, 649146258), d: 7435029458905025217 }
]

//go:linkname test_truncate_round time.TestTruncateRound
export function test_truncate_round(mutable t: &testing::T) {
    let mutable bsec = &big::Int {}
    let mutable bnsec = &big::Int {}
    let mutable bd = &big::Int {}
    let mutable bt = &big::Int {}
    let mutable br = &big::Int {}
    let mutable bq = &big::Int {}
    let mutable b1e9 = &big::Int {}
    b1e9.set_int64(1e9)
    let test_one = function(ti: int64, tns: int64, di: int64) -> boolean {
        t.helper()
        let t0 = unix(ti, tns).utc()
        let mutable d = di as Duration
        if d < 0 {
            d = -d
        }
        if d <= 0 {
            d = 1
        }
        let (sec, nsec) = abs(t0)
        bsec.set_int64(sec)
        bnsec.set_int64(nsec)
        bt.mul(bsec, b1e9)
        bt.add(bt, bnsec)
        bd.set_int64(d as int64)
        bq.div_mod(bt, bd, br)
        let r = br.int64()
        let mutable t1 = t0.add(-(r as Duration))
        {
            let trunc = t0.truncate(d)
            if trunc != t1 {
                t.errorf("Time.Truncate(%s, %s) = %s, want %s\n" + "%v trunc %v =\n%v want\n%v", t0.format(RFC3339_NANO), d, trunc, t1.format(RFC3339_NANO), abs_string(t0), d as int64, abs_string(trunc), abs_string(t1))
                return false
            }
        }
        if r > (d as int64) / 2 or r + r == d as int64 {
            t1 = t1.add(d)
        }
        {
            let rnd = t0.round(d)
            if rnd != t1 {
                t.errorf("Time.Round(%s, %s) = %s, want %s\n" + "%v round %v =\n%v want\n%v", t0.format(RFC3339_NANO), d, rnd, t1.format(RFC3339_NANO), abs_string(t0), d as int64, abs_string(rnd), abs_string(t1))
                return false
            }
        }
        return true
    }
    for tt in truncate_round_tests {
        test_one(tt.t.unix(), tt.t.nanosecond() as int64, tt.d as int64)
    }
    {
        let mutable i = 0
        while i < 100 {
            {
                let mutable j = 1
                while j < 100 {
                    test_one(UNIX_TO_ZERO, i as int64, j as int64)
                    test_one(UNIX_TO_ZERO, -(i as int64), j as int64)
                    if t.failed() {
                        return
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    if t.failed() {
        return
    }
    let mutable cfg = &quick::Config { max_count: 100000 }
    if testing::short() {
        cfg.max_count = 1000
    }
    let f1 = function(mutable ti: int64, tns: int32, logdi: int32) -> boolean {
        let mutable d = 1 as Duration
        let a = (logdi % 9) as uint
        let b = (logdi >> 16) % 9
        d <<= a
        {
            let mutable i = 0
            while i < b as integer {
                d *= 5
                i += 1
            }
        }
        ti >>= 1
        return test_one(ti, tns as int64, d as int64)
    }
    quick::check(f1, cfg)
    let f2 = function(mutable ti: int64, tns: int32, di: int32) -> boolean {
        let mutable d = (di as Duration) * SECOND
        if d < 0 {
            d = -d
        }
        ti >>= 1
        return test_one(ti, tns as int64, d as int64)
    }
    quick::check(f2, cfg)
    let f3 = function(mutable tns: int64, mutable di: int64) -> boolean {
        di &= 0xfffffffe
        if di == 0 {
            di = 2
        }
        tns -= tns % di
        if tns < 0 {
            tns += di / 2
        } else {
            tns -= di / 2
        }
        return test_one(0, tns, di)
    }
    quick::check(f3, cfg)
    let f4 = function(mutable ti: int64, tns: int32, di: int64) -> boolean {
        ti >>= 1
        return test_one(ti, tns as int64, di)
    }
    quick::check(f4, cfg)
}

export struct ISOWeekTest {
    year: integer,
    month: integer,
    day: integer,
    yex: integer,
    wex: integer,
}

//go:linkname iso_week_tests time.isoWeekTests
let iso_week_tests: [ISOWeekTest] = [
    ISOWeekTest { year: 1981, month: 1, day: 1, yex: 1981, wex: 1 },
    ISOWeekTest { year: 1982, month: 1, day: 1, yex: 1981, wex: 53 },
    ISOWeekTest { year: 1983, month: 1, day: 1, yex: 1982, wex: 52 },
    ISOWeekTest { year: 1984, month: 1, day: 1, yex: 1983, wex: 52 },
    ISOWeekTest { year: 1985, month: 1, day: 1, yex: 1985, wex: 1 },
    ISOWeekTest { year: 1986, month: 1, day: 1, yex: 1986, wex: 1 },
    ISOWeekTest { year: 1987, month: 1, day: 1, yex: 1987, wex: 1 },
    ISOWeekTest { year: 1988, month: 1, day: 1, yex: 1987, wex: 53 },
    ISOWeekTest { year: 1989, month: 1, day: 1, yex: 1988, wex: 52 },
    ISOWeekTest { year: 1990, month: 1, day: 1, yex: 1990, wex: 1 },
    ISOWeekTest { year: 1991, month: 1, day: 1, yex: 1991, wex: 1 },
    ISOWeekTest { year: 1992, month: 1, day: 1, yex: 1992, wex: 1 },
    ISOWeekTest { year: 1993, month: 1, day: 1, yex: 1992, wex: 53 },
    ISOWeekTest { year: 1994, month: 1, day: 1, yex: 1993, wex: 52 },
    ISOWeekTest { year: 1995, month: 1, day: 2, yex: 1995, wex: 1 },
    ISOWeekTest { year: 1996, month: 1, day: 1, yex: 1996, wex: 1 },
    ISOWeekTest { year: 1996, month: 1, day: 7, yex: 1996, wex: 1 },
    ISOWeekTest { year: 1996, month: 1, day: 8, yex: 1996, wex: 2 },
    ISOWeekTest { year: 1997, month: 1, day: 1, yex: 1997, wex: 1 },
    ISOWeekTest { year: 1998, month: 1, day: 1, yex: 1998, wex: 1 },
    ISOWeekTest { year: 1999, month: 1, day: 1, yex: 1998, wex: 53 },
    ISOWeekTest { year: 2000, month: 1, day: 1, yex: 1999, wex: 52 },
    ISOWeekTest { year: 2001, month: 1, day: 1, yex: 2001, wex: 1 },
    ISOWeekTest { year: 2002, month: 1, day: 1, yex: 2002, wex: 1 },
    ISOWeekTest { year: 2003, month: 1, day: 1, yex: 2003, wex: 1 },
    ISOWeekTest { year: 2004, month: 1, day: 1, yex: 2004, wex: 1 },
    ISOWeekTest { year: 2005, month: 1, day: 1, yex: 2004, wex: 53 },
    ISOWeekTest { year: 2006, month: 1, day: 1, yex: 2005, wex: 52 },
    ISOWeekTest { year: 2007, month: 1, day: 1, yex: 2007, wex: 1 },
    ISOWeekTest { year: 2008, month: 1, day: 1, yex: 2008, wex: 1 },
    ISOWeekTest { year: 2009, month: 1, day: 1, yex: 2009, wex: 1 },
    ISOWeekTest { year: 2010, month: 1, day: 1, yex: 2009, wex: 53 },
    ISOWeekTest { year: 2010, month: 1, day: 1, yex: 2009, wex: 53 },
    ISOWeekTest { year: 2011, month: 1, day: 1, yex: 2010, wex: 52 },
    ISOWeekTest { year: 2011, month: 1, day: 2, yex: 2010, wex: 52 },
    ISOWeekTest { year: 2011, month: 1, day: 3, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 4, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 5, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 6, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 7, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 8, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 9, yex: 2011, wex: 1 },
    ISOWeekTest { year: 2011, month: 1, day: 10, yex: 2011, wex: 2 },
    ISOWeekTest { year: 2011, month: 1, day: 11, yex: 2011, wex: 2 },
    ISOWeekTest { year: 2011, month: 6, day: 12, yex: 2011, wex: 23 },
    ISOWeekTest { year: 2011, month: 6, day: 13, yex: 2011, wex: 24 },
    ISOWeekTest { year: 2011, month: 12, day: 25, yex: 2011, wex: 51 },
    ISOWeekTest { year: 2011, month: 12, day: 26, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2011, month: 12, day: 27, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2011, month: 12, day: 28, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2011, month: 12, day: 29, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2011, month: 12, day: 30, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2011, month: 12, day: 31, yex: 2011, wex: 52 },
    ISOWeekTest { year: 1995, month: 1, day: 1, yex: 1994, wex: 52 },
    ISOWeekTest { year: 2012, month: 1, day: 1, yex: 2011, wex: 52 },
    ISOWeekTest { year: 2012, month: 1, day: 2, yex: 2012, wex: 1 },
    ISOWeekTest { year: 2012, month: 1, day: 8, yex: 2012, wex: 1 },
    ISOWeekTest { year: 2012, month: 1, day: 9, yex: 2012, wex: 2 },
    ISOWeekTest { year: 2012, month: 12, day: 23, yex: 2012, wex: 51 },
    ISOWeekTest { year: 2012, month: 12, day: 24, yex: 2012, wex: 52 },
    ISOWeekTest { year: 2012, month: 12, day: 30, yex: 2012, wex: 52 },
    ISOWeekTest { year: 2012, month: 12, day: 31, yex: 2013, wex: 1 },
    ISOWeekTest { year: 2013, month: 1, day: 1, yex: 2013, wex: 1 },
    ISOWeekTest { year: 2013, month: 1, day: 6, yex: 2013, wex: 1 },
    ISOWeekTest { year: 2013, month: 1, day: 7, yex: 2013, wex: 2 },
    ISOWeekTest { year: 2013, month: 12, day: 22, yex: 2013, wex: 51 },
    ISOWeekTest { year: 2013, month: 12, day: 23, yex: 2013, wex: 52 },
    ISOWeekTest { year: 2013, month: 12, day: 29, yex: 2013, wex: 52 },
    ISOWeekTest { year: 2013, month: 12, day: 30, yex: 2014, wex: 1 },
    ISOWeekTest { year: 2014, month: 1, day: 1, yex: 2014, wex: 1 },
    ISOWeekTest { year: 2014, month: 1, day: 5, yex: 2014, wex: 1 },
    ISOWeekTest { year: 2014, month: 1, day: 6, yex: 2014, wex: 2 },
    ISOWeekTest { year: 2015, month: 1, day: 1, yex: 2015, wex: 1 },
    ISOWeekTest { year: 2016, month: 1, day: 1, yex: 2015, wex: 53 },
    ISOWeekTest { year: 2017, month: 1, day: 1, yex: 2016, wex: 52 },
    ISOWeekTest { year: 2018, month: 1, day: 1, yex: 2018, wex: 1 },
    ISOWeekTest { year: 2019, month: 1, day: 1, yex: 2019, wex: 1 },
    ISOWeekTest { year: 2020, month: 1, day: 1, yex: 2020, wex: 1 },
    ISOWeekTest { year: 2021, month: 1, day: 1, yex: 2020, wex: 53 },
    ISOWeekTest { year: 2022, month: 1, day: 1, yex: 2021, wex: 52 },
    ISOWeekTest { year: 2023, month: 1, day: 1, yex: 2022, wex: 52 },
    ISOWeekTest { year: 2024, month: 1, day: 1, yex: 2024, wex: 1 },
    ISOWeekTest { year: 2025, month: 1, day: 1, yex: 2025, wex: 1 },
    ISOWeekTest { year: 2026, month: 1, day: 1, yex: 2026, wex: 1 },
    ISOWeekTest { year: 2027, month: 1, day: 1, yex: 2026, wex: 53 },
    ISOWeekTest { year: 2028, month: 1, day: 1, yex: 2027, wex: 52 },
    ISOWeekTest { year: 2029, month: 1, day: 1, yex: 2029, wex: 1 },
    ISOWeekTest { year: 2030, month: 1, day: 1, yex: 2030, wex: 1 },
    ISOWeekTest { year: 2031, month: 1, day: 1, yex: 2031, wex: 1 },
    ISOWeekTest { year: 2032, month: 1, day: 1, yex: 2032, wex: 1 },
    ISOWeekTest { year: 2033, month: 1, day: 1, yex: 2032, wex: 53 },
    ISOWeekTest { year: 2034, month: 1, day: 1, yex: 2033, wex: 52 },
    ISOWeekTest { year: 2035, month: 1, day: 1, yex: 2035, wex: 1 },
    ISOWeekTest { year: 2036, month: 1, day: 1, yex: 2036, wex: 1 },
    ISOWeekTest { year: 2037, month: 1, day: 1, yex: 2037, wex: 1 },
    ISOWeekTest { year: 2038, month: 1, day: 1, yex: 2037, wex: 53 },
    ISOWeekTest { year: 2039, month: 1, day: 1, yex: 2038, wex: 52 },
    ISOWeekTest { year: 2040, month: 1, day: 1, yex: 2039, wex: 52 }
]

//go:linkname test_iso_week time.TestISOWeek
export function test_iso_week(mutable t: &testing::T) {
    for wt in iso_week_tests {
        let dt = date(wt.year, wt.month as Month, wt.day, 0, 0, 0, 0, utc)
        let (y, w) = dt.iso_week()
        if w != wt.wex or y != wt.yex {
            t.errorf("got %d/%d; expected %d/%d for %d-%02d-%02d", y, w, wt.yex, wt.wex, wt.year, wt.month, wt.day)
        }
    }
    {
        let mutable year = 1950
        while year < 2100 {
            {
                let (y, w) = date(year, JANUARY, 4, 0, 0, 0, 0, utc).iso_week()
                if y != year or w != 1 {
                    t.errorf("got %d/%d; expected %d/1 for Jan 04", y, w, year)
                }
            }
            year += 1
        }
    }
}

export struct YearDayTest {
    year: integer,
    month: integer,
    day: integer,
    yday: integer,
}

//go:linkname year_day_tests time.yearDayTests
// Test YearDay in several different scenarios
// and corner cases
let year_day_tests: [YearDayTest] = [
    YearDayTest { year: 2007, month: 1, day: 1, yday: 1 },
    YearDayTest { year: 2007, month: 1, day: 15, yday: 15 },
    YearDayTest { year: 2007, month: 2, day: 1, yday: 32 },
    YearDayTest { year: 2007, month: 2, day: 15, yday: 46 },
    YearDayTest { year: 2007, month: 3, day: 1, yday: 60 },
    YearDayTest { year: 2007, month: 3, day: 15, yday: 74 },
    YearDayTest { year: 2007, month: 4, day: 1, yday: 91 },
    YearDayTest { year: 2007, month: 12, day: 31, yday: 365 },
    YearDayTest { year: 2008, month: 1, day: 1, yday: 1 },
    YearDayTest { year: 2008, month: 1, day: 15, yday: 15 },
    YearDayTest { year: 2008, month: 2, day: 1, yday: 32 },
    YearDayTest { year: 2008, month: 2, day: 15, yday: 46 },
    YearDayTest { year: 2008, month: 3, day: 1, yday: 61 },
    YearDayTest { year: 2008, month: 3, day: 15, yday: 75 },
    YearDayTest { year: 2008, month: 4, day: 1, yday: 92 },
    YearDayTest { year: 2008, month: 12, day: 31, yday: 366 },
    YearDayTest { year: 1900, month: 1, day: 1, yday: 1 },
    YearDayTest { year: 1900, month: 1, day: 15, yday: 15 },
    YearDayTest { year: 1900, month: 2, day: 1, yday: 32 },
    YearDayTest { year: 1900, month: 2, day: 15, yday: 46 },
    YearDayTest { year: 1900, month: 3, day: 1, yday: 60 },
    YearDayTest { year: 1900, month: 3, day: 15, yday: 74 },
    YearDayTest { year: 1900, month: 4, day: 1, yday: 91 },
    YearDayTest { year: 1900, month: 12, day: 31, yday: 365 },
    YearDayTest { year: 1, month: 1, day: 1, yday: 1 },
    YearDayTest { year: 1, month: 1, day: 15, yday: 15 },
    YearDayTest { year: 1, month: 2, day: 1, yday: 32 },
    YearDayTest { year: 1, month: 2, day: 15, yday: 46 },
    YearDayTest { year: 1, month: 3, day: 1, yday: 60 },
    YearDayTest { year: 1, month: 3, day: 15, yday: 74 },
    YearDayTest { year: 1, month: 4, day: 1, yday: 91 },
    YearDayTest { year: 1, month: 12, day: 31, yday: 365 },
    YearDayTest { year: -1, month: 1, day: 1, yday: 1 },
    YearDayTest { year: -1, month: 1, day: 15, yday: 15 },
    YearDayTest { year: -1, month: 2, day: 1, yday: 32 },
    YearDayTest { year: -1, month: 2, day: 15, yday: 46 },
    YearDayTest { year: -1, month: 3, day: 1, yday: 60 },
    YearDayTest { year: -1, month: 3, day: 15, yday: 74 },
    YearDayTest { year: -1, month: 4, day: 1, yday: 91 },
    YearDayTest { year: -1, month: 12, day: 31, yday: 365 },
    YearDayTest { year: -400, month: 1, day: 1, yday: 1 },
    YearDayTest { year: -400, month: 1, day: 15, yday: 15 },
    YearDayTest { year: -400, month: 2, day: 1, yday: 32 },
    YearDayTest { year: -400, month: 2, day: 15, yday: 46 },
    YearDayTest { year: -400, month: 3, day: 1, yday: 61 },
    YearDayTest { year: -400, month: 3, day: 15, yday: 75 },
    YearDayTest { year: -400, month: 4, day: 1, yday: 92 },
    YearDayTest { year: -400, month: 12, day: 31, yday: 366 },
    YearDayTest { year: 1582, month: 10, day: 4, yday: 277 },
    YearDayTest { year: 1582, month: 10, day: 15, yday: 288 }
]

//go:linkname year_day_locations time.yearDayLocations
// Check to see if YearDay is location sensitive
let year_day_locations: [&Location] = [
    fixed_zone("UTC-8", -8 * 60 * 60), fixed_zone("UTC-4", -4 * 60 * 60), utc,
    fixed_zone("UTC+4", 4 * 60 * 60), fixed_zone("UTC+8", 8 * 60 * 60)
]

//go:linkname test_year_day time.TestYearDay
export function test_year_day(mutable t: &testing::T) {
    for (i, loc) in year_day_locations {
        for ydt in year_day_tests {
            let dt = date(ydt.year, ydt.month as Month, ydt.day, 0, 0, 0, 0, loc)
            let yday = dt.year_day()
            if yday != ydt.yday {
                t.errorf("Date(%d-%02d-%02d in %v).YearDay() = %d, want %d", ydt.year, ydt.month, ydt.day, loc, yday, ydt.yday)
                continue
            }
            if ydt.year < 0 or ydt.year > 9999 {
                continue
            }
            let f = fmt::sprintf("%04d-%02d-%02d %03d %+.2d00", ydt.year, ydt.month, ydt.day, ydt.yday, (i - 2) * 4)
            let (dt1, err) = parse("2006-01-02 002 -0700", f)
            if err != nil {
                t.errorf("Parse(\"2006-01-02 002 -0700\", %q): %v", f, err)
                continue
            }
            if not dt1.equal(dt) {
                t.errorf("Parse(\"2006-01-02 002 -0700\", %q) = %v, want %v", f, dt1, dt)
            }
        }
    }
}

//go:linkname duration_tests time.durationTests
let duration_tests: [struct { str: string, d: Duration }] = [
    struct { str: string, d: time::Duration } { str: "0s", d: 0 },
    struct { str: string, d: time::Duration } { str: "1ns", d: 1 * NANOSECOND },
    struct { str: string, d: time::Duration } { str: "1.1µs", d: 1100 * NANOSECOND },
    struct { str: string, d: time::Duration } { str: "2.2ms", d: 2200 * MICROSECOND },
    struct { str: string, d: time::Duration } { str: "3.3s", d: 3300 * MILLISECOND },
    struct { str: string, d: time::Duration } { str: "4m5s", d: 4 * MINUTE + 5 * SECOND },
    struct { str: string, d: time::Duration } { str: "4m5.001s", d: 4 * MINUTE + 5001 * MILLISECOND },
    struct { str: string, d: time::Duration } { str: "5h6m7.001s", d: 5 * HOUR + 6 * MINUTE + 7001 * MILLISECOND },
    struct { str: string, d: time::Duration } { str: "8m0.000000001s", d: 8 * MINUTE + 1 * NANOSECOND },
    struct { str: string, d: time::Duration } { str: "2562047h47m16.854775807s", d: (1 << 63) - 1 },
    struct { str: string, d: time::Duration } { str: "-2562047h47m16.854775808s", d: -1 << 63 }
]

//go:linkname test_duration_string time.TestDurationString
export function test_duration_string(mutable t: &testing::T) {
    for tt in duration_tests {
        {
            let str = tt.d.string()
            if str != tt.str {
                t.errorf("Duration(%d).String() = %s, want %s", tt.d as int64, str, tt.str)
            }
        }
        if tt.d > 0 {
            {
                let str = (-tt.d).string()
                if str != "-" + tt.str {
                    t.errorf("Duration(%d).String() = %s, want %s", (-tt.d) as int64, str, "-" + tt.str)
                }
            }
        }
    }
}

//go:linkname date_tests time.dateTests
let date_tests: [struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &Location, unix: int64 }] = [struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 6,
    hour: 1,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1320566400,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 6,
    hour: 1,
    min: 59,
    sec: 59,
    nsec: 0,
    z: local,
    unix: 1320569999,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 6,
    hour: 2,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1320573600,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 3,
    day: 13,
    hour: 1,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1300006800,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 3,
    day: 13,
    hour: 1,
    min: 59,
    sec: 59,
    nsec: 0,
    z: local,
    unix: 1300010399,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 3,
    day: 13,
    hour: 3,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1300010400,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 3,
    day: 13,
    hour: 2,
    min: 30,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1300008600,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2012,
    month: 12,
    day: 24,
    hour: 0,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: 1356336000,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 18,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 19,
    hour: -17,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 17,
    hour: 31,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 18,
    hour: 6,
    min: 116,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 10,
    day: 49,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 18,
    hour: 7,
    min: 55,
    sec: 95,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 11,
    day: 18,
    hour: 7,
    min: 56,
    sec: 34,
    nsec: 1e9,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2011,
    month: 12,
    day: -12,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2012,
    month: 1,
    day: -43,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2012,
    month: (JANUARY - 2) as integer,
    day: 18,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 2010,
    month: (DECEMBER + 11) as integer,
    day: 18,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 1970,
    month: 1,
    day: 15297,
    hour: 7,
    min: 56,
    sec: 35,
    nsec: 0,
    z: local,
    unix: 1321631795,
}, struct { year: integer, month: integer, day: integer, hour: integer, min: integer, sec: integer, nsec: integer, z: &time::Location, unix: int64 } {
    year: 1970,
    month: 1,
    day: -25508,
    hour: 0,
    min: 0,
    sec: 0,
    nsec: 0,
    z: local,
    unix: -2203948800,
}]

//go:linkname test_date time.TestDate
export function test_date(mutable t: &testing::T) {
    for tt in date_tests {
        let time = date(tt.year, tt.month as Month, tt.day, tt.hour, tt.min, tt.sec, tt.nsec, tt.z)
        let want = unix(tt.unix, 0)
        if not time.equal(want) {
            t.errorf("Date(%d, %d, %d, %d, %d, %d, %d, %s) = %v, want %v", tt.year, tt.month, tt.day, tt.hour, tt.min, tt.sec, tt.nsec, tt.z, time, want)
        }
    }
}

//go:linkname add_date_tests time.addDateTests
// Several ways of getting from
// Fri Nov 18 7:56:35 PST 2011
// to
// Thu Mar 19 7:56:35 PST 2016
let add_date_tests: [struct { years: integer, months: integer, days: integer }] = [struct { years: integer, months: integer, days: integer } { years: 4, months: 4, days: 1 }, struct { years: integer, months: integer, days: integer } { years: 3, months: 16, days: 1 }, struct { years: integer, months: integer, days: integer } { years: 3, months: 15, days: 30 }, struct { years: integer, months: integer, days: integer } { years: 5, months: -6, days: -18 - 30 - 12 }]

//go:linkname test_add_date time.TestAddDate
export function test_add_date(mutable t: &testing::T) {
    let t0 = date(2011, 11, 18, 7, 56, 35, 0, utc)
    let t1 = date(2016, 3, 19, 7, 56, 35, 0, utc)
    for at in add_date_tests {
        let time = t0.add_date(at.years, at.months, at.days)
        if not time.equal(t1) {
            t.errorf("AddDate(%d, %d, %d) = %v, want %v", at.years, at.months, at.days, time, t1)
        }
    }
    let t2 = date(1899, 12, 31, 0, 0, 0, 0, utc)
    let days = t2.unix() / (24 * 60 * 60)
    let t3 = unix(0, 0).add_date(0, 0, days as integer)
    if not t2.equal(t3) {
        t.errorf("Adddate(0, 0, %d) = %v, want %v", days, t3, t2)
    }
}

//go:linkname days_in_tests time.daysInTests
let days_in_tests: [struct { year: integer, month: integer, di: integer }] = [
    struct { year: integer, month: integer, di: integer } { year: 2011, month: 1, di: 31 },
    struct { year: integer, month: integer, di: integer } { year: 2011, month: 2, di: 28 },
    struct { year: integer, month: integer, di: integer } { year: 2012, month: 2, di: 29 },
    struct { year: integer, month: integer, di: integer } { year: 2011, month: 6, di: 30 },
    struct { year: integer, month: integer, di: integer } { year: 2011, month: 12, di: 31 }
]

//go:linkname test_days_in time.TestDaysIn
export function test_days_in(mutable t: &testing::T) {
    for tt in days_in_tests {
        let di = days_in(tt.month as Month, tt.year)
        if di != tt.di {
            t.errorf("got %d; expected %d for %d-%02d", di, tt.di, tt.year, tt.month)
        }
    }
}

//go:linkname test_add_to_exact_second time.TestAddToExactSecond
export function test_add_to_exact_second(mutable t: &testing::T) {
    let t1 = now()
    let t2 = t1.add(SECOND - (t1.nanosecond() as Duration))
    let sec = (t1.second() + 1) % 60
    if t2.second() != sec or t2.nanosecond() != 0 {
        t.errorf("sec = %d, nsec = %d, want sec = %d, nsec = 0", t2.second(), t2.nanosecond(), sec)
    }
}

//go:linkname equal_time_and_zone time.equalTimeAndZone
function equal_time_and_zone(a: Time, b: Time) -> boolean {
    let (aname, aoffset) = a.zone()
    let (bname, boffset) = b.zone()
    return a.equal(b) and aoffset == boffset and aname == bname
}

//go:linkname gob_tests time.gobTests
let gob_tests: [Time] = [
    date(0, 1, 2, 3, 4, 5, 6, utc), date(7, 8, 9, 10, 11, 12, 13, fixed_zone("", 0)),
    unix(81985467080890095, 0x76543210), time::Time {},
    date(1, 2, 3, 4, 5, 6, 7, fixed_zone("", 32767 * 60)),
    date(1, 2, 3, 4, 5, 6, 7, fixed_zone("", -32768 * 60))
]

//go:linkname test_time_gob time.TestTimeGob
export function test_time_gob(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable enc = gob::new_encoder(&b)
    let mutable dec = gob::new_decoder(&b)
    for tt in gob_tests {
        let mutable gobtt: Time = time::Time {}
        {
            let err = enc.encode(&tt)
            if err != nil {
                t.errorf("%v gob Encode error = %q, want nil", tt, err)
            } else {
                {
                    let err = dec.decode(&gobtt)
                    if err != nil {
                        t.errorf("%v gob Decode error = %q, want nil", tt, err)
                    } else if not equal_time_and_zone(gobtt, tt) {
                        t.errorf("Decoded time = %v, want %v", gobtt, tt)
                    }
                }
            }
        }
        b.reset()
    }
}

//go:linkname invalid_encoding_tests time.invalidEncodingTests
let invalid_encoding_tests: [struct { bytes: [byte], want: string }] = [struct { bytes: [byte], want: string } { bytes: [], want: "Time.UnmarshalBinary: no data" }, struct { bytes: [byte], want: string } { bytes: [0, 2, 3], want: "Time.UnmarshalBinary: unsupported version" }, struct { bytes: [byte], want: string } { bytes: [1, 2, 3], want: "Time.UnmarshalBinary: invalid length" }]

//go:linkname test_invalid_time_gob time.TestInvalidTimeGob
export function test_invalid_time_gob(mutable t: &testing::T) {
    for tt in invalid_encoding_tests {
        let mutable ignored: Time = time::Time {}
        let mutable err = ignored.gob_decode(tt.bytes)
        if err == nil or err.error() != tt.want {
            t.errorf("time.GobDecode(%#v) error = %v, want %v", tt.bytes, err, tt.want)
        }
        err = ignored.unmarshal_binary(tt.bytes)
        if err == nil or err.error() != tt.want {
            t.errorf("time.UnmarshalBinary(%#v) error = %v, want %v", tt.bytes, err, tt.want)
        }
    }
}

//go:linkname not_encodable_times time.notEncodableTimes
let not_encodable_times: [struct { time: Time, want: string }] = [struct { time: time::Time, want: string } { time: date(0, 1, 2, 3, 4, 5, 6, fixed_zone("", -1 * 60)), want: "Time.MarshalBinary: unexpected zone offset" }, struct { time: time::Time, want: string } { time: date(0, 1, 2, 3, 4, 5, 6, fixed_zone("", -32769 * 60)), want: "Time.MarshalBinary: unexpected zone offset" }, struct { time: time::Time, want: string } { time: date(0, 1, 2, 3, 4, 5, 6, fixed_zone("", 32768 * 60)), want: "Time.MarshalBinary: unexpected zone offset" }]

//go:linkname test_not_gob_encodable_time time.TestNotGobEncodableTime
export function test_not_gob_encodable_time(mutable t: &testing::T) {
    for tt in not_encodable_times {
        let (_, mutable err) = tt.time.gob_encode()
        if err == nil or err.error() != tt.want {
            t.errorf("%v GobEncode error = %v, want %v", tt.time, err, tt.want)
        }
        (_, err) = tt.time.marshal_binary()
        if err == nil or err.error() != tt.want {
            t.errorf("%v MarshalBinary error = %v, want %v", tt.time, err, tt.want)
        }
    }
}

//go:linkname json_tests time.jsonTests
let json_tests: [struct { time: Time, json: string }] = [struct { time: time::Time, json: string } { time: date(9999, 4, 12, 23, 20, 50, 520 * 1e6, utc), json: "\"9999-04-12T23:20:50.52Z\"" }, struct { time: time::Time, json: string } { time: date(1996, 12, 19, 16, 39, 57, 0, local), json: "\"1996-12-19T16:39:57-08:00\"" }, struct { time: time::Time, json: string } { time: date(0, 1, 1, 0, 0, 0, 1, fixed_zone("", 1 * 60)), json: "\"0000-01-01T00:00:00.000000001+00:01\"" }, struct { time: time::Time, json: string } { time: date(2020, 1, 1, 0, 0, 0, 0, fixed_zone("", 23 * 60 * 60 + 59 * 60)), json: "\"2020-01-01T00:00:00+23:59\"" }]

//go:linkname test_time_json time.TestTimeJSON
export function test_time_json(mutable t: &testing::T) {
    for tt in json_tests {
        let mutable json_time: Time = time::Time {}
        {
            let (json_bytes, mutable err) = json::marshal(tt.time)
            if err != nil {
                t.errorf("%v json.Marshal error = %v, want nil", tt.time, err)
            } else if json_bytes as string != tt.json {
                t.errorf("%v JSON = %#q, want %#q", tt.time, json_bytes as string, tt.json)
            } else {
                {
                    err = json::unmarshal(json_bytes, &json_time)
                    if err != nil {
                        t.errorf("%v json.Unmarshal error = %v, want nil", tt.time, err)
                    } else if not equal_time_and_zone(json_time, tt.time) {
                        t.errorf("Unmarshaled time = %v, want %v", json_time, tt.time)
                    }
                }
            }
        }
    }
}

//go:linkname test_unmarshal_invalid_times time.TestUnmarshalInvalidTimes
export function test_unmarshal_invalid_times(mutable t: &testing::T) {
    let tests: [struct { in: string, want: string }] = [struct { in: string, want: string } { in: "{}", want: function() -> string {
        if goexperiment::JSO_NV2 {
            return "json: cannot unmarshal object into Go value of type time.Time"
        } else {
            return "Time.UnmarshalJSON: input is not a JSON string"
        }
    }() }, struct { in: string, want: string } { in: "[]", want: function() -> string {
        if goexperiment::JSO_NV2 {
            return "json: cannot unmarshal array into Go value of type time.Time"
        } else {
            return "Time.UnmarshalJSON: input is not a JSON string"
        }
    }() }, struct { in: string, want: string } { in: "\"2000-01-01T1:12:34Z\"", want: "<nil>" }, struct { in: string, want: string } { in: "\"2000-01-01T00:00:00,000Z\"", want: "<nil>" }, struct { in: string, want: string } { in: "\"2000-01-01T00:00:00+24:00\"", want: "<nil>" }, struct { in: string, want: string } { in: "\"2000-01-01T00:00:00+00:60\"", want: "<nil>" }, struct { in: string, want: string } { in: "\"2000-01-01T00:00:00+123:45\"", want: "parsing time \"2000-01-01T00:00:00+123:45\" as \"2006-01-02T15:04:05Z07:00\": cannot parse \"+123:45\" as \"Z07:00\"" }]
    for tt in tests {
        let mutable ts: Time = time::Time {}
        let want = tt.want
        let mutable err = json::unmarshal(tt.in as [byte], &ts)
        if fmt::sprint(err) != want {
            t.errorf("Time.UnmarshalJSON(%s) = %v, want %v", tt.in, err, want)
        }
        if strings::has_prefix(tt.in, "\"") and strings::has_suffix(tt.in, "\"") {
            err = ts.unmarshal_text(strings::trim(tt.in, "\"") as [byte])
            if fmt::sprint(err) != want {
                t.errorf("Time.UnmarshalText(%s) = %v, want %v", tt.in, err, want)
            }
        }
    }
}

//go:linkname test_marshal_invalid_times time.TestMarshalInvalidTimes
export function test_marshal_invalid_times(mutable t: &testing::T) {
    let tests: [struct { time: Time, want: string }] = [
        struct { time: time::Time, want: string } { time: date(10000, 1, 1, 0, 0, 0, 0, utc), want: "Time.MarshalJSON: year outside of range [0,9999]" },
        struct { time: time::Time, want: string } { time: date(-998, 1, 1, 0, 0, 0, 0, utc).add(-SECOND), want: "Time.MarshalJSON: year outside of range [0,9999]" },
        struct { time: time::Time, want: string } { time: date(0, 1, 1, 0, 0, 0, 0, utc).add(-NANOSECOND), want: "Time.MarshalJSON: year outside of range [0,9999]" },
        struct { time: time::Time, want: string } { time: date(2020, 1, 1, 0, 0, 0, 0, fixed_zone("", 24 * 60 * 60)), want: "Time.MarshalJSON: timezone hour outside of range [0,23]" },
        struct { time: time::Time, want: string } { time: date(2020, 1, 1, 0, 0, 0, 0, fixed_zone("", 123 * 60 * 60)), want: "Time.MarshalJSON: timezone hour outside of range [0,23]" }
    ]
    for tt in tests {
        let mutable want = tt.want
        let (mutable b, mutable err) = tt.time.marshal_json()
        when {
            b != nil => {
                t.errorf("(%v).MarshalText() = %q, want nil", tt.time, b)
            }
            err == nil or err.error() != want => {
                t.errorf("(%v).MarshalJSON() error = %v, want %v", tt.time, err, want)
            }
        }
        want = strings::replace_all(tt.want, "JSON", "Text")
        (b, err) = tt.time.marshal_text()
        when {
            b != nil => {
                t.errorf("(%v).MarshalText() = %q, want nil", tt.time, b)
            }
            err == nil or err.error() != want => {
                t.errorf("(%v).MarshalText() error = %v, want %v", tt.time, err, want)
            }
        }
        let buf = ([byte])::with_capacity(64)
        want = strings::replace_all(tt.want, "MarshalJSON", "AppendText")
        (b, err) = tt.time.append_text(buf)
        when {
            b != nil => {
                t.errorf("(%v).AppendText() = %q, want nil", tt.time, b)
            }
            err == nil or err.error() != want => {
                t.errorf("(%v).AppendText() error = %v, want %v", tt.time, err, want)
            }
        }
    }
}

//go:linkname parse_duration_tests time.parseDurationTests
let parse_duration_tests: [struct { in: string, want: Duration }] = [
    struct { in: string, want: time::Duration } { in: "0", want: 0 },
    struct { in: string, want: time::Duration } { in: "5s", want: 5 * SECOND },
    struct { in: string, want: time::Duration } { in: "30s", want: 30 * SECOND },
    struct { in: string, want: time::Duration } { in: "1478s", want: 1478 * SECOND },
    struct { in: string, want: time::Duration } { in: "-5s", want: -5 * SECOND },
    struct { in: string, want: time::Duration } { in: "+5s", want: 5 * SECOND },
    struct { in: string, want: time::Duration } { in: "-0", want: 0 },
    struct { in: string, want: time::Duration } { in: "+0", want: 0 },
    struct { in: string, want: time::Duration } { in: "5.0s", want: 5 * SECOND },
    struct { in: string, want: time::Duration } { in: "5.6s", want: 5 * SECOND + 600 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "5.s", want: 5 * SECOND },
    struct { in: string, want: time::Duration } { in: ".5s", want: 500 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "1.0s", want: 1 * SECOND },
    struct { in: string, want: time::Duration } { in: "1.00s", want: 1 * SECOND },
    struct { in: string, want: time::Duration } { in: "1.004s", want: 1 * SECOND + 4 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "1.0040s", want: 1 * SECOND + 4 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "100.00100s", want: 100 * SECOND + 1 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "10ns", want: 10 * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "11us", want: 11 * MICROSECOND },
    struct { in: string, want: time::Duration } { in: "12µs", want: 12 * MICROSECOND },
    struct { in: string, want: time::Duration } { in: "12μs", want: 12 * MICROSECOND },
    struct { in: string, want: time::Duration } { in: "13ms", want: 13 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "14s", want: 14 * SECOND },
    struct { in: string, want: time::Duration } { in: "15m", want: 15 * MINUTE },
    struct { in: string, want: time::Duration } { in: "16h", want: 16 * HOUR },
    struct { in: string, want: time::Duration } { in: "3h30m", want: 3 * HOUR + 30 * MINUTE },
    struct { in: string, want: time::Duration } { in: "10.5s4m", want: 4 * MINUTE + 10 * SECOND + 500 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "-2m3.4s", want: -(2 * MINUTE + 3 * SECOND + 400 * MILLISECOND) },
    struct { in: string, want: time::Duration } { in: "1h2m3s4ms5us6ns", want: 1 * HOUR + 2 * MINUTE + 3 * SECOND + 4 * MILLISECOND + 5 * MICROSECOND + 6 * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "39h9m14.425s", want: 39 * HOUR + 9 * MINUTE + 14 * SECOND + 425 * MILLISECOND },
    struct { in: string, want: time::Duration } { in: "52763797000ns", want: 52763797000 * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "0.3333333333333333333h", want: 20 * MINUTE },
    struct { in: string, want: time::Duration } { in: "9007199254740993ns", want: ((1 << 53) + 1) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "9223372036854775807ns", want: ((1 << 63) - 1) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "9223372036854775.807us", want: ((1 << 63) - 1) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "9223372036s854ms775us807ns", want: ((1 << 63) - 1) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "-9223372036854775808ns", want: (-1 << 63) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "-9223372036854775.808us", want: (-1 << 63) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "-9223372036s854ms775us808ns", want: (-1 << 63) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "-9223372036854775808ns", want: (-1 << 63) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "-2562047h47m16.854775808s", want: (-1 << 63) * NANOSECOND },
    struct { in: string, want: time::Duration } { in: "0.100000000000000000000h", want: 6 * MINUTE },
    struct { in: string, want: time::Duration } { in: "0.830103483285477580700h", want: 49 * MINUTE + 48 * SECOND + 372539827 * NANOSECOND }
]

//go:linkname test_parse_duration time.TestParseDuration
export function test_parse_duration(mutable t: &testing::T) {
    for tc in parse_duration_tests {
        let (d, err) = parse_duration(tc.in)
        if err != nil or d != tc.want {
            t.errorf("ParseDuration(%q) = %v, %v, want %v, nil", tc.in, d, err, tc.want)
        }
    }
}

//go:linkname parse_duration_error_tests time.parseDurationErrorTests
let parse_duration_error_tests: [struct { in: string, expect: string }] = [
    struct { in: string, expect: string } { in: "", expect: "\"\"" },
    struct { in: string, expect: string } { in: "3", expect: "\"3\"" },
    struct { in: string, expect: string } { in: "-", expect: "\"-\"" },
    struct { in: string, expect: string } { in: "s", expect: "\"s\"" },
    struct { in: string, expect: string } { in: ".", expect: "\".\"" },
    struct { in: string, expect: string } { in: "-.", expect: "\"-.\"" },
    struct { in: string, expect: string } { in: ".s", expect: "\".s\"" },
    struct { in: string, expect: string } { in: "+.s", expect: "\"+.s\"" },
    struct { in: string, expect: string } { in: "1d", expect: "\"1d\"" },
    struct { in: string, expect: string } { in: "\x85\x85", expect: "\"\\x85\\x85\"" },
    struct { in: string, expect: string } { in: "\xffff", expect: "\"\\xffff\"" },
    struct { in: string, expect: string } { in: "hello \xffff world", expect: "\"hello \\xffff world\"" },
    struct { in: string, expect: string } { in: "\uFFFD", expect: "\"\\xef\\xbf\\xbd\"" },
    struct { in: string, expect: string } { in: "\uFFFD hello \uFFFD world", expect: "\"\\xef\\xbf\\xbd hello \\xef\\xbf\\xbd world\"" },
    struct { in: string, expect: string } { in: "9223372036854775810ns", expect: "\"9223372036854775810ns\"" },
    struct { in: string, expect: string } { in: "9223372036854775808ns", expect: "\"9223372036854775808ns\"" },
    struct { in: string, expect: string } { in: "-9223372036854775809ns", expect: "\"-9223372036854775809ns\"" },
    struct { in: string, expect: string } { in: "9223372036854776us", expect: "\"9223372036854776us\"" },
    struct { in: string, expect: string } { in: "3000000h", expect: "\"3000000h\"" },
    struct { in: string, expect: string } { in: "9223372036854775.808us", expect: "\"9223372036854775.808us\"" },
    struct { in: string, expect: string } { in: "9223372036854ms775us808ns", expect: "\"9223372036854ms775us808ns\"" }
]

//go:linkname test_parse_duration_errors time.TestParseDurationErrors
export function test_parse_duration_errors(mutable t: &testing::T) {
    for tc in parse_duration_error_tests {
        let (_, err) = parse_duration(tc.in)
        if err == nil {
            t.errorf("ParseDuration(%q) = _, nil, want _, non-nil", tc.in)
        } else if not strings::contains(err.error(), tc.expect) {
            t.errorf("ParseDuration(%q) = _, %q, error does not contain %q", tc.in, err, tc.expect)
        }
    }
}

//go:linkname test_parse_duration_round_trip time.TestParseDurationRoundTrip
export function test_parse_duration_round_trip(mutable t: &testing::T) {
    let max0 = math::MAX_INT64 as Duration
    let (max1, mutable err) = parse_duration(max0.string())
    if err != nil or max0 != max1 {
        t.errorf("round-trip failed: %d => %q => %d, %v", max0, max0.string(), max1, err)
    }
    let min0 = math::MIN_INT64 as Duration
    let mutable min1: time::Duration = 0
    (min1, err) = parse_duration(min0.string())
    if err != nil or min0 != min1 {
        t.errorf("round-trip failed: %d => %q => %d, %v", min0, min0.string(), min1, err)
    }
    {
        let mutable i = 0
        while i < 100 {
            let d0 = (rand::int31() as Duration) * MILLISECOND
            let s = d0.string()
            let (d1, err) = parse_duration(s)
            if err != nil or d0 != d1 {
                t.errorf("round-trip failed: %d => %q => %d, %v", d0, s, d1, err)
            }
            i += 1
        }
    }
}

//go:linkname test_location_race time.TestLocationRace
// golang.org/issue/4622
export function test_location_race(t: &testing::T) {
    reset_local_once_for_test()
    let c = Channel<string>::new(1)
    concurrently { function() {
        c.send(now().string())
    }() }
    _ = now().string()
    c.receive()
    sleep(100 * MILLISECOND)
    force_us_pacific_for_testing()
}

let mutable t: Time

let mutable u: int64

//go:linkname malloc_test time.mallocTest
let malloc_test: [struct { count: integer, desc: string, fn: () -> unit }] = [struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "time.Now()", fn: function() {
    t = now()
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "time.Now().UnixNano()", fn: function() {
    u = now().unix_nano()
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "time.Now().UnixMilli()", fn: function() {
    u = now().unix_milli()
} }, struct { count: integer, desc: string, fn: () -> unit } { count: 0, desc: "time.Now().UnixMicro()", fn: function() {
    u = now().unix_micro()
} }]

//go:linkname test_count_mallocs time.TestCountMallocs
export function test_count_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.skip("skipping; GOMAXPROCS>1")
    }
    for mt in malloc_test {
        let allocs = testing::allocs_per_run(100, mt.fn) as integer
        if allocs > mt.count {
            t.errorf("%s: %d allocs, want %d", mt.desc, allocs, mt.count)
        }
    }
}

//go:linkname test_load_fixed time.TestLoadFixed
export function test_load_fixed(mutable t: &testing::T) {
    let (loc, err) = load_location("Etc/GMT+1")
    if err != nil {
        t.fatal(err)
    }
    let (name, offset) = now().in(loc).zone()
    let mutable want_name = ["GMT+1", "-01"]
    if runtime::GOOS == "openbsd" {
        want_name = want_name.appending("+01")
    }
    if not slices::contains(want_name, name) or offset != -1 * 60 * 60 {
        t.errorf("Now().In(loc).Zone() = %q, %d, want %q (one of), %d", name, offset, want_name, -1 * 60 * 60)
    }
}

const MIN_DURATION: Duration = -1 << 63

const MAX_DURATION: Duration = (1 << 63) - 1

//go:linkname sub_tests time.subTests
let sub_tests: [struct { t: Time, u: Time, d: Duration }] = [
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: Time {}, u: Time {}, d: 0 as Duration },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2009, 11, 23, 0, 0, 0, 1, utc), u: date(2009, 11, 23, 0, 0, 0, 0, utc), d: 1 as Duration },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2009, 11, 23, 0, 0, 0, 0, utc), u: date(2009, 11, 24, 0, 0, 0, 0, utc), d: -24 * HOUR },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2009, 11, 24, 0, 0, 0, 0, utc), u: date(2009, 11, 23, 0, 0, 0, 0, utc), d: 24 * HOUR },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(-2009, 11, 24, 0, 0, 0, 0, utc), u: date(-2009, 11, 23, 0, 0, 0, 0, utc), d: 24 * HOUR },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: Time {}, u: date(2109, 11, 23, 0, 0, 0, 0, utc), d: MIN_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2109, 11, 23, 0, 0, 0, 0, utc), u: Time {}, d: MAX_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: Time {}, u: date(-2109, 11, 23, 0, 0, 0, 0, utc), d: MAX_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(-2109, 11, 23, 0, 0, 0, 0, utc), u: Time {}, d: MIN_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2290, 1, 1, 0, 0, 0, 0, utc), u: date(2000, 1, 1, 0, 0, 0, 0, utc), d: 290 * 365 * 24 * HOUR + 71 * 24 * HOUR },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2300, 1, 1, 0, 0, 0, 0, utc), u: date(2000, 1, 1, 0, 0, 0, 0, utc), d: MAX_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2000, 1, 1, 0, 0, 0, 0, utc), u: date(2290, 1, 1, 0, 0, 0, 0, utc), d: -290 * 365 * 24 * HOUR - 71 * 24 * HOUR },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2000, 1, 1, 0, 0, 0, 0, utc), u: date(2300, 1, 1, 0, 0, 0, 0, utc), d: MIN_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: date(2311, 11, 26, 0o2, 16, 47, 63535996, utc), u: date(2019, 8, 16, 2, 29, 30, 268436582, utc), d: 9223372036795099414 },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: min_mono_time, u: max_mono_time, d: MIN_DURATION },
    struct { t: time::Time, u: time::Time, d: time::Duration } { t: max_mono_time, u: min_mono_time, d: MAX_DURATION }
]

//go:linkname test_sub time.TestSub
export function test_sub(mutable t: &testing::T) {
    for (i, st) in sub_tests {
        let got = st.t.sub(st.u)
        if got != st.d {
            t.errorf("#%d: Sub(%v, %v): got %v; want %v", i, st.t, st.u, got, st.d)
        }
    }
}

//go:linkname ns_duration_tests time.nsDurationTests
let ns_duration_tests: [struct { d: Duration, want: int64 }] = [struct { d: time::Duration, want: int64 } { d: (-1000) as Duration, want: -1000 }, struct { d: time::Duration, want: int64 } { d: (-1) as Duration, want: -1 }, struct { d: time::Duration, want: int64 } { d: 1 as Duration, want: 1 }, struct { d: time::Duration, want: int64 } { d: 1000 as Duration, want: 1000 }]

//go:linkname test_duration_nanoseconds time.TestDurationNanoseconds
export function test_duration_nanoseconds(mutable t: &testing::T) {
    for tt in ns_duration_tests {
        {
            let got = tt.d.nanoseconds()
            if got != tt.want {
                t.errorf("Duration(%s).Nanoseconds() = %d; want: %d", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname us_duration_tests time.usDurationTests
let us_duration_tests: [struct { d: Duration, want: int64 }] = [struct { d: time::Duration, want: int64 } { d: (-1000) as Duration, want: -1 }, struct { d: time::Duration, want: int64 } { d: 1000 as Duration, want: 1 }]

//go:linkname test_duration_microseconds time.TestDurationMicroseconds
export function test_duration_microseconds(mutable t: &testing::T) {
    for tt in us_duration_tests {
        {
            let got = tt.d.microseconds()
            if got != tt.want {
                t.errorf("Duration(%s).Microseconds() = %d; want: %d", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname ms_duration_tests time.msDurationTests
let ms_duration_tests: [struct { d: Duration, want: int64 }] = [struct { d: time::Duration, want: int64 } { d: (-1000000) as Duration, want: -1 }, struct { d: time::Duration, want: int64 } { d: 1000000 as Duration, want: 1 }]

//go:linkname test_duration_milliseconds time.TestDurationMilliseconds
export function test_duration_milliseconds(mutable t: &testing::T) {
    for tt in ms_duration_tests {
        {
            let got = tt.d.milliseconds()
            if got != tt.want {
                t.errorf("Duration(%s).Milliseconds() = %d; want: %d", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname sec_duration_tests time.secDurationTests
let sec_duration_tests: [struct { d: Duration, want: float }] = [struct { d: time::Duration, want: float } { d: 300000000 as Duration, want: 0.3 }]

//go:linkname test_duration_seconds time.TestDurationSeconds
export function test_duration_seconds(mutable t: &testing::T) {
    for tt in sec_duration_tests {
        {
            let got = tt.d.seconds()
            if got != tt.want {
                t.errorf("Duration(%s).Seconds() = %g; want: %g", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname min_duration_tests time.minDurationTests
let min_duration_tests: [struct { d: Duration, want: float }] = [
    struct { d: time::Duration, want: float } { d: (-60000000000) as Duration, want: -1 },
    struct { d: time::Duration, want: float } { d: (-1) as Duration, want: -1 / 60e9 },
    struct { d: time::Duration, want: float } { d: 1 as Duration, want: 1 / 60e9 },
    struct { d: time::Duration, want: float } { d: 60000000000 as Duration, want: 1 },
    struct { d: time::Duration, want: float } { d: 3000 as Duration, want: 5e-8 }
]

//go:linkname test_duration_minutes time.TestDurationMinutes
export function test_duration_minutes(mutable t: &testing::T) {
    for tt in min_duration_tests {
        {
            let got = tt.d.minutes()
            if got != tt.want {
                t.errorf("Duration(%s).Minutes() = %g; want: %g", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname hour_duration_tests time.hourDurationTests
let hour_duration_tests: [struct { d: Duration, want: float }] = [
    struct { d: time::Duration, want: float } { d: (-3600000000000) as Duration, want: -1 },
    struct { d: time::Duration, want: float } { d: (-1) as Duration, want: -1 / 3600e9 },
    struct { d: time::Duration, want: float } { d: 1 as Duration, want: 1 / 3600e9 },
    struct { d: time::Duration, want: float } { d: 3600000000000 as Duration, want: 1 },
    struct { d: time::Duration, want: float } { d: 36 as Duration, want: 1e-11 }
]

//go:linkname test_duration_hours time.TestDurationHours
export function test_duration_hours(mutable t: &testing::T) {
    for tt in hour_duration_tests {
        {
            let got = tt.d.hours()
            if got != tt.want {
                t.errorf("Duration(%s).Hours() = %g; want: %g", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname duration_truncate_tests time.durationTruncateTests
let duration_truncate_tests: [struct { d: Duration, m: Duration, want: Duration }] = [
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 0, m: SECOND, want: 0 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: -7 * SECOND, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: 0, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: 1, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE + 10 * SECOND, m: 10 * SECOND, want: MINUTE + 10 * SECOND },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 2 * MINUTE + 10 * SECOND, m: MINUTE, want: 2 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 10 * MINUTE + 10 * SECOND, m: 3 * MINUTE, want: 9 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE + 10 * SECOND, m: MINUTE + 10 * SECOND + 1, want: 0 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE + 10 * SECOND, m: HOUR, want: 0 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -MINUTE, m: SECOND, want: -MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -10 * MINUTE, m: 3 * MINUTE, want: -9 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -10 * MINUTE, m: HOUR, want: 0 }
]

//go:linkname test_duration_truncate time.TestDurationTruncate
export function test_duration_truncate(mutable t: &testing::T) {
    for tt in duration_truncate_tests {
        {
            let got = tt.d.truncate(tt.m)
            if got != tt.want {
                t.errorf("Duration(%s).Truncate(%s) = %s; want: %s", tt.d, tt.m, got, tt.want)
            }
        }
    }
}

//go:linkname duration_round_tests time.durationRoundTests
let duration_round_tests: [struct { d: Duration, m: Duration, want: Duration }] = [
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 0, m: SECOND, want: 0 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: -11 * SECOND, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: 0, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: MINUTE, m: 1, want: MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 2 * MINUTE, m: MINUTE, want: 2 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 2 * MINUTE + 10 * SECOND, m: MINUTE, want: 2 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 2 * MINUTE + 30 * SECOND, m: MINUTE, want: 3 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 2 * MINUTE + 50 * SECOND, m: MINUTE, want: 3 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -MINUTE, m: 1, want: -MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -2 * MINUTE, m: MINUTE, want: -2 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -2 * MINUTE - 10 * SECOND, m: MINUTE, want: -2 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -2 * MINUTE - 30 * SECOND, m: MINUTE, want: -3 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -2 * MINUTE - 50 * SECOND, m: MINUTE, want: -3 * MINUTE },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 8e18, m: 3e18, want: 9e18 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: 9e18, m: 5e18, want: (1 << 63) - 1 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -8e18, m: 3e18, want: -9e18 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: -9e18, m: 5e18, want: -1 << 63 },
    struct { d: time::Duration, m: time::Duration, want: time::Duration } { d: (3 << 61) - 1, m: 3 << 61, want: 3 << 61 }
]

//go:linkname test_duration_round time.TestDurationRound
export function test_duration_round(mutable t: &testing::T) {
    for tt in duration_round_tests {
        {
            let got = tt.d.round(tt.m)
            if got != tt.want {
                t.errorf("Duration(%s).Round(%s) = %s; want: %s", tt.d, tt.m, got, tt.want)
            }
        }
    }
}

//go:linkname duration_abs_tests time.durationAbsTests
let duration_abs_tests: [struct { d: Duration, want: Duration }] = [
    struct { d: time::Duration, want: time::Duration } { d: 0, want: 0 },
    struct { d: time::Duration, want: time::Duration } { d: 1, want: 1 },
    struct { d: time::Duration, want: time::Duration } { d: -1, want: 1 },
    struct { d: time::Duration, want: time::Duration } { d: 1 * MINUTE, want: 1 * MINUTE },
    struct { d: time::Duration, want: time::Duration } { d: -1 * MINUTE, want: 1 * MINUTE },
    struct { d: time::Duration, want: time::Duration } { d: MIN_DURATION, want: MAX_DURATION },
    struct { d: time::Duration, want: time::Duration } { d: MIN_DURATION + 1, want: MAX_DURATION },
    struct { d: time::Duration, want: time::Duration } { d: MIN_DURATION + 2, want: MAX_DURATION - 1 },
    struct { d: time::Duration, want: time::Duration } { d: MAX_DURATION, want: MAX_DURATION },
    struct { d: time::Duration, want: time::Duration } { d: MAX_DURATION - 1, want: MAX_DURATION - 1 }
]

//go:linkname test_duration_abs time.TestDurationAbs
export function test_duration_abs(mutable t: &testing::T) {
    for tt in duration_abs_tests {
        {
            let got = tt.d.abs()
            if got != tt.want {
                t.errorf("Duration(%s).Abs() = %s; want: %s", tt.d, got, tt.want)
            }
        }
    }
}

//go:linkname default_loc_tests time.defaultLocTests
let default_loc_tests: [struct { name: string, f: (Time, Time) -> boolean }] = [struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "After", f: function(t1: Time, t2: Time) -> boolean {
    return t1.after(t2) == t2.after(t1)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Before", f: function(t1: Time, t2: Time) -> boolean {
    return t1.before(t2) == t2.before(t1)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Equal", f: function(t1: Time, t2: Time) -> boolean {
    return t1.equal(t2) == t2.equal(t1)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Compare", f: function(t1: Time, t2: Time) -> boolean {
    return t1.compare(t2) == t2.compare(t1)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "IsZero", f: function(t1: Time, t2: Time) -> boolean {
    return t1.is_zero() == t2.is_zero()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Date", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1, c1) = t1.date()
    let (a2, b2, c2) = t2.date()
    return a1 == a2 and b1 == b2 and c1 == c2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Year", f: function(t1: Time, t2: Time) -> boolean {
    return t1.year() == t2.year()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Month", f: function(t1: Time, t2: Time) -> boolean {
    return t1.month() == t2.month()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Day", f: function(t1: Time, t2: Time) -> boolean {
    return t1.day() == t2.day()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Weekday", f: function(t1: Time, t2: Time) -> boolean {
    return t1.weekday() == t2.weekday()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "ISOWeek", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.iso_week()
    let (a2, b2) = t2.iso_week()
    return a1 == a2 and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Clock", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1, c1) = t1.clock()
    let (a2, b2, c2) = t2.clock()
    return a1 == a2 and b1 == b2 and c1 == c2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Hour", f: function(t1: Time, t2: Time) -> boolean {
    return t1.hour() == t2.hour()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Minute", f: function(t1: Time, t2: Time) -> boolean {
    return t1.minute() == t2.minute()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Second", f: function(t1: Time, t2: Time) -> boolean {
    return t1.second() == t2.second()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Nanosecond", f: function(t1: Time, t2: Time) -> boolean {
    return t1.hour() == t2.hour()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "YearDay", f: function(t1: Time, t2: Time) -> boolean {
    return t1.year_day() == t2.year_day()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Add", f: function(t1: Time, t2: Time) -> boolean {
    return t1.add(HOUR).equal(t2.add(HOUR))
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Sub", f: function(t1: Time, t2: Time) -> boolean {
    return t1.sub(t2) == t2.sub(t1)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "AddDate", f: function(t1: Time, t2: Time) -> boolean {
    return t1.add_date(1991, 9, 3) == t2.add_date(1991, 9, 3)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "UTC", f: function(t1: Time, t2: Time) -> boolean {
    return t1.utc() == t2.utc()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Local", f: function(t1: Time, t2: Time) -> boolean {
    return t1.local() == t2.local()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "In", f: function(t1: Time, t2: Time) -> boolean {
    return t1.in(utc) == t2.in(utc)
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Local", f: function(t1: Time, t2: Time) -> boolean {
    return t1.local() == t2.local()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Zone", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.zone()
    let (a2, b2) = t2.zone()
    return a1 == a2 and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Unix", f: function(t1: Time, t2: Time) -> boolean {
    return t1.unix() == t2.unix()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "UnixNano", f: function(t1: Time, t2: Time) -> boolean {
    return t1.unix_nano() == t2.unix_nano()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "UnixMilli", f: function(t1: Time, t2: Time) -> boolean {
    return t1.unix_milli() == t2.unix_milli()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "UnixMicro", f: function(t1: Time, t2: Time) -> boolean {
    return t1.unix_micro() == t2.unix_micro()
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "AppendBinary", f: function(t1: Time, t2: Time) -> boolean {
    let buf1 = ([byte])::with_length_and_capacity(4, 32)
    let buf2 = ([byte])::with_length_and_capacity(4, 32)
    let (a1, b1) = t1.append_binary(buf1)
    let (a2, b2) = t2.append_binary(buf2)
    return bytes::equal(a1[4..], a2[4..]) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "MarshalBinary", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.marshal_binary()
    let (a2, b2) = t2.marshal_binary()
    return bytes::equal(a1, a2) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "GobEncode", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.gob_encode()
    let (a2, b2) = t2.gob_encode()
    return bytes::equal(a1, a2) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "MarshalJSON", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.marshal_json()
    let (a2, b2) = t2.marshal_json()
    return bytes::equal(a1, a2) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "AppendText", f: function(t1: Time, t2: Time) -> boolean {
    let max_cap = RFC3339_NANO.length() + 4
    let buf1 = ([byte])::with_length_and_capacity(4, max_cap)
    let buf2 = ([byte])::with_length_and_capacity(4, max_cap)
    let (a1, b1) = t1.append_text(buf1)
    let (a2, b2) = t2.append_text(buf2)
    return bytes::equal(a1[4..], a2[4..]) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "MarshalText", f: function(t1: Time, t2: Time) -> boolean {
    let (a1, b1) = t1.marshal_text()
    let (a2, b2) = t2.marshal_text()
    return bytes::equal(a1, a2) and b1 == b2
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Truncate", f: function(t1: Time, t2: Time) -> boolean {
    return t1.truncate(HOUR).equal(t2.truncate(HOUR))
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "Round", f: function(t1: Time, t2: Time) -> boolean {
    return t1.round(HOUR).equal(t2.round(HOUR))
} }, struct { name: string, f: (time::Time, time::Time) -> boolean } { name: "== Time{}", f: function(t1: Time, t2: Time) -> boolean {
    return (t1 == Time {}) == (t2 == Time {})
} }]

//go:linkname test_default_loc time.TestDefaultLoc
export function test_default_loc(mutable t: &testing::T) {
    for tt in default_loc_tests {
        let t1 = Time {}
        let t2 = Time {}.utc()
        if not tt.f(t1, t2) {
            t.errorf("Time{} and Time{}.UTC() behave differently for %s", tt.name)
        }
    }
}

//go:linkname benchmark_now time.BenchmarkNow
export function benchmark_now(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            t = now()
            i += 1
        }
    }
}

//go:linkname benchmark_now_unix_nano time.BenchmarkNowUnixNano
export function benchmark_now_unix_nano(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u = now().unix_nano()
            i += 1
        }
    }
}

//go:linkname benchmark_now_unix_milli time.BenchmarkNowUnixMilli
export function benchmark_now_unix_milli(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u = now().unix_milli()
            i += 1
        }
    }
}

//go:linkname benchmark_now_unix_micro time.BenchmarkNowUnixMicro
export function benchmark_now_unix_micro(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u = now().unix_micro()
            i += 1
        }
    }
}

//go:linkname benchmark_since time.BenchmarkSince
export function benchmark_since(mutable b: &testing::B) {
    let start = now()
    while b.loop() {
        u = since(start) as int64
    }
}

//go:linkname benchmark_until time.BenchmarkUntil
export function benchmark_until(mutable b: &testing::B) {
    let end = now().add(1 * HOUR)
    while b.loop() {
        u = until(end) as int64
    }
}

//go:linkname benchmark_format time.BenchmarkFormat
export function benchmark_format(b: &testing::B) {
    let t = unix(1265346057, 0)
    {
        let mutable i = 0
        while i < b.n {
            t.format("Mon Jan  2 15:04:05 2006")
            i += 1
        }
    }
}

//go:linkname benchmark_format_rfc3339 time.BenchmarkFormatRFC3339
export function benchmark_format_rfc3339(b: &testing::B) {
    let t = unix(1265346057, 0)
    {
        let mutable i = 0
        while i < b.n {
            t.format("2006-01-02T15:04:05Z07:00")
            i += 1
        }
    }
}

//go:linkname benchmark_format_rfc3339_nano time.BenchmarkFormatRFC3339Nano
export function benchmark_format_rfc3339_nano(b: &testing::B) {
    let t = unix(1265346057, 0)
    {
        let mutable i = 0
        while i < b.n {
            t.format("2006-01-02T15:04:05.999999999Z07:00")
            i += 1
        }
    }
}

//go:linkname benchmark_format_now time.BenchmarkFormatNow
export function benchmark_format_now(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            t.format("Mon Jan  2 15:04:05 2006")
            i += 1
        }
    }
}

//go:linkname benchmark_marshal_json time.BenchmarkMarshalJSON
export function benchmark_marshal_json(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            t.marshal_json()
            i += 1
        }
    }
}

//go:linkname benchmark_marshal_text time.BenchmarkMarshalText
export function benchmark_marshal_text(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            t.marshal_text()
            i += 1
        }
    }
}

//go:linkname benchmark_marshal_binary time.BenchmarkMarshalBinary
export function benchmark_marshal_binary(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            t.marshal_binary()
            i += 1
        }
    }
}

//go:linkname benchmark_parse time.BenchmarkParse
export function benchmark_parse(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse(ANSIC, "Mon Jan  2 15:04:05 2006")
            i += 1
        }
    }
}

const TESTDATA_RFC3339_UTC = "2020-08-22T11:27:43.123456789Z"

//go:linkname benchmark_parse_rfc3339_utc time.BenchmarkParseRFC3339UTC
export function benchmark_parse_rfc3339_utc(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse(RFC3339, TESTDATA_RFC3339_UTC)
            i += 1
        }
    }
}

//go:linkname testdata_rfc3339_utc_bytes time.testdataRFC3339UTCBytes
let testdata_rfc3339_utc_bytes = TESTDATA_RFC3339_UTC as [byte]

//go:linkname benchmark_parse_rfc3339_utc_bytes time.BenchmarkParseRFC3339UTCBytes
export function benchmark_parse_rfc3339_utc_bytes(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse(RFC3339, testdata_rfc3339_utc_bytes as string)
            i += 1
        }
    }
}

const TESTDATA_RFC3339_TZ = "2020-08-22T11:27:43.123456789-02:00"

//go:linkname benchmark_parse_rfc3339_tz time.BenchmarkParseRFC3339TZ
export function benchmark_parse_rfc3339_tz(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse(RFC3339, TESTDATA_RFC3339_TZ)
            i += 1
        }
    }
}

//go:linkname testdata_rfc3339_tz_bytes time.testdataRFC3339TZBytes
let testdata_rfc3339_tz_bytes = TESTDATA_RFC3339_TZ as [byte]

//go:linkname benchmark_parse_rfc3339_tz_bytes time.BenchmarkParseRFC3339TZBytes
export function benchmark_parse_rfc3339_tz_bytes(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse(RFC3339, testdata_rfc3339_tz_bytes as string)
            i += 1
        }
    }
}

//go:linkname benchmark_parse_duration time.BenchmarkParseDuration
export function benchmark_parse_duration(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_duration("9007199254.740993ms")
            parse_duration("9007199254740993ns")
            i += 1
        }
    }
}

//go:linkname benchmark_parse_duration_error time.BenchmarkParseDurationError
export function benchmark_parse_duration_error(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            parse_duration("9223372036854775810ns")
            parse_duration("9007199254.740993")
            i += 1
        }
    }
}

//go:linkname benchmark_hour time.BenchmarkHour
export function benchmark_hour(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.hour()
            i += 1
        }
    }
}

//go:linkname benchmark_second time.BenchmarkSecond
export function benchmark_second(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.second()
            i += 1
        }
    }
}

//go:linkname benchmark_date time.BenchmarkDate
export function benchmark_date(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            (_, _, _) = t.date()
            i += 1
        }
    }
}

//go:linkname benchmark_year time.BenchmarkYear
export function benchmark_year(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.year()
            i += 1
        }
    }
}

//go:linkname benchmark_year_day time.BenchmarkYearDay
export function benchmark_year_day(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.year_day()
            i += 1
        }
    }
}

//go:linkname benchmark_month time.BenchmarkMonth
export function benchmark_month(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.month()
            i += 1
        }
    }
}

//go:linkname benchmark_day time.BenchmarkDay
export function benchmark_day(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.day()
            i += 1
        }
    }
}

//go:linkname benchmark_iso_week time.BenchmarkISOWeek
export function benchmark_iso_week(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            (_, _) = t.iso_week()
            i += 1
        }
    }
}

//go:linkname benchmark_go_string time.BenchmarkGoString
export function benchmark_go_string(b: &testing::B) {
    let t = now()
    {
        let mutable i = 0
        while i < b.n {
            _ = t.go_string()
            i += 1
        }
    }
}

//go:linkname benchmark_date_func time.BenchmarkDateFunc
export function benchmark_date_func(b: &testing::B) {
    let mutable t: Time = time::Time {}
    for _ in 0..<b.n {
        t = date(2020, 8, 22, 11, 27, 43, 123456789, utc)
    }
    _ = t
}

//go:linkname benchmark_unmarshal_text time.BenchmarkUnmarshalText
export function benchmark_unmarshal_text(b: &testing::B) {
    let mutable t: Time = time::Time {}
    let in = "2020-08-22T11:27:43.123456789-02:00" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            t.unmarshal_text(in)
            i += 1
        }
    }
}

//go:linkname test_marshal_binary_zero_time time.TestMarshalBinaryZeroTime
export function test_marshal_binary_zero_time(mutable t: &testing::T) {
    let t0 = Time {}
    let (enc, err) = t0.marshal_binary()
    if err != nil {
        t.fatal(err)
    }
    let mutable t1 = now()
    {
        let err = t1.unmarshal_binary(enc)
        if err != nil {
            t.fatal(err)
        }
    }
    if t1 != t0 {
        t.errorf("t0=%#v\nt1=%#v\nwant identical structures", t0, t1)
    }
}

//go:linkname test_marshal_binary_version2 time.TestMarshalBinaryVersion2
export function test_marshal_binary_version2(mutable t: &testing::T) {
    let (t0, mutable err) = parse(RFC3339, "1880-01-01T00:00:00Z")
    if err != nil {
        t.errorf("Failed to parse time, error = %v", err)
    }
    let mutable loc: &time::Location = nil
    (loc, err) = load_location("US/Eastern")
    if err != nil {
        t.errorf("Failed to load location, error = %v", err)
    }
    let t1 = t0.in(loc)
    let mutable b: [byte] = nil
    (b, err) = t1.marshal_binary()
    if err != nil {
        t.errorf("Failed to Marshal, error = %v", err)
    }
    let mutable t2 = Time {}
    err = t2.unmarshal_binary(b)
    if err != nil {
        t.errorf("Failed to Unmarshal, error = %v", err)
    }
    if not (t0.equal(t1) and t1.equal(t2)) {
        if not t0.equal(t1) {
            t.errorf("The result t1: %+v after Marshal is not matched original t0: %+v", t1, t0)
        }
        if not t1.equal(t2) {
            t.errorf("The result t2: %+v after Unmarshal is not matched original t1: %+v", t2, t1)
        }
    }
}

//go:linkname test_marshal_binary_version2_bugfix time.TestMarshalBinaryVersion2Bugfix
export function test_marshal_binary_version2_bugfix(mutable t: &testing::T) {
    let offset_sec = -5 * 3600 - 30 * 60 - 45
    let loc = fixed_zone("LMT", offset_sec)
    let t1 = date(2024, 6, 15, 12, 0, 0, 0, loc)
    let (b, mutable err) = t1.marshal_binary()
    if err != nil {
        t.errorf("Failed to Marshal, error = %v", err)
    }
    let mutable t2 = Time {}
    err = t2.unmarshal_binary(b)
    if err != nil {
        t.errorf("Failed to Unmarshal, error = %v", err)
    }
    let (_, t1_origin_offset) = t1.zone()
    let (_, t2_origin_offset) = t2.zone()
    if t1_origin_offset != t2_origin_offset {
        t.errorf("The result offsetSec: %d after Unmarshal is not matched original offsetSec: %d", t2_origin_offset, t1_origin_offset)
    }
}

//go:linkname test_unmarshal_text_allocations time.TestUnmarshalTextAllocations
export function test_unmarshal_text_allocations(mutable t: &testing::T) {
    let in = TESTDATA_RFC3339_UTC as [byte]
    {
        let allocs = testing::allocs_per_run(100, function() {
            let mutable t: Time = time::Time {}
            t.unmarshal_text(in)
        })
        if allocs != 0 {
            t.errorf("got %v allocs, want 0 allocs", allocs)
        }
    }
}

//go:linkname test_zero_month_string time.TestZeroMonthString
// Issue 17720: Zero value of time.Month fails to print
export function test_zero_month_string(mutable t: &testing::T) {
    {
        let got = (0 as Month).string()
        let want = "%!Month(0)"
        if got != want {
            t.errorf("zero month = %q; want %q", got, want)
        }
    }
}

//go:linkname test_weekday_string time.TestWeekdayString
// Issue 24692: Out of range weekday panics
export function test_weekday_string(mutable t: &testing::T) {
    {
        let got = TUESDAY.string()
        let want = "Tuesday"
        if got != want {
            t.errorf("Tuesday weekday = %q; want %q", got, want)
        }
    }
    {
        let got = (14 as Weekday).string()
        let want = "%!Weekday(14)"
        if got != want {
            t.errorf("14th weekday = %q; want %q", got, want)
        }
    }
}

//go:linkname test_read_file_limit time.TestReadFileLimit
export function test_read_file_limit(mutable t: &testing::T) {
    const ZERO = "/dev/zero"
    {
        let (_, err) = os::stat(ZERO)
        if err != nil {
            t.skip("skipping test without a /dev/zero")
        }
    }
    let (_, err) = read_file(ZERO)
    if err == nil or not strings::contains(err.error(), "is too large") {
        t.errorf("readFile(%q) error = %v; want error containing 'is too large'", ZERO, err)
    }
}

//go:linkname test_concurrent_timer_reset time.TestConcurrentTimerReset
// Issue 25686: hard crash on concurrent timer access.
// Issue 37400: panic with "racy use of timers"
// This test deliberately invokes a race condition.
// We are testing that we don't crash with "fatal error: panic holding locks",
// and that we also don't panic.
export function test_concurrent_timer_reset(t: &testing::T) {
    const GOROUTINES = 8
    const TRIES = 1000
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES)
    let mutable timer = new_timer(HOUR)
    {
        let mutable i = 0
        while i < GOROUTINES {
            concurrently { function(i: integer) {
                defer wg.done()
                {
                    let mutable j = 0
                    while j < TRIES {
                        timer.reset(HOUR + ((i * j) as Duration))
                        j += 1
                    }
                }
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname test_concurrent_timer_reset_stop time.TestConcurrentTimerResetStop
// Issue 37400: panic with "racy use of timers".
export function test_concurrent_timer_reset_stop(t: &testing::T) {
    const GOROUTINES = 8
    const TRIES = 1000
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES * 2)
    let mutable timer = new_timer(HOUR)
    {
        let mutable i = 0
        while i < GOROUTINES {
            concurrently { function(i: integer) {
                defer wg.done()
                {
                    let mutable j = 0
                    while j < TRIES {
                        timer.reset(HOUR + ((i * j) as Duration))
                        j += 1
                    }
                }
            }(i) }
            concurrently { function(i: integer) {
                defer wg.done()
                timer.stop()
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname test_time_is_dst time.TestTimeIsDST
export function test_time_is_dst(mutable t: &testing::T) {
    let undo = disable_platform_sources()
    defer undo()
    let (tz_with_dst, mutable err) = load_location("Australia/Sydney")
    if err != nil {
        t.fatalf("could not load tz 'Australia/Sydney': %v", err)
    }
    let mutable tz_without_dst: &time::Location = nil
    (tz_without_dst, err) = load_location("Australia/Brisbane")
    if err != nil {
        t.fatalf("could not load tz 'Australia/Brisbane': %v", err)
    }
    let tz_fixed = fixed_zone("FIXED_TIME", 12345)
    let tests = ([struct { time: time::Time, want: boolean }; 8]) { struct { time: time::Time, want: boolean } { time: date(2009, 1, 1, 12, 0, 0, 0, utc), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 6, 1, 12, 0, 0, 0, utc), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 1, 1, 12, 0, 0, 0, tz_with_dst), want: true }, struct { time: time::Time, want: boolean } { time: date(2009, 6, 1, 12, 0, 0, 0, tz_with_dst), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 1, 1, 12, 0, 0, 0, tz_without_dst), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 6, 1, 12, 0, 0, 0, tz_without_dst), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 1, 1, 12, 0, 0, 0, tz_fixed), want: false }, struct { time: time::Time, want: boolean } { time: date(2009, 6, 1, 12, 0, 0, 0, tz_fixed), want: false } }
    for (i, tt) in tests {
        let got = tt.time.is_dst()
        if got != tt.want {
            t.errorf("#%d:: (%#v).IsDST()=%t, want %t", i, tt.time.format(RFC3339), got, tt.want)
        }
    }
}

//go:linkname test_time_add_sec_overflow time.TestTimeAddSecOverflow
export function test_time_add_sec_overflow(mutable t: &testing::T) {
    let mutable max_int64: int64 = (1 << 63) - 1
    let time_ext = max_int64 - unix_to_internal - 50
    let mutable not_mono_time = unix(time_ext, 0)
    {
        let mutable i = 0 as int64
        while i < 100 {
            let sec = not_mono_time.unix()
            not_mono_time = not_mono_time.add((i * 1e9) as Duration)
            {
                let new_sec = not_mono_time.unix()
                if new_sec != sec + i and new_sec + unix_to_internal != max_int64 {
                    t.fatalf("time ext: %d overflows with positive delta, overflow threshold: %d", new_sec, max_int64)
                }
            }
            i += 1
        }
    }
    max_int64 = -max_int64
    not_mono_time = not_mono_negative_time
    {
        let mutable i = 0 as int64
        while i > -100 {
            let sec = not_mono_time.unix()
            not_mono_time = not_mono_time.add((i * 1e9) as Duration)
            {
                let new_sec = not_mono_time.unix()
                if new_sec != sec + i and new_sec + unix_to_internal != max_int64 {
                    t.fatalf("time ext: %d overflows with positive delta, overflow threshold: %d", new_sec, max_int64)
                }
            }
            i -= 1
        }
    }
}

//go:linkname test_time_with_zone_transition time.TestTimeWithZoneTransition
// Issue 49284: time: ParseInLocation incorrectly because of Daylight Saving Time
export function test_time_with_zone_transition(mutable t: &testing::T) {
    let undo = disable_platform_sources()
    defer undo()
    let (loc, err) = load_location("Asia/Shanghai")
    if err != nil {
        t.fatal(err)
    }
    let tests = ([struct { give: time::Time, want: time::Time }; 8]) { struct { give: time::Time, want: time::Time } { give: date(1991, APRIL, 13, 17, 50, 0, 0, loc), want: date(1991, APRIL, 13, 9, 50, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, APRIL, 13, 18, 0, 0, 0, loc), want: date(1991, APRIL, 13, 10, 0, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, APRIL, 14, 1, 50, 0, 0, loc), want: date(1991, APRIL, 13, 17, 50, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, APRIL, 14, 3, 0, 0, 0, loc), want: date(1991, APRIL, 13, 18, 0, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, SEPTEMBER, 14, 16, 50, 0, 0, loc), want: date(1991, SEPTEMBER, 14, 7, 50, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, SEPTEMBER, 14, 17, 0, 0, 0, loc), want: date(1991, SEPTEMBER, 14, 8, 0, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, SEPTEMBER, 15, 0, 50, 0, 0, loc), want: date(1991, SEPTEMBER, 14, 15, 50, 0, 0, utc) }, struct { give: time::Time, want: time::Time } { give: date(1991, SEPTEMBER, 15, 2, 0o0, 0, 0, loc), want: date(1991, SEPTEMBER, 14, 18, 0o0, 0, 0, utc) } }
    for (i, tt) in tests {
        if not tt.give.equal(tt.want) {
            t.errorf("#%d:: %#v is not equal to %#v", i, tt.give.format(RFC3339), tt.want.format(RFC3339))
        }
    }
}

//go:linkname test_zone_bounds time.TestZoneBounds
export function test_zone_bounds(mutable t: &testing::T) {
    let undo = disable_platform_sources()
    defer undo()
    let (loc, err) = load_location("Asia/Shanghai")
    if err != nil {
        t.fatal(err)
    }
    for test in utctests {
        let sec = test.seconds
        let golden = &test.golden
        let tm = unix(sec, 0).utc()
        let (start, end) = tm.zone_bounds()
        if not (start.is_zero() and end.is_zero()) {
            t.errorf("ZoneBounds of %+v expects two zero Time, got:\n  start=%v\n  end=%v", *golden, start, end)
        }
    }
    let begin_time = date(math::MIN_INT32, JANUARY, 1, 0, 0, 0, 0, loc)
    let (mutable start, mutable end) = begin_time.zone_bounds()
    if not start.is_zero() or end.is_zero() {
        t.errorf("ZoneBounds of %v expects start is zero Time, got:\n  start=%v\n  end=%v", begin_time, start, end)
    }
    let forever_time = date(math::MAX_INT32, JANUARY, 1, 0, 0, 0, 0, loc)
    (start, end) = forever_time.zone_bounds()
    if start.is_zero() or not end.is_zero() {
        t.errorf("ZoneBounds of %v expects end is zero Time, got:\n  start=%v\n  end=%v", forever_time, start, end)
    }
    let bound_one = date(1990, SEPTEMBER, 16, 1, 0, 0, 0, loc)
    let bound_two = date(1991, APRIL, 14, 3, 0, 0, 0, loc)
    let bound_three = date(1991, SEPTEMBER, 15, 1, 0, 0, 0, loc)
    let make_local_time = function(sec: int64) -> Time {
        return unix(sec, 0)
    }
    let real_tests = ([struct { give_time: time::Time, want_start: time::Time, want_end: time::Time }; 24]) { struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, APRIL, 13, 17, 50, 0, 0, loc), want_start: bound_one, want_end: bound_two }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, APRIL, 13, 18, 0, 0, 0, loc), want_start: bound_one, want_end: bound_two }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, APRIL, 14, 1, 50, 0, 0, loc), want_start: bound_one, want_end: bound_two }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: bound_two, want_start: bound_two, want_end: bound_three }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, SEPTEMBER, 14, 16, 50, 0, 0, loc), want_start: bound_two, want_end: bound_three }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, SEPTEMBER, 14, 17, 0, 0, 0, loc), want_start: bound_two, want_end: bound_three }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, SEPTEMBER, 15, 0, 50, 0, 0, loc), want_start: bound_two, want_end: bound_three }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: bound_three, want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1991, DECEMBER, 15, 1, 50, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, APRIL, 13, 17, 50, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, APRIL, 13, 18, 0, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, APRIL, 14, 1, 50, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, SEPTEMBER, 14, 16, 50, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, SEPTEMBER, 14, 17, 0, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: date(1992, SEPTEMBER, 15, 0, 50, 0, 0, loc), want_start: bound_three, want_end: Time {} }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(0), want_start: make_local_time(-5756400), want_end: make_local_time(9972000) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(1221681866), want_start: make_local_time(1205056800), want_end: make_local_time(1225616400) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2152173599), want_start: make_local_time(2145916800), want_end: make_local_time(2152173600) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2152173600), want_start: make_local_time(2152173600), want_end: make_local_time(2172733200) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2152173601), want_start: make_local_time(2152173600), want_end: make_local_time(2172733200) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2159200800), want_start: make_local_time(2152173600), want_end: make_local_time(2172733200) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2172733199), want_start: make_local_time(2152173600), want_end: make_local_time(2172733200) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2172733200), want_start: make_local_time(2172733200), want_end: make_local_time(2177452800) }, struct { give_time: time::Time, want_start: time::Time, want_end: time::Time } { give_time: make_local_time(2240568000), want_start: make_local_time(2235632400), want_end: make_local_time(2240611200) } }
    for (i, tt) in real_tests {
        let (start, end) = tt.give_time.zone_bounds()
        if not start.equal(tt.want_start) or not end.equal(tt.want_end) {
            t.errorf("#%d:: ZoneBounds of %v expects right bounds:\n  got start=%v\n  want start=%v\n  got end=%v\n  want end=%v", i, tt.give_time, start, tt.want_start, end, tt.want_end)
        }
    }
}
