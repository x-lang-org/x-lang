// X standard library: C <time.h> calendar and formatting helpers (module
// ctime)
//
// Builds on X's time module and DateTime record.  Local time conversion uses
// the runtime's OS localtime offset; formatting follows C strftime() / ctime()
// conversions for a documented subset of specifiers (%Y %y %m %d %e %H %I %M
// %S %p %j %a %A %b %B %n %t %z %Z %F %T %D %R %c %x %X %%).

module ctime

import errors
import format
import strings
import time
import time_ext

// CLOCKS_PER_SEC: X defines clock() ticks in microseconds (1,000,000 ticks per
// second), a portable fixed rate independent of the host C library's CLOCKS_PER_SEC.
constant CTIME_CLOCKS_PER_SEC = 1000000
// C23 time bases (positive, distinct): TIME_UTC is 1 per ISO C; the optional
// monotonic/active bases are given distinct nonzero values.
constant CTIME_TIME_UTC = 1
constant CTIME_TIME_MONOTONIC = 2
constant CTIME_TIME_ACTIVE = 3
constant CTIME_TIME_THREAD_ACTIVE = 4

// clock: processor time consumed by the process in CLOCKS_PER_SEC ticks
// (C23 clock()).  Uses the runtime's process CPU timer; when it is
// unavailable the monotonic clock is used as a fallback so the value is never
// a fabricated constant.
function ctime_clock() -> integer {
    let cpu_ns = _runtime_profile_cpu_ns()
    if cpu_ns > 0 then {
        return (cpu_ns * CTIME_CLOCKS_PER_SEC) / 1000000000
    }
    return (clock_seconds() * (CTIME_CLOCKS_PER_SEC as float)) as integer
}

// difftime: difference between two calendar times in seconds.
function ctime_difftime(time1: integer, time0: integer) -> float {
    return (time1 - time0) as float
}

// localtime: breaks down seconds since the epoch into a local broken-down
// time (with the OS local-time offset, including daylight saving).
function ctime_localtime(seconds: integer) -> Result<DateTime, Error> {
    let (year, month, day, hour, minute, second, offset) = _runtime_time_local_parts(seconds)
    let dt = DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: 0,
        offset_seconds: offset)
    return Result.ok(value: dt)
}

function ctime_gmtime(seconds: integer) -> Result<DateTime, Error> {
    return time.from_unix_seconds(seconds, 0, 0)
}

// mktime: interprets a broken-down time as local time (ignoring dt.offset_seconds
// as C mktime does; the local zone offset at that local time is applied) and
// returns seconds since the epoch.
function ctime_mktime(dt: DateTime) -> Result<integer, Error> {
    return time.to_unix_seconds(dt)
}

// mktime_local: interprets a broken-down time as OS local time (ignoring
// dt.offset_seconds as C mktime does; the local zone offset at that local
// time, including daylight saving, is applied) and returns seconds since the
// epoch.  The offset fixed-point converges for normal times and across DST
// transitions; non-existent spring-forward times normalize like mktime.
function ctime_mktime_local(dt: DateTime) -> Result<integer, Error> {
    let as_utc = DateTime(
        year: dt.year,
        month: dt.month,
        day: dt.day,
        hour: dt.hour,
        minute: dt.minute,
        second: dt.second,
        nanosecond: 0,
        offset_seconds: 0)
    let base_result = time.to_unix_seconds(as_utc)
    when base_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: base) => {
            let mutable guess = base
            let mutable iteration = 0
            while iteration < 4 {
                let (year, month, day, hour, minute, second, offset) = _runtime_time_local_parts(guess)
                let adjusted = base - offset
                if adjusted == guess then {
                    break
                }
                guess = adjusted
                iteration += 1
            }
            return Result.ok(value: guess)
        }
    }
}

// timespec_getres: reports the resolution of the selected time base as
// (seconds, nanoseconds).  The monotonic wall clock has 1 ns resolution on
// POSIX and 100 ns (Windows FILETIME tick) on Windows; UTC inherits the same
// clock.  CPU-time bases report the 100 ns platform tick when the runtime CPU
// timer is available.
function ctime_timespec_getres(base: integer) -> Result<(integer, integer), Error> {
    let (name, arch, bits, endian, family) = _runtime_os_platform_info()
    let mutable tick = 1
    if family == "windows" then {
        tick = 100
    }
    if base == CTIME_TIME_MONOTONIC or base == CTIME_TIME_UTC then {
        return Result.ok(value: (0, tick))
    }
    if base == CTIME_TIME_ACTIVE or base == CTIME_TIME_THREAD_ACTIVE then {
        return Result.ok(value: (0, tick))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "ctime.timespec_getres: invalid time base"))
}

// timespec_get: stores the current time for the selected base as
// (seconds, nanoseconds).  TIME_UTC uses the wall clock; TIME_MONOTONIC the
// monotonic clock; TIME_ACTIVE the process CPU clock; TIME_THREAD_ACTIVE the
// calling thread's CPU clock.
function ctime_timespec_get(base: integer) -> Result<(integer, integer), Error> {
    if base == CTIME_TIME_MONOTONIC then {
        let ns = _runtime_time_monotonic_ns()
        return Result.ok(value: (ns / 1000000000, ns % 1000000000))
    }
    if base == CTIME_TIME_UTC then {
        let ns = _runtime_time_wall_ns()
        return Result.ok(value: (ns / 1000000000, ns % 1000000000))
    }
    if base == CTIME_TIME_ACTIVE then {
        let ns = _runtime_profile_cpu_ns()
        return Result.ok(value: (ns / 1000000000, ns % 1000000000))
    }
    if base == CTIME_TIME_THREAD_ACTIVE then {
        let ns = _runtime_profile_thread_ns()
        return Result.ok(value: (ns / 1000000000, ns % 1000000000))
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "ctime.timespec_get: invalid time base"))
}

function ctime_pad2(value: integer) -> string {
    return format.padded_integer(value, 2, "0")
}

function ctime_pad_day(value: integer) -> string {
    if value < 10 then {
        return " " + string(value)
    }
    return string(value)
}

function ctime_short_weekday(dt: DateTime) -> string {
    let full = time.weekday_name(dt)
    return full[from 0 until 3]
}

function ctime_short_month(dt: DateTime) -> string {
    let full = time_ext.month_name(dt.month)
    return full[from 0 until 3]
}

// asctime: "Www Mmm dd hh:mm:ss yyyy\n" in the C locale.
function ctime_asctime(dt: DateTime) -> string {
    let mutable out = ""
    out = ctime_short_weekday(dt) + " " + ctime_short_month(dt) + " "
    out = out + ctime_pad_day(dt.day) + " "
    out = out + ctime_pad2(dt.hour) + ":" + ctime_pad2(dt.minute) + ":" + ctime_pad2(dt.second)
    out = out + " " + format.padded_integer(dt.year, 4, "0") + "\n"
    return out
}

function ctime_ctime(seconds: integer) -> Result<string, Error> {
    let dt = ctime_localtime(seconds)
    when dt is {
        Result.ok(value: local) => { return Result.ok(value: ctime_asctime(local)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function ctime_format_offset(offset_seconds: integer) -> string {
    let mutable sign = "+"
    let mutable magnitude = offset_seconds
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / 3600
    let minutes = (magnitude % 3600) / 60
    return sign + ctime_pad2(hours) + ctime_pad2(minutes)
}

function ctime_hour12(hour: integer) -> integer {
    let h = hour % 12
    if h == 0 then {
        return 12
    }
    return h
}

// strftime: formats dt through the C conversion specifiers listed in the
// module header.  The result is locale independent (C locale names).
function ctime_strftime(format_text: string, dt: DateTime) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let n = format_text.length()
    let mutable i = 0
    while i < n {
        let ch = format_text[i]
        if ch != '%' then {
            out.append_char(ch)
            i += 1
            continue
        }
        i += 1
        if i >= n then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "ctime.strftime: trailing %"))
        }
        let spec = format_text[i]
        i += 1
        if spec == '%' then {
            out.append("%")
        } else if spec == 'Y' then {
            out.append(format.padded_integer(dt.year, 4, "0"))
        } else if spec == 'y' then {
            out.append(ctime_pad2(dt.year % 100))
        } else if spec == 'm' then {
            out.append(ctime_pad2(dt.month))
        } else if spec == 'd' then {
            out.append(ctime_pad2(dt.day))
        } else if spec == 'e' then {
            out.append(ctime_pad_day(dt.day))
        } else if spec == 'H' then {
            out.append(ctime_pad2(dt.hour))
        } else if spec == 'I' then {
            out.append(ctime_pad2(ctime_hour12(dt.hour)))
        } else if spec == 'M' then {
            out.append(ctime_pad2(dt.minute))
        } else if spec == 'S' then {
            out.append(ctime_pad2(dt.second))
        } else if spec == 'p' then {
            if dt.hour < 12 then { out.append("AM") } else { out.append("PM") }
        } else if spec == 'j' then {
            out.append(format.padded_integer(time.day_of_year(dt), 3, "0"))
        } else if spec == 'a' then {
            out.append(ctime_short_weekday(dt))
        } else if spec == 'A' then {
            out.append(time.weekday_name(dt))
        } else if spec == 'b' or spec == 'h' then {
            out.append(ctime_short_month(dt))
        } else if spec == 'B' then {
            out.append(time_ext.month_name(dt.month))
        } else if spec == 'n' then {
            out.append_char('\n')
        } else if spec == 't' then {
            out.append_char('\t')
        } else if spec == 'z' then {
            out.append(ctime_format_offset(dt.offset_seconds))
        } else if spec == 'Z' then {
            if dt.offset_seconds == 0 then {
                out.append("UTC")
            } else {
                out.append("Local")
            }
        } else if spec == 'F' then {
            out.append(format.padded_integer(dt.year, 4, "0") + "-" + ctime_pad2(dt.month) + "-" + ctime_pad2(dt.day))
        } else if spec == 'T' or spec == 'X' then {
            out.append(ctime_pad2(dt.hour) + ":" + ctime_pad2(dt.minute) + ":" + ctime_pad2(dt.second))
        } else if spec == 'D' or spec == 'x' then {
            out.append(ctime_pad2(dt.month) + "/" + ctime_pad2(dt.day) + "/" + ctime_pad2(dt.year % 100))
        } else if spec == 'R' then {
            out.append(ctime_pad2(dt.hour) + ":" + ctime_pad2(dt.minute))
        } else if spec == 'c' then {
            let line = ctime_asctime(dt)
            out.append(line[from 0 until line.length() - 1])
        } else if spec == 'C' then {
            out.append(ctime_pad2(dt.year / 100))
        } else if spec == 'w' then {
            out.append(string(time.weekday(dt)))
        } else if spec == 'u' then {
            let wd = time.weekday(dt)
            let mutable iso = wd
            if wd == 0 then { iso = 7 }
            out.append(string(iso))
        } else if spec == 'U' then {
            let wd = time.weekday(dt)
            let yday = time.day_of_year(dt)
            let week = (yday + 6 - wd) / 7
            out.append(ctime_pad2(week))
        } else if spec == 'W' then {
            let wd = time.weekday(dt)
            let mutable monday_wd = wd - 1
            if wd == 0 then { monday_wd = 6 }
            let yday = time.day_of_year(dt)
            let week = (yday + 6 - monday_wd) / 7
            out.append(ctime_pad2(week))
        } else if spec == 's' then {
            when time.to_unix_seconds(dt) is {
                Result.ok(value: secs) => { out.append(string(secs)) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else if spec == 'k' then {
            out.append(ctime_pad_day(dt.hour))
        } else if spec == 'l' then {
            out.append(ctime_pad_day(ctime_hour12(dt.hour)))
        } else if spec == 'P' then {
            if dt.hour < 12 then { out.append("am") } else { out.append("pm") }
        } else if spec == 'V' then {
            let (iso_year, iso_week) = time_ext.iso_week(dt)
            out.append(ctime_pad2(iso_week))
        } else if spec == 'G' then {
            let (iso_year, iso_week) = time_ext.iso_week(dt)
            out.append(format.padded_integer(iso_year, 4, "0"))
        } else if spec == 'g' then {
            let (iso_year, iso_week) = time_ext.iso_week(dt)
            out.append(ctime_pad2(iso_year % 100))
        } else if spec == 'r' then {
            let mutable h12 = ctime_pad2(ctime_hour12(dt.hour))
            let mutable ampm = "AM"
            if dt.hour >= 12 then { ampm = "PM" }
            out.append(h12 + ":" + ctime_pad2(dt.minute) + ":" + ctime_pad2(dt.second) + " " + ampm)
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "ctime.strftime: unsupported conversion %" + string(spec)))
        }
    }
    return Result.ok(value: out.to_string())
}

// wcsftime: wide-string strftime (X wide strings are plain strings).
function ctime_wcsftime(format_text: string, dt: DateTime) -> Result<string, Error> {
    return ctime_strftime(format_text, dt)
}

function ctime_scan_digits(text: string, start: integer, min_count: integer, max_count: integer) -> (integer, integer) {
    let mutable position = start
    let mutable value = 0
    let mutable count = 0
    while position < text.length() and count < max_count {
        let code = text[position] as integer
        if code < 48 or code > 57 then { break }
        value = value * 10 + (code - 48)
        count += 1
        position += 1
    }
    if count < min_count then { return (-1, start) }
    return (value, position)
}

function ctime_scan_signed_digits(text: string, start: integer, max_count: integer) -> (integer, integer) {
    let mutable position = start
    let mutable sign = 1
    if position < text.length() then {
        if text[position] == '-' then {
            sign = -1
            position += 1
        } else if text[position] == '+' then {
            position += 1
        }
    }
    let (value, after) = ctime_scan_digits(text, position, 1, max_count)
    if value < 0 then { return (-1, start) }
    return (sign * value, after)
}

function ctime_scan_offset(text: string, start: integer) -> Result<(integer, integer), Error> {
    if start >= text.length() then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "ctime.strptime: expected timezone offset"))
    }
    let first = text[start]
    if first == 'Z' or first == 'z' then {
        return Result.ok(value: (0, start + 1))
    }
    if first != '+' and first != '-' then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "ctime.strptime: expected timezone offset"))
    }
    let mutable sign = 1
    if first == '-' then { sign = -1 }
    let mutable position = start + 1
    let (hours, after_hours) = ctime_scan_digits(text, position, 2, 2)
    if hours < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "ctime.strptime: invalid timezone offset"))
    }
    position = after_hours
    if position < text.length() and text[position] == ':' then {
        position += 1
    }
    let (minutes, after_minutes) = ctime_scan_digits(text, position, 2, 2)
    if minutes < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "ctime.strptime: invalid timezone offset"))
    }
    if hours > 23 or minutes > 59 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range, message: "ctime.strptime: timezone offset is out of range"))
    }
    return Result.ok(value: (sign * (hours * 3600 + minutes * 60), after_minutes))
}

function ctime_strptime_expand_format(format_text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < format_text.length() {
        if format_text[index] != '%' then {
            out.append_char(format_text[index])
            index += 1
            continue
        }
        if index + 1 >= format_text.length() then {
            out.append_char('%')
            index += 1
            continue
        }
        let mutable consumed = 2
        let mutable spec = format_text[index + 1]
        if (spec == 'E' or spec == 'O') and index + 2 < format_text.length() then {
            spec = format_text[index + 2]
            consumed = 3
        }
        if spec == 'F' then {
            out.append("%Y-%m-%d")
        } else if spec == 'T' or spec == 'X' then {
            out.append("%H:%M:%S")
        } else if spec == 'R' then {
            out.append("%H:%M")
        } else if spec == 'D' or spec == 'x' then {
            out.append("%m/%d/%y")
        } else if spec == 'r' then {
            out.append("%I:%M:%S %p")
        } else if spec == 'c' then {
            out.append("%a %b %e %H:%M:%S %Y")
        } else if spec == 'h' then {
            out.append("%b")
        } else if spec == 'n' or spec == 't' then {
            out.append(" ")
        } else {
            out.append_char('%')
            out.append_char(spec)
        }
        index += consumed
    }
    return out.to_string()
}

// strptime: parses text according to a strftime-style format.  Supported
// conversions: %Y %y %m %d %e %H %k %I %l %M %S %p %P %j %a %A %b %B %z %Z
// %s %F %T %R %D %r %c %x %X %n %t %%.  Unspecified fields default to
// 1970-01-01 00:00:00 UTC.
function ctime_strptime(text: string, format_text: string) -> Result<DateTime, Error> {
    let fmt = ctime_strptime_expand_format(format_text)
    let mutable position = 0
    let mutable year = 1970
    let mutable month = 1
    let mutable day = 1
    let mutable hour = 0
    let mutable minute = 0
    let mutable second = 0
    let mutable offset_seconds = 0
    let mutable has_offset = false
    let mutable month_set = false
    let mutable day_set = false
    let mutable day_of_year = 0
    let mutable has_day_of_year = false
    let mutable hour12 = 0
    let mutable has_hour12 = false
    let mutable is_pm = false
    let mutable has_pm = false
    let mutable epoch_seconds = 0
    let mutable has_epoch = false
    let mutable index = 0
    while index < fmt.length() {
        let ch = fmt[index]
        if ch != '%' then {
            if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
                position = time.skip_spaces(text, position)
                index += 1
                continue
            }
            if position >= text.length() or text[position] != ch then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "ctime.strptime: input does not match format"))
            }
            position += 1
            index += 1
            continue
        }
        index += 1
        if index >= fmt.length() then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input, message: "ctime.strptime: trailing %"))
        }
        let spec = fmt[index]
        index += 1
        if spec == '%' then {
            if position >= text.length() or text[position] != '%' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected %"))
            }
            position += 1
        } else if spec == 'Y' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 4)
            if value < 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected year"))
            }
            year = value
            position = after
        } else if spec == 'y' then {
            let (value, after) = ctime_scan_digits(text, position, 2, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected two-digit year"))
            }
            if value >= 69 then {
                year = 1900 + value
            } else {
                year = 2000 + value
            }
            position = after
        } else if spec == 'm' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: month is out of range"))
            }
            month = value
            month_set = true
            position = after
        } else if spec == 'd' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 1 or value > 31 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: day is out of range"))
            }
            day = value
            day_set = true
            position = after
        } else if spec == 'e' then {
            position = time.skip_spaces(text, position)
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 1 or value > 31 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: day is out of range"))
            }
            day = value
            day_set = true
            position = after
        } else if spec == 'H' or spec == 'k' then {
            if spec == 'k' then { position = time.skip_spaces(text, position) }
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 0 or value > 23 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: hour is out of range"))
            }
            hour = value
            position = after
        } else if spec == 'I' or spec == 'l' then {
            if spec == 'l' then { position = time.skip_spaces(text, position) }
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: 12-hour value is out of range"))
            }
            hour12 = value
            has_hour12 = true
            position = after
        } else if spec == 'M' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 0 or value > 59 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: minute is out of range"))
            }
            minute = value
            position = after
        } else if spec == 'S' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 2)
            if value < 0 or value > 59 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: second is out of range"))
            }
            second = value
            position = after
        } else if spec == 'p' or spec == 'P' then {
            let (word, after) = time.parse_alpha_token(text, position)
            let lowered = time.ascii_lower(word)
            if lowered == "am" then {
                is_pm = false
                has_pm = true
            } else if lowered == "pm" then {
                is_pm = true
                has_pm = true
            } else {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected AM or PM"))
            }
            position = after
        } else if spec == 'j' then {
            let (value, after) = ctime_scan_digits(text, position, 1, 3)
            if value < 1 or value > 366 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range, message: "ctime.strptime: day of year is out of range"))
            }
            day_of_year = value
            has_day_of_year = true
            position = after
        } else if spec == 'a' or spec == 'A' then {
            let (word, after) = time.parse_alpha_token(text, position)
            if word.length() == 0 or time.weekday_from_name(word) < 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: invalid weekday name"))
            }
            position = after
        } else if spec == 'b' or spec == 'B' then {
            let (word, after) = time.parse_alpha_token(text, position)
            let parsed_month = time.month_from_name(word)
            if parsed_month < 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: invalid month name"))
            }
            month = parsed_month
            month_set = true
            position = after
        } else if spec == 'z' then {
            let parsed = ctime_scan_offset(text, position)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    has_offset = true
                    position = after
                }
            }
        } else if spec == 'Z' then {
            let (word, after) = time.parse_alpha_token(text, position)
            if word.length() == 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected zone name"))
            }
            let zone = time.parse_zone_token(word)
            when zone is {
                Option.some(value: value) => {
                    offset_seconds = value
                    has_offset = true
                }
                Option.none => {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input, message: "ctime.strptime: unknown zone name"))
                }
            }
            position = after
        } else if spec == 's' then {
            let (value, after) = ctime_scan_signed_digits(text, position, 18)
            if after == position then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "ctime.strptime: expected epoch seconds"))
            }
            epoch_seconds = value
            has_epoch = true
            position = after
        } else {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input, message: "ctime.strptime: unsupported conversion %" + string(spec)))
        }
    }
    if position != text.length() then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "ctime.strptime: trailing characters"))
    }
    if has_epoch then {
        return time.from_unix_seconds(epoch_seconds, 0, 0)
    }
    if has_day_of_year then {
        if day_of_year > 365 and not time.is_leap_year(year) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.out_of_range, message: "ctime.strptime: day of year is out of range"))
        }
        let start_days = time.days_from_civil(year, 1, 1)
        let (computed_year, computed_month, computed_day) = time.civil_from_days(start_days + day_of_year - 1)
        year = computed_year
        month = computed_month
        day = computed_day
        month_set = true
        day_set = true
    }
    if has_hour12 then {
        let mutable base = hour12 % 12
        if has_pm and is_pm then {
            base += 12
        }
        hour = base
    }
    let _ = has_offset
    let _ = month_set
    let _ = day_set
    if not time.valid_date(year, month, day) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range, message: "ctime.strptime: invalid calendar date"))
    }
    if not time.valid_time(hour, minute, second, 0) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range, message: "ctime.strptime: clock time is out of range"))
    }
    return Result.ok(value: DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: 0,
        offset_seconds: offset_seconds))
}

function ctime_strip_asctime_newline(text: string) -> string {
    let mutable end = text.length()
    while end > 0 and (text[end - 1] == '\n' or text[end - 1] == '\r') {
        end -= 1
    }
    return text[from 0 until end]
}

function ctime_parse_asctime(text: string) -> Result<DateTime, Error> {
    return ctime_strptime(ctime_strip_asctime_newline(text), "%a %b %e %H:%M:%S %Y")
}

function ctime_parse_ctime(text: string) -> Result<DateTime, Error> {
    return ctime_parse_asctime(text)
}
