// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/abs_test.go
module time

import unsafe as _

interface TestingT {
    function error(args: [any]...)
    function errorf(format: string, args: [any]...)
    function fail()
    function fail_now()
    function failed() -> boolean
    function fatal(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function helper()
    function log(args: [any]...)
    function logf(format: string, args: [any]...)
    function skip(args: [any]...)
    function skip_now()
    function skipf(format: string, args: [any]...)
}

//go:linkname internal_tests time.InternalTests
export let internal_tests: [struct { export name: string, export test: (TestingT) -> unit }] = [
    struct { export name: string, export test: (TestingT) -> unit } { name: "AbsDaysSplit", test: test_abs_days_split },
    struct { export name: string, export test: (TestingT) -> unit } { name: "AbsYdaySplit", test: test_abs_yday_split },
    struct { export name: string, export test: (TestingT) -> unit } { name: "AbsDate", test: test_abs_date },
    struct { export name: string, export test: (TestingT) -> unit } { name: "DateToAbsDays", test: test_date_to_abs_days },
    struct { export name: string, export test: (TestingT) -> unit } { name: "DaysIn", test: test_days_in },
    struct { export name: string, export test: (TestingT) -> unit } { name: "DaysBefore", test: test_days_before }
]

//go:linkname test_abs_days_split time.testAbsDaysSplit
function test_abs_days_split(t: TestingT) {
    let is_leap = function(year: uint64) -> boolean {
        return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
    }
    let mutable bad = 0
    let mutable want_year = 0 as uint64
    let mutable want_yday = 0 as AbsYday
    {
        let mutable days: AbsDays = 0
        while days < 1e6 as AbsDays {
            let (century, cyear, yday) = days.split()
            if century != (want_year / 100) as AbsCentury or cyear != (want_year % 100) as AbsCyear or yday != want_yday {
                t.errorf("absDays(%d).split() = %d, %d, %d, want %d, %d, %d", days, century, cyear, yday, want_year / 100, want_year % 100, want_yday)
                {
                    bad += 1
                    if bad >= 20 {
                        t.fatalf("too many errors")
                    }
                }
            }
            let mutable end = 365 as AbsYday
            if is_leap(want_year + 1) {
                end = 366
            }
            {
                want_yday += 1
                if want_yday == end {
                    want_year += 1
                    want_yday = 0
                }
            }
            days += 1
        }
    }
}

//go:linkname test_abs_yday_split time.testAbsYdaySplit
function test_abs_yday_split(t: TestingT) {
    let ends = [31, 30, 31, 30, 31, 31, 30, 31, 30, 31, 31, 29]
    let mutable bad = 0
    let mutable want_month = 3 as AbsMonth
    let mutable want_day = 1
    {
        let mutable yday: AbsYday = 0
        while yday < 366 as AbsYday {
            let (month, day) = yday.split()
            if month != want_month or day != want_day {
                t.errorf("absYday(%d).split() = %d, %d, want %d, %d", yday, month, day, want_month, want_day)
                {
                    bad += 1
                    if bad >= 20 {
                        t.fatalf("too many errors")
                    }
                }
            }
            {
                want_day += 1
                if want_day > ends[want_month - 3] {
                    want_month += 1
                    want_day = 1
                }
            }
            yday += 1
        }
    }
}

//go:linkname test_abs_date time.testAbsDate
function test_abs_date(t: TestingT) {
    let ends = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    let is_leap = function(year: integer) -> boolean {
        let y = (year as uint64) + ABSOLUTE_YEARS
        return y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)
    }
    let mutable want_year = 0
    let mutable want_month = MARCH
    let mutable want_mday = 1
    let mutable want_yday = 31 + 29 + 1
    let mutable bad = 0
    let absolute_years = ABSOLUTE_YEARS as int64
    {
        let mutable days: AbsDays = 0
        while days < 1e6 as AbsDays {
            let (mutable year, month, mday) = days.date()
            year += absolute_years as integer
            if year != want_year or month != want_month or mday != want_mday {
                t.errorf("days(%d).date() = %v, %v, %v, want %v, %v, %v", days, year, month, mday, want_year, want_month, want_mday)
                {
                    bad += 1
                    if bad >= 20 {
                        t.fatalf("too many errors")
                    }
                }
            }
            let mutable yday: integer = 0
            (year, yday) = days.year_yday()
            year += absolute_years as integer
            if year != want_year or yday != want_yday {
                t.errorf("days(%d).yearYday() = %v, %v, want %v, %v, ", days, year, yday, want_year, want_yday)
                {
                    bad += 1
                    if bad >= 20 {
                        t.fatalf("too many errors")
                    }
                }
            }
            {
                want_mday += 1
                if want_mday == ends[want_month - 1] + 1 or (want_month == FEBRUARY and want_mday == 29 and not is_leap(year)) {
                    want_month += 1
                    want_mday = 1
                }
            }
            want_yday += 1
            if want_month == DECEMBER + 1 {
                want_year += 1
                want_month = JANUARY
                want_mday = 1
                want_yday = 1
            }
            days += 1
        }
    }
}

//go:linkname test_date_to_abs_days time.testDateToAbsDays
function test_date_to_abs_days(t: TestingT) {
    let is_leap = function(year: int64) -> boolean {
        return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
    }
    let mutable want_days = MARCH_THRU_DECEMBER as AbsDays
    let mutable bad = 0
    {
        let mutable year = 1 as int64
        while year < 10000 {
            let days = date_to_abs_days(year - ABSOLUTE_YEARS, JANUARY, 1)
            if days != want_days {
                t.errorf("dateToAbsDays(abs %d, Jan, 1) = %d, want %d", year, days, want_days)
                {
                    bad += 1
                    if bad >= 20 {
                        t.fatalf("too many errors")
                    }
                }
            }
            want_days += 365
            if is_leap(year) {
                want_days += 1
            }
            year += 1
        }
    }
}

//go:linkname test_days_in time.testDaysIn
function test_days_in(t: TestingT) {
    let is_leap = function(year: integer) -> boolean {
        return year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
    }
    let want = [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    let mutable bad = 0
    {
        let mutable year = 0
        while year <= 1600 {
            {
                let mutable m = JANUARY
                while m <= DECEMBER {
                    let mutable w = want[m]
                    if m == FEBRUARY and is_leap(year) {
                        w += 1
                    }
                    let d = days_in_inner(m, year - 800)
                    if d != w {
                        t.errorf("daysIn(%v, %d) = %d, want %d", m, year - 800, d, w)
                        {
                            bad += 1
                            if bad >= 20 {
                                t.fatalf("too many errors")
                            }
                        }
                    }
                    m += 1
                }
            }
            year += 1
        }
    }
}

//go:linkname test_days_before time.testDaysBefore
function test_days_before(t: TestingT) {
    for (m, want) in [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334, 365] {
        let d = days_before((m + 1) as Month)
        if d != want {
            t.errorf("daysBefore(%d) = %d, want %d", m, d, want)
        }
    }
}
