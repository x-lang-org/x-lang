import bytes
import ctime
import errors
import filesystem
import flagmore
import gorand
import limits
import logging
import os
import path
import parse
import quick
import slog
import strings
import syscall
import testing
import time
import time_ext
import timex
import winffi

function expect_date(dt: DateTime, year: integer, month: integer, day: integer, hour: integer, minute: integer, second: integer, nanosecond: integer, offset: integer) {
    testing.equal(dt.year, year)
    testing.equal(dt.month, month)
    testing.equal(dt.day, day)
    testing.equal(dt.hour, hour)
    testing.equal(dt.minute, minute)
    testing.equal(dt.second, second)
    testing.equal(dt.nanosecond, nanosecond)
    testing.equal(dt.offset_seconds, offset)
}

function make_dt(year: integer, month: integer, day: integer, hour: integer = 0, minute: integer = 0, second: integer = 0, nanosecond: integer = 0, offset: integer = 0) -> DateTime {
    when time.date(year, month, day, hour, minute, second, nanosecond, offset) is {
        Result.ok(value: dt) => { return dt }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
}

function push_u32_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function build_tzif() -> Bytes {
    let mutable out = bytes.new()
    bytes.append(out, 84)
    bytes.append(out, 90)
    bytes.append(out, 105)
    bytes.append(out, 102)
    bytes.append(out, 0)
    let mutable i = 0
    while i < 15 {
        bytes.append(out, 0)
        i += 1
    }
    push_u32_be(out, 0)
    push_u32_be(out, 0)
    push_u32_be(out, 0)
    push_u32_be(out, 2)
    push_u32_be(out, 2)
    push_u32_be(out, 4)
    push_u32_be(out, 1000000)
    push_u32_be(out, 2000000)
    bytes.append(out, 1)
    bytes.append(out, 0)
    push_u32_be(out, 0)
    bytes.append(out, 0)
    bytes.append(out, 0)
    push_u32_be(out, 3600)
    bytes.append(out, 1)
    bytes.append(out, 2)
    bytes.append(out, 83)
    bytes.append(out, 0)
    bytes.append(out, 68)
    bytes.append(out, 0)
    return out
}

function test_time_full() {
    // Civil date inverse conversion, including pre-epoch and leap years.
    let samples = [
        [1970, 1, 1], [1969, 12, 31], [2000, 2, 29], [1900, 3, 1],
        [2024, 2, 29], [1, 1, 1], [0, 1, 1], [9999, 12, 31]
    ]
    let mutable index = 0
    while index < samples.length() {
        let y = samples[index][0]
        let m = samples[index][1]
        let d = samples[index][2]
        let days = time.days_from_civil(y, m, d)
        let (cy, cm, cd) = time.civil_from_days(days)
        testing.equal(cy, y, "civil year roundtrip")
        testing.equal(cm, m, "civil month roundtrip")
        testing.equal(cd, d, "civil day roundtrip")
        let (py, pm, pd) = time.civil_from_days(days - 1)
        testing.equal(time.days_from_civil(py, pm, pd), days - 1, "civil day minus one")
        index += 1
    }
    when time.from_unix_seconds(-1, 0, 0) is {
        Result.ok(value: dt) => { expect_date(dt, 1969, 12, 31, 23, 59, 59, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.from_unix_seconds(0, 0, 86401) is {
        Result.ok(value: ignored) => { testing.fail("from_unix_seconds should reject offset > 86400") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }

    // Duration parsing extensions and overflow-checked datetime helpers.
    when time.parse_duration("1µs") is {
        Result.ok(value: d) => { testing.equal(d.nanoseconds, 1000) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_duration("2μs") is {
        Result.ok(value: d) => { testing.equal(d.nanoseconds, 2000) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let far_future = make_dt(3000, 1, 1)
    when time.datetime_to_unix_nanoseconds(far_future) is {
        Result.ok(value: ignored) => { testing.fail("year 3000 nanoseconds should overflow") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    let year_2024 = make_dt(2024, 1, 1)
    let overflow_add = time.datetime_add_duration(year_2024, time.nanoseconds(limits.INTEGER_MAX))
    testing.is_true(errors.is_kind(overflow_add, ErrorKind.out_of_range))
    let overflow_days = time.datetime_add_days(year_2024, 9223372036854775807)
    testing.is_true(errors.is_kind(overflow_days, ErrorKind.out_of_range))

    // RFC 2822 formatting/parsing and RFC 3339 strict wrapper.
    let utc = make_dt(2024, 3, 5, 6, 7, 8, 0, 0)
    testing.equal(time.format_rfc2822(utc), "Tue, 05 Mar 2024 06:07:08 +0000")
    when time.parse_rfc2822(time.format_rfc2822(utc)) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let zoned = make_dt(2024, 3, 5, 6, 7, 8, 0, 5400)
    testing.equal(time.format_rfc2822(zoned), "Tue, 05 Mar 2024 06:07:08 +0130")
    when time.parse_rfc2822(time.format_rfc2822(zoned)) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 5400) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let odd_offset = make_dt(2024, 3, 5, 6, 7, 8, 0, 19845)
    when time.parse_rfc2822(time.format_rfc2822(odd_offset)) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 19845) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_rfc2822("Thu, 01 Jan 1970 00:00:00 GMT") is {
        Result.ok(value: parsed) => { expect_date(parsed, 1970, 1, 1, 0, 0, 0, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_rfc2822("1 Jan 24 03:04 +0530") is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 1, 1, 3, 4, 0, 0, 19800) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_rfc2822("Thu, 01 Jan 1970 00:00:00 UT (epoch)") is {
        Result.ok(value: parsed) => { expect_date(parsed, 1970, 1, 1, 0, 0, 0, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_rfc1123("Tue, 05 Mar 2024 06:07:08 UTC") is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(time.parse_rfc2822("Funday, 05 Mar 2024 06:07:08 +0000"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_rfc2822("05 Foo 2024 06:07:08 +0000"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_rfc2822("05 Mar 2024 06:07:08"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_rfc2822("05 Mar 2024 06:07:08 +2500"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_rfc2822("05 Mar 2024 06:07:08 +0000 trailing"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_rfc2822("31 Feb 2024 06:07:08 +0000"), ErrorKind.out_of_range))

    when time.parse_rfc3339(time.to_rfc3339(utc)) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.parse_iso8601("2024-01-02T03:04:05-24:00") is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail("parse_iso8601 must keep accepting -24:00: " + e.message) }
    }
    testing.is_true(errors.is_kind(time.parse_rfc3339("2024-01-02T03:04:05-24:00"), ErrorKind.out_of_range))
    testing.is_false(errors.is_kind(time.parse_rfc3339("2024-01-02T03:04:05+23:59:59"), ErrorKind.out_of_range))
}

function test_timex_full() {
    let min_duration = Duration(nanoseconds: limits.INTEGER_MIN)
    let one = time.seconds(1)
    when timex.duration_checked_neg(min_duration) is {
        Option.some(value: ignored) => { testing.fail("negating INTEGER_MIN must fail") }
        Option.none => { }
    }
    when timex.duration_checked_neg(one) is {
        Option.some(value: d) => { testing.equal(d.nanoseconds, -1000000000) }
        Option.none => { testing.fail("negating one second should succeed") }
    }
    when timex.duration_checked_abs(min_duration) is {
        Option.some(value: ignored) => { testing.fail("abs of INTEGER_MIN must fail") }
        Option.none => { }
    }
    let negative = Duration(nanoseconds: -1500000000)
    when timex.duration_checked_abs(negative) is {
        Option.some(value: d) => { testing.equal(d.nanoseconds, 1500000000) }
        Option.none => { testing.fail("abs should succeed") }
    }
    when timex.duration_checked_from_days(106752) is {
        Option.some(value: ignored) => { testing.fail("days overflow expected") }
        Option.none => { }
    }
    when timex.duration_checked_from_days(106751) is {
        Option.some(value: d) => { testing.equal(d.nanoseconds, 9223286400000000000) }
        Option.none => { testing.fail("max days should succeed") }
    }
    when timex.duration_checked_from_weeks(15251) is {
        Option.some(value: ignored) => { testing.fail("weeks overflow expected") }
        Option.none => { }
    }
    when timex.duration_checked_from_micros(9223372036854776) is {
        Option.some(value: ignored) => { testing.fail("micros overflow expected") }
        Option.none => { }
    }
    when timex.duration_checked_from_nanos(9223372036, 854775807) is {
        Option.some(value: d) => { testing.equal(d.nanoseconds, limits.INTEGER_MAX) }
        Option.none => { testing.fail("max nanos should succeed") }
    }
    when timex.duration_checked_from_nanos(9223372037, 0) is {
        Option.some(value: ignored) => { testing.fail("nanos overflow expected") }
        Option.none => { }
    }
    when timex.duration_checked_div_duration_floor(one, time.nanoseconds(0)) is {
        Option.some(value: ignored) => { testing.fail("division by zero must fail") }
        Option.none => { }
    }
    when timex.duration_checked_div_duration_ceil(time.seconds(7), time.seconds(2)) is {
        Option.some(value: quotient) => { testing.equal(quotient, 4) }
        Option.none => { testing.fail("ceil division expected") }
    }
    testing.close_enough(timex.duration_as_secs_f64(one), 1.0, 0.000001)
    testing.close_enough(timex.duration_as_micros_f64(time.milliseconds(1)), 1000.0, 0.0001)
    when timex.duration_from_millis_f64(2.5) is {
        Result.ok(value: d) => { testing.equal(d.nanoseconds, 2500000) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(timex.duration_from_millis_f64(-1.0), ErrorKind.invalid_input))
}

function test_layout_roundtrip(dt: DateTime, layouts: [string], expected_offset: integer, expected_year: integer, expected_nanosecond: integer) {
    let mutable index = 0
    while index < layouts.length() {
        let layout = layouts[index]
        let text = time_ext.format_layout(dt, layout)
        let mutable ns_expected = 0
        if layout == time_ext.RFC3339NANO or layout == time_ext.STAMPMILLI or layout == time_ext.STAMPMICRO or layout == time_ext.STAMPNANO then {
            ns_expected = expected_nanosecond
        }
        let mutable second_expected = dt.second
        if layout == time_ext.RFC822 or layout == time_ext.RFC822Z then {
            second_expected = 0
        }
        when time_ext.parse_layout(text, layout) is {
            Result.ok(value: back) => {
                if layout == time_ext.DATEONLY then {
                    expect_date(back, dt.year, dt.month, dt.day, 0, 0, 0, 0, 0)
                } else if layout == time_ext.STAMP or layout == time_ext.STAMPMILLI or layout == time_ext.STAMPMICRO or layout == time_ext.STAMPNANO then {
                    expect_date(back, 0, dt.month, dt.day, dt.hour, dt.minute, second_expected, ns_expected, 0)
                } else {
                    expect_date(back, expected_year, dt.month, dt.day, dt.hour, dt.minute, second_expected, ns_expected, expected_offset)
                }
            }
            Result.error(problem: e) => { testing.fail("parse_layout failed for " + layout + ": " + e.message) }
        }
        index += 1
    }
}

function test_time_ext_full() {
    let utc_dt = make_dt(2024, 3, 5, 6, 7, 8, 500000000, 0)
    let full_layouts = [
        time_ext.ANSIC, time_ext.UNIXDATE, time_ext.RUBYDATE,
        time_ext.RFC822, time_ext.RFC822Z, time_ext.RFC850,
        time_ext.RFC1123, time_ext.RFC1123Z, time_ext.RFC3339,
        time_ext.RFC3339NANO, time_ext.LAYOUT, time_ext.STAMP,
        time_ext.STAMPMILLI, time_ext.STAMPMICRO, time_ext.STAMPNANO,
        time_ext.DATETIME, time_ext.DATEONLY
    ]
    test_layout_roundtrip(utc_dt, full_layouts, 0, 2024, 500000000)
    let zoned_dt = make_dt(2024, 3, 5, 6, 7, 8, 500000000, 5400)
    let zoned_layouts = [
        time_ext.RUBYDATE, time_ext.RFC822Z, time_ext.RFC1123Z,
        time_ext.RFC3339, time_ext.RFC3339NANO, time_ext.LAYOUT
    ]
    test_layout_roundtrip(zoned_dt, zoned_layouts, 5400, 2024, 500000000)
    when time_ext.parse_layout("6:07AM", time_ext.KITCHEN) is {
        Result.ok(value: parsed) => { expect_date(parsed, 0, 1, 1, 6, 7, 0, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time_ext.parse_layout("2024-03-05T06:07:08.5Z", time_ext.RFC3339) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 500000000, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let offset_dt = make_dt(2024, 3, 5, 6, 7, 8, 0, 19845)
    let offset_layout = "2006-01-02T15:04:05-07:00:00"
    let offset_text = time_ext.format_layout(offset_dt, offset_layout)
    testing.equal(offset_text, "2024-03-05T06:07:08+05:30:45")
    when time_ext.parse_layout(offset_text, offset_layout) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 19845) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time_ext.parse_layout("2024-02-29", time_ext.TIMEONLY) is {
        Result.ok(value: ignored) => { testing.fail("time-only layout must reject date text") }
        Result.error(problem: _) => { }
    }
    testing.is_true(errors.is_kind(time_ext.parse_layout("2024-03-05T06:07:08.1234567890Z", time_ext.RFC3339NANO), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time_ext.parse_layout("2024-02-30T06:07:08Z", time_ext.RFC3339), ErrorKind.out_of_range))

    // DST-aware location conversion using a synthetic TZif database.
    when time_ext.load_location_from_tzdata("Test/Zone", build_tzif()) is {
        Result.ok(value: zone) => {
            when time.from_unix_seconds(500000, 0, 0) is {
                Result.ok(value: before) => {
                    testing.equal(time_ext.datetime_zone_offset(before, zone), 0)
                    testing.equal(time_ext.datetime_zone_name(before, zone), "S")
                    when time_ext.datetime_in(before, zone) is {
                        Result.ok(value: converted) => {
                            testing.equal(converted.offset_seconds, 0)
                            testing.equal(converted.hour, before.hour)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when time.from_unix_seconds(1500000, 0, 0) is {
                Result.ok(value: after) => {
                    testing.equal(time_ext.datetime_zone_offset(after, zone), 3600)
                    testing.equal(time_ext.datetime_zone_name(after, zone), "D")
                    when time_ext.datetime_in(after, zone) is {
                        Result.ok(value: converted) => {
                            testing.equal(converted.offset_seconds, 3600)
                            testing.equal(converted.hour, after.hour + 1)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // File-based TZif loading.
    let directory = filesystem.temporary_directory()
    let room = errors.value_or(directory, "")
    if room.length() > 0 then {
        let zone_path = path.join([room, "TestZone.tzif"])
        filesystem.write_bytes(zone_path, build_tzif())
        when time_ext.load_location_file(zone_path) is {
            Result.ok(value: zone) => {
                testing.equal(zone.transitions.length(), 2)
                testing.equal(time_ext.location_offset_at(zone, 1500000), 3600)
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
        filesystem.remove_file(zone_path)
    }
    when time_ext.load_location("UTC") is {
        Result.ok(value: zone) => { testing.equal(zone.offset_seconds, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time_ext.load_location("../etc/passwd") is {
        Result.ok(value: ignored) => { testing.fail("invalid zone name should fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when time_ext.load_location("NoSuch/Zone") is {
        Result.ok(value: ignored) => { testing.fail("unknown zone should fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.not_found)) }
    }
}

function test_ctime_full() {
    let dt = make_dt(2024, 3, 5, 6, 7, 8, 0, 0)
    let formats = [
        "%Y-%m-%d %H:%M:%S", "%F %T", "%Y-%m-%dT%H:%M:%S%z",
        "%a %b %e %H:%M:%S %Y", "%A, %B %d, %Y %I:%M:%S %p",
        "%D %R", "%Y-%j", "%s"
    ]
    let mutable index = 0
    while index < formats.length() {
        let format_text = formats[index]
        when ctime.strftime(format_text, dt) is {
            Result.ok(value: text) => {
                when ctime.strptime(text, format_text) is {
                    Result.ok(value: parsed) => {
                        if format_text == "%D %R" then {
                            expect_date(parsed, 2024, 3, 5, 6, 7, 0, 0, 0)
                        } else if format_text == "%Y-%j" then {
                            expect_date(parsed, 2024, 3, 5, 0, 0, 0, 0, 0)
                        } else {
                            expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0)
                        }
                    }
                    Result.error(problem: e) => { testing.fail("strptime failed for " + format_text + ": " + e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
        index += 1
    }
    let zoned = make_dt(2024, 3, 5, 6, 7, 8, 0, 19800)
    when ctime.strftime("%Y-%m-%d %H:%M:%S %z", zoned) is {
        Result.ok(value: text) => {
            testing.equal(text, "2024-03-05 06:07:08 +0530")
            when ctime.strptime(text, "%Y-%m-%d %H:%M:%S %z") is {
                Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 19800) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let asctime_text = ctime.asctime(dt)
    testing.equal(asctime_text, "Tue Mar  5 06:07:08 2024\n")
    when ctime.parse_asctime(asctime_text) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.parse_ctime(asctime_text) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let trimmed_asctime = asctime_text[from 0 until asctime_text.length() - 1]
    when ctime.parse_asctime(trimmed_asctime) is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 3, 5, 6, 7, 8, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let iso_day = make_dt(2021, 1, 1)
    when ctime.strftime("%G-%V-%g", iso_day) is {
        Result.ok(value: text) => { testing.equal(text, "2020-53-20") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.strptime("2021-01-01 366", "%Y-%m-%d %j") is {
        Result.ok(value: ignored) => { testing.fail("non-leap day 366 must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when ctime.strptime("2024-02-29 60", "%Y-%m-%d %j") is {
        Result.ok(value: parsed) => { expect_date(parsed, 2024, 2, 29, 0, 0, 0, 0, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(ctime.strptime("2024-03-05 06:07:08 extra", "%Y-%m-%d %H:%M:%S")))
    testing.is_true(errors.is_error(ctime.strptime("2024-13-05", "%Y-%m-%d")))
    testing.is_true(errors.is_error(ctime.parse_asctime("not a time")))

    // Local-time mktime roundtrip across the platform timezone.
    when ctime.localtime(1700000000) is {
        Result.ok(value: local) => {
            when ctime.mktime_local(local) is {
                Result.ok(value: seconds) => { testing.equal(seconds, 1700000000) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function test_flagmore_full() {
    let mutable verbose_value = false
    let mutable verbose_calls = 0
    let verbose_flag = flagmore.bool_flag("verbose", "v", "false", "enable `verbose` mode", function (text: string) -> Result<unit, Error> {
        verbose_calls += 1
        when flagmore.bool_value(text) is {
            Result.ok(value: parsed) => {
                verbose_value = parsed
                return Result.ok(value: ())
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    })
    let mutable count_value = 0
    let count_flag = flagmore.flag("count", "c", true, "1", "number of runs", function (text: string) -> Result<unit, Error> {
        when parse.integer(text, 10, true) is {
            Result.ok(value: number) => {
                count_value = number
                return Result.ok(value: ())
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    })
    let mutable tag_text = ""
    let mutable tag_calls = 0
    let tag_flag = flagmore.flag("tag", "t", true, "", "tag `value`", function (text: string) -> Result<unit, Error> {
        tag_calls += 1
        if text == "bad" then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bad tag"))
        }
        if tag_text.length() > 0 then { tag_text = tag_text + "," }
        tag_text = tag_text + text
        return Result.ok(value: ())
    })
    let flags = [verbose_flag, count_flag, tag_flag]

    when flagmore.parse(["-v", "--count=5", "-c", "7", "--tag", "a", "pos", "--count", "9"], flags) is {
        Result.ok(value: parsed) => {
            testing.is_true(verbose_value)
            testing.equal(verbose_calls, 1)
            testing.equal(count_value, 7)
            testing.equal(tag_text, "a")
            testing.equal(flagmore.nflag(parsed), 3)
            testing.equal(flagmore.args(parsed).length(), 3)
            testing.equal(flagmore.args(parsed)[0], "pos")
            testing.equal(flagmore.args(parsed)[1], "--count")
            testing.equal(flagmore.flag_value(count_flag), "7")
            testing.equal(flagmore.flag_value(tag_flag), "a")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when flagmore.parse_gnu(["-v", "--count=5", "-c", "7", "--tag", "a", "pos", "--count", "9"], flags) is {
        Result.ok(value: parsed) => {
            testing.equal(count_value, 9)
            testing.equal(flagmore.nflag(parsed), 3)
            testing.equal(flagmore.args(parsed).length(), 1)
            testing.equal(flagmore.args(parsed)[0], "pos")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Clustered short flags, attached values, and explicit boolean values.
    verbose_calls = 0
    when flagmore.parse(["-vvv", "-c=3", "--verbose=false"], flags) is {
        Result.ok(value: parsed) => {
            testing.equal(verbose_calls, 4)
            testing.is_false(verbose_value)
            testing.equal(count_value, 3)
            testing.equal(flagmore.nflag(parsed), 2)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when flagmore.parse(["-c5"], flags) is {
        Result.ok(value: parsed) => { testing.equal(count_value, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when flagmore.parse(["-vc7"], flags) is {
        Result.ok(value: parsed) => {
            testing.is_true(verbose_value)
            testing.equal(count_value, 7)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when flagmore.parse(["--verbose", "false", "--", "-x"], flags) is {
        Result.ok(value: parsed) => {
            testing.is_true(verbose_value)
            testing.equal(flagmore.args(parsed).length(), 3)
            testing.equal(flagmore.args(parsed)[0], "false")
            testing.equal(flagmore.args(parsed)[1], "--")
            testing.equal(flagmore.args(parsed)[2], "-x")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    tag_text = ""
    tag_calls = 0
    when flagmore.parse(["--tag", "a", "--tag=b"], flags) is {
        Result.ok(value: parsed) => {
            testing.equal(tag_calls, 2)
            testing.equal(tag_text, "a,b")
            testing.equal(flagmore.flag_value(tag_flag), "b")
            testing.equal(flagmore.nflag(parsed), 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Defaults are reported as unprovided options.
    when flagmore.parse([], flags) is {
        Result.ok(value: parsed) => {
            testing.equal(flagmore.nflag(parsed), 0)
            testing.equal(flagmore.args(parsed).length(), 0)
            let mutable found_default = false
            let mutable index = 0
            while index < parsed.options.length() {
                if parsed.options[index].name == "count" and parsed.options[index].provided == false then {
                    testing.equal(parsed.options[index].value, "1")
                    found_default = true
                }
                index += 1
            }
            testing.is_true(found_default)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(flagmore.parse(["--nope"], flags), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(flagmore.parse(["-c"], flags), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(flagmore.parse(["--verbose=maybe"], flags), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(flagmore.parse(["--count=abc"], flags), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(flagmore.parse(["--tag", "bad"], flags), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(flagmore.parse(["-z"], flags), ErrorKind.invalid_input))
    let duplicate = flagmore.bool_flag("verbose", "w", "false", "dup", function (text: string) -> Result<unit, Error> { return Result.ok(value: ()) })
    testing.is_true(errors.is_kind(flagmore.parse([], [verbose_flag, duplicate]), ErrorKind.invalid_input))
    let bad_name = flagmore.bool_flag("-bad", "", "false", "bad", function (text: string) -> Result<unit, Error> { return Result.ok(value: ()) })
    testing.is_true(errors.is_kind(flagmore.parse([], [bad_name]), ErrorKind.invalid_input))
    let defaults = flagmore.print_defaults(flags)
    testing.is_true(strings.contains(defaults, "-v, --verbose"))
    testing.is_true(strings.contains(defaults, "verbose"))
    testing.is_true(strings.contains(defaults, "(default \"1\")"))
    when flagmore.bool_value("TRUE") is {
        Result.ok(value: parsed) => { testing.is_true(parsed) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(flagmore.bool_value("maybe")))
}

function test_logging_slog_full() {
    when logging.level_from_code(0) is {
        Result.ok(value: level) => { testing.equal(logging.level_name(level), "DEBUG") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when logging.level_from_code(3) is {
        Result.ok(value: level) => { testing.equal(logging.level_name(level), "ERROR") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when logging.level_from_code(9) is {
        Result.ok(value: ignored) => { testing.fail("level code 9 must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when logging.level_from_name("WARNING") is {
        Result.ok(value: level) => { testing.equal(logging.level_name(level), "WARN") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(logging.field_float("ratio", 1.5).name, "ratio")

    let mutable control = new_string_builder()
    control.append_char(127 as character)
    testing.equal(logging.escape_value(control.to_string()), "\"\\u007f\"")
    control = new_string_builder()
    control.append_char(8 as character)
    control.append_char(12 as character)
    control.append_char(1 as character)
    control.append_char(127 as character)
    testing.equal(slog.json_escape(control.to_string()), "\\b\\f\\u0001\\u007f")
    testing.equal(slog.json_escape("a\"b\\c\nd"), "a\\\"b\\\\c\\nd")

    let logger = slog.new_logger(1, SlogLevel.info)
    let empty_group = slog.with_group(logger, "")
    testing.equal(empty_group.group_prefix, "")
    let grouped = slog.with_group(logger, "g")
    testing.equal(grouped.group_prefix, "g")
    let nested_empty = slog.with_group(grouped, "")
    testing.equal(nested_empty.group_prefix, "g")
    let text_handler = slog.new_text_handler(1, SlogLevel.info)
    testing.equal(slog.text_handler_with_group(text_handler, "").group_prefix, "")
    testing.equal(slog.text_handler_with_group(slog.text_handler_with_group(text_handler, "a"), "").group_prefix, "a")
    let json_handler = slog.new_json_handler(1, SlogLevel.info)
    testing.equal(slog.json_handler_with_group(json_handler, "").group_prefix, "")
    testing.equal(slog.level_name(slog.text_handler_with_level(text_handler, SlogLevel.warn).level), "WARN")
    testing.equal(slog.level_name(slog.json_handler_with_level(json_handler, SlogLevel.error).level), "ERROR")

    let attr = slog.string("key", "value")
    testing.equal(slog.attr_key(attr), "key")
    testing.equal(slog.value_text(slog.attr_value(attr)), "value")
    testing.equal(slog.value_uint64_value(slog.value_uint64(42)), 42)

    let rec = slog.new_record(SlogLevel.info, "hello")
    let stamped = slog.record_with_timestamp(rec, make_dt(2024, 1, 2, 3, 4, 5))
    when slog.record_timestamp(stamped) is {
        Option.some(value: ts) => { expect_date(ts, 2024, 1, 2, 3, 4, 5, 0, 0) }
        Option.none => { testing.fail("expected timestamp") }
    }
    testing.is_none(slog.record_timestamp(rec))
    let with_pc = slog.record_with_pc(rec, 77)
    testing.equal(slog.record_pc(with_pc), 77)
    testing.equal(slog.record_pc(rec), 0)

    let mutable lv = slog.new_level_var(SlogLevel.info)
    when slog.level_var_marshal_json(lv) is {
        Result.ok(value: data) => {
            testing.is_true(bytes.length(data) > 0)
            when slog.level_var_unmarshal_json(lv, bytes.from_string("\"WARN\"")) is {
                Result.ok(value: ignored) => {
                    testing.equal(slog.level_name(lv.level), "WARN")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when slog.level_var_unmarshal_json(lv, bytes.from_string("\"not-a-level\"")) is {
        Result.ok(value: ignored) => { testing.fail("invalid level JSON should fail") }
        Result.error(problem: _) => { }
    }
    testing.equal(slog.level_name(lv.level), "WARN")

    let options = slog.handler_options_default()
    testing.is_false(options.add_source)
    testing.equal(slog.level_name(options.level), "INFO")
    let mutable rec2 = slog.new_record(SlogLevel.info, "m")
    slog.record_add(rec2, [slog.string("a", "1"), slog.string("b", "2")])
    let replace_options = SlogHandlerOptions(
        add_source: false,
        level: SlogLevel.info,
        replace_attr: Option.some(value: function (groups: [string], item: SlogAttr) -> Option<SlogAttr> {
            if slog.attr_key(item) == "b" then {
                return Option.none
            }
            return Option.some(value: slog.string(slog.attr_key(item), "x"))
        }))
    let replaced = slog.apply_replace_attr(rec2, replace_options)
    testing.equal(slog.record_num_attrs(replaced), 1)
    testing.equal(slog.attr_key(slog.record_attrs(replaced)[0]), "a")
    testing.equal(slog.value_text(slog.attr_value(slog.record_attrs(replaced)[0])), "x")
    testing.equal(slog.record_num_attrs(slog.apply_replace_attr(rec2, options)), 2)
}

function test_quick_full() {
    let rng = gorand.new(gorand.new_source(3))
    let negative_scale = quick.config_with_scale(0, -2.0, rng)
    testing.equal(quick.max_count(negative_scale), 100)
    let custom = quick.config_with_values(4, rng, function (state: GoRand, size: integer) -> (any, boolean) {
        return (size, true)
    })
    let identity = function (value: any) -> any { return value }
    when quick.check_equal(identity, identity, custom) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { testing.fail("custom generator equal check should pass") }
    }
    let failing_config = quick.config_with_values(1, rng, function (state: GoRand, size: integer) -> (any, boolean) {
        return (size, false)
    })
    let always = function (value: any) -> boolean { return true }
    when quick.check(always, failing_config) is {
        Result.ok(value: _) => { testing.fail("unsupported generator should report setup error") }
        Result.error(problem: failure) => {
            when failure is {
                QuickFailure.setup_failed(error: err) => { testing.is_true(err.message.length() > 0) }
                QuickFailure.check_failed(error: _) => { testing.fail("unexpected check failure") }
                QuickFailure.equal_failed(error: _) => { testing.fail("unexpected equal failure") }
            }
        }
    }
}

function test_syscall_full() {
    let interrupted_target = errors.new(kind: ErrorKind.interrupted, message: "")
    let would_block_target = errors.new(kind: ErrorKind.would_block, message: "")
    let io_target = errors.new(kind: ErrorKind.io_failure, message: "")
    let invalid_target = errors.new(kind: ErrorKind.invalid_input, message: "")
    let range_target = errors.new(kind: ErrorKind.out_of_range, message: "")
    testing.is_true(syscall.errno_is(SYSCALL_EINTR, interrupted_target))
    testing.is_false(syscall.errno_is(SYSCALL_EAGAIN, interrupted_target))
    testing.is_true(syscall.errno_is(SYSCALL_EAGAIN, would_block_target))
    testing.is_true(syscall.errno_is(SYSCALL_EWOULDBLOCK, would_block_target))
    testing.is_true(syscall.errno_is(SYSCALL_EIO, io_target))
    testing.is_true(syscall.errno_is(SYSCALL_EINVAL, invalid_target))
    testing.is_true(syscall.errno_is(SYSCALL_ERANGE, range_target))
    testing.is_true(syscall.errno_is(SYSCALL_EOVERFLOW, range_target))
    testing.is_true(syscall.errno_is(SYSCALL_ENAMETOOLONG, range_target))
    testing.equal(syscall.signal_string(17), "child exited")
    testing.equal(syscall.signal_string(31), "bad system call")
    testing.equal(syscall.signal_string(99), "signal 99")
    testing.equal(syscall.errno_error(SYSCALL_EAGAIN), "The operation would block.")
    testing.equal(syscall.errno_error(SYSCALL_ETIMEDOUT), "The operation timed out.")
    testing.equal(syscall.errno_error(SYSCALL_EIO), "The I/O operation failed.")
    testing.equal(syscall.errno_error(SYSCALL_ENOSPC), "There is not enough space on the disk.")
    testing.equal(syscall.errno_error(SYSCALL_EINVAL), "The parameter is incorrect.")
    testing.equal(syscall.errno_error(987654), "errno 987654")
}

function test_winffi_full() {
    let pointer = winffi.mem_alloc(64)
    testing.is_true(pointer != 0)
    if pointer != 0 then {
        testing.equal(winffi.mem_write_u16(pointer, 0, 4660), 2)
        testing.equal(winffi.mem_read_u16(pointer, 0), 4660)
        testing.equal(winffi.mem_write_u32(pointer, 2, 3735928559), 4)
        testing.equal(winffi.mem_read_u32(pointer, 2), 3735928559)
        testing.equal(winffi.mem_write_u64(pointer, 8, 1234567890123), 8)
        testing.equal(winffi.mem_read_u64(pointer, 8), 1234567890123)
        testing.equal(winffi.mem_set(pointer + 32, 171, 4), 4)
        testing.equal(winffi.mem_read_u32(pointer, 32), 2880154539)
        testing.equal(winffi.mem_copy(pointer + 40, pointer, 16), 16)
        testing.equal(winffi.mem_read_u16(pointer, 40), 4660)
        testing.equal(winffi.mem_read_u16(pointer, 42), 48879)
        winffi.mem_free(pointer)
    }
    let zeroed = winffi.mem_alloc_zeroed(16)
    testing.is_true(zeroed != 0)
    if zeroed != 0 then {
        let data = winffi.mem_read(zeroed, 16)
        let mutable index = 0
        let mutable all_zero = true
        while index < 16 {
            if _runtime_bytes_get(data, index) != 0 then { all_zero = false }
            index += 1
        }
        testing.is_true(all_zero)
        winffi.mem_free(zeroed)
    }
    let cstr = winffi.mem_alloc_cstr("hello")
    testing.equal(winffi.mem_read_cstr(cstr), "hello")
    testing.is_true(winffi.mem_write_cstr(cstr, "hi") > 0)
    testing.equal(winffi.mem_read_cstr(cstr), "hi")
    winffi.mem_free(cstr)
    let wstr = winffi.mem_alloc_wstr("wide")
    testing.equal(winffi.mem_read_wstr(wstr), "wide")
    winffi.mem_free(wstr)

    // Exercise dynamic symbol lookup/call when a known C library is present.
    let mutable library = "libc.so.6"
    let mutable symbol = "getpid"
    if os.is_windows() then {
        library = "kernel32.dll"
        symbol = "GetCurrentProcessId"
    }
    when winffi.load(library) is {
        Result.ok(value: handle) => {
            when winffi.lookup(handle, symbol) is {
                Result.ok(value: address) => {
                    testing.equal(winffi.call0(address), os.process_id())
                    testing.equal(winffi.call(address, []), os.process_id())
                }
                Result.error(problem: _) => { testing.fail("winffi lookup of " + symbol + " failed") }
            }
            when winffi.close(handle) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: _) => {
            // Some POSIX systems name libc differently; the memory wrappers
            // above already cover the FFI runtime without this optional call.
        }
    }
}

function main() {
    test_time_full()
    test_timex_full()
    test_time_ext_full()
    test_ctime_full()
    test_flagmore_full()
    test_logging_slog_full()
    test_quick_full()
    test_syscall_full()
    test_winffi_full()
    print("platform time/os full ok")
}
