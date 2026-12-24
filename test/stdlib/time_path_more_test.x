import errors
import os
import path
import testing
import time

function expect_duration(result: Result<Duration, Error>, expected: integer) {
    when result is {
        Result.ok(value: duration) => { testing.equal(duration.nanoseconds, expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function expect_datetime_iso(result: Result<DateTime, Error>, expected: string) {
    when result is {
        Result.ok(value: dt) => { testing.equal(time.to_iso8601(dt), expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    // Duration parsing: signed, fractional, multi-unit and bare zero forms.
    expect_duration(time.parse_duration("0"), 0)
    expect_duration(time.parse_duration("+0"), 0)
    expect_duration(time.parse_duration("-0"), 0)
    expect_duration(time.parse_duration("0s"), 0)
    expect_duration(time.parse_duration("1ns"), 1)
    expect_duration(time.parse_duration("1us"), 1000)
    expect_duration(time.parse_duration("300ms"), 300000000)
    expect_duration(time.parse_duration("1.5s"), 1500000000)
    expect_duration(time.parse_duration(".5s"), 500000000)
    expect_duration(time.parse_duration("5.s"), 5000000000)
    expect_duration(time.parse_duration("+2s"), 2000000000)
    expect_duration(time.parse_duration("-250ms"), -250000000)
    expect_duration(time.parse_duration("1.25s"), 1250000000)
    expect_duration(time.parse_duration("0.5h"), 1800000000000)
    expect_duration(time.parse_duration("1.5h"), 5400000000000)
    expect_duration(time.parse_duration("-1.5h"), -5400000000000)
    expect_duration(time.parse_duration("2h45m"), 9900000000000)
    expect_duration(time.parse_duration("1m30s"), 90000000000)
    expect_duration(time.parse_duration("1h2m3s4ms5us6ns"), 3723004005006)
    expect_duration(time.parse_duration("0.001ms"), 1000)
    expect_duration(time.parse_duration("0.000000001s"), 1)
    expect_duration(time.parse_duration("0.0000000001s"), 0)
    expect_duration(time.parse_duration("1.0000000005s"), 1000000000)
    expect_duration(time.parse_duration("1.5ms"), 1500000)
    expect_duration(time.parse_duration("9223372036854775807ns"), 9223372036854775807)
    expect_duration(time.parse_duration("-9223372036854775807ns"), -9223372036854775807)
    expect_duration(time.parse_duration("2562047h47m16.854775807s"), 9223372036854775807)
    expect_duration(time.parse_duration("-9223372036854775808ns"), -9223372036854775807 - 1)
    expect_duration(time.parse_duration("-2562047h47m16.854775808s"), -9223372036854775807 - 1)

    // Invalid syntax and range errors.
    testing.is_true(errors.is_kind(time.parse_duration(""), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1x"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("abc"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1s2"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1..2s"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1.2.3s"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1s "), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration(" 1s"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("."), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("s"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("+"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("-"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("1ss"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(time.parse_duration("9223372036854775808ns"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("-9223372036854775809ns"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("2562047h47m16.854775808s"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("-2562047h47m16.854775809s"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("2562048h"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("999999999999999999999h"), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.parse_duration("2562047h47m16.854775807s1ns"), ErrorKind.out_of_range))

    // Duration formatting.
    testing.equal(time.duration_string(time.nanoseconds(0)), "0s")
    testing.equal(time.duration_string(time.nanoseconds(1)), "1ns")
    testing.equal(time.duration_string(time.nanoseconds(999)), "999ns")
    testing.equal(time.duration_string(time.nanoseconds(1000)), "1us")
    testing.equal(time.duration_string(time.nanoseconds(1200)), "1.2us")
    testing.equal(time.duration_string(time.nanoseconds(1500)), "1.5us")
    testing.equal(time.duration_string(time.nanoseconds(1000000)), "1ms")
    testing.equal(time.duration_string(time.nanoseconds(1500000)), "1.5ms")
    testing.equal(time.duration_string(time.nanoseconds(100000000)), "100ms")
    testing.equal(time.duration_string(time.nanoseconds(300000000)), "300ms")
    testing.equal(time.duration_string(time.nanoseconds(1000000000)), "1s")
    testing.equal(time.duration_string(time.nanoseconds(1500000000)), "1.5s")
    testing.equal(time.duration_string(time.nanoseconds(-1500000000)), "-1.5s")
    testing.equal(time.duration_string(time.nanoseconds(-250000000)), "-250ms")
    testing.equal(time.duration_string(time.nanoseconds(60000000000)), "1m0s")
    testing.equal(time.duration_string(time.nanoseconds(90000000000)), "1m30s")
    testing.equal(time.duration_string(time.nanoseconds(3600000000000)), "1h0m0s")
    testing.equal(time.duration_string(time.nanoseconds(9900000000000)), "2h45m0s")
    testing.equal(time.duration_string(time.nanoseconds(61234567890)), "1m1.23456789s")
    testing.equal(time.duration_string(time.nanoseconds(9223372036854775807)), "2562047h47m16.854775807s")
    testing.equal(time.duration_string(time.nanoseconds(-9223372036854775807 - 1)), "-2562047h47m16.854775808s")
    expect_duration(time.parse_duration(time.duration_string(time.milliseconds(1500))), 1500000000)
    expect_duration(time.parse_duration(time.duration_string(time.nanoseconds(-1500000000))), -1500000000)
    expect_duration(time.parse_duration(time.duration_string(time.seconds(90))), 90000000000)
    expect_duration(time.parse_duration(time.duration_string(time.nanoseconds(9900000000000))), 9900000000000)
    expect_duration(time.parse_duration(time.duration_string(time.nanoseconds(1500))), 1500)
    expect_duration(time.parse_duration(time.duration_string(time.nanoseconds(-9223372036854775807 - 1))), -9223372036854775807 - 1)

    // Calendar construction and validation.
    when time.date(2024, 2, 29, 12, 30, 45, 123456789) is {
        Result.ok(value: dt) => {
            testing.equal(dt.year, 2024)
            testing.equal(dt.month, 2)
            testing.equal(dt.day, 29)
            testing.equal(dt.hour, 12)
            testing.equal(dt.minute, 30)
            testing.equal(dt.second, 45)
            testing.equal(dt.nanosecond, 123456789)
            testing.equal(dt.offset_seconds, 0)
            testing.equal(time.to_iso8601(dt), "2024-02-29T12:30:45.123456789Z")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.date(2024, 1, 1, 10, 0, 0, 0, 7200) is {
        Result.ok(value: dt) => {
            testing.equal(time.to_iso8601(dt), "2024-01-01T10:00:00+02:00")
            when time.to_unix_seconds(dt) is {
                Result.ok(value: seconds) => { testing.equal(seconds, 1704096000) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.date(2023, 1, 1) is {
        Result.ok(value: dt) => {
            testing.equal(dt.hour, 0)
            testing.equal(dt.minute, 0)
            testing.equal(dt.second, 0)
            testing.equal(dt.nanosecond, 0)
            testing.equal(dt.offset_seconds, 0)
            testing.equal(time.to_iso8601(dt), "2023-01-01T00:00:00Z")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.date(2000, 2, 29) is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(time.date(2023, 2, 29), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(1900, 2, 29), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 13, 1), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 0, 1), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 0), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 24, 0, 0), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 60, 0), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 0, 60), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 0, 0, 1000000000), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 0, 0, -1), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 0, 0, 0, 86401), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(time.date(2024, 1, 1, 0, 0, 0, 0, -86401), ErrorKind.out_of_range))

    // Unix milliseconds and microseconds, including negative floor semantics.
    expect_datetime_iso(time.unix_milliseconds(0), "1970-01-01T00:00:00Z")
    expect_datetime_iso(time.unix_milliseconds(1704067200123), "2024-01-01T00:00:00.123000000Z")
    expect_datetime_iso(time.unix_milliseconds(-1), "1969-12-31T23:59:59.999000000Z")
    expect_datetime_iso(time.unix_milliseconds(-1001), "1969-12-31T23:59:58.999000000Z")
    when time.unix_milliseconds(1704067200123) is {
        Result.ok(value: dt) => {
            when time.datetime_to_unix_milliseconds(dt) is {
                Result.ok(value: millis) => { testing.equal(millis, 1704067200123) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    expect_datetime_iso(time.unix_microseconds(0), "1970-01-01T00:00:00Z")
    expect_datetime_iso(time.unix_microseconds(1704067200123456), "2024-01-01T00:00:00.123456000Z")
    expect_datetime_iso(time.unix_microseconds(-1), "1969-12-31T23:59:59.999999000Z")
    expect_datetime_iso(time.unix_microseconds(-1000001), "1969-12-31T23:59:58.999999000Z")
    when time.unix_microseconds(1704067200123456) is {
        Result.ok(value: dt) => {
            when time.datetime_to_unix_microseconds(dt) is {
                Result.ok(value: micros) => { testing.equal(micros, 1704067200123456) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Monotonic time_until.
    let now = time.monotonic()
    let future = time.instant_add(now, time.seconds(5))
    let remaining = time.until(future)
    testing.is_true(remaining.nanoseconds > 0)
    testing.is_true(remaining.nanoseconds <= 5000000000)
    let past = time.instant_sub(now, time.seconds(2))
    testing.is_true(time.until(past).nanoseconds < 0)

    // Month and weekday constants match the calendar and weekday numbering.
    testing.equal(time.MONTH_JANUARY, 1)
    testing.equal(time.MONTH_FEBRUARY, 2)
    testing.equal(time.MONTH_DECEMBER, 12)
    testing.equal(time.WEEKDAY_SUNDAY, 0)
    testing.equal(time.WEEKDAY_MONDAY, 1)
    testing.equal(time.WEEKDAY_SATURDAY, 6)
    when time.date(2024, 1, 1) is {
        Result.ok(value: dt) => {
            testing.equal(time.weekday(dt), time.WEEKDAY_MONDAY)
            testing.equal(time.weekday_name(dt), "Monday")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.date(2024, 1, 7) is {
        Result.ok(value: dt) => {
            testing.equal(time.weekday(dt), time.WEEKDAY_SUNDAY)
            testing.equal(time.weekday_name(dt), "Sunday")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Path volume names for Windows and POSIX rules.
    testing.equal(path.volume_name_style("C:\\dir\\file.txt", true), "C:")
    testing.equal(path.volume_name_style("C:/dir/file.txt", true), "C:")
    testing.equal(path.volume_name_style("c:relative", true), "c:")
    testing.equal(path.volume_name_style("C:", true), "C:")
    testing.equal(path.volume_name_style("\\\\host\\share\\x", true), "\\\\host\\share")
    testing.equal(path.volume_name_style("//host/share/x", true), "//host/share")
    testing.equal(path.volume_name_style("\\\\host\\share", true), "\\\\host\\share")
    testing.equal(path.volume_name_style("\\\\host", true), "\\\\host")
    testing.equal(path.volume_name_style("\\rooted", true), "")
    testing.equal(path.volume_name_style("dir/file", true), "")
    testing.equal(path.volume_name_style("", true), "")
    testing.equal(path.volume_name_style("C:\\dir\\file.txt", false), "")
    testing.equal(path.volume_name_style("\\\\host\\share\\x", false), "")
    testing.equal(path.volume_name_style("/usr/bin", false), "")

    // Slash conversion.
    testing.equal(path.to_slash_style("a\\b\\c", true), "a/b/c")
    testing.equal(path.to_slash_style("a\\b/c", true), "a/b/c")
    testing.equal(path.to_slash_style("a\\b\\c", false), "a\\b\\c")
    testing.equal(path.to_slash_style("", true), "")
    testing.equal(path.from_slash_style("a/b/c", true), "a\\b\\c")
    testing.equal(path.from_slash_style("a/b\\c", true), "a\\b\\c")
    testing.equal(path.from_slash_style("a/b/c", false), "a/b/c")
    testing.equal(path.from_slash_style("", true), "")
    testing.equal(path.to_slash_style(path.from_slash_style("a/b/c", true), true), "a/b/c")
    testing.equal(path.from_slash_style(path.to_slash_style("a\\b\\c", true), true), "a\\b\\c")

    // Local relative path checks for POSIX rules.
    testing.is_false(path.is_local_style("", false))
    testing.is_true(path.is_local_style(".", false))
    testing.is_true(path.is_local_style("./a", false))
    testing.is_true(path.is_local_style("a", false))
    testing.is_true(path.is_local_style("a/b", false))
    testing.is_true(path.is_local_style("a//b", false))
    testing.is_true(path.is_local_style("a/", false))
    testing.is_true(path.is_local_style("a/../b", false))
    testing.is_true(path.is_local_style("a/..", false))
    testing.is_true(path.is_local_style("a/b/..", false))
    testing.is_true(path.is_local_style("...", false))
    testing.is_false(path.is_local_style("..", false))
    testing.is_false(path.is_local_style("../a", false))
    testing.is_false(path.is_local_style("a/../../b", false))
    testing.is_false(path.is_local_style("/a", false))
    testing.is_false(path.is_local_style("/", false))

    // Local relative path checks for Windows rules.
    testing.is_false(path.is_local_style("", true))
    testing.is_true(path.is_local_style(".", true))
    testing.is_true(path.is_local_style("a", true))
    testing.is_true(path.is_local_style("a\\b", true))
    testing.is_true(path.is_local_style("a/b", true))
    testing.is_true(path.is_local_style("a\\..\\b", true))
    testing.is_true(path.is_local_style("a\\..", true))
    testing.is_false(path.is_local_style("..", true))
    testing.is_false(path.is_local_style("..\\a", true))
    testing.is_false(path.is_local_style("a\\..\\..\\b", true))
    testing.is_false(path.is_local_style("C:\\a", true))
    testing.is_false(path.is_local_style("C:a", true))
    testing.is_false(path.is_local_style("\\a", true))
    testing.is_false(path.is_local_style("/a", true))
    testing.is_false(path.is_local_style("\\\\host\\share\\x", true))

    // Split returns directory (with trailing separator) and file name.
    let (empty_dir, empty_file) = path.split_style("", false)
    testing.equal(empty_dir, "")
    testing.equal(empty_file, "")
    let (bare_dir, bare_file) = path.split_style("a", false)
    testing.equal(bare_dir, "")
    testing.equal(bare_file, "a")
    let (dir1, file1) = path.split_style("a/b", false)
    testing.equal(dir1, "a/")
    testing.equal(file1, "b")
    let (dir2, file2) = path.split_style("/a", false)
    testing.equal(dir2, "/")
    testing.equal(file2, "a")
    let (dir3, file3) = path.split_style("a/b/", false)
    testing.equal(dir3, "a/b/")
    testing.equal(file3, "")
    let (dir4, file4) = path.split_style("/", false)
    testing.equal(dir4, "/")
    testing.equal(file4, "")
    let (dir5, file5) = path.split_style("a//b", false)
    testing.equal(dir5, "a//")
    testing.equal(file5, "b")
    let (wdir1, wfile1) = path.split_style("C:\\dir\\file.txt", true)
    testing.equal(wdir1, "C:\\dir\\")
    testing.equal(wfile1, "file.txt")
    let (wdir2, wfile2) = path.split_style("C:/dir/file.txt", true)
    testing.equal(wdir2, "C:/dir/")
    testing.equal(wfile2, "file.txt")
    let (wdir3, wfile3) = path.split_style("C:\\dir/sub\\file", true)
    testing.equal(wdir3, "C:\\dir/sub\\")
    testing.equal(wfile3, "file")
    let (wdir4, wfile4) = path.split_style("C:\\", true)
    testing.equal(wdir4, "C:\\")
    testing.equal(wfile4, "")
    let (wdir5, wfile5) = path.split_style("file", true)
    testing.equal(wdir5, "")
    testing.equal(wfile5, "file")

    // Platform-selecting wrappers follow the current OS rules.
    let windows = os.platform().name == "windows"
    let volume = path.volume_name("C:\\dir\\file.txt")
    if windows then {
        testing.equal(volume, "C:")
        testing.equal(path.to_slash("a\\b"), "a/b")
        testing.equal(path.from_slash("a/b"), "a\\b")
        testing.is_true(path.is_local("a\\b"))
        testing.is_false(path.is_local("\\a"))
        let (platform_dir, platform_file) = path.split("a\\b")
        testing.equal(platform_dir, "a\\")
        testing.equal(platform_file, "b")
    } else {
        testing.equal(volume, "")
        testing.equal(path.to_slash("a\\b"), "a\\b")
        testing.equal(path.from_slash("a/b"), "a/b")
        testing.is_true(path.is_local("a/b"))
        testing.is_false(path.is_local("/a"))
        let (platform_dir, platform_file) = path.split("a\\b")
        testing.equal(platform_dir, "")
        testing.equal(platform_file, "a\\b")
    }

    print("time/path extras ok")
}
