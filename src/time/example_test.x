// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/example_test.go
module time_test

import fmt
import math
import time
import unsafe as _

//go:linkname expensive_call time.expensiveCall
function expensive_call() {
}

//go:linkname example_duration time.ExampleDuration
export function example_duration() {
    let t0 = time::now()
    expensive_call()
    let t1 = time::now()
    fmt::printf("The call took %v to run.\n", t1.sub(t0))
}

//go:linkname example_duration_round time.ExampleDuration_Round
export function example_duration_round() {
    let (d, err) = time::parse_duration("1h15m30.918273645s")
    if err != nil {
        panic(err)
    }
    let round: [time::Duration] = [
        time::NANOSECOND, time::MICROSECOND, time::MILLISECOND, time::SECOND, 2 * time::SECOND,
        time::MINUTE, 10 * time::MINUTE, time::HOUR
    ]
    for r in round {
        fmt::printf("d.Round(%6s) = %s\n", r, d.round(r).string())
    }
}

//go:linkname example_duration_string time.ExampleDuration_String
export function example_duration_string() {
    fmt::println(1 * time::HOUR + 2 * time::MINUTE + 300 * time::MILLISECOND)
    fmt::println(300 * time::MILLISECOND)
}

//go:linkname example_duration_truncate time.ExampleDuration_Truncate
export function example_duration_truncate() {
    let (d, err) = time::parse_duration("1h15m30.918273645s")
    if err != nil {
        panic(err)
    }
    let trunc: [time::Duration] = [
        time::NANOSECOND, time::MICROSECOND, time::MILLISECOND, time::SECOND, 2 * time::SECOND,
        time::MINUTE, 10 * time::MINUTE, time::HOUR
    ]
    for t in trunc {
        fmt::printf("d.Truncate(%6s) = %s\n", t, d.truncate(t).string())
    }
}

//go:linkname example_parse_duration time.ExampleParseDuration
export function example_parse_duration() {
    let (hours, _) = time::parse_duration("10h")
    let (complex, _) = time::parse_duration("1h10m10s")
    let (micro, _) = time::parse_duration("1µs")
    let (micro2, _) = time::parse_duration("1us")
    fmt::println(hours)
    fmt::println(complex)
    fmt::printf("There are %.0f seconds in %v.\n", complex.seconds(), complex)
    fmt::printf("There are %d nanoseconds in %v.\n", micro.nanoseconds(), micro)
    fmt::printf("There are %6.2e seconds in %v.\n", micro2.seconds(), micro2)
}

//go:linkname example_since time.ExampleSince
export function example_since() {
    let start = time::now()
    expensive_call()
    let elapsed = time::since(start)
    fmt::printf("The call took %v to run.\n", elapsed)
}

//go:linkname example_until time.ExampleUntil
export function example_until() {
    let future_time = time::now().add(5 * time::SECOND)
    let duration_until = time::until(future_time)
    fmt::printf("Duration until future time: %.0f seconds", math::ceil(duration_until.seconds()))
}

//go:linkname example_duration_abs time.ExampleDuration_Abs
export function example_duration_abs() {
    let positive_duration = 5 * time::SECOND
    let negative_duration = -3 * time::SECOND
    let min_int64_case_duration = math::MIN_INT64 as time::Duration
    let abs_positive = positive_duration.abs()
    let abs_negative = negative_duration.abs()
    let abs_special = min_int64_case_duration.abs() == math::MAX_INT64 as time::Duration
    fmt::printf("Absolute value of positive duration: %v\n", abs_positive)
    fmt::printf("Absolute value of negative duration: %v\n", abs_negative)
    fmt::printf("Absolute value of MinInt64 equal to MaxInt64: %t\n", abs_special)
}

//go:linkname example_duration_hours time.ExampleDuration_Hours
export function example_duration_hours() {
    let (h, _) = time::parse_duration("4h30m")
    fmt::printf("I've got %.1f hours of work left.", h.hours())
}

//go:linkname example_duration_microseconds time.ExampleDuration_Microseconds
export function example_duration_microseconds() {
    let (u, _) = time::parse_duration("1s")
    fmt::printf("One second is %d microseconds.\n", u.microseconds())
}

//go:linkname example_duration_milliseconds time.ExampleDuration_Milliseconds
export function example_duration_milliseconds() {
    let (u, _) = time::parse_duration("1s")
    fmt::printf("One second is %d milliseconds.\n", u.milliseconds())
}

//go:linkname example_duration_minutes time.ExampleDuration_Minutes
export function example_duration_minutes() {
    let (m, _) = time::parse_duration("1h30m")
    fmt::printf("The movie is %.0f minutes long.", m.minutes())
}

//go:linkname example_duration_nanoseconds time.ExampleDuration_Nanoseconds
export function example_duration_nanoseconds() {
    let (u, _) = time::parse_duration("1µs")
    fmt::printf("One microsecond is %d nanoseconds.\n", u.nanoseconds())
}

//go:linkname example_duration_seconds time.ExampleDuration_Seconds
export function example_duration_seconds() {
    let (m, _) = time::parse_duration("1m30s")
    fmt::printf("Take off in t-%.0f seconds.", m.seconds())
}

let mutable c: Channel<integer>

function handle(_: integer) {
}

//go:linkname example_after time.ExampleAfter
export function example_after() {
    wait race {
        let m = c.receive() => {
            handle(m)
        }
        time::after(10 * time::SECOND).receive() => {
            fmt::println("timed out")
        }
    }
}

//go:linkname example_sleep time.ExampleSleep
export function example_sleep() {
    time::sleep(100 * time::MILLISECOND)
}

//go:linkname status_update time.statusUpdate
function status_update() -> string {
    return ""
}

//go:linkname example_tick time.ExampleTick
export function example_tick() {
    let c = time::tick(5 * time::SECOND)
    for next in c {
        fmt::printf("%v %s\n", next, status_update())
    }
}

//go:linkname example_month time.ExampleMonth
export function example_month() {
    let (_, month, day) = time::now().date()
    if month == time::NOVEMBER and day == 10 {
        fmt::println("Happy Go day!")
    }
}

//go:linkname example_date time.ExampleDate
export function example_date() {
    let t = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, time::utc)
    fmt::printf("Go launched at %s\n", t.local())
}

//go:linkname example_new_ticker time.ExampleNewTicker
export function example_new_ticker() {
    let mutable ticker = time::new_ticker(time::SECOND)
    defer ticker.stop()
    let done = Channel<boolean>::new()
    concurrently { function() {
        time::sleep(10 * time::SECOND)
        done.send(true)
    }() }
    loop {
        wait race {
            done.receive() => {
                fmt::println("Done!")
                return
            }
            let t = ticker.c.receive() => {
                fmt::println("Current time: ", t)
            }
        }
    }
}

//go:linkname example_time_format time.ExampleTime_Format
export function example_time_format() {
    let (mutable t, mutable err) = time::parse(time::UNIX_DATE, "Wed Feb 25 11:06:39 PST 2015")
    if err != nil {
        panic(err)
    }
    let mutable tz: &time::Location = nil
    (tz, err) = time::load_location("Asia/Shanghai")
    if err != nil {
        panic(err)
    }
    fmt::println("default format:", t)
    fmt::println("Unix format:", t.format(time::UNIX_DATE))
    fmt::println("Same, in UTC:", t.utc().format(time::UNIX_DATE))
    fmt::println("in Shanghai with seconds:", t.in(tz).format("2006-01-02T15:04:05 -070000"))
    fmt::println("in Shanghai with colon seconds:", t.in(tz).format("2006-01-02T15:04:05 -07:00:00"))
    let do = function(name: string, layout: string, want: string) {
        let got = t.format(layout)
        if want != got {
            fmt::printf("error: for %q got %q; expected %q\n", layout, got, want)
            return
        }
        fmt::printf("%-16s %q gives %q\n", name, layout, got)
    }
    fmt::printf("\nFormats:\n\n")
    do("Basic full date", "Mon Jan 2 15:04:05 MST 2006", "Wed Feb 25 11:06:39 PST 2015")
    do("Basic short date", "2006/01/02", "2015/02/25")
    do("AM/PM", "3PM==3pm==15h", "11AM==11am==11h")
    (t, err) = time::parse(time::UNIX_DATE, "Wed Feb 25 11:06:39.1234 PST 2015")
    if err != nil {
        panic(err)
    }
    do("No fraction", time::UNIX_DATE, "Wed Feb 25 11:06:39 PST 2015")
    do("0s for fraction", "15:04:05.00000", "11:06:39.12340")
    do("9s for fraction", "15:04:05.99999999", "11:06:39.1234")
}

//go:linkname example_time_format_pad time.ExampleTime_Format_pad
export function example_time_format_pad() {
    let (t, err) = time::parse(time::UNIX_DATE, "Sat Mar 7 11:06:39 PST 2015")
    if err != nil {
        panic(err)
    }
    let do = function(name: string, layout: string, want: string) {
        let got = t.format(layout)
        if want != got {
            fmt::printf("error: for %q got %q; expected %q\n", layout, got, want)
            return
        }
        fmt::printf("%-16s %q gives %q\n", name, layout, got)
    }
    do("Unix", time::UNIX_DATE, "Sat Mar  7 11:06:39 PST 2015")
    do("No pad", "<2>", "<7>")
    do("Spaces", "<_2>", "< 7>")
    do("Zeros", "<02>", "<07>")
    do("Suppressed pad", "04:05", "06:39")
}

//go:linkname example_time_go_string time.ExampleTime_GoString
export function example_time_go_string() {
    let mutable t = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, time::utc)
    fmt::println(t.go_string())
    t = t.add(1 * time::MINUTE)
    fmt::println(t.go_string())
    t = t.add_date(0, 1, 0)
    fmt::println(t.go_string())
    (t, _) = time::parse("Jan 2, 2006 at 3:04pm (MST)", "Feb 3, 2013 at 7:54pm (UTC)")
    fmt::println(t.go_string())
}

//go:linkname example_parse time.ExampleParse
export function example_parse() {
    // LONG_FORM shows by example how the reference time would be represented in
    // the desired layout.
    const LONG_FORM = "Jan 2, 2006 at 3:04pm (MST)"
    let (mutable t, _) = time::parse(LONG_FORM, "Feb 3, 2013 at 7:54pm (PST)")
    fmt::println(t)
    // SHORT_FORM is another way the reference time would be represented
    // in the desired layout; it has no time zone present.
    // Note: without explicit zone, returns time in UTC.
    const SHORT_FORM = "2006-Jan-02"
    (t, _) = time::parse(SHORT_FORM, "2013-Feb-03")
    fmt::println(t)
    (t, _) = time::parse(time::RFC3339, "2006-01-02T15:04:05Z")
    fmt::println(t)
    (t, _) = time::parse(time::RFC3339, "2006-01-02T15:04:05+07:00")
    fmt::println(t)
    let (_, err) = time::parse(time::RFC3339, time::RFC3339)
    fmt::println("error", err)
}

//go:linkname example_parse_in_location time.ExampleParseInLocation
export function example_parse_in_location() {
    let (loc, _) = time::load_location("Europe/Berlin")
    // This will look for the name CEST in the Europe/Berlin time zone.
    const LONG_FORM = "Jan 2, 2006 at 3:04pm (MST)"
    let (mutable t, _) = time::parse_in_location(LONG_FORM, "Jul 9, 2012 at 5:02am (CEST)", loc)
    fmt::println(t)
    // Note: without explicit zone, returns time in given location.
    const SHORT_FORM = "2006-Jan-02"
    (t, _) = time::parse_in_location(SHORT_FORM, "2012-Jul-09", loc)
    fmt::println(t)
}

//go:linkname example_unix time.ExampleUnix
export function example_unix() {
    let unix_time = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, time::utc)
    fmt::println(unix_time.unix())
    let t = time::unix(unix_time.unix(), 0).utc()
    fmt::println(t)
}

//go:linkname example_unix_micro time.ExampleUnixMicro
export function example_unix_micro() {
    let umt = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, time::utc)
    fmt::println(umt.unix_micro())
    let t = time::unix_micro(umt.unix_micro()).utc()
    fmt::println(t)
}

//go:linkname example_unix_milli time.ExampleUnixMilli
export function example_unix_milli() {
    let umt = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, time::utc)
    fmt::println(umt.unix_milli())
    let t = time::unix_milli(umt.unix_milli()).utc()
    fmt::println(t)
}

//go:linkname example_time_unix time.ExampleTime_Unix
export function example_time_unix() {
    fmt::println(time::unix(1e9, 0).utc())
    fmt::println(time::unix(0, 1e18).utc())
    fmt::println(time::unix(2e9, -1e18).utc())
    let t = time::date(2001, time::SEPTEMBER, 9, 1, 46, 40, 0, time::utc)
    fmt::println(t.unix())
    fmt::println(t.unix_nano())
}

//go:linkname example_time_round time.ExampleTime_Round
export function example_time_round() {
    let t = time::date(0, 0, 0, 12, 15, 30, 918273645, time::utc)
    let round: [time::Duration] = [
        time::NANOSECOND, time::MICROSECOND, time::MILLISECOND, time::SECOND, 2 * time::SECOND,
        time::MINUTE, 10 * time::MINUTE, time::HOUR
    ]
    for d in round {
        fmt::printf("t.Round(%6s) = %s\n", d, t.round(d).format("15:04:05.999999999"))
    }
}

//go:linkname example_time_truncate time.ExampleTime_Truncate
export function example_time_truncate() {
    let (t, _) = time::parse("2006 Jan 02 15:04:05", "2012 Dec 07 12:15:30.918273645")
    let trunc: [time::Duration] = [
        time::NANOSECOND, time::MICROSECOND, time::MILLISECOND, time::SECOND, 2 * time::SECOND,
        time::MINUTE, 10 * time::MINUTE
    ]
    for d in trunc {
        fmt::printf("t.Truncate(%5s) = %s\n", d, t.truncate(d).format("15:04:05.999999999"))
    }
    let midnight = time::date(t.year(), t.month(), t.day(), 0, 0, 0, 0, time::local)
    _ = midnight
}

//go:linkname example_load_location time.ExampleLoadLocation
export function example_load_location() {
    let (location, err) = time::load_location("America/Los_Angeles")
    if err != nil {
        panic(err)
    }
    let time_in_utc = time::date(2018, 8, 30, 12, 0, 0, 0, time::utc)
    fmt::println(time_in_utc.in(location))
}

//go:linkname example_location time.ExampleLocation
export function example_location() {
    let seconds_east_of_utc = (8 * time::HOUR).seconds() as integer
    let beijing = time::fixed_zone("Beijing Time", seconds_east_of_utc)
    let time_in_utc = time::date(2009, 1, 1, 12, 0, 0, 0, time::utc)
    let same_time_in_beijing = time::date(2009, 1, 1, 20, 0, 0, 0, beijing)
    let times_are_equal = time_in_utc.equal(same_time_in_beijing)
    fmt::println(times_are_equal)
}

//go:linkname example_time_add time.ExampleTime_Add
export function example_time_add() {
    let start = time::date(2009, 1, 1, 12, 0, 0, 0, time::utc)
    let after_ten_seconds = start.add(time::SECOND * 10)
    let after_ten_minutes = start.add(time::MINUTE * 10)
    let after_ten_hours = start.add(time::HOUR * 10)
    let after_ten_days = start.add(time::HOUR * 24 * 10)
    fmt::printf("start = %v\n", start)
    fmt::printf("start.Add(time.Second * 10) = %v\n", after_ten_seconds)
    fmt::printf("start.Add(time.Minute * 10) = %v\n", after_ten_minutes)
    fmt::printf("start.Add(time.Hour * 10) = %v\n", after_ten_hours)
    fmt::printf("start.Add(time.Hour * 24 * 10) = %v\n", after_ten_days)
}

//go:linkname example_time_add_date time.ExampleTime_AddDate
export function example_time_add_date() {
    let start = time::date(2023, 0o3, 25, 12, 0, 0, 0, time::utc)
    let one_day_later = start.add_date(0, 0, 1)
    let day_duration = one_day_later.sub(start)
    let one_month_later = start.add_date(0, 1, 0)
    let one_year_later = start.add_date(1, 0, 0)
    let (zurich, err) = time::load_location("Europe/Zurich")
    if err != nil {
        panic(err)
    }
    let start_zurich = time::date(2023, 0o3, 25, 12, 0, 0, 0, zurich)
    let one_day_later_zurich = start_zurich.add_date(0, 0, 1)
    let day_duration_zurich = one_day_later_zurich.sub(start_zurich)
    fmt::printf("oneDayLater: start.AddDate(0, 0, 1) = %v\n", one_day_later)
    fmt::printf("oneMonthLater: start.AddDate(0, 1, 0) = %v\n", one_month_later)
    fmt::printf("oneYearLater: start.AddDate(1, 0, 0) = %v\n", one_year_later)
    fmt::printf("oneDayLaterZurich: startZurich.AddDate(0, 0, 1) = %v\n", one_day_later_zurich)
    fmt::printf("Day duration in UTC: %v | Day duration in Zürich: %v\n", day_duration, day_duration_zurich)
}

//go:linkname example_time_after time.ExampleTime_After
export function example_time_after() {
    let year2000 = time::date(2000, 1, 1, 0, 0, 0, 0, time::utc)
    let year3000 = time::date(3000, 1, 1, 0, 0, 0, 0, time::utc)
    let is_year3000_after_year2000 = year3000.after(year2000)
    let is_year2000_after_year3000 = year2000.after(year3000)
    fmt::printf("year3000.After(year2000) = %v\n", is_year3000_after_year2000)
    fmt::printf("year2000.After(year3000) = %v\n", is_year2000_after_year3000)
}

//go:linkname example_time_before time.ExampleTime_Before
export function example_time_before() {
    let year2000 = time::date(2000, 1, 1, 0, 0, 0, 0, time::utc)
    let year3000 = time::date(3000, 1, 1, 0, 0, 0, 0, time::utc)
    let is_year2000_before_year3000 = year2000.before(year3000)
    let is_year3000_before_year2000 = year3000.before(year2000)
    fmt::printf("year2000.Before(year3000) = %v\n", is_year2000_before_year3000)
    fmt::printf("year3000.Before(year2000) = %v\n", is_year3000_before_year2000)
}

//go:linkname example_time_date time.ExampleTime_Date
export function example_time_date() {
    let d = time::date(2000, 2, 1, 12, 30, 0, 0, time::utc)
    let (year, month, day) = d.date()
    fmt::printf("year = %v\n", year)
    fmt::printf("month = %v\n", month)
    fmt::printf("day = %v\n", day)
}

//go:linkname example_time_day time.ExampleTime_Day
export function example_time_day() {
    let d = time::date(2000, 2, 1, 12, 30, 0, 0, time::utc)
    let day = d.day()
    fmt::printf("day = %v\n", day)
}

//go:linkname example_time_equal time.ExampleTime_Equal
export function example_time_equal() {
    let seconds_east_of_utc = (8 * time::HOUR).seconds() as integer
    let beijing = time::fixed_zone("Beijing Time", seconds_east_of_utc)
    let d1 = time::date(2000, 2, 1, 12, 30, 0, 0, time::utc)
    let d2 = time::date(2000, 2, 1, 20, 30, 0, 0, beijing)
    let dates_equal_using_equal_operator = d1 == d2
    let dates_equal_using_function = d1.equal(d2)
    fmt::printf("datesEqualUsingEqualOperator = %v\n", dates_equal_using_equal_operator)
    fmt::printf("datesEqualUsingFunction = %v\n", dates_equal_using_function)
}

//go:linkname example_time_string time.ExampleTime_String
export function example_time_string() {
    let time_with_nanoseconds = time::date(2000, 2, 1, 12, 13, 14, 15, time::utc)
    let with_nanoseconds = time_with_nanoseconds.string()
    let time_without_nanoseconds = time::date(2000, 2, 1, 12, 13, 14, 0, time::utc)
    let without_nanoseconds = time_without_nanoseconds.string()
    fmt::printf("withNanoseconds = %v\n", with_nanoseconds)
    fmt::printf("withoutNanoseconds = %v\n", without_nanoseconds)
}

//go:linkname example_time_sub time.ExampleTime_Sub
export function example_time_sub() {
    let start = time::date(2000, 1, 1, 0, 0, 0, 0, time::utc)
    let end = time::date(2000, 1, 1, 12, 0, 0, 0, time::utc)
    let difference = end.sub(start)
    fmt::printf("difference = %v\n", difference)
}

//go:linkname example_time_append_binary time.ExampleTime_AppendBinary
export function example_time_append_binary() {
    let t = time::date(2025, 4, 1, 15, 30, 45, 123456789, time::utc)
    let mutable buffer: [byte] = nil
    let mutable err: Error = nil
    (buffer, err) = t.append_binary(buffer)
    if err != nil {
        panic(err)
    }
    let mutable parse_time = time::Time {}
    err = parse_time.unmarshal_binary(buffer[..])
    if err != nil {
        panic(err)
    }
    fmt::printf("t: %v\n", t)
    fmt::printf("parseTime: %v\n", parse_time)
    fmt::printf("equal: %v\n", parse_time.equal(t))
}

//go:linkname example_time_append_format time.ExampleTime_AppendFormat
export function example_time_append_format() {
    let t = time::date(2017, time::NOVEMBER, 4, 11, 0, 0, 0, time::utc)
    let mutable text = "Time: " as [byte]
    text = t.append_format(text, time::KITCHEN)
    fmt::println(text as string)
}

//go:linkname example_time_append_text time.ExampleTime_AppendText
export function example_time_append_text() {
    let t = time::date(2025, 4, 1, 15, 30, 45, 123456789, time::utc)
    let mutable buffer = "t: " as [byte]
    let mutable err: Error = nil
    (buffer, err) = t.append_text(buffer)
    if err != nil {
        panic(err)
    }
    fmt::printf("%s\n", buffer)
}

//go:linkname example_fixed_zone time.ExampleFixedZone
export function example_fixed_zone() {
    let loc = time::fixed_zone("UTC-8", -8 * 60 * 60)
    let t = time::date(2009, time::NOVEMBER, 10, 23, 0, 0, 0, loc)
    fmt::println("The time is:", t.format(time::RFC822))
}
