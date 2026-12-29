// X stage1 runtime-core pure-X time/calendar helpers (module stage1_xrt_time)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, pure-X prototype of the
// pure computation parts of the `_runtime_time_*` family for a future
// X-implemented runtime.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_time_smoke.x`.
//
// Design constraints:
//   - Pure X source only, zero third-party dependencies.  The only import is
//     the sibling prototype `stage1_xrt` for the shared `Stage1XrtError` type,
//     the growable byte buffer used by formatting, and `i64_to_string`.
//     No `_runtime_time_*` or other `_runtime_*` primitives are called here.
//   - Deterministic and locale-independent: no locale, hash-map ordering,
//     time-zone database, or host clock dependency.  All failures return
//     `Result.error` with a deterministic `Stage1XrtError.message`; integer
//     overflow is checked and reported instead of panicking.
//   - No OS clock, sleep, or time-zone syscalls are performed.  Actual
//     monotonic/wall readings, sleeping, and local offsets require runtime
//     syscalls; see the clock interface below for the documented future
//     runtime hook.
//
// Public API (qualified as stage1_xrt_time.<name>):
//
//   Exported constants:
//     NS_PER_SECOND = 1000000000
//     SECONDS_PER_MINUTE = 60
//     SECONDS_PER_HOUR = 3600
//     SECONDS_PER_DAY = 86400
//     EPOCH_YEAR = 1970
//     MIN_YEAR = 1                       // supported proleptic Gregorian year
//     MAX_YEAR = 9999                    // supported proleptic Gregorian year
//     NS_MIN_YEAR = 1677                 // first year reachable by int64 ns
//     NS_MAX_YEAR = 2262                 // last year reachable by int64 ns
//     MAX_OFFSET_SECONDS = 86400         // local offset magnitude bound
//     MAX_NANOSECOND = 999999999
//     MIN_DAYS = -719162                 // 0001-01-01 days since 1970-01-01
//     MAX_DAYS = 2932896                 // 9999-12-31 days since 1970-01-01
//     INT64_MAX = 9223372036854775807
//     INT64_MIN = -9223372036854775807 - 1
//
//   Records:
//     Stage1XrtTimeParts {
//       year: integer,            // 1..9999 (ns conversions: 1677..2262)
//       month: integer,           // 1..12
//       day: integer,             // 1..days_in_month(year, month)
//       hour: integer,            // 0..23
//       minute: integer,          // 0..59
//       second: integer,          // 0..59 (leap seconds are not represented)
//       nanosecond: integer,      // 0..999999999
//       weekday: integer,         // 0 = Sunday .. 6 = Saturday
//       yearday: integer,         // 1..366
//       offset_seconds: integer,  // 0 for UTC; local offset east of UTC
//       is_dst: boolean,          // always false (no time-zone database)
//     }
//     Stage1XrtTimeClock {
//       wall_ns: function() -> integer,
//       monotonic_ns: function() -> integer,
//       sleep_ns: function(integer) -> unit,
//       local_offset_seconds: function(integer) -> integer,
//     }
//
//   Calendar primitives (proleptic Gregorian, no leap seconds):
//     is_leap_year(year) -> boolean
//     days_in_month(year, month) -> integer        // 0 for invalid month
//     valid_date(year, month, day) -> boolean      // year 1..9999, month 1..12
//     valid_time(hour, minute, second, nanosecond) -> boolean
//     days_from_civil(year, month, day) -> Result<integer, Stage1XrtError>
//     civil_from_days(days) -> Result<(integer, integer, integer), Stage1XrtError>
//     parts_from_civil(year, month, day, hour = 0, minute = 0, second = 0,
//                      nanosecond = 0, offset_seconds = 0)
//       -> Result<Stage1XrtTimeParts, Stage1XrtError>
//
//   Conversions (signed 64-bit Unix epoch nanoseconds; pre-1970 supported):
//     utc_parts_from_ns(ns) -> Stage1XrtTimeParts
//       // total over every signed 64-bit ns value (years 1677..2262)
//     local_parts_from_ns(ns, offset_seconds)
//       -> Result<Stage1XrtTimeParts, Stage1XrtError>
//       // local civil time = UTC + offset_seconds; offset must be -86400..86400
//     utc_parts_from_seconds(seconds) -> Result<Stage1XrtTimeParts, Stage1XrtError>
//       // supports years 1..9999; nanosecond = 0
//     local_parts_from_seconds(seconds, offset_seconds)
//       -> Result<Stage1XrtTimeParts, Stage1XrtError>
//       // supports years 1..9999; nanosecond = 0
//     ns_from_utc_parts(parts) -> Result<integer, Stage1XrtError>
//       // interprets civil fields as UTC; requires offset_seconds == 0;
//       // derived weekday/yearday/is_dst are ignored; errors when the
//       // resulting nanoseconds do not fit signed 64-bit
//     ns_from_local_parts(parts) -> Result<integer, Stage1XrtError>
//       // interprets civil fields as local time at parts.offset_seconds;
//       // derived weekday/yearday/is_dst are ignored
//
//   Runtime tuple-shape adapters (7-tuples matching the runtime builtins):
//     runtime_utc_parts(seconds)
//       -> Result<(integer, integer, integer, integer, integer, integer, integer), Stage1XrtError>
//       // (year, month, day, hour, minute, second, 0)
//     runtime_local_parts(seconds, offset_seconds)
//       -> Result<(integer, integer, integer, integer, integer, integer, integer), Stage1XrtError>
//       // (year, month, day, hour, minute, second, offset_seconds)
//
//   Clock/sleep abstraction (pure; no OS calls):
//     monotonic_delta_ns(start, end) -> Result<integer, Stage1XrtError>
//       // checked end - start; negative when end < start
//     sleep_ns_valid(ns) -> boolean                // ns >= 0; never sleeps
//     clock_now_utc(clock) -> Stage1XrtTimeParts   // calls clock.wall_ns()
//     clock_now_local(clock) -> Result<Stage1XrtTimeParts, Stage1XrtError>
//       // calls clock.wall_ns() and clock.local_offset_seconds(utc_seconds)
//     clock_monotonic_ns(clock) -> integer         // calls clock.monotonic_ns()
//     clock_monotonic_delta_ns(clock, start) -> Result<integer, Stage1XrtError>
//       // reads clock.monotonic_ns() and computes checked end - start
//     clock_sleep_ns(clock, ns) -> Result<unit, Stage1XrtError>
//       // validates ns >= 0, then calls clock.sleep_ns(ns) when ns > 0
//
//   Formatting (matches stdlib time.to_iso8601 / time.to_rfc3339 shape):
//     format_offset(offset_seconds) -> Result<string, Stage1XrtError>
//       // "Z" for 0, else "+HH:MM" or "-HH:MM" (":SS" appended when nonzero)
//     format_date(parts) -> Result<string, Stage1XrtError>       // YYYY-MM-DD
//     format_time(parts) -> Result<string, Stage1XrtError>       // HH:MM:SS
//     format_time_nanos(parts) -> Result<string, Stage1XrtError>
//       // HH:MM:SS, plus "." + 9 digits when nanosecond != 0
//     format_rfc3339(parts) -> Result<string, Stage1XrtError>
//       // YYYY-MM-DDTHH:MM:SS[.fffffffff](Z|+HH:MM[:SS]|-HH:MM[:SS])
//     format_iso8601(parts) -> Result<string, Stage1XrtError>    // alias
//
// Mapping of runtime builtins to pure-X counterparts (all wired through the pure-X runtime assembly, Round 3):
//
//   _runtime_time_monotonic_ns()
//     Runtime semantics: signed 64-bit nanoseconds from an unspecified
//     monotonic clock origin (Windows QueryPerformanceCounter scaled to ns;
//     POSIX CLOCK_MONOTONIC); unaffected by wall-clock adjustments.
//     Pure-X counterpart: monotonic_delta_ns(start, end) for checked
//     differences; clock_monotonic_ns(clock) / clock_monotonic_delta_ns(...)
//     for caller-supplied readings.  Reading the real clock requires a runtime
//     syscall and is NOT implemented here.
//
//   _runtime_time_wall_ns()
//     Runtime semantics: signed 64-bit nanoseconds since 1970-01-01T00:00:00Z
//     (Windows FILETIME minus the 1601-to-1970 offset; POSIX CLOCK_REALTIME);
//     negative before 1970.  Runtime does not range-check the conversion.
//     Pure-X counterpart: utc_parts_from_ns(ns), local_parts_from_ns(ns, off),
//     formatting helpers, and clock_now_utc/clock_now_local with a caller
//     callback.  Reading the real clock requires a runtime syscall and is NOT
//     implemented here.
//
//   _runtime_time_sleep_ns(ns)
//     Runtime semantics: ns < 0 panics ("time.sleep: duration must not be
//     negative"); 0 is a no-op; positive sleeps (Windows rounds up to
//     milliseconds; POSIX nanosleep retries EINTR).  Pure-X counterpart:
//     sleep_ns_valid(ns) validation and clock_sleep_ns(clock, ns), which
//     invokes the caller-supplied sleep callback.  Actual sleeping requires a
//     runtime syscall and is NOT implemented here; no fake sleep is performed.
//
//   _runtime_time_utc_parts(sec)
//     Runtime semantics: Unix seconds (not nanoseconds) -> 7-tuple
//     (year, month 1..12, day 1..31, hour, minute, second, offset = 0) using
//     gmtime; no leap seconds; host time_t range.
//     Pure-X counterpart: utc_parts_from_seconds(sec) for the full record or
//     runtime_utc_parts(sec) for the same 7-tuple shape.  For nanosecond
//     inputs use utc_parts_from_ns(ns) within the int64 ns range.  Our
//     calendar range is documented as years 1..9999 (proleptic Gregorian).
//
//   _runtime_time_local_parts(sec)
//     Runtime semantics: Unix seconds -> 7-tuple with the host OS local-time
//     offset in seconds (including daylight saving via the host time-zone
//     database); offset is east of UTC (UTC+8 => +28800).
//     Pure-X counterpart: local_parts_from_seconds(sec, offset_seconds) /
//     runtime_local_parts(sec, offset_seconds) or
//     local_parts_from_ns(ns, offset_seconds).  There is NO time-zone database
//     or DST inference here: the caller supplies one fixed offset in seconds
//     for the instant (-86400..86400).  is_dst is always false.  A future
//     runtime can supply offsets via Stage1XrtTimeClock.local_offset_seconds.
//
// Calendar range and bounds:
//   - The proleptic Gregorian calendar is used for civil years 1..9999 with
//     standard leap-year rules (divisible by 4, except centuries not divisible
//     by 400: 2000 and 2400 are leap; 1900 and 2100 are not).
//   - Leap seconds are not represented: second is 0..59, minute 0..59,
//     hour 0..23, nanosecond 0..999999999.
//   - Weekday is 0 = Sunday .. 6 = Saturday (1970-01-01 is Thursday, 4).
//     Yearday is 1..366.
//   - Signed 64-bit nanoseconds span 1677-09-21T00:12:43.145224192Z
//     (INT64_MIN) through 2262-04-11T23:47:16.854775807Z (INT64_MAX), about
//     292 years.  utc_parts_from_ns is total over that entire range.
//   - utc_parts_from_seconds / local_parts_from_seconds cover the wider civil
//     range 0001-01-01T00:00:00 through 9999-12-31T23:59:59, and return
//     Result.error outside it.
//   - ns_from_utc_parts / ns_from_local_parts validate civil fields (years
//     1..9999) and then return "unix nanoseconds out of range" when the result
//     does not fit signed 64-bit (for example year 1, year 9999, or
//     1677-09-21T00:12:43.145224191Z).
//   - Local offsets are bounded to -86400..86400 seconds inclusive.  The local
//     civil result of local_parts_from_seconds must remain in years 1..9999.
//   - All internal arithmetic avoids signed overflow for every int64 input;
//     checked operations return Result.error instead of panicking.
//
// Explicit limitations:
//   - No OS clock, monotonic counter, sleep, time-zone database, or DST
//     handling.  Stage1XrtTimeClock is only a dependency-injection interface;
//     callers/future runtime supply the callbacks.
//   - No ISO-8601/RFC3339 parsing in this prototype (formatting only).
//   - No RFC 2822 / locale month or weekday names / strftime layouts.
//   - Offsets of +/-86400 seconds format as +/-24:00 (ISO-8601 style); strict
//     RFC 3339 requires offsets within +/-23:59:59.
//   - No sub-nanosecond precision, no leap-second table, no calendar systems
//     other than proleptic Gregorian.
//   - Formatting uses the list-backed stage1_xrt buffer; it is intended for
//     short date/time strings and is single-threaded.

module stage1_xrt_time

import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_TIME_NS_PER_SECOND = 1000000000
constant STAGE1_XRT_TIME_SECONDS_PER_MINUTE = 60
constant STAGE1_XRT_TIME_SECONDS_PER_HOUR = 3600
constant STAGE1_XRT_TIME_SECONDS_PER_DAY = 86400
constant STAGE1_XRT_TIME_EPOCH_YEAR = 1970
constant STAGE1_XRT_TIME_MIN_YEAR = 1
constant STAGE1_XRT_TIME_MAX_YEAR = 9999
constant STAGE1_XRT_TIME_NS_MIN_YEAR = 1677
constant STAGE1_XRT_TIME_NS_MAX_YEAR = 2262
constant STAGE1_XRT_TIME_MAX_OFFSET_SECONDS = 86400
constant STAGE1_XRT_TIME_MAX_NANOSECOND = 999999999
// Days since 1970-01-01 for 0001-01-01 and 9999-12-31 (proleptic Gregorian).
constant STAGE1_XRT_TIME_MIN_DAYS = -719162
constant STAGE1_XRT_TIME_MAX_DAYS = 2932896
constant STAGE1_XRT_TIME_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_TIME_INT64_MIN = -9223372036854775807 - 1

// ---------------------------------------------------------------- types

record Stage1XrtTimeParts {
    year: integer,
    month: integer,
    day: integer,
    hour: integer,
    minute: integer,
    second: integer,
    nanosecond: integer,
    weekday: integer,
    yearday: integer,
    offset_seconds: integer,
    is_dst: boolean,
}

// Dependency-injection interface for a future runtime clock.  This module
// never creates an OS clock; callers supply callbacks backed by real runtime
// syscalls (or deterministic fakes in tests).
record Stage1XrtTimeClock {
    wall_ns: function() -> integer,
    monotonic_ns: function() -> integer,
    sleep_ns: function(integer) -> unit,
    local_offset_seconds: function(integer) -> integer,
}

// ---------------------------------------------------------------- internal arithmetic

function stage1_xrt_time_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: message)
}

function stage1_xrt_time_internal_checked_add(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a > STAGE1_XRT_TIME_INT64_MAX - b then {
        return Option.none
    }
    if b < 0 and a < STAGE1_XRT_TIME_INT64_MIN - b then {
        return Option.none
    }
    return Option.some(value: a + b)
}

function stage1_xrt_time_internal_checked_sub(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a < STAGE1_XRT_TIME_INT64_MIN + b then {
        return Option.none
    }
    if b < 0 and a > STAGE1_XRT_TIME_INT64_MAX + b then {
        return Option.none
    }
    return Option.some(value: a - b)
}

function stage1_xrt_time_internal_checked_mul(a: integer, b: integer) -> Option<integer> {
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if a == -1 and b == STAGE1_XRT_TIME_INT64_MIN then {
        return Option.none
    }
    if b == -1 and a == STAGE1_XRT_TIME_INT64_MIN then {
        return Option.none
    }
    if a > 0 then {
        if b > 0 then {
            if a > STAGE1_XRT_TIME_INT64_MAX / b then {
                return Option.none
            }
        } else {
            if b < STAGE1_XRT_TIME_INT64_MIN / a then {
                return Option.none
            }
        }
    } else {
        if b > 0 then {
            if a < STAGE1_XRT_TIME_INT64_MIN / b then {
                return Option.none
            }
        } else {
            if a < STAGE1_XRT_TIME_INT64_MAX / b then {
                return Option.none
            }
        }
    }
    return Option.some(value: a * b)
}

// Floor division/modulo for a positive divisor.  X `/` and `%` truncate
// toward zero, so negative values need an adjustment.
function stage1_xrt_time_internal_floor_div(a: integer, b: integer) -> integer {
    let q = a / b
    let r = a % b
    if r < 0 then {
        return q - 1
    }
    return q
}

function stage1_xrt_time_internal_floor_mod(a: integer, b: integer) -> integer {
    let r = a % b
    if r < 0 then {
        return r + b
    }
    return r
}

// Splits Unix epoch nanoseconds into floor seconds and 0..999999999 nanos.
// Uses division/remainder only, so INT64_MIN does not overflow.
function stage1_xrt_time_internal_split_unix_ns(ns: integer) -> (integer, integer) {
    let q = ns / STAGE1_XRT_TIME_NS_PER_SECOND
    let r = ns % STAGE1_XRT_TIME_NS_PER_SECOND
    let mutable seconds = q
    let mutable nanosecond = r
    if r < 0 then {
        seconds = q - 1
        nanosecond = r + STAGE1_XRT_TIME_NS_PER_SECOND
    }
    return (seconds, nanosecond)
}

// Splits Unix seconds into floor days and 0..86399 second-of-day without
// multiplying (safe for every int64 input).
function stage1_xrt_time_internal_split_seconds(seconds: integer) -> (integer, integer) {
    let q = seconds / STAGE1_XRT_TIME_SECONDS_PER_DAY
    let r = seconds % STAGE1_XRT_TIME_SECONDS_PER_DAY
    let mutable days = q
    let mutable second_of_day = r
    if r < 0 then {
        days = q - 1
        second_of_day = r + STAGE1_XRT_TIME_SECONDS_PER_DAY
    }
    return (days, second_of_day)
}

// ---------------------------------------------------------------- internal calendar math

function stage1_xrt_time_internal_days_from_civil(year: integer, month: integer, day: integer) -> integer {
    let mutable y = year
    if month <= 2 then {
        y -= 1
    }
    let era = stage1_xrt_time_internal_floor_div(y, 400)
    let yoe = y - era * 400
    let mutable mp = month + 9
    if month > 2 then {
        mp = month - 3
    }
    let doy = (153 * mp + 2) / 5 + day - 1
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
}

function stage1_xrt_time_internal_civil_from_days(days: integer) -> (integer, integer, integer) {
    let z = days + 719468
    let era = stage1_xrt_time_internal_floor_div(z, 146097)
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

// Builds a parts record from validated day count and 0..86399 second-of-day.
// Callers guarantee days in [MIN_DAYS, MAX_DAYS].
function stage1_xrt_time_internal_parts_from_days(days: integer, second_of_day: integer, nanosecond: integer, offset_seconds: integer) -> Stage1XrtTimeParts {
    let (year, month, day) = stage1_xrt_time_internal_civil_from_days(days)
    let hour = second_of_day / STAGE1_XRT_TIME_SECONDS_PER_HOUR
    let minute = (second_of_day % STAGE1_XRT_TIME_SECONDS_PER_HOUR) / STAGE1_XRT_TIME_SECONDS_PER_MINUTE
    let second = second_of_day % STAGE1_XRT_TIME_SECONDS_PER_MINUTE
    let weekday = stage1_xrt_time_internal_floor_mod(days + 4, 7)
    let year_start_days = stage1_xrt_time_internal_days_from_civil(year, 1, 1)
    let yearday = days - year_start_days + 1
    return Stage1XrtTimeParts(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
        nanosecond: nanosecond,
        weekday: weekday,
        yearday: yearday,
        offset_seconds: offset_seconds,
        is_dst: false)
}

// ---------------------------------------------------------------- validation

function stage1_xrt_time_internal_validate_date(year: integer, month: integer, day: integer) -> Option<Stage1XrtError> {
    if year < STAGE1_XRT_TIME_MIN_YEAR or year > STAGE1_XRT_TIME_MAX_YEAR then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: year out of range 1..9999: " + stage1_xrt.i64_to_string(year)))
    }
    if month < 1 or month > 12 then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: month out of range 1..12: " + stage1_xrt.i64_to_string(month)))
    }
    let limit = stage1_xrt_time_days_in_month(year, month)
    if day < 1 or day > limit then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: day out of range for " + stage1_xrt.i64_to_string(year) + "-" + stage1_xrt.i64_to_string(month) + ": " + stage1_xrt.i64_to_string(day) + " (expected 1.." + stage1_xrt.i64_to_string(limit) + ")"))
    }
    return Option.none
}

function stage1_xrt_time_internal_validate_time(hour: integer, minute: integer, second: integer, nanosecond: integer) -> Option<Stage1XrtError> {
    if hour < 0 or hour > 23 then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: hour out of range 0..23: " + stage1_xrt.i64_to_string(hour)))
    }
    if minute < 0 or minute > 59 then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: minute out of range 0..59: " + stage1_xrt.i64_to_string(minute)))
    }
    if second < 0 or second > 59 then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: second out of range 0..59: " + stage1_xrt.i64_to_string(second)))
    }
    if nanosecond < 0 or nanosecond > STAGE1_XRT_TIME_MAX_NANOSECOND then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: nanosecond out of range 0..999999999: " + stage1_xrt.i64_to_string(nanosecond)))
    }
    return Option.none
}

function stage1_xrt_time_internal_validate_offset(offset_seconds: integer) -> Option<Stage1XrtError> {
    if offset_seconds < -STAGE1_XRT_TIME_MAX_OFFSET_SECONDS or offset_seconds > STAGE1_XRT_TIME_MAX_OFFSET_SECONDS then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_time: offset_seconds out of range -86400..86400: " + stage1_xrt.i64_to_string(offset_seconds)))
    }
    return Option.none
}

// ---------------------------------------------------------------- calendar primitives

function stage1_xrt_time_is_leap_year(year: integer) -> boolean {
    if year % 400 == 0 then {
        return true
    }
    if year % 100 == 0 then {
        return false
    }
    return year % 4 == 0
}

// Days in month for a proleptic Gregorian year; returns 0 for invalid months.
function stage1_xrt_time_days_in_month(year: integer, month: integer) -> integer {
    if month < 1 or month > 12 then {
        return 0
    }
    if month == 2 then {
        if stage1_xrt_time_is_leap_year(year) then {
            return 29
        }
        return 28
    }
    if month == 4 or month == 6 or month == 9 or month == 11 then {
        return 30
    }
    return 31
}

function stage1_xrt_time_valid_date(year: integer, month: integer, day: integer) -> boolean {
    if year < STAGE1_XRT_TIME_MIN_YEAR or year > STAGE1_XRT_TIME_MAX_YEAR then {
        return false
    }
    if month < 1 or month > 12 then {
        return false
    }
    if day < 1 or day > stage1_xrt_time_days_in_month(year, month) then {
        return false
    }
    return true
}

function stage1_xrt_time_valid_time(hour: integer, minute: integer, second: integer, nanosecond: integer) -> boolean {
    if hour < 0 or hour > 23 then {
        return false
    }
    if minute < 0 or minute > 59 then {
        return false
    }
    if second < 0 or second > 59 then {
        return false
    }
    if nanosecond < 0 or nanosecond > STAGE1_XRT_TIME_MAX_NANOSECOND then {
        return false
    }
    return true
}

// Days since 1970-01-01 for a validated civil date (years 1..9999).
function stage1_xrt_time_days_from_civil(year: integer, month: integer, day: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(year, month, day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    return Result.ok(value: stage1_xrt_time_internal_days_from_civil(year, month, day))
}

// Inverse of days_from_civil; days must lie in 0001-01-01..9999-12-31.
function stage1_xrt_time_civil_from_days(days: integer) -> Result<(integer, integer, integer), Stage1XrtError> {
    if days < STAGE1_XRT_TIME_MIN_DAYS or days > STAGE1_XRT_TIME_MAX_DAYS then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_time: days out of range -719162..2932896: " + stage1_xrt.i64_to_string(days)))
    }
    return Result.ok(value: stage1_xrt_time_internal_civil_from_days(days))
}

// Constructs a validated parts record from civil fields and computes weekday,
// yearday, and is_dst (always false).  Offset defaults to 0 (UTC).
function stage1_xrt_time_parts_from_civil(year: integer, month: integer, day: integer, hour: integer = 0, minute: integer = 0, second: integer = 0, nanosecond: integer = 0, offset_seconds: integer = 0) -> Result<Stage1XrtTimeParts, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(year, month, day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_time(hour, minute, second, nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_offset(offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let days = stage1_xrt_time_internal_days_from_civil(year, month, day)
    let second_of_day = hour * STAGE1_XRT_TIME_SECONDS_PER_HOUR + minute * STAGE1_XRT_TIME_SECONDS_PER_MINUTE + second
    return Result.ok(value: stage1_xrt_time_internal_parts_from_days(days, second_of_day, nanosecond, offset_seconds))
}

// ---------------------------------------------------------------- conversions

// Converts signed 64-bit Unix epoch nanoseconds to UTC civil parts.  Total
// over every int64 value: 1677-09-21T00:12:43.145224192Z (INT64_MIN) through
// 2262-04-11T23:47:16.854775807Z (INT64_MAX).
function stage1_xrt_time_utc_parts_from_ns(ns: integer) -> Stage1XrtTimeParts {
    let (seconds, nanosecond) = stage1_xrt_time_internal_split_unix_ns(ns)
    let (days, second_of_day) = stage1_xrt_time_internal_split_seconds(seconds)
    return stage1_xrt_time_internal_parts_from_days(days, second_of_day, nanosecond, 0)
}

// Converts Unix epoch nanoseconds to local civil parts using a caller-provided
// fixed offset east of UTC (UTC+8 => 28800).  There is no time-zone database
// or DST inference; is_dst is always false.  Offset must be -86400..86400.
function stage1_xrt_time_local_parts_from_ns(ns: integer, offset_seconds: integer) -> Result<Stage1XrtTimeParts, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_offset(offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let (seconds, nanosecond) = stage1_xrt_time_internal_split_unix_ns(ns)
    when stage1_xrt_time_internal_checked_add(seconds, offset_seconds) is {
        Option.some(value: local_seconds) => {
            let (days, second_of_day) = stage1_xrt_time_internal_split_seconds(local_seconds)
            if days < STAGE1_XRT_TIME_MIN_DAYS or days > STAGE1_XRT_TIME_MAX_DAYS then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
            }
            return Result.ok(value: stage1_xrt_time_internal_parts_from_days(days, second_of_day, nanosecond, offset_seconds))
        }
        Option.none => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
}

// Converts Unix epoch seconds to UTC civil parts (nanosecond = 0).  Supports
// civil years 1..9999 (wider than the int64 nanosecond range).
function stage1_xrt_time_utc_parts_from_seconds(seconds: integer) -> Result<Stage1XrtTimeParts, Stage1XrtError> {
    let (days, second_of_day) = stage1_xrt_time_internal_split_seconds(seconds)
    if days < STAGE1_XRT_TIME_MIN_DAYS or days > STAGE1_XRT_TIME_MAX_DAYS then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
    }
    return Result.ok(value: stage1_xrt_time_internal_parts_from_days(days, second_of_day, 0, 0))
}

// Converts Unix epoch seconds to local civil parts using a caller-provided
// fixed offset east of UTC.  The local civil result must stay in years 1..9999.
function stage1_xrt_time_local_parts_from_seconds(seconds: integer, offset_seconds: integer) -> Result<Stage1XrtTimeParts, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_offset(offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_checked_add(seconds, offset_seconds) is {
        Option.some(value: local_seconds) => {
            let (days, second_of_day) = stage1_xrt_time_internal_split_seconds(local_seconds)
            if days < STAGE1_XRT_TIME_MIN_DAYS or days > STAGE1_XRT_TIME_MAX_DAYS then {
                return Result.error(problem: Stage1XrtError(
                    message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
            }
            return Result.ok(value: stage1_xrt_time_internal_parts_from_days(days, second_of_day, 0, offset_seconds))
        }
        Option.none => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
}

// Builds Unix epoch nanoseconds from total seconds and 0..999999999 nanos,
// returning an error when the result does not fit signed 64-bit.  Handles the
// negative edge (total_seconds = -9223372037 with nanos >= 145224192) without
// overflowing the intermediate product.
function stage1_xrt_time_internal_ns_from_total_seconds(total_seconds: integer, nanosecond: integer) -> Result<integer, Stage1XrtError> {
    if total_seconds >= 0 then {
        when stage1_xrt_time_internal_checked_mul(total_seconds, STAGE1_XRT_TIME_NS_PER_SECOND) is {
            Option.some(value: base) => {
                when stage1_xrt_time_internal_checked_add(base, nanosecond) is {
                    Option.some(value: total) => { return Result.ok(value: total) }
                    Option.none => { }
                }
            }
            Option.none => { }
        }
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_time: unix nanoseconds out of range"))
    }
    when stage1_xrt_time_internal_checked_add(total_seconds, 1) is {
        Option.some(value: shifted) => {
            when stage1_xrt_time_internal_checked_mul(shifted, STAGE1_XRT_TIME_NS_PER_SECOND) is {
                Option.some(value: base) => {
                    let delta = STAGE1_XRT_TIME_NS_PER_SECOND - nanosecond
                    when stage1_xrt_time_internal_checked_sub(base, delta) is {
                        Option.some(value: total) => { return Result.ok(value: total) }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: unix nanoseconds out of range"))
}

// Converts UTC civil parts to signed 64-bit Unix epoch nanoseconds.  Validates
// date and time, requires offset_seconds == 0, ignores derived weekday/yearday/
// is_dst fields, and errors when the nanoseconds do not fit signed 64-bit.
function stage1_xrt_time_ns_from_utc_parts(parts: Stage1XrtTimeParts) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(parts.year, parts.month, parts.day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_time(parts.hour, parts.minute, parts.second, parts.nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if parts.offset_seconds != 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_time: ns_from_utc_parts requires offset_seconds 0 (use ns_from_local_parts)"))
    }
    let days = stage1_xrt_time_internal_days_from_civil(parts.year, parts.month, parts.day)
    let total_seconds = days * STAGE1_XRT_TIME_SECONDS_PER_DAY + parts.hour * STAGE1_XRT_TIME_SECONDS_PER_HOUR + parts.minute * STAGE1_XRT_TIME_SECONDS_PER_MINUTE + parts.second
    return stage1_xrt_time_internal_ns_from_total_seconds(total_seconds, parts.nanosecond)
}

// Converts local civil parts to signed 64-bit Unix epoch nanoseconds by
// subtracting parts.offset_seconds.  Validates date, time, and offset; ignores
// derived weekday/yearday/is_dst fields.
function stage1_xrt_time_ns_from_local_parts(parts: Stage1XrtTimeParts) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(parts.year, parts.month, parts.day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_time(parts.hour, parts.minute, parts.second, parts.nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_offset(parts.offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let days = stage1_xrt_time_internal_days_from_civil(parts.year, parts.month, parts.day)
    let local_total_seconds = days * STAGE1_XRT_TIME_SECONDS_PER_DAY + parts.hour * STAGE1_XRT_TIME_SECONDS_PER_HOUR + parts.minute * STAGE1_XRT_TIME_SECONDS_PER_MINUTE + parts.second
    when stage1_xrt_time_internal_checked_sub(local_total_seconds, parts.offset_seconds) is {
        Option.some(value: utc_seconds) => {
            return stage1_xrt_time_internal_ns_from_total_seconds(utc_seconds, parts.nanosecond)
        }
        Option.none => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: unix nanoseconds out of range"))
}

// Runtime-shaped 7-tuple adapter for _runtime_time_utc_parts(sec):
// (year, month, day, hour, minute, second, 0).
function stage1_xrt_time_runtime_utc_parts(seconds: integer) -> Result<(integer, integer, integer, integer, integer, integer, integer), Stage1XrtError> {
    when stage1_xrt_time_utc_parts_from_seconds(seconds) is {
        Result.ok(value: parts) => {
            return Result.ok(value: (parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.second, parts.offset_seconds))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
}

// Runtime-shaped 7-tuple adapter for _runtime_time_local_parts(sec) with a
// caller-provided offset: (year, month, day, hour, minute, second, offset).
function stage1_xrt_time_runtime_local_parts(seconds: integer, offset_seconds: integer) -> Result<(integer, integer, integer, integer, integer, integer, integer), Stage1XrtError> {
    when stage1_xrt_time_local_parts_from_seconds(seconds, offset_seconds) is {
        Result.ok(value: parts) => {
            return Result.ok(value: (parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.second, parts.offset_seconds))
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: seconds out of supported range 0001-01-01..9999-12-31"))
}

// ---------------------------------------------------------------- clock/sleep abstraction

// Checked monotonic elapsed nanoseconds: end - start.  Negative when end <
// start; overflow returns Result.error.  This never reads a clock.
function stage1_xrt_time_monotonic_delta_ns(start: integer, end: integer) -> Result<integer, Stage1XrtError> {
    when stage1_xrt_time_internal_checked_sub(end, start) is {
        Option.some(value: delta) => { return Result.ok(value: delta) }
        Option.none => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_time: monotonic delta out of range"))
}

// Runtime _runtime_time_sleep_ns rejects negative durations and treats 0 as a
// no-op.  This helper only validates; it never sleeps.
function stage1_xrt_time_sleep_ns_valid(ns: integer) -> boolean {
    return ns >= 0
}

function stage1_xrt_time_clock_now_utc(clock: Stage1XrtTimeClock) -> Stage1XrtTimeParts {
    let read = clock.wall_ns
    let ns = read()
    return stage1_xrt_time_utc_parts_from_ns(ns)
}

function stage1_xrt_time_clock_now_local(clock: Stage1XrtTimeClock) -> Result<Stage1XrtTimeParts, Stage1XrtError> {
    let read_wall = clock.wall_ns
    let ns = read_wall()
    let utc_seconds = stage1_xrt_time_internal_floor_div(ns, STAGE1_XRT_TIME_NS_PER_SECOND)
    let read_offset = clock.local_offset_seconds
    let offset_seconds = read_offset(utc_seconds)
    return stage1_xrt_time_local_parts_from_ns(ns, offset_seconds)
}

function stage1_xrt_time_clock_monotonic_ns(clock: Stage1XrtTimeClock) -> integer {
    let read = clock.monotonic_ns
    return read()
}

function stage1_xrt_time_clock_monotonic_delta_ns(clock: Stage1XrtTimeClock, start: integer) -> Result<integer, Stage1XrtError> {
    let read = clock.monotonic_ns
    let end = read()
    return stage1_xrt_time_monotonic_delta_ns(start, end)
}

// Validates ns >= 0 and, when ns > 0, invokes the caller-supplied sleep
// callback.  This module performs no OS sleep itself.
function stage1_xrt_time_clock_sleep_ns(clock: Stage1XrtTimeClock, ns: integer) -> Result<unit, Stage1XrtError> {
    if not stage1_xrt_time_sleep_ns_valid(ns) then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_time: sleep duration must not be negative: " + stage1_xrt.i64_to_string(ns)))
    }
    if ns > 0 then {
        let sleep = clock.sleep_ns
        sleep(ns)
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- formatting

// Zero-pads a non-negative decimal integer to at least width characters.
function stage1_xrt_time_internal_pad(value: integer, width: integer) -> string {
    let text = stage1_xrt.i64_to_string(value)
    let length = text.length()
    if length >= width then {
        return text
    }
    let mutable out = stage1_xrt.buf_new(width)
    let mutable remaining = width - length
    while remaining > 0 {
        stage1_xrt.buf_append_byte(out, 48)
        remaining -= 1
    }
    stage1_xrt.buf_append_string(out, text)
    when stage1_xrt.buf_to_string(out) is {
        Result.ok(value: padded) => { return padded }
        Result.error(problem: _) => { return text }
    }
    return text
}

// Formats an offset as "Z" for 0, otherwise "+HH:MM"/"-HH:MM", appending
// ":SS" when the offset has non-zero seconds.  Accepts -86400..86400.
function stage1_xrt_time_format_offset(offset_seconds: integer) -> Result<string, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_offset(offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if offset_seconds == 0 then {
        return Result.ok(value: "Z")
    }
    let mutable sign = "+"
    let mutable magnitude = offset_seconds
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / STAGE1_XRT_TIME_SECONDS_PER_HOUR
    let minutes = (magnitude % STAGE1_XRT_TIME_SECONDS_PER_HOUR) / STAGE1_XRT_TIME_SECONDS_PER_MINUTE
    let seconds = magnitude % STAGE1_XRT_TIME_SECONDS_PER_MINUTE
    let mutable out = sign + stage1_xrt_time_internal_pad(hours, 2) + ":" + stage1_xrt_time_internal_pad(minutes, 2)
    if seconds != 0 then {
        out = out + ":" + stage1_xrt_time_internal_pad(seconds, 2)
    }
    return Result.ok(value: out)
}

function stage1_xrt_time_format_date(parts: Stage1XrtTimeParts) -> Result<string, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(parts.year, parts.month, parts.day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let out = stage1_xrt_time_internal_pad(parts.year, 4) + "-" + stage1_xrt_time_internal_pad(parts.month, 2) + "-" + stage1_xrt_time_internal_pad(parts.day, 2)
    return Result.ok(value: out)
}

function stage1_xrt_time_format_time(parts: Stage1XrtTimeParts) -> Result<string, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_time(parts.hour, parts.minute, parts.second, parts.nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let out = stage1_xrt_time_internal_pad(parts.hour, 2) + ":" + stage1_xrt_time_internal_pad(parts.minute, 2) + ":" + stage1_xrt_time_internal_pad(parts.second, 2)
    return Result.ok(value: out)
}

function stage1_xrt_time_format_time_nanos(parts: Stage1XrtTimeParts) -> Result<string, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_time(parts.hour, parts.minute, parts.second, parts.nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let mutable out = stage1_xrt_time_internal_pad(parts.hour, 2) + ":" + stage1_xrt_time_internal_pad(parts.minute, 2) + ":" + stage1_xrt_time_internal_pad(parts.second, 2)
    if parts.nanosecond != 0 then {
        out = out + "." + stage1_xrt_time_internal_pad(parts.nanosecond, 9)
    }
    return Result.ok(value: out)
}

// Formats civil parts as RFC 3339 / ISO 8601:
// YYYY-MM-DDTHH:MM:SS[.fffffffff](Z|+HH:MM[:SS]|-HH:MM[:SS]).
// Fractional seconds are emitted as 9 digits only when nanosecond != 0,
// matching stdlib time.to_iso8601 / time.to_rfc3339.
function stage1_xrt_time_format_rfc3339(parts: Stage1XrtTimeParts) -> Result<string, Stage1XrtError> {
    when stage1_xrt_time_internal_validate_date(parts.year, parts.month, parts.day) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_time(parts.hour, parts.minute, parts.second, parts.nanosecond) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_xrt_time_internal_validate_offset(parts.offset_seconds) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let mutable out = stage1_xrt_time_internal_pad(parts.year, 4) + "-" + stage1_xrt_time_internal_pad(parts.month, 2) + "-" + stage1_xrt_time_internal_pad(parts.day, 2)
    out = out + "T" + stage1_xrt_time_internal_pad(parts.hour, 2) + ":" + stage1_xrt_time_internal_pad(parts.minute, 2) + ":" + stage1_xrt_time_internal_pad(parts.second, 2)
    if parts.nanosecond != 0 then {
        out = out + "." + stage1_xrt_time_internal_pad(parts.nanosecond, 9)
    }
    when stage1_xrt_time_format_offset(parts.offset_seconds) is {
        Result.ok(value: offset_text) => { out = out + offset_text }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.ok(value: out)
}

function stage1_xrt_time_format_iso8601(parts: Stage1XrtTimeParts) -> Result<string, Stage1XrtError> {
    return stage1_xrt_time_format_rfc3339(parts)
}
