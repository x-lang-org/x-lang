// X standard library: durations, monotonic instants and UTC/local civil time
// (module time)
//
// Durations and instants use signed 64-bit nanoseconds.  Monotonic instants
// come from the operating system monotonic clock and are unaffected by wall
// clock adjustments.  Civil DateTime values are calendar values with a UTC
// offset in seconds; leap seconds are not represented.

module time

import errors
import format
import limits

// Unit conversion constants (matching std.time unit names).
constant TIME_NS_PER_US = 1000
constant TIME_NS_PER_MS = 1000000
constant TIME_NS_PER_S = 1000000000
constant TIME_NS_PER_MIN = 60000000000
constant TIME_NS_PER_HOUR = 3600000000000
constant TIME_NS_PER_DAY = 86400000000000
constant TIME_NS_PER_WEEK = 604800000000000
constant TIME_US_PER_MS = 1000
constant TIME_US_PER_S = 1000000
constant TIME_US_PER_MIN = 60000000
constant TIME_US_PER_HOUR = 3600000000
constant TIME_US_PER_DAY = 86400000000
constant TIME_US_PER_WEEK = 604800000000
constant TIME_MS_PER_S = 1000
constant TIME_MS_PER_MIN = 60000
constant TIME_MS_PER_HOUR = 3600000
constant TIME_MS_PER_DAY = 86400000
constant TIME_MS_PER_WEEK = 604800000
constant TIME_S_PER_MIN = 60
constant TIME_S_PER_HOUR = 3600
constant TIME_S_PER_DAY = 86400
constant TIME_S_PER_WEEK = 604800
constant TIME_SECONDS_PER_DAY = 86400
constant TIME_EPOCH_YEAR = 1970

// Month and weekday constants matching time_weekday (0 = Sunday).
constant TIME_MONTH_JANUARY = 1
constant TIME_MONTH_FEBRUARY = 2
constant TIME_MONTH_MARCH = 3
constant TIME_MONTH_APRIL = 4
constant TIME_MONTH_MAY = 5
constant TIME_MONTH_JUNE = 6
constant TIME_MONTH_JULY = 7
constant TIME_MONTH_AUGUST = 8
constant TIME_MONTH_SEPTEMBER = 9
constant TIME_MONTH_OCTOBER = 10
constant TIME_MONTH_NOVEMBER = 11
constant TIME_MONTH_DECEMBER = 12
constant TIME_WEEKDAY_SUNDAY = 0
constant TIME_WEEKDAY_MONDAY = 1
constant TIME_WEEKDAY_TUESDAY = 2
constant TIME_WEEKDAY_WEDNESDAY = 3
constant TIME_WEEKDAY_THURSDAY = 4
constant TIME_WEEKDAY_FRIDAY = 5
constant TIME_WEEKDAY_SATURDAY = 6

record Duration {
    nanoseconds: integer,
}

record Instant {
    nanoseconds: integer,
}

record DateTime {
    year: integer,
    month: integer,
    day: integer,
    hour: integer,
    minute: integer,
    second: integer,
    nanosecond: integer,
    offset_seconds: integer,
}

// Checked integer helpers kept local so the core time module does not pull
// in the full math module (which wraps the platform libm primitives).  This
// keeps the compiler-bootstrap dependency closure free of numeric runtime
// primitives beyond basic integer/bytes operations.
function time_checked_add(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a > limits.INTEGER_MAX - b then {
        return Option.none
    }
    if b < 0 and a < limits.INTEGER_MIN - b then {
        return Option.none
    }
    return Option.some(value: a + b)
}

function time_checked_sub(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a < limits.INTEGER_MIN + b then {
        return Option.none
    }
    if b < 0 and a > limits.INTEGER_MAX + b then {
        return Option.none
    }
    return Option.some(value: a - b)
}

function time_checked_mul(a: integer, b: integer) -> Option<integer> {
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if a == -1 and b == limits.INTEGER_MIN then {
        return Option.none
    }
    if b == -1 and a == limits.INTEGER_MIN then {
        return Option.none
    }
    if a > 0 then {
        if b > 0 then {
            if a > limits.INTEGER_MAX / b then {
                return Option.none
            }
        } else {
            if b < limits.INTEGER_MIN / a then {
                return Option.none
            }
        }
    } else {
        if b > 0 then {
            if a < limits.INTEGER_MIN / b then {
                return Option.none
            }
        } else {
            if a == limits.INTEGER_MIN or b == limits.INTEGER_MIN then {
                return Option.none
            }
            let positive_b = -b
            let limit = limits.INTEGER_MAX / positive_b
            if a < -limit then {
                return Option.none
            }
        }
    }
    return Option.some(value: a * b)
}

function time_nanoseconds(count: integer) -> Duration {
    return Duration(nanoseconds: count)
}

function time_milliseconds(count: integer) -> Duration {
    return Duration(nanoseconds: count * 1000000)
}

function time_seconds(count: integer) -> Duration {
    return Duration(nanoseconds: count * 1000000000)
}

function time_minutes(count: integer) -> Duration {
    return Duration(nanoseconds: count * 60000000000)
}

function time_hours(count: integer) -> Duration {
    return Duration(nanoseconds: count * 3600000000000)
}

function time_duration_nanoseconds(duration: Duration) -> integer {
    return duration.nanoseconds
}

function time_duration_seconds(duration: Duration) -> float {
    return (duration.nanoseconds as float) / 1000000000.0
}

function time_duration_add(a: Duration, b: Duration) -> Duration {
    return Duration(nanoseconds: a.nanoseconds + b.nanoseconds)
}

function time_duration_sub(a: Duration, b: Duration) -> Duration {
    return Duration(nanoseconds: a.nanoseconds - b.nanoseconds)
}

function time_duration_negate(duration: Duration) -> Duration {
    return Duration(nanoseconds: -duration.nanoseconds)
}

function time_duration_compare(a: Duration, b: Duration) -> integer {
    if a.nanoseconds < b.nanoseconds then { return -1 }
    if a.nanoseconds > b.nanoseconds then { return 1 }
    return 0
}

function time_duration_is_zero(duration: Duration) -> boolean {
    return duration.nanoseconds == 0
}

function time_duration_is_negative(duration: Duration) -> boolean {
    return duration.nanoseconds < 0
}

function time_duration_abs(duration: Duration) -> Duration {
    if duration.nanoseconds < 0 then {
        return Duration(nanoseconds: -duration.nanoseconds)
    }
    return duration
}

function time_duration_total_seconds(duration: Duration) -> integer {
    return duration.nanoseconds / 1000000000
}

function time_duration_total_milliseconds(duration: Duration) -> integer {
    return duration.nanoseconds / 1000000
}

function time_monotonic() -> Instant {
    return Instant(nanoseconds: time_monotonic_ns())
}

// Raw monotonic clock reading in nanoseconds.  This is the single boundary
// for _runtime_time_monotonic_ns; other modules call time.monotonic_ns().
function time_monotonic_ns() -> integer {
    return _runtime_time_monotonic_ns()
}

// Raw UTC wall-clock reading in nanoseconds since the Unix epoch.  Single
// boundary for _runtime_time_wall_ns.
function time_wall_ns() -> integer {
    return _runtime_time_wall_ns()
}

// Sleeps for the given number of nanoseconds.  Single boundary for
// _runtime_time_sleep_ns.
function time_sleep_ns(nanoseconds: integer) {
    _runtime_time_sleep_ns(nanoseconds)
}

// Local civil calendar fields (year, month, day, hour, minute, second,
// utc offset seconds) for the given Unix seconds.  Single boundary for
// _runtime_time_local_parts.
function time_local_parts(seconds: integer) -> (integer, integer, integer, integer, integer, integer, integer) {
    return _runtime_time_local_parts(seconds)
}

// UTC civil calendar fields for the given Unix seconds (offset is 0).
// Pure X proleptic-Gregorian conversion using the same civil-day helpers as
// time.from_unix_seconds / time.to_unix_seconds.
function time_utc_parts(seconds: integer) -> (integer, integer, integer, integer, integer, integer, integer) {
    let days = time_floor_div(seconds, 86400)
    let second_of_day = seconds - days * 86400
    let (year, month, day) = time_civil_from_days(days)
    let hour = second_of_day / 3600
    let minute = (second_of_day % 3600) / 60
    let second = second_of_day % 60
    return (year, month, day, hour, minute, second, 0)
}

function time_instant_from_unix_nanoseconds(nanoseconds: integer) -> Instant {
    return Instant(nanoseconds: nanoseconds)
}

function time_since(start: Instant) -> Duration {
    let now = time_monotonic()
    return Duration(nanoseconds: now.nanoseconds - start.nanoseconds)
}

function time_monotonic_seconds() -> float {
    return (time_monotonic_ns() as float) / 1000000000.0
}

function time_instant_add(instant: Instant, duration: Duration) -> Instant {
    return Instant(nanoseconds: instant.nanoseconds + duration.nanoseconds)
}

function time_instant_sub(instant: Instant, duration: Duration) -> Instant {
    return Instant(nanoseconds: instant.nanoseconds - duration.nanoseconds)
}

function time_instant_difference(a: Instant, b: Instant) -> Duration {
    return Duration(nanoseconds: a.nanoseconds - b.nanoseconds)
}

function time_instant_compare(a: Instant, b: Instant) -> integer {
    if a.nanoseconds < b.nanoseconds then { return -1 }
    if a.nanoseconds > b.nanoseconds then { return 1 }
    return 0
}

function time_sleep(duration: Duration) {
    if duration.nanoseconds < 0 then {
        errors.panic("time.sleep: duration must not be negative")
    }
    time_sleep_ns(duration.nanoseconds)
}

function time_is_leap_year(year: integer) -> boolean {
    if year % 400 == 0 then { return true }
    if year % 100 == 0 then { return false }
    return year % 4 == 0
}

function time_days_in_month(year: integer, month: integer) -> integer {
    if month == 2 then {
        if time_is_leap_year(year) then { return 29 }
        return 28
    }
    if month == 4 or month == 6 or month == 9 or month == 11 then {
        return 30
    }
    return 31
}

function time_valid_date(year: integer, month: integer, day: integer) -> boolean {
    if month < 1 or month > 12 then { return false }
    if day < 1 or day > time_days_in_month(year, month) then { return false }
    return true
}

function time_valid_time(hour: integer, minute: integer, second: integer, nanosecond: integer) -> boolean {
    if hour < 0 or hour > 23 then { return false }
    if minute < 0 or minute > 59 then { return false }
    if second < 0 or second > 59 then { return false }
    if nanosecond < 0 or nanosecond > 999999999 then { return false }
    return true
}

function time_floor_div(a: integer, b: integer) -> integer {
    let mutable q = a / b
    let r = a % b
    if r != 0 and ((r < 0) != (b < 0)) then {
        q -= 1
    }
    return q
}

function time_days_from_civil(year: integer, month: integer, day: integer) -> integer {
    let mutable y = year
    if month <= 2 then {
        y -= 1
    }
    let era = time_floor_div(y, 400)
    let yoe = y - era * 400
    let mutable mp = month
    if month > 2 then {
        mp = month - 3
    } else {
        mp = month + 9
    }
    let doy = (153 * mp + 2) / 5 + day - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
}

// Inverse of time_days_from_civil: converts days since 1970-01-01 to a
// proleptic Gregorian (year, month, day) tuple.  Works for negative days.
function time_civil_from_days(days: integer) -> (integer, integer, integer) {
    let z = days + 719468
    let era = time_floor_div(z, 146097)
    let doe = z - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let y = yoe + era * 400
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let day = doy - (153 * mp + 2) / 5 + 1
    let mutable month = mp - 9
    if mp < 10 then {
        month = mp + 3
    }
    if month <= 2 then {
        return (y + 1, month, day)
    }
    return (y, month, day)
}

function time_from_unix_seconds(seconds: integer, nanosecond: integer = 0, offset_seconds: integer = 0) -> Result<DateTime, Error> {
    if nanosecond < 0 or nanosecond > 999999999 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.from_unix_seconds: nanosecond must be between 0 and 999999999"))
    }
    if offset_seconds < -86400 or offset_seconds > 86400 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.from_unix_seconds: offset is out of range"))
    }
    let local_seconds = seconds + offset_seconds
    let days = time_floor_div(local_seconds, 86400)
    let second_of_day = local_seconds - days * 86400
    let (year, month, day) = time_civil_from_days(days)
    let hour = second_of_day / 3600
    let minute = (second_of_day % 3600) / 60
    let second = second_of_day % 60
    return Result.ok(value: DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: nanosecond,
        offset_seconds: offset_seconds))
}

function time_now_utc() -> DateTime {
    let wall = time_wall_ns()
    let seconds = wall / 1000000000
    let nanosecond = wall % 1000000000
    let dt = time_from_unix_seconds(seconds, nanosecond, 0)
    when dt is {
        Result.ok(value: value) => { return value }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
    return DateTime(
        year: 1970, month: 1, day: 1, hour: 0, minute: 0, second: 0,
        nanosecond: 0, offset_seconds: 0)
}

function time_now_local() -> Result<DateTime, Error> {
    let wall = time_wall_ns()
    let seconds = wall / 1000000000
    let nanosecond = wall % 1000000000
    let (year, month, day, hour, minute, second, offset) = time_local_parts(seconds)
    if not time_valid_time(hour, minute, second, nanosecond) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.io_failure,
            message: "time.now_local: operating system returned an invalid time"))
    }
    return Result.ok(value: DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: nanosecond,
        offset_seconds: offset))
}

function time_to_unix_seconds(dt: DateTime) -> Result<integer, Error> {
    if not time_valid_date(dt.year, dt.month, dt.day) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.to_unix_seconds: invalid calendar date"))
    }
    if not time_valid_time(dt.hour, dt.minute, dt.second, dt.nanosecond) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.to_unix_seconds: invalid clock time"))
    }
    if dt.offset_seconds < -86400 or dt.offset_seconds > 86400 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.to_unix_seconds: offset is out of range"))
    }
    let days = time_days_from_civil(dt.year, dt.month, dt.day)
    let seconds = days * 86400 + dt.hour * 3600 + dt.minute * 60 + dt.second - dt.offset_seconds
    return Result.ok(value: seconds)
}

function time_to_iso8601(dt: DateTime) -> string {
    let check = time_to_unix_seconds(dt)
    when check is {
        Result.error(problem: e) => { errors.panic(e.message) }
        Result.ok(value: ignored) => { }
    }
    let mutable out = format.padded_integer(dt.year, 4, "0")
    out = out + "-" + format.padded_integer(dt.month, 2, "0")
    out = out + "-" + format.padded_integer(dt.day, 2, "0")
    out = out + "T" + format.padded_integer(dt.hour, 2, "0")
    out = out + ":" + format.padded_integer(dt.minute, 2, "0")
    out = out + ":" + format.padded_integer(dt.second, 2, "0")
    if dt.nanosecond != 0 then {
        out = out + "." + format.padded_integer(dt.nanosecond, 9, "0")
    }
    if dt.offset_seconds == 0 then {
        out = out + "Z"
    } else {
        let mutable offset = dt.offset_seconds
        if offset < 0 then {
            out = out + "-"
            offset = -offset
        } else {
            out = out + "+"
        }
        let offset_hours = offset / 3600
        let offset_minutes = (offset % 3600) / 60
        let offset_seconds = offset % 60
        out = out + format.padded_integer(offset_hours, 2, "0")
        out = out + ":" + format.padded_integer(offset_minutes, 2, "0")
        if offset_seconds != 0 then {
            out = out + ":" + format.padded_integer(offset_seconds, 2, "0")
        }
    }
    return out
}

function time_parse_digits(text: string, start: integer, count: integer) -> integer {
    let mutable value = 0
    let mutable index = 0
    while index < count {
        let ch = text[start + index]
        let code = ch as integer
        if code < 48 or code > 57 then {
            return -1
        }
        value = value * 10 + (code - 48)
        index += 1
    }
    return value
}

function time_parse_iso8601(text: string) -> Result<DateTime, Error> {
    let length = text.length()
    if length < 20 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: input is too short"))
    }
    let year = time_parse_digits(text, 0, 4)
    let month = time_parse_digits(text, 5, 2)
    let day = time_parse_digits(text, 8, 2)
    let hour = time_parse_digits(text, 11, 2)
    let minute = time_parse_digits(text, 14, 2)
    let second = time_parse_digits(text, 17, 2)
    if year < 0 or month < 0 or day < 0 or hour < 0 or minute < 0 or second < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: expected digits in YYYY-MM-DDTHH:MM:SS"))
    }
    if text[4] != '-' or text[7] != '-' or (text[10] != 'T' and text[10] != 't') or text[13] != ':' or text[16] != ':' then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: invalid date/time separator"))
    }
    if not time_valid_date(year, month, day) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.parse_iso8601: invalid calendar date"))
    }
    let mutable position = 19
    let mutable nanosecond = 0
    if position < length and text[position] == '.' then {
        position += 1
        let start = position
        let mutable digits = 0
        let mutable value = 0
        while position < length {
            let code = text[position] as integer
            if code < 48 or code > 57 then {
                break
            }
            if digits >= 9 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "time.parse_iso8601: fractional seconds have too many digits"))
            }
            value = value * 10 + (code - 48)
            digits += 1
            position += 1
        }
        if digits == 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_iso8601: missing fractional seconds"))
        }
        let mutable scale = digits
        while scale < 9 {
            value = value * 10
            scale += 1
        }
        nanosecond = value
        if start == position then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_iso8601: invalid fractional seconds"))
        }
    }
    if position >= length then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: missing timezone (use Z or +/-HH:MM[:SS])"))
    }
    let mutable offset_seconds = 0
    let zone = text[position]
    if zone == 'Z' or zone == 'z' then {
        position += 1
    } else if zone == '+' or zone == '-' then {
        if position + 6 > length then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_iso8601: incomplete timezone offset"))
        }
        if text[position + 3] != ':' then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_iso8601: invalid timezone offset"))
        }
        let offset_hours = time_parse_digits(text, position + 1, 2)
        let offset_minutes = time_parse_digits(text, position + 4, 2)
        let mutable offset_extra_seconds = 0
        let mutable next_position = position + 6
        if next_position < length and text[next_position] == ':' then {
            if next_position + 3 > length then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "time.parse_iso8601: incomplete timezone offset"))
            }
            offset_extra_seconds = time_parse_digits(text, next_position + 1, 2)
            if offset_extra_seconds < 0 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input,
                    message: "time.parse_iso8601: invalid timezone offset"))
            }
            if offset_extra_seconds > 59 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_iso8601: timezone offset is out of range"))
            }
            next_position += 3
        }
        if offset_hours < 0 or offset_minutes < 0 or offset_minutes > 59 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.out_of_range,
                message: "time.parse_iso8601: timezone offset is out of range"))
        }
        if offset_hours > 23 and not (offset_hours == 24 and offset_minutes == 0 and offset_extra_seconds == 0) then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.out_of_range,
                message: "time.parse_iso8601: timezone offset is out of range"))
        }
        offset_seconds = offset_hours * 3600 + offset_minutes * 60 + offset_extra_seconds
        if zone == '-' then {
            offset_seconds = -offset_seconds
        }
        position = next_position
    } else {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: invalid timezone designator"))
    }
    if position != length then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_iso8601: trailing characters"))
    }
    if not time_valid_time(hour, minute, second, nanosecond) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.parse_iso8601: clock time is out of range"))
    }
    return Result.ok(value: DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: nanosecond,
        offset_seconds: offset_seconds))
}

function time_ascii_lower(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code >= 65 and code <= 90 then {
            out.append_char((code + 32) as character)
        } else {
            out.append_char(text[index])
        }
        index += 1
    }
    return out.to_string()
}

function time_ascii_upper(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let code = text[index] as integer
        if code >= 97 and code <= 122 then {
            out.append_char((code - 32) as character)
        } else {
            out.append_char(text[index])
        }
        index += 1
    }
    return out.to_string()
}

function time_is_letter(ch: character) -> boolean {
    let code = ch as integer
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    return false
}

function time_is_space_char(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 13
}

function time_skip_spaces(text: string, start: integer) -> integer {
    let mutable position = start
    while position < text.length() and time_is_space_char(text[position]) {
        position += 1
    }
    return position
}

function time_require_space(text: string, start: integer) -> integer {
    if start >= text.length() or not time_is_space_char(text[start]) then {
        return -1
    }
    return time_skip_spaces(text, start)
}

function time_parse_digit_run(text: string, start: integer) -> (integer, integer) {
    let mutable position = start
    let mutable value = 0
    let mutable digits = 0
    while position < text.length() {
        let code = text[position] as integer
        if code < 48 or code > 57 then { break }
        if digits >= 9 then { return (-1, start) }
        value = value * 10 + (code - 48)
        digits += 1
        position += 1
    }
    if digits == 0 then { return (-1, start) }
    return (value, position)
}

function time_parse_alpha_token(text: string, start: integer) -> (string, integer) {
    let mutable position = start
    while position < text.length() and time_is_letter(text[position]) {
        position += 1
    }
    if position == start then {
        return ("", start)
    }
    return (text[from start until position], position)
}

function time_month_short_name(month: integer) -> string {
    if month == 1 then { return "Jan" }
    if month == 2 then { return "Feb" }
    if month == 3 then { return "Mar" }
    if month == 4 then { return "Apr" }
    if month == 5 then { return "May" }
    if month == 6 then { return "Jun" }
    if month == 7 then { return "Jul" }
    if month == 8 then { return "Aug" }
    if month == 9 then { return "Sep" }
    if month == 10 then { return "Oct" }
    if month == 11 then { return "Nov" }
    if month == 12 then { return "Dec" }
    return ""
}

function time_month_long_name(month: integer) -> string {
    if month == 1 then { return "January" }
    if month == 2 then { return "February" }
    if month == 3 then { return "March" }
    if month == 4 then { return "April" }
    if month == 5 then { return "May" }
    if month == 6 then { return "June" }
    if month == 7 then { return "July" }
    if month == 8 then { return "August" }
    if month == 9 then { return "September" }
    if month == 10 then { return "October" }
    if month == 11 then { return "November" }
    if month == 12 then { return "December" }
    return ""
}

function time_month_from_name(name: string) -> integer {
    let lower = time_ascii_lower(name)
    let mutable month = 1
    while month <= 12 {
        if lower == time_ascii_lower(time_month_short_name(month)) or lower == time_ascii_lower(time_month_long_name(month)) then {
            return month
        }
        month += 1
    }
    return -1
}

function time_weekday_short_name(dt: DateTime) -> string {
    let full = time_weekday_name(dt)
    return full[from 0 until 3]
}

function time_weekday_from_name(name: string) -> integer {
    let lower = time_ascii_lower(name)
    let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    let short_names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
    let mutable index = 0
    while index < 7 {
        if lower == names[index] or lower == short_names[index] then {
            return index
        }
        index += 1
    }
    return -1
}

function time_parse_zone_token(token: string) -> Option<integer> {
    let length = token.length()
    if length == 0 then { return Option.none }
    let first = token[0]
    if first == '+' or first == '-' then {
        let mutable sign = 1
        if first == '-' then { sign = -1 }
        let mutable digits = ""
        let mutable index = 1
        while index < length {
            let ch = token[index]
            let code = ch as integer
            if code >= 48 and code <= 57 then {
                digits = digits + token[from index until index + 1]
            } else if ch != ':' then {
                return Option.none
            }
            index += 1
        }
        if digits.length() != 4 and digits.length() != 6 then {
            return Option.none
        }
        let hours = time_parse_digits(digits, 0, 2)
        let minutes = time_parse_digits(digits, 2, 2)
        let mutable seconds = 0
        if digits.length() == 6 then {
            seconds = time_parse_digits(digits, 4, 2)
        }
        if hours < 0 or minutes < 0 or minutes > 59 or seconds < 0 or seconds > 59 then {
            return Option.none
        }
        if hours > 23 and not (hours == 24 and minutes == 0 and seconds == 0) then {
            return Option.none
        }
        return Option.some(value: sign * (hours * 3600 + minutes * 60 + seconds))
    }
    let upper = time_ascii_upper(token)
    if upper == "UT" or upper == "GMT" or upper == "UTC" or upper == "Z" then {
        return Option.some(value: 0)
    }
    if upper == "EST" then { return Option.some(value: -5 * 3600) }
    if upper == "EDT" then { return Option.some(value: -4 * 3600) }
    if upper == "CST" then { return Option.some(value: -6 * 3600) }
    if upper == "CDT" then { return Option.some(value: -5 * 3600) }
    if upper == "MST" then { return Option.some(value: -7 * 3600) }
    if upper == "MDT" then { return Option.some(value: -6 * 3600) }
    if upper == "PST" then { return Option.some(value: -8 * 3600) }
    if upper == "PDT" then { return Option.some(value: -7 * 3600) }
    if length == 1 and first != 'J' then {
        let code = upper[0] as integer
        if code >= 65 and code <= 73 then {
            return Option.some(value: (code - 64) * 3600)
        }
        if code >= 75 and code <= 77 then {
            return Option.some(value: (code - 65) * 3600)
        }
        if code >= 78 and code <= 89 then {
            return Option.some(value: -(code - 77) * 3600)
        }
    }
    return Option.none
}

// Formats a DateTime in RFC 2822 style (also accepted by RFC 1123 parsers):
// "Thu, 01 Jan 1970 00:00:00 +0000".  An offset with non-zero seconds appends
// an HHMMSS extension so the value still round-trips losslessly.
function time_format_rfc2822(dt: DateTime) -> string {
    let check = time_to_unix_seconds(dt)
    when check is {
        Result.error(problem: e) => { errors.panic(e.message) }
        Result.ok(value: ignored) => { }
    }
    let mutable out = time_weekday_short_name(dt)
    out = out + ", " + format.padded_integer(dt.day, 2, "0")
    out = out + " " + time_month_short_name(dt.month)
    out = out + " " + format.padded_integer(dt.year, 4, "0")
    out = out + " " + format.padded_integer(dt.hour, 2, "0")
    out = out + ":" + format.padded_integer(dt.minute, 2, "0")
    out = out + ":" + format.padded_integer(dt.second, 2, "0")
    let mutable magnitude = dt.offset_seconds
    let mutable sign = "+"
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / 3600
    let minutes = (magnitude % 3600) / 60
    let seconds = magnitude % 60
    out = out + " " + sign + format.padded_integer(hours, 2, "0") + format.padded_integer(minutes, 2, "0")
    if seconds != 0 then {
        out = out + format.padded_integer(seconds, 2, "0")
    }
    return out
}

function time_parse_rfc2822(text: string) -> Result<DateTime, Error> {
    let length = text.length()
    let mutable position = time_skip_spaces(text, 0)
    if position >= length then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: empty input"))
    }
    // Optional day-of-week prefix, e.g. "Thu, " or "Thursday, ".
    if time_is_letter(text[position]) then {
        let (word, after_word) = time_parse_alpha_token(text, position)
        let mutable padding = time_skip_spaces(text, after_word)
        if padding < length and text[padding] == ',' then {
            padding += 1
        }
        if time_weekday_from_name(word) < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_rfc2822: invalid weekday"))
        }
        position = time_skip_spaces(text, padding)
    }
    let (day, after_day) = time_parse_digit_run(text, position)
    if day < 0 or after_day - position > 2 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: expected day of month"))
    }
    position = time_require_space(text, after_day)
    if position < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: missing separator after day"))
    }
    let (month_word, after_month) = time_parse_alpha_token(text, position)
    let month = time_month_from_name(month_word)
    if month < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: invalid month name"))
    }
    position = time_require_space(text, after_month)
    if position < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: missing separator after month"))
    }
    let (raw_year, after_year) = time_parse_digit_run(text, position)
    let year_digits = after_year - position
    if raw_year < 0 or (year_digits != 2 and year_digits != 4) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: expected two- or four-digit year"))
    }
    let mutable year = raw_year
    if year_digits == 2 then {
        if raw_year >= 69 then {
            year = 1900 + raw_year
        } else {
            year = 2000 + raw_year
        }
    }
    position = time_require_space(text, after_year)
    if position < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: missing separator before time"))
    }
    let (hour, after_hour) = time_parse_digit_run(text, position)
    let hour_digits = after_hour - position
    if hour < 0 or hour_digits > 2 or after_hour >= length or text[after_hour] != ':' then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: expected HH:MM time"))
    }
    position = after_hour + 1
    let (minute, after_minute) = time_parse_digit_run(text, position)
    let minute_digits = after_minute - position
    if minute < 0 or minute_digits > 2 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: expected minutes"))
    }
    position = after_minute
    let mutable second = 0
    if position < length and text[position] == ':' then {
        position += 1
        let (value, after_second) = time_parse_digit_run(text, position)
        let second_digits = after_second - position
        if value < 0 or second_digits > 2 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_rfc2822: expected seconds"))
        }
        second = value
        position = after_second
    }
    position = time_require_space(text, position)
    if position < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: missing separator before zone"))
    }
    let zone_start = position
    while position < length and not time_is_space_char(text[position]) and text[position] != '(' {
        position += 1
    }
    let zone_token = text[from zone_start until position]
    let zone = time_parse_zone_token(zone_token)
    let mutable offset_seconds = 0
    when zone is {
        Option.some(value: value) => { offset_seconds = value }
        Option.none => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_rfc2822: invalid timezone"))
        }
    }
    position = time_skip_spaces(text, position)
    if position < length and text[position] == '(' then {
        let mutable closed = false
        while position < length {
            if text[position] == ')' then {
                closed = true
                position += 1
                break
            }
            position += 1
        }
        if not closed then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_rfc2822: unterminated comment"))
        }
        position = time_skip_spaces(text, position)
    }
    if position != length then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_rfc2822: trailing characters"))
    }
    if not time_valid_date(year, month, day) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.parse_rfc2822: invalid calendar date"))
    }
    if not time_valid_time(hour, minute, second, 0) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.parse_rfc2822: clock time is out of range"))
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

function time_parse_rfc1123(text: string) -> Result<DateTime, Error> {
    return time_parse_rfc2822(text)
}

function time_to_rfc3339(dt: DateTime) -> string {
    return time_to_iso8601(dt)
}

// Strict RFC 3339 wrapper around time_parse_iso8601: rejects the extended
// +/-24:00 offset accepted by the general ISO-8601 parser.
function time_parse_rfc3339(text: string) -> Result<DateTime, Error> {
    let parsed = time_parse_iso8601(text)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: dt) => {
            let mutable magnitude = dt.offset_seconds
            if magnitude < 0 then { magnitude = -magnitude }
            if magnitude > 86399 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_rfc3339: timezone offset is out of range"))
            }
            return Result.ok(value: dt)
        }
    }
}

function time_floor_mod(a: integer, b: integer) -> integer {
    let r = a % b
    if r < 0 then {
        return r + b
    }
    return r
}

function time_days_from_epoch(dt: DateTime) -> integer {
    return time_days_from_civil(dt.year, dt.month, dt.day)
}

function time_weekday(dt: DateTime) -> integer {
    let days = time_days_from_civil(dt.year, dt.month, dt.day)
    return time_floor_mod(days + 4, 7)
}

function time_weekday_name(dt: DateTime) -> string {
    let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    return names[time_weekday(dt)]
}

function time_day_of_year(dt: DateTime) -> integer {
    let start = time_days_from_civil(dt.year, 1, 1)
    let current = time_days_from_civil(dt.year, dt.month, dt.day)
    return current - start + 1
}

function time_date_valid(dt: DateTime) -> boolean {
    if not time_valid_date(dt.year, dt.month, dt.day) then {
        return false
    }
    return time_valid_time(dt.hour, dt.minute, dt.second, dt.nanosecond)
}

function time_datetime_to_unix_nanoseconds(dt: DateTime) -> Result<integer, Error> {
    let seconds = time_to_unix_seconds(dt)
    when seconds is {
        Result.ok(value: total) => {
            let base = time_checked_mul(total, 1000000000)
            when base is {
                Option.some(value: base_ns) => {
                    let combined = time_checked_add(base_ns, dt.nanosecond)
                    when combined is {
                        Option.some(value: nanos) => {
                            return Result.ok(value: nanos)
                        }
                        Option.none => {
                            return Result.error(problem: errors.new(
                                kind: ErrorKind.out_of_range,
                                message: "time: unix nanoseconds are out of range"))
                        }
                    }
                }
                Option.none => {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.out_of_range,
                        message: "time: unix nanoseconds are out of range"))
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function time_datetime_compare(a: DateTime, b: DateTime) -> Result<integer, Error> {
    let left = time_datetime_to_unix_nanoseconds(a)
    when left is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: left_ns) => {
            let right = time_datetime_to_unix_nanoseconds(b)
            when right is {
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
                Result.ok(value: right_ns) => {
                    if left_ns < right_ns then {
                        return Result.ok(value: -1)
                    }
                    if left_ns > right_ns then {
                        return Result.ok(value: 1)
                    }
                    return Result.ok(value: 0)
                }
            }
        }
    }
}

function time_datetime_add_duration(dt: DateTime, duration: Duration) -> Result<DateTime, Error> {
    let total_ns = time_datetime_to_unix_nanoseconds(dt)
    when total_ns is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: base_ns) => {
            let combined = time_checked_add(base_ns, duration.nanoseconds)
            when combined is {
                Option.some(value: next_ns) => {
                    let next_seconds = time_floor_div(next_ns, 1000000000)
                    let next_nanosecond = next_ns - next_seconds * 1000000000
                    return time_from_unix_seconds(next_seconds, next_nanosecond, dt.offset_seconds)
                }
                Option.none => {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.out_of_range,
                        message: "time.datetime_add_duration: result is out of range"))
                }
            }
        }
    }
}

function time_datetime_add_days(dt: DateTime, days: integer) -> Result<DateTime, Error> {
    let nanos = time_checked_mul(days, 86400000000000)
    when nanos is {
        Option.some(value: value) => {
            return time_datetime_add_duration(dt, Duration(nanoseconds: value))
        }
        Option.none => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.out_of_range,
                message: "time.datetime_add_days: day count is out of range"))
        }
    }
}

function time_datetime_to_offset(dt: DateTime, offset_seconds: integer) -> Result<DateTime, Error> {
    let base = time_to_unix_seconds(dt)
    when base is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: seconds) => {
            if offset_seconds < -86400 or offset_seconds > 86400 then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.to_offset: offset is out of range"))
            }
            return time_from_unix_seconds(seconds, dt.nanosecond, offset_seconds)
        }
    }
}

function time_format_date(dt: DateTime) -> string {
    let mutable out = format.padded_integer(dt.year, 4, "0")
    out = out + "-" + format.padded_integer(dt.month, 2, "0")
    out = out + "-" + format.padded_integer(dt.day, 2, "0")
    return out
}

function time_format_clock(dt: DateTime) -> string {
    let mutable out = format.padded_integer(dt.hour, 2, "0")
    out = out + ":" + format.padded_integer(dt.minute, 2, "0")
    out = out + ":" + format.padded_integer(dt.second, 2, "0")
    return out
}

// Total whole microseconds in a duration (truncated toward zero).
function time_duration_microseconds(duration: Duration) -> integer {
    return duration.nanoseconds / 1000
}

// Total whole minutes in a duration (truncated toward zero).
function time_duration_total_minutes(duration: Duration) -> integer {
    return duration.nanoseconds / 60000000000
}

// Total whole hours in a duration (truncated toward zero).
function time_duration_total_hours(duration: Duration) -> integer {
    return duration.nanoseconds / 3600000000000
}

// Rounds a duration to the nearest multiple of unit, with halfway values
// rounded away from zero.  A non-positive unit returns the duration unchanged.
function time_duration_round(duration: Duration, unit: Duration) -> Duration {
    let step = unit.nanoseconds
    if step <= 0 then {
        return duration
    }
    let value = duration.nanoseconds
    let quotient = value / step
    let remainder = value % step
    let mutable magnitude = remainder
    if magnitude < 0 then {
        magnitude = -magnitude
    }
    let mutable rounded = quotient
    if magnitude * 2 >= step then {
        if value >= 0 then {
            rounded += 1
        } else {
            rounded -= 1
        }
    }
    return Duration(nanoseconds: rounded * step)
}

// Truncates a duration toward zero to a multiple of unit.  A non-positive
// unit returns the duration unchanged.
function time_duration_truncate(duration: Duration, unit: Duration) -> Duration {
    let step = unit.nanoseconds
    if step <= 0 then {
        return duration
    }
    let quotient = duration.nanoseconds / step
    return Duration(nanoseconds: quotient * step)
}

function time_datetime_to_unix_milliseconds(dt: DateTime) -> Result<integer, Error> {
    let nanoseconds = time_datetime_to_unix_nanoseconds(dt)
    when nanoseconds is {
        Result.ok(value: value) => {
            return Result.ok(value: value / 1000000)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function time_datetime_to_unix_microseconds(dt: DateTime) -> Result<integer, Error> {
    let nanoseconds = time_datetime_to_unix_nanoseconds(dt)
    when nanoseconds is {
        Result.ok(value: value) => {
            return Result.ok(value: value / 1000)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

// Returns a - b as a Duration, or an error when either DateTime is invalid.
function time_datetime_subtract(a: DateTime, b: DateTime) -> Result<Duration, Error> {
    let left = time_datetime_to_unix_nanoseconds(a)
    when left is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: left_value) => {
            let right = time_datetime_to_unix_nanoseconds(b)
            when right is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: right_value) => {
                    let diff = time_checked_sub(left_value, right_value)
                    when diff is {
                        Option.some(value: value) => {
                            return Result.ok(value: Duration(nanoseconds: value))
                        }
                        Option.none => {
                            return Result.error(problem: errors.new(
                                kind: ErrorKind.out_of_range,
                                message: "time: datetime difference is out of range"))
                        }
                    }
                }
            }
        }
    }
}

// Returns whether the two DateTimes represent the same instant.
function time_datetime_equal(a: DateTime, b: DateTime) -> boolean {
    let comparison = time_datetime_subtract(a, b)
    when comparison is {
        Result.ok(value: duration) => { return duration.nanoseconds == 0 }
        Result.error(problem: e) => { return false }
    }
}

// Returns whether a occurs strictly before b.
function time_datetime_before(a: DateTime, b: DateTime) -> boolean {
    let comparison = time_datetime_subtract(a, b)
    when comparison is {
        Result.ok(value: duration) => { return duration.nanoseconds < 0 }
        Result.error(problem: e) => { return false }
    }
}

// Returns whether a occurs strictly after b.
function time_datetime_after(a: DateTime, b: DateTime) -> boolean {
    let comparison = time_datetime_subtract(a, b)
    when comparison is {
        Result.ok(value: duration) => { return duration.nanoseconds > 0 }
        Result.error(problem: e) => { return false }
    }
}

// Parses a Go-style duration string such as "300ms", "-1.5h" or "2h45m".
// Supported units are ns, us, ms, s, m and h.  The bare string "0" (with an
// optional sign) is accepted as the zero duration.  Fractional nanoseconds
// are truncated toward zero.
function time_parse_duration(text: string) -> Result<Duration, Error> {
    let length = text.length()
    if length == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_duration: empty duration string"))
    }
    let mutable position = 0
    let mutable negative = false
    if text[0] == '-' or text[0] == '+' then {
        if text[0] == '-' then {
            negative = true
        }
        position = 1
    }
    if position >= length then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time.parse_duration: missing duration value"))
    }
    if position + 1 == length and text[position] == '0' then {
        return Result.ok(value: Duration(nanoseconds: 0))
    }
    let mutable total = 0
    while position < length {
        let mutable has_digits = false
        let mutable whole_neg = 0
        let mutable whole_overflow = false
        while position < length {
            let code = text[position] as integer
            if code < 48 or code > 57 then {
                break
            }
            let digit = code - 48
            if not whole_overflow then {
                if whole_neg < limits.INTEGER_MIN / 10 or (whole_neg == limits.INTEGER_MIN / 10 and digit > 8) then {
                    whole_overflow = true
                } else {
                    whole_neg = whole_neg * 10 - digit
                }
            }
            has_digits = true
            position += 1
        }
        let mutable fraction = 0
        let mutable fraction_digits = 0
        if position < length and text[position] == '.' then {
            position += 1
            while position < length {
                let code = text[position] as integer
                if code < 48 or code > 57 then {
                    break
                }
                if fraction_digits < 12 then {
                    fraction = fraction * 10 + (code - 48)
                    fraction_digits += 1
                }
                has_digits = true
                position += 1
            }
        }
        if not has_digits then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_duration: invalid duration value"))
        }
        let mutable unit_ns = 0
        let mutable unit_length = 0
        if position < length then {
            let first = text[position]
            if position + 1 < length and first == 'n' and text[position + 1] == 's' then {
                unit_ns = 1
                unit_length = 2
            } else if position + 1 < length and first == 'u' and text[position + 1] == 's' then {
                unit_ns = 1000
                unit_length = 2
            } else if position + 1 < length and (first as integer) == 181 and text[position + 1] == 's' then {
                unit_ns = 1000
                unit_length = 2
            } else if position + 1 < length and (first as integer) == 956 and text[position + 1] == 's' then {
                unit_ns = 1000
                unit_length = 2
            } else if position + 1 < length and first == 'm' and text[position + 1] == 's' then {
                unit_ns = 1000000
                unit_length = 2
            } else if first == 's' then {
                unit_ns = 1000000000
                unit_length = 1
            } else if first == 'm' then {
                unit_ns = 60000000000
                unit_length = 1
            } else if first == 'h' then {
                unit_ns = 3600000000000
                unit_length = 1
            }
        }
        if unit_length == 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time.parse_duration: missing or unknown unit"))
        }
        position += unit_length
        let mutable fraction_ns = 0
        if fraction_digits > 0 then {
            let mutable scale = 1
            let mutable scale_step = 0
            while scale_step < fraction_digits {
                scale = scale * 10
                scale_step += 1
            }
            let mutable reduced_unit = unit_ns
            while scale > 1 and reduced_unit % 10 == 0 {
                reduced_unit = reduced_unit / 10
                scale = scale / 10
            }
            if fraction != 0 and reduced_unit > limits.INTEGER_MAX / fraction then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            fraction_ns = (fraction * reduced_unit) / scale
        }
        if negative then {
            if whole_overflow then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            if whole_neg < limits.INTEGER_MIN / unit_ns then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            let whole_ns = whole_neg * unit_ns
            if whole_ns < limits.INTEGER_MIN + fraction_ns then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            let component = whole_ns - fraction_ns
            if total < limits.INTEGER_MIN - component then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            total = total + component
        } else {
            if whole_overflow or whole_neg == limits.INTEGER_MIN then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            let whole = -whole_neg
            if whole > limits.INTEGER_MAX / unit_ns then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            let whole_ns = whole * unit_ns
            if whole_ns > limits.INTEGER_MAX - fraction_ns then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            let component = whole_ns + fraction_ns
            if total > limits.INTEGER_MAX - component then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "time.parse_duration: duration is out of range"))
            }
            total = total + component
        }
    }
    return Result.ok(value: Duration(nanoseconds: total))
}

function time_format_duration_fraction(value: integer, precision: integer) -> (integer, string) {
    let mutable scale = 1
    let mutable index = 0
    while index < precision {
        scale = scale * 10
        index += 1
    }
    let whole = value / scale
    let fraction = value % scale
    if fraction == 0 then {
        return (whole, "")
    }
    let digits = format.padded_integer(fraction, precision, "0")
    let mutable end = digits.length()
    while end > 0 and digits[end - 1] == '0' {
        end -= 1
    }
    return (whole, "." + digits[from 0 until end])
}

// Formats a duration in a human-readable Go-like form, for example "1.5s",
// "300ms", "2h45m0s" or "-1h30m0s".  Sub-second values use "ns", "us" or
// "ms"; microsecond output is ASCII "us" rather than the Unicode micro sign.
function time_duration_string(duration: Duration) -> string {
    let nanoseconds = duration.nanoseconds
    if nanoseconds == 0 then {
        return "0s"
    }
    if nanoseconds == limits.INTEGER_MIN then {
        return "-2562047h47m16.854775808s"
    }
    let negative = nanoseconds < 0
    let mutable magnitude = nanoseconds
    if negative then {
        magnitude = -magnitude
    }
    let mutable out = ""
    if magnitude < 1000000000 then {
        if magnitude < 1000 then {
            out = format.integer(magnitude) + "ns"
        } else if magnitude < 1000000 then {
            let (whole, fraction_text) = time_format_duration_fraction(magnitude, 3)
            out = format.integer(whole) + fraction_text + "us"
        } else {
            let (whole, fraction_text) = time_format_duration_fraction(magnitude, 6)
            out = format.integer(whole) + fraction_text + "ms"
        }
    } else {
        let (seconds, fraction_text) = time_format_duration_fraction(magnitude, 9)
        let seconds_part = seconds % 60
        let minutes_total = seconds / 60
        let seconds_text = format.integer(seconds_part) + fraction_text + "s"
        if minutes_total == 0 then {
            out = seconds_text
        } else if minutes_total < 60 then {
            out = format.integer(minutes_total) + "m" + seconds_text
        } else {
            let hours = minutes_total / 60
            let minutes = minutes_total % 60
            out = format.integer(hours) + "h" + format.integer(minutes) + "m" + seconds_text
        }
    }
    if negative then {
        out = "-" + out
    }
    return out
}

// Builds a civil DateTime from calendar and clock fields after validation.
// The offset is limited to the same range accepted by time_to_unix_seconds.
function time_date(year: integer, month: integer, day: integer, hour: integer = 0, minute: integer = 0, second: integer = 0, nanosecond: integer = 0, offset_seconds: integer = 0) -> Result<DateTime, Error> {
    if not time_valid_date(year, month, day) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.date: invalid calendar date"))
    }
    if not time_valid_time(hour, minute, second, nanosecond) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.date: invalid clock time"))
    }
    if offset_seconds < -86400 or offset_seconds > 86400 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: "time.date: offset is out of range"))
    }
    return Result.ok(value: DateTime(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: nanosecond,
        offset_seconds: offset_seconds))
}

// Converts milliseconds since the Unix epoch to a UTC DateTime, flooring
// negative timestamps to the preceding second.
function time_unix_milliseconds(milliseconds: integer) -> Result<DateTime, Error> {
    let seconds = time_floor_div(milliseconds, 1000)
    let nanosecond = time_floor_mod(milliseconds, 1000) * 1000000
    return time_from_unix_seconds(seconds, nanosecond, 0)
}

// Converts microseconds since the Unix epoch to a UTC DateTime, flooring
// negative timestamps to the preceding second.
function time_unix_microseconds(microseconds: integer) -> Result<DateTime, Error> {
    let seconds = time_floor_div(microseconds, 1000000)
    let nanosecond = time_floor_mod(microseconds, 1000000) * 1000
    return time_from_unix_seconds(seconds, nanosecond, 0)
}

// Returns the duration remaining until target (target - now) using the
// monotonic clock.  The result is negative when target is in the past.
function time_until(target: Instant) -> Duration {
    let now = time_monotonic()
    return Duration(nanoseconds: target.nanoseconds - now.nanoseconds)
}
