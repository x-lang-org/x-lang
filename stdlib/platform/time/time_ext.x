// X standard library: timers, tickers, locations and time formatting helpers
// (module time_ext)
//
// Pure-X counterparts for Go time helpers that are not part of the core time
// module: cooperative Timer/Ticker records driven by the monotonic clock,
// fixed/local locations, Go standard layout constants, calendar helpers
// (ISO week, month names, rounding/truncation) and DateTime conversion.

module time_ext

import bytes
import channel
import errors
import filesystem
import os
import strings
import thread
import time

constant TIME_EXT_LAYOUT = "01/02 03:04:05PM '06 -0700"
constant TIME_EXT_ANSIC = "Mon Jan _2 15:04:05 2006"
constant TIME_EXT_UNIXDATE = "Mon Jan _2 15:04:05 MST 2006"
constant TIME_EXT_RUBYDATE = "Mon Jan 02 15:04:05 -0700 2006"
constant TIME_EXT_RFC822 = "02 Jan 06 15:04 MST"
constant TIME_EXT_RFC822Z = "02 Jan 06 15:04 -0700"
constant TIME_EXT_RFC850 = "Monday, 02-Jan-06 15:04:05 MST"
constant TIME_EXT_RFC1123 = "Mon, 02 Jan 2006 15:04:05 MST"
constant TIME_EXT_RFC1123Z = "Mon, 02 Jan 2006 15:04:05 -0700"
constant TIME_EXT_RFC3339 = "2006-01-02T15:04:05Z07:00"
constant TIME_EXT_RFC3339NANO = "2006-01-02T15:04:05.999999999Z07:00"
constant TIME_EXT_KITCHEN = "3:04PM"
constant TIME_EXT_STAMP = "Jan _2 15:04:05"
constant TIME_EXT_STAMPMILLI = "Jan _2 15:04:05.000"
constant TIME_EXT_STAMPMICRO = "Jan _2 15:04:05.000000"
constant TIME_EXT_STAMPNANO = "Jan _2 15:04:05.000000000"
constant TIME_EXT_DATETIME = "2006-01-02 15:04:05"
constant TIME_EXT_DATEONLY = "2006-01-02"
constant TIME_EXT_TIMEONLY = "15:04:05"

record TimeLocation {
    name: string,
    offset_seconds: integer,
    transitions: [integer],
    transition_offsets: [integer],
    transition_dst: [boolean],
    transition_names: [string],
    initial_name: string,
    initial_dst: boolean,
}

record Timer {
    deadline: Instant,
    active: boolean,
    c: Channel<DateTime>,
    generation: integer,
    fired: boolean,
}

record Ticker {
    interval: Duration,
    next: Instant,
    active: boolean,
    c: Channel<DateTime>,
    generation: integer,
}

function time_ext_fixed_zone(name: string, offset_seconds: integer) -> TimeLocation {
    return TimeLocation(name: name, offset_seconds: offset_seconds, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)
}

function time_ext_location_string(location: TimeLocation) -> string {
    if location.name.length() > 0 then {
        return location.name
    }
    if location.offset_seconds == 0 then {
        return "UTC"
    }
    let mutable sign = "+"
    let mutable magnitude = location.offset_seconds
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / 3600
    let minutes = (magnitude % 3600) / 60
    let mutable mm = string(minutes)
    if minutes < 10 then {
        mm = "0" + mm
    }
    return "UTC" + sign + string(hours) + ":" + mm
}

function time_ext_utc_location() -> TimeLocation {
    return TimeLocation(name: "UTC", offset_seconds: 0, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)
}

function time_ext_local_location() -> TimeLocation {
    let local = time.now_local()
    when local is {
        Result.ok(value: dt) => {
            return TimeLocation(name: "Local", offset_seconds: dt.offset_seconds, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)
        }
        Result.error(problem: ignored) => {
            return TimeLocation(name: "Local", offset_seconds: 0, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)
        }
    }
}

function time_ext_load_location(name: string) -> Result<TimeLocation, Error> {
    if name == "" or name == "UTC" then {
        return Result.ok(value: time_ext_utc_location())
    }
    if name == "Local" then {
        return Result.ok(value: time_ext_local_location())
    }
    if name == "Etc/UTC" or name == "Etc/GMT" or name == "GMT" or name == "Zulu" then {
        return Result.ok(value: time_ext_utc_location())
    }
    if name.length() == 0 or strings.contains(name, "..") or name[0] == '/' or name[0] == '\\' then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "time_ext.load_location: invalid time zone name"))
    }
    if not os.is_windows() then {
        let mutable directory = "/usr/share/zoneinfo"
        when os.environment("TZDIR") is {
            Option.some(value: configured) => {
                if configured.length() > 0 then { directory = configured }
            }
            Option.none => { }
        }
        let candidate = directory + "/" + name
        if filesystem.exists(candidate) then {
            return time_ext_load_location_file(candidate)
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "time_ext.load_location: time zone database is not available for " + name))
}

function time_ext_datetime_in(dt: DateTime, location: TimeLocation) -> Result<DateTime, Error> {
    let converted = time.datetime_to_unix_nanoseconds(dt)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: total) => {
            let mutable seconds = total / 1000000000
            let mutable nanos = total % 1000000000
            if nanos < 0 then {
                nanos += 1000000000
                seconds -= 1
            }
            let mutable low = 0
            let mutable high = location.transitions.length() - 1
            let mutable found = -1
            while low <= high {
                let middle = (low + high) / 2
                if location.transitions[middle] <= seconds then {
                    found = middle
                    low = middle + 1
                } else {
                    high = middle - 1
                }
            }
            let mutable offset = location.offset_seconds
            if found >= 0 then {
                offset = location.transition_offsets[found]
            }
            return time.from_unix_seconds(seconds, nanos, offset)
        }
    }
}

function time_ext_datetime_location(dt: DateTime) -> TimeLocation {
    return TimeLocation(name: "", offset_seconds: dt.offset_seconds, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)
}

function time_ext_datetime_is_zero(dt: DateTime) -> boolean {
    return dt.year == 0 and dt.month == 0 and dt.day == 0 and dt.hour == 0 and dt.minute == 0 and dt.second == 0 and dt.nanosecond == 0 and dt.offset_seconds == 0
}

function time_ext_clock(dt: DateTime) -> (integer, integer, integer) {
    return (dt.hour, dt.minute, dt.second)
}

function time_ext_datetime_fields(dt: DateTime) -> (integer, integer, integer) {
    return (dt.year, dt.month, dt.day)
}

function time_ext_month_name(month: integer) -> string {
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
    return "%!Month(" + string(month) + ")"
}

function time_ext_weeks_in_year(year: integer) -> integer {
    let mutable first = DateTime(year: year, month: 1, day: 1, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
    let created = time.date(year, 1, 1)
    when created is {
        Result.ok(value: dt) => { first = dt }
        Result.error(problem: ignored) => { return 52 }
    }
    let wd = time.weekday(first)
    let leap = time.is_leap_year(year)
    if wd == 4 or (wd == 3 and leap) then {
        return 53
    }
    return 52
}

function time_ext_iso_week(dt: DateTime) -> (integer, integer) {
    let wd = time.weekday(dt)
    let mutable iso_wd = wd
    if iso_wd == 0 then {
        iso_wd = 7
    }
    let doy = time.day_of_year(dt)
    let mutable week = (doy - iso_wd + 10) / 7
    let mutable year = dt.year
    if week < 1 then {
        year -= 1
        week = time_ext_weeks_in_year(year)
    } else if week == 53 and time_ext_weeks_in_year(year) == 52 then {
        year += 1
        week = 1
    }
    return (year, week)
}

function time_ext_floor_div(a: integer, b: integer) -> integer {
    let q = a / b
    let r = a % b
    if r != 0 and ((r < 0) != (b < 0)) then {
        return q - 1
    }
    return q
}

function time_ext_round_nanos(nanos: integer, unit: integer) -> integer {
    let mutable sign = 1
    let mutable magnitude = nanos
    if magnitude < 0 then {
        sign = -1
        magnitude = -magnitude
    }
    let half = unit / 2
    let rounded = ((magnitude + half) / unit) * unit
    return sign * rounded
}

function time_ext_apply_nanos(nanos: integer, offset_seconds: integer) -> Result<DateTime, Error> {
    let mutable seconds = nanos / 1000000000
    let mutable rem = nanos % 1000000000
    if rem < 0 then {
        rem += 1000000000
        seconds -= 1
    }
    return time.from_unix_seconds(seconds, rem, offset_seconds)
}

function time_ext_datetime_round(dt: DateTime, unit: Duration) -> Result<DateTime, Error> {
    let step = unit.nanoseconds
    if step <= 0 then {
        return Result.ok(value: dt)
    }
    let converted = time.datetime_to_unix_nanoseconds(dt)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: nanos) => {
            return time_ext_apply_nanos(time_ext_round_nanos(nanos, step), dt.offset_seconds)
        }
    }
}

function time_ext_datetime_truncate(dt: DateTime, unit: Duration) -> Result<DateTime, Error> {
    let step = unit.nanoseconds
    if step <= 0 then {
        return Result.ok(value: dt)
    }
    let converted = time.datetime_to_unix_nanoseconds(dt)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: nanos) => {
            let quotient = nanos / step
            return time_ext_apply_nanos(quotient * step, dt.offset_seconds)
        }
    }
}

function time_ext_make_channel() -> Channel<DateTime> {
    when channel.buffered(1) is {
        Result.ok(value: ch) => { return ch }
        Result.error(problem: e) => { _runtime_fail("time_ext: cannot create timer channel") }
    }
}

function time_ext_spawn_detached(work: function() -> unit) {
    let handle = _runtime_thread_spawn(work)
    let (status, payload) = _runtime_thread_detach(handle)
    if status != 0 then {
        _runtime_fail("time_ext: cannot detach timer worker thread")
    }
}

function time_ext_timer_worker(mutable timer: Timer, generation: integer) {
    let slice = time.milliseconds(1)
    let mutable running = true
    while running {
        if not timer.active or timer.generation != generation then {
            running = false
        } else if time.instant_compare(time.monotonic(), timer.deadline) >= 0 then {
            timer.active = false
            timer.fired = true
            let sent = channel.try_send(timer.c, time.now_utc())
            running = false
        } else {
            time.sleep(slice)
        }
    }
}

function time_ext_new_timer(delay: Duration) -> Timer {
    let deadline = time.instant_add(time.monotonic(), delay)
    let ch = time_ext_make_channel()
    let mutable timer = Timer(deadline: deadline, active: true, c: ch, generation: 0, fired: false)
    let generation = timer.generation
    let worker = function () -> unit { time_ext_timer_worker(timer, generation) }
    time_ext_spawn_detached(worker)
    return timer
}

function time_ext_after(delay: Duration) -> Timer {
    return time_ext_new_timer(delay)
}

function time_ext_timer_stop(mutable timer: Timer) -> boolean {
    let was_active = timer.active
    timer.active = false
    timer.fired = false
    timer.generation += 1
    return was_active
}

function time_ext_timer_reset(mutable timer: Timer, delay: Duration) -> boolean {
    let was_active = timer.active
    timer.deadline = time.instant_add(time.monotonic(), delay)
    timer.active = true
    timer.fired = false
    timer.generation += 1
    let generation = timer.generation
    let worker = function () -> unit { time_ext_timer_worker(timer, generation) }
    time_ext_spawn_detached(worker)
    return was_active
}

function time_ext_timer_expired(timer: Timer) -> boolean {
    if not timer.active then {
        return timer.fired
    }
    return time.instant_compare(time.monotonic(), timer.deadline) >= 0
}

function time_ext_after_func(delay: Duration, callback: function() -> unit) -> Timer {
    let deadline = time.instant_add(time.monotonic(), delay)
    let ch = time_ext_make_channel()
    let mutable timer = Timer(deadline: deadline, active: true, c: ch, generation: 0, fired: false)
    let waiter = function () -> unit {
        let mutable waiting = true
        while waiting {
            if not timer.active then {
                waiting = false
            } else {
                let now = time.monotonic()
                if time.instant_compare(now, deadline) >= 0 then {
                    timer.active = false
                    timer.fired = true
                    callback()
                    waiting = false
                } else {
                    let remaining = time.instant_difference(deadline, now)
                    if remaining.nanoseconds > 5000000 then {
                        time.sleep(time.milliseconds(1))
                    } else {
                        thread.yield()
                    }
                }
            }
        }
    }
    time_ext_spawn_detached(waiter)
    return timer
}

function time_ext_ticker_worker(ticker: Ticker, generation: integer, start: Instant) {
    let slice = time.milliseconds(1)
    let mutable due = start
    let mutable running = true
    while running {
        if not ticker.active or ticker.generation != generation then {
            running = false
        } else {
            let now = time.monotonic()
            if time.instant_compare(now, due) >= 0 then {
                let sent = channel.try_send(ticker.c, time.now_utc())
                let interval = ticker.interval
                let mutable steps = 0
                while time.instant_compare(now, due) >= 0 and steps < 1000000 {
                    due = time.instant_add(due, interval)
                    steps += 1
                }
            } else {
                time.sleep(slice)
            }
        }
    }
}

function time_ext_new_ticker(interval: Duration) -> Ticker {
    if interval.nanoseconds <= 0 then {
        _runtime_fail("time_ext.new_ticker: interval must be positive")
    }
    let next = time.instant_add(time.monotonic(), interval)
    let ch = time_ext_make_channel()
    let mutable ticker = Ticker(interval: interval, next: next, active: true, c: ch, generation: 0)
    let generation = ticker.generation
    let start = ticker.next
    let worker = function () -> unit { time_ext_ticker_worker(ticker, generation, start) }
    time_ext_spawn_detached(worker)
    return ticker
}

function time_ext_tick(interval: Duration) -> Ticker {
    return time_ext_new_ticker(interval)
}

function time_ext_ticker_stop(mutable ticker: Ticker) {
    ticker.active = false
    ticker.generation += 1
}

function time_ext_ticker_reset(mutable ticker: Ticker, interval: Duration) {
    if interval.nanoseconds <= 0 then {
        _runtime_fail("time_ext.ticker_reset: interval must be positive")
    }
    ticker.interval = interval
    ticker.next = time.instant_add(time.monotonic(), interval)
    ticker.active = true
    ticker.generation += 1
    let generation = ticker.generation
    let start = ticker.next
    let worker = function () -> unit { time_ext_ticker_worker(ticker, generation, start) }
    time_ext_spawn_detached(worker)
}

function time_ext_ticker_poll(mutable ticker: Ticker) -> boolean {
    if not ticker.active then {
        return false
    }
    let now = time.monotonic()
    if time.instant_compare(now, ticker.next) < 0 then {
        return false
    }
    let step_ns = ticker.interval.nanoseconds
    let mutable missed = 0
    while time.instant_compare(now, ticker.next) >= 0 {
        ticker.next = time.instant_add(ticker.next, ticker.interval)
        missed += 1
    }
    return missed > 0
}

constant TIME_EXT_MICROSECOND = 1000

record ParseError {
    layout: string,
    value: string,
    layout_element: string,
    value_element: string,
    message: string,
}

function time_ext_parse_error_new(layout: string, value: string, layout_element: string, value_element: string, message: string) -> ParseError {
    return ParseError(
        layout: layout,
        value: value,
        layout_element: layout_element,
        value_element: value_element,
        message: message)
}

function time_ext_parse_error_error(problem: ParseError) -> string {
    if problem.message.length() > 0 then {
        return "parsing time \"" + problem.value + "\" as \"" + problem.layout + "\": " + problem.message
    }
    return "parsing time \"" + problem.value + "\" as \"" + problem.layout + "\": cannot parse \"" + problem.value_element + "\" as \"" + problem.layout_element + "\""
}

function time_ext_datetime_marshal_text(dt: DateTime) -> Result<Bytes, Error> {
    return Result.ok(value: bytes.from_string(time.to_iso8601(dt)))
}

function time_ext_datetime_append_text(dt: DateTime, data: Bytes) -> Result<Bytes, Error> {
    bytes.append_string(data, time.to_iso8601(dt))
    return Result.ok(value: data)
}

function time_ext_datetime_unmarshal_text(data: Bytes) -> Result<DateTime, Error> {
    let converted = bytes.to_string(data)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => { return time.parse_iso8601(text) }
    }
}

function time_ext_datetime_marshal_json(dt: DateTime) -> Result<Bytes, Error> {
    return Result.ok(value: bytes.from_string("\"" + time.to_iso8601(dt) + "\""))
}

function time_ext_datetime_unmarshal_json(data: Bytes) -> Result<DateTime, Error> {
    let converted = bytes.to_string(data)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            let mutable trimmed = strings.trim(text)
            if trimmed.length() >= 2 and strings.starts_with(trimmed, "\"") and strings.ends_with(trimmed, "\"") then {
                trimmed = strings.trim_suffix(strings.trim_prefix(trimmed, "\""), "\"")
                return time.parse_iso8601(trimmed)
            }
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "time: invalid JSON time value"))
        }
    }
}

function time_ext_datetime_go_string(dt: DateTime) -> string {
    let month = time_ext_month_name(dt.month)
    let mutable zone = "time.UTC"
    if dt.offset_seconds != 0 then {
        zone = "time.FixedZone(\"\", " + string(dt.offset_seconds) + ")"
    }
    return "time.Date(" + string(dt.year) + ", time." + month + ", " + string(dt.day) + ", " + string(dt.hour) + ", " + string(dt.minute) + ", " + string(dt.second) + ", " + string(dt.nanosecond) + ", " + zone + ")"
}

function time_ext_byte_at(data: Bytes, offset: integer) -> integer {
    return _runtime_bytes_get(data, offset)
}

function time_ext_read_u32_be(data: Bytes, offset: integer) -> integer {
    return (time_ext_byte_at(data, offset) * 16777216) + (time_ext_byte_at(data, offset + 1) * 65536) + (time_ext_byte_at(data, offset + 2) * 256) + time_ext_byte_at(data, offset + 3)
}

function time_ext_read_i32_be(data: Bytes, offset: integer) -> integer {
    let value = time_ext_read_u32_be(data, offset)
    if value >= 2147483648 then {
        return value - 4294967296
    }
    return value
}

function time_ext_read_i64_be(data: Bytes, offset: integer) -> integer {
    let high = time_ext_read_u32_be(data, offset)
    let low = time_ext_read_u32_be(data, offset + 4)
    let mutable signed_high = high
    if high >= 2147483648 then {
        signed_high = high - 4294967296
    }
    return signed_high * 4294967296 + low
}

function time_ext_pad_number(value: integer, width: integer, pad: string) -> string {
    let mutable text = string(value)
    while text.length() < width {
        text = pad + text
    }
    return text
}

function time_ext_tz_abbrev(chars: Bytes, start: integer, char_count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable index = start
    let mutable limit = start + char_count
    while index < limit and time_ext_byte_at(chars, index) != 0 {
        out.append_char(time_ext_byte_at(chars, index) as character)
        index += 1
    }
    return out.to_string()
}

function time_ext_load_location_from_tzdata(name: string, data: Bytes) -> Result<TimeLocation, Error> {
    let total = bytes.length(data)
    if total < 44 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "time: malformed time zone information: file too short"))
    }
    if time_ext_byte_at(data, 0) != 84 or time_ext_byte_at(data, 1) != 90 or time_ext_byte_at(data, 2) != 105 or time_ext_byte_at(data, 3) != 102 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "time: malformed time zone information: bad magic"))
    }
    let version = time_ext_byte_at(data, 4)
    let mutable isutcnt = time_ext_read_u32_be(data, 20)
    let mutable isstdcnt = time_ext_read_u32_be(data, 24)
    let mutable leapcnt = time_ext_read_u32_be(data, 28)
    let mutable timecnt = time_ext_read_u32_be(data, 32)
    let mutable typecnt = time_ext_read_u32_be(data, 36)
    let mutable charcnt = time_ext_read_u32_be(data, 40)
    let mutable data_start = 44
    let mutable time_width = 4
    if version == 50 or version == 51 or version == 52 then {
        let v1_size = timecnt * 4 + timecnt + typecnt * 6 + charcnt + leapcnt * 8 + isstdcnt + isutcnt
        let second_header = 44 + v1_size
        if second_header + 44 > total then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "time: malformed time zone information: truncated v2 header"))
        }
        if time_ext_byte_at(data, second_header) != 84 or time_ext_byte_at(data, second_header + 1) != 90 or time_ext_byte_at(data, second_header + 2) != 105 or time_ext_byte_at(data, second_header + 3) != 102 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "time: malformed time zone information: bad v2 magic"))
        }
        isutcnt = time_ext_read_u32_be(data, second_header + 20)
        isstdcnt = time_ext_read_u32_be(data, second_header + 24)
        leapcnt = time_ext_read_u32_be(data, second_header + 28)
        timecnt = time_ext_read_u32_be(data, second_header + 32)
        typecnt = time_ext_read_u32_be(data, second_header + 36)
        charcnt = time_ext_read_u32_be(data, second_header + 40)
        data_start = second_header + 44
        time_width = 8
    }
    if typecnt <= 0 or typecnt > 10000 or timecnt < 0 or timecnt > 100000 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "time: malformed time zone information: invalid counts"))
    }
    let needed = timecnt * time_width + timecnt + typecnt * 6 + charcnt
    if data_start + needed > total then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "time: malformed time zone information: truncated data"))
    }
    let times_offset = data_start
    let indices_offset = times_offset + timecnt * time_width
    let types_offset = indices_offset + timecnt
    let chars_offset = types_offset + typecnt * 6
    let mutable type_offsets: [integer] = []
    let mutable type_dst: [boolean] = []
    let mutable type_names: [string] = []
    let mutable index = 0
    while index < typecnt {
        let type_offset = time_ext_read_i32_be(data, types_offset + index * 6)
        let is_dst = time_ext_byte_at(data, types_offset + index * 6 + 4) != 0
        let abbr_index = time_ext_byte_at(data, types_offset + index * 6 + 5)
        let mutable abbr_count = charcnt - abbr_index
        if abbr_count < 0 then {
            abbr_count = 0
        }
        let abbrev = time_ext_tz_abbrev(data, chars_offset + abbr_index, abbr_count)
        type_offsets.push(type_offset)
        type_dst.push(is_dst)
        type_names.push(abbrev)
        index += 1
    }
    let mutable transitions: [integer] = []
    let mutable transition_offsets: [integer] = []
    let mutable transition_dst: [boolean] = []
    let mutable transition_names: [string] = []
    index = 0
    while index < timecnt {
        let mutable transition_time = 0
        if time_width == 8 then {
            transition_time = time_ext_read_i64_be(data, times_offset + index * 8)
        } else {
            transition_time = time_ext_read_i32_be(data, times_offset + index * 4)
        }
        let type_index = time_ext_byte_at(data, indices_offset + index)
        if type_index < 0 or type_index >= typecnt then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_data,
                message: "time: malformed time zone information: bad type index"))
        }
        transitions.push(transition_time)
        transition_offsets.push(type_offsets[type_index])
        transition_dst.push(type_dst[type_index])
        transition_names.push(type_names[type_index])
        index += 1
    }
    return Result.ok(value: TimeLocation(
        name: name,
        offset_seconds: type_offsets[0],
        transitions: transitions,
        transition_offsets: transition_offsets,
        transition_dst: transition_dst,
        transition_names: transition_names,
        initial_name: type_names[0],
        initial_dst: type_dst[0]))
}

function time_ext_load_location_file(path: string) -> Result<TimeLocation, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            return time_ext_load_location_from_tzdata(path, data)
        }
    }
}

function time_ext_location_transition_index(location: TimeLocation, unix_seconds: integer) -> integer {
    let mutable low = 0
    let mutable high = location.transitions.length() - 1
    let mutable found = -1
    while low <= high {
        let middle = (low + high) / 2
        if location.transitions[middle] <= unix_seconds then {
            found = middle
            low = middle + 1
        } else {
            high = middle - 1
        }
    }
    return found
}

function time_ext_location_offset_at(location: TimeLocation, unix_seconds: integer) -> integer {
    let index = time_ext_location_transition_index(location, unix_seconds)
    if index < 0 then {
        return location.offset_seconds
    }
    return location.transition_offsets[index]
}

function time_ext_location_is_dst_at(location: TimeLocation, unix_seconds: integer) -> boolean {
    let index = time_ext_location_transition_index(location, unix_seconds)
    if index < 0 then {
        return location.initial_dst
    }
    return location.transition_dst[index]
}

function time_ext_location_name_at(location: TimeLocation, unix_seconds: integer) -> string {
    let index = time_ext_location_transition_index(location, unix_seconds)
    if index < 0 then {
        if location.initial_name.length() > 0 then {
            return location.initial_name
        }
        if location.name.length() > 0 then {
            return location.name
        }
        return time_ext_location_string(location)
    }
    return location.transition_names[index]
}

function time_ext_datetime_zone_offset(dt: DateTime, location: TimeLocation) -> integer {
    let converted = time_ext_datetime_unix_seconds(dt)
    when converted is {
        Result.ok(value: seconds) => {
            return time_ext_location_offset_at(location, seconds)
        }
        Result.error(problem: ignored) => {
            return location.offset_seconds
        }
    }
}

function time_ext_datetime_zone_name(dt: DateTime, location: TimeLocation) -> string {
    let converted = time_ext_datetime_unix_seconds(dt)
    when converted is {
        Result.ok(value: seconds) => {
            return time_ext_location_name_at(location, seconds)
        }
        Result.error(problem: ignored) => {
            return time_ext_location_string(location)
        }
    }
}

function time_ext_split_unix_nanos(total: integer) -> (integer, integer) {
    let mutable seconds = total / 1000000000
    let mutable nanos = total % 1000000000
    if nanos < 0 then {
        nanos += 1000000000
        seconds -= 1
    }
    return (seconds, nanos)
}

function time_ext_datetime_unix_seconds(dt: DateTime) -> Result<integer, Error> {
    let converted = time.datetime_to_unix_nanoseconds(dt)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: total) => {
            let (seconds, nanos) = time_ext_split_unix_nanos(total)
            return Result.ok(value: seconds)
        }
    }
}

function time_ext_datetime_isdst(dt: DateTime, location: TimeLocation) -> boolean {
    let converted = time_ext_datetime_unix_seconds(dt)
    when converted is {
        Result.ok(value: seconds) => {
            return time_ext_location_is_dst_at(location, seconds)
        }
        Result.error(problem: ignored) => { return false }
    }
}

function time_ext_datetime_zone_bounds(dt: DateTime, location: TimeLocation) -> (DateTime, DateTime) {
    let mutable start = DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
    let mutable finish = DateTime(year: 0, month: 0, day: 0, hour: 0, minute: 0, second: 0, nanosecond: 0, offset_seconds: 0)
    let converted = time_ext_datetime_unix_seconds(dt)
    when converted is {
        Result.error(problem: ignored) => { }
        Result.ok(value: seconds) => {
            let index = time_ext_location_transition_index(location, seconds)
            if index >= 0 then {
                let start_seconds = location.transitions[index]
                let start_offset = location.transition_offsets[index]
                when time.from_unix_seconds(start_seconds, 0, start_offset) is {
                    Result.ok(value: value) => { start = value }
                    Result.error(problem: ignored) => { }
                }
                if index + 1 < location.transitions.length() then {
                    let end_seconds = location.transitions[index + 1]
                    let end_offset = location.transition_offsets[index + 1]
                    when time.from_unix_seconds(end_seconds, 0, end_offset) is {
                        Result.ok(value: value) => { finish = value }
                        Result.error(problem: ignored) => { }
                    }
                }
            } else if location.transitions.length() > 0 then {
                let end_seconds = location.transitions[0]
                let end_offset = location.transition_offsets[0]
                when time.from_unix_seconds(end_seconds, 0, end_offset) is {
                    Result.ok(value: value) => { finish = value }
                    Result.error(problem: ignored) => { }
                }
            }
        }
    }
    return (start, finish)
}

function time_ext_datetime_local(dt: DateTime) -> DateTime {
    let local = time.now_local()
    when local is {
        Result.ok(value: now) => {
            when time.datetime_to_offset(dt, now.offset_seconds) is {
                Result.ok(value: converted) => { return converted }
                Result.error(problem: ignored) => { return dt }
            }
        }
        Result.error(problem: ignored) => { return dt }
    }
}

function time_ext_datetime_append_binary(dt: DateTime, data: Bytes) -> Result<Bytes, Error> {
    let converted = time.datetime_to_unix_nanoseconds(dt)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: total) => {
            let (seconds, nanos) = time_ext_split_unix_nanos(total)
            let offset = dt.offset_seconds
            let mutable version = 1
            let mutable offset_min = 0
            let mutable offset_sec = 0
            if offset == 0 then {
                offset_min = -1
            } else {
                if offset % 60 != 0 then {
                    version = 2
                    offset_sec = offset % 60
                }
                offset_min = offset / 60
                if offset_min < -32768 or offset_min == -1 or offset_min > 32767 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.out_of_range,
                        message: "Time.MarshalBinary: unexpected zone offset"))
                }
            }
            bytes.append(data, version)
            let mutable shift = 56
            while shift >= 0 {
                bytes.append(data, (seconds >> shift) & 255)
                shift -= 8
            }
            shift = 24
            while shift >= 0 {
                bytes.append(data, (nanos >> shift) & 255)
                shift -= 8
            }
            bytes.append(data, (offset_min >> 8) & 255)
            bytes.append(data, offset_min & 255)
            if version == 2 then {
                bytes.append(data, offset_sec & 255)
            }
            return Result.ok(value: data)
        }
    }
}

function time_ext_datetime_marshal_binary(dt: DateTime) -> Result<Bytes, Error> {
    return time_ext_datetime_append_binary(dt, bytes.new())
}

function time_ext_datetime_unmarshal_binary(data: Bytes) -> Result<DateTime, Error> {
    let length = bytes.length(data)
    if length == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Time.UnmarshalBinary: no data"))
    }
    let version = time_ext_byte_at(data, 0)
    if version != 1 and version != 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Time.UnmarshalBinary: unsupported version"))
    }
    let mutable want_length = 15
    if version == 2 then {
        want_length = 16
    }
    if length != want_length then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "Time.UnmarshalBinary: invalid length"))
    }
    let seconds = time_ext_read_i64_be(data, 1)
    let nanos = time_ext_read_u32_be(data, 9)
    let offset_raw = (time_ext_byte_at(data, 13) * 256) + time_ext_byte_at(data, 14)
    let mutable offset_min = offset_raw
    if offset_min >= 32768 then {
        offset_min -= 65536
    }
    let mutable offset = offset_min * 60
    if version == 2 then {
        let offset_sec = time_ext_byte_at(data, 15)
        let mutable signed_sec = offset_sec
        if offset_sec >= 128 then {
            signed_sec = offset_sec - 256
        }
        offset += signed_sec
    }
    if offset == -60 then {
        offset = 0
    }
    return time.from_unix_seconds(seconds, nanos, offset)
}

function time_ext_datetime_gob_encode(dt: DateTime) -> Result<Bytes, Error> {
    return time_ext_datetime_marshal_binary(dt)
}

function time_ext_datetime_gob_decode(data: Bytes) -> Result<DateTime, Error> {
    return time_ext_datetime_unmarshal_binary(data)
}

function time_ext_match_at(text: string, token: string, position: integer) -> boolean {
    if position + token.length() > text.length() then {
        return false
    }
    let mutable index = 0
    while index < token.length() {
        if text[position + index] != token[index] then {
            return false
        }
        index += 1
    }
    return true
}

function time_ext_offset_text(offset_seconds: integer, colon: boolean) -> string {
    let mutable sign = "+"
    let mutable magnitude = offset_seconds
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / 3600
    let minutes = (magnitude % 3600) / 60
    if colon then {
        return sign + time_ext_pad_number(hours, 2, "0") + ":" + time_ext_pad_number(minutes, 2, "0")
    }
    return sign + time_ext_pad_number(hours, 2, "0") + time_ext_pad_number(minutes, 2, "0")
}

function time_ext_offset_text_seconds(offset_seconds: integer) -> string {
    let mutable sign = "+"
    let mutable magnitude = offset_seconds
    if magnitude < 0 then {
        sign = "-"
        magnitude = -magnitude
    }
    let hours = magnitude / 3600
    let minutes = (magnitude % 3600) / 60
    let seconds = magnitude % 60
    return sign + time_ext_pad_number(hours, 2, "0") + ":" + time_ext_pad_number(minutes, 2, "0") + ":" + time_ext_pad_number(seconds, 2, "0")
}

function time_ext_format_layout(dt: DateTime, layout: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    let length = layout.length()
    while index < length {
        // Fractional second run: .000... or .999...
        if layout[index] == '.' and index + 1 < length and (layout[index + 1] == '0' or layout[index + 1] == '9') then {
            let digit = layout[index + 1]
            let mutable end = index + 1
            while end < length and layout[end] == digit and end - index <= 9 {
                end += 1
            }
            let count = end - index - 1
            let digits = time_ext_pad_number(dt.nanosecond, 9, "0")
            if digit == '0' then {
                out.append(".")
                let mutable k = 0
                while k < count and k < 9 {
                    out.append_char(digits[k])
                    k += 1
                }
            } else {
                let mutable trimmed = strings.truncate(digits, count)
                while trimmed.length() > 0 and trimmed[trimmed.length() - 1] == '0' {
                    trimmed = strings.truncate(trimmed, trimmed.length() - 1)
                }
                if trimmed.length() > 0 then {
                    out.append(".")
                    out.append(trimmed)
                }
            }
            index = end
        } else if time_ext_match_at(layout, "January", index) then {
            out.append(time_ext_month_name(dt.month))
            index += 7
        } else if time_ext_match_at(layout, "Monday", index) then {
            out.append(time.weekday_name(dt))
            index += 6
        } else if time_ext_match_at(layout, "2006", index) then {
            out.append(time_ext_pad_number(dt.year, 4, "0"))
            index += 4
        } else if time_ext_match_at(layout, "002", index) then {
            out.append(time_ext_pad_number(time.day_of_year(dt), 3, "0"))
            index += 3
        } else if time_ext_match_at(layout, "__2", index) then {
            out.append(time_ext_pad_number(time.day_of_year(dt), 3, " "))
            index += 3
        } else if time_ext_match_at(layout, "Z07:00:00", index) then {
            if dt.offset_seconds == 0 then { out.append("Z") } else { out.append(time_ext_offset_text_seconds(dt.offset_seconds)) }
            index += 9
        } else if time_ext_match_at(layout, "-07:00:00", index) then {
            out.append(time_ext_offset_text_seconds(dt.offset_seconds))
            index += 9
        } else if time_ext_match_at(layout, "Z07:00", index) then {
            if dt.offset_seconds == 0 then { out.append("Z") } else { out.append(time_ext_offset_text(dt.offset_seconds, true)) }
            index += 6
        } else if time_ext_match_at(layout, "-07:00", index) then {
            out.append(time_ext_offset_text(dt.offset_seconds, true))
            index += 6
        } else if time_ext_match_at(layout, "Z0700", index) then {
            if dt.offset_seconds == 0 then { out.append("Z") } else { out.append(time_ext_offset_text(dt.offset_seconds, false)) }
            index += 5
        } else if time_ext_match_at(layout, "-0700", index) then {
            out.append(time_ext_offset_text(dt.offset_seconds, false))
            index += 5
        } else if time_ext_match_at(layout, "Jan", index) then {
            out.append(strings.truncate(time_ext_month_name(dt.month), 3))
            index += 3
        } else if time_ext_match_at(layout, "Mon", index) then {
            out.append(strings.truncate(time.weekday_name(dt), 3))
            index += 3
        } else if time_ext_match_at(layout, "MST", index) then {
            if dt.offset_seconds == 0 then {
                out.append("UTC")
            } else {
                out.append(time_ext_location_string(TimeLocation(name: "", offset_seconds: dt.offset_seconds, transitions: [], transition_offsets: [], transition_dst: [], transition_names: [], initial_name: "", initial_dst: false)))
            }
            index += 3
        } else if time_ext_match_at(layout, "Z07", index) then {
            if dt.offset_seconds == 0 then { out.append("Z") } else { out.append(strings.truncate(time_ext_offset_text(dt.offset_seconds, false), 3)) }
            index += 3
        } else if time_ext_match_at(layout, "-07", index) then {
            out.append(strings.truncate(time_ext_offset_text(dt.offset_seconds, false), 3))
            index += 3
        } else if time_ext_match_at(layout, "15", index) then {
            out.append(time_ext_pad_number(dt.hour, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "03", index) then {
            let mutable hour = dt.hour % 12
            if hour == 0 then { hour = 12 }
            out.append(time_ext_pad_number(hour, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "04", index) then {
            out.append(time_ext_pad_number(dt.minute, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "05", index) then {
            out.append(time_ext_pad_number(dt.second, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "02", index) then {
            out.append(time_ext_pad_number(dt.day, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "01", index) then {
            out.append(time_ext_pad_number(dt.month, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "06", index) then {
            out.append(time_ext_pad_number(dt.year % 100, 2, "0"))
            index += 2
        } else if time_ext_match_at(layout, "_2", index) then {
            out.append(time_ext_pad_number(dt.day, 2, " "))
            index += 2
        } else if time_ext_match_at(layout, "PM", index) then {
            if dt.hour < 12 then { out.append("AM") } else { out.append("PM") }
            index += 2
        } else if time_ext_match_at(layout, "pm", index) then {
            if dt.hour < 12 then { out.append("am") } else { out.append("pm") }
            index += 2
        } else if layout[index] == '3' then {
            let mutable hour = dt.hour % 12
            if hour == 0 then { hour = 12 }
            out.append(string(hour))
            index += 1
        } else if layout[index] == '1' then {
            out.append(string(dt.month))
            index += 1
        } else if layout[index] == '2' then {
            out.append(string(dt.day))
            index += 1
        } else if layout[index] == '4' then {
            out.append(string(dt.minute))
            index += 1
        } else if layout[index] == '5' then {
            out.append(string(dt.second))
            index += 1
        } else {
            out.append_char(layout[index])
            index += 1
        }
    }
    return out.to_string()
}

function time_ext_datetime_append_format(dt: DateTime, data: Bytes, layout: string) -> Result<Bytes, Error> {
    bytes.append_string(data, time_ext_format_layout(dt, layout))
    return Result.ok(value: data)
}

// ---- Go-style layout parsing -------------------------------------------------

function time_ext_layout_scan_digits(text: string, start: integer, min_count: integer, max_count: integer) -> (integer, integer) {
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

function time_ext_layout_parse_offset(text: string, position: integer, colon: boolean, with_minutes: boolean, with_seconds: boolean, allow_z: boolean) -> Result<(integer, integer), Error> {
    if position >= text.length() then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "time.parse_layout: expected timezone offset"))
    }
    let first = text[position]
    if allow_z and (first == 'Z' or first == 'z') then {
        return Result.ok(value: (0, position + 1))
    }
    if first != '+' and first != '-' then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "time.parse_layout: expected timezone offset"))
    }
    let mutable sign = 1
    if first == '-' then { sign = -1 }
    let mutable cursor = position + 1
    let (hours, after_hours) = time_ext_layout_scan_digits(text, cursor, 2, 2)
    if hours < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid timezone offset"))
    }
    cursor = after_hours
    let mutable minutes = 0
    let mutable seconds = 0
    if with_minutes then {
        if colon then {
            if cursor >= text.length() or text[cursor] != ':' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid timezone offset"))
            }
            cursor += 1
        }
        let (parsed_minutes, after_minutes) = time_ext_layout_scan_digits(text, cursor, 2, 2)
        if parsed_minutes < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid timezone offset"))
        }
        minutes = parsed_minutes
        cursor = after_minutes
    }
    if with_seconds then {
        if colon then {
            if cursor >= text.length() or text[cursor] != ':' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid timezone offset"))
            }
            cursor += 1
        }
        let (parsed_seconds, after_seconds) = time_ext_layout_scan_digits(text, cursor, 2, 2)
        if parsed_seconds < 0 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid timezone offset"))
        }
        seconds = parsed_seconds
        cursor = after_seconds
    }
    if minutes > 59 or seconds > 59 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range, message: "time.parse_layout: timezone offset is out of range"))
    }
    if hours > 23 and not (hours == 24 and minutes == 0 and seconds == 0) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range, message: "time.parse_layout: timezone offset is out of range"))
    }
    return Result.ok(value: (sign * (hours * 3600 + minutes * 60 + seconds), cursor))
}

function time_ext_layout_parse_fraction(text: string, position: integer) -> Result<(integer, integer), Error> {
    if position >= text.length() or (text[position] != '.' and text[position] != ',') then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "time.parse_layout: expected fractional seconds"))
    }
    let mutable cursor = position + 1
    let mutable value = 0
    let mutable digits = 0
    while cursor < text.length() {
        let code = text[cursor] as integer
        if code < 48 or code > 57 then { break }
        if digits >= 9 then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input, message: "time.parse_layout: fractional seconds have too many digits"))
        }
        value = value * 10 + (code - 48)
        digits += 1
        cursor += 1
    }
    if digits == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input, message: "time.parse_layout: missing fractional seconds"))
    }
    while digits < 9 {
        value = value * 10
        digits += 1
    }
    return Result.ok(value: (value, cursor))
}

function time_ext_layout_has_fraction(layout: string, index: integer) -> boolean {
    return index + 1 < layout.length() and layout[index] == '.' and (layout[index + 1] == '0' or layout[index + 1] == '9')
}

// parse_layout parses text according to a Go-style layout, mirroring
// time_ext_format_layout (including RFC3339/RFC1123/RFC822/Kitchen/Stamp
// layouts, fractional seconds and numeric/name zones).
function time_ext_parse_layout(text: string, layout: string) -> Result<DateTime, Error> {
    let mutable year = 0
    let mutable month = 1
    let mutable day = 1
    let mutable hour = 0
    let mutable minute = 0
    let mutable second = 0
    let mutable nanosecond = 0
    let mutable offset_seconds = 0
    let mutable has_hour12 = false
    let mutable hour12 = 0
    let mutable has_pm = false
    let mutable is_pm = false
    let mutable has_yday = false
    let mutable yday = 0
    let mutable position = 0
    let mutable index = 0
    while index < layout.length() {
        if time_ext_layout_has_fraction(layout, index) then {
            let digit = layout[index + 1]
            let mutable end = index + 1
            while end < layout.length() and layout[end] == digit and end - index <= 9 {
                end += 1
            }
            let count = end - index - 1
            let mutable fraction_ns = 0
            if position < text.length() and (text[position] == '.' or text[position] == ',') then {
                let parsed = time_ext_layout_parse_fraction(text, position)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pair) => {
                        let (value, after) = pair
                        fraction_ns = value
                        position = after
                    }
                }
            } else if digit == '0' then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_input, message: "time.parse_layout: missing fractional seconds"))
            }
            nanosecond = fraction_ns
            index = end
            continue
        }
        if time_ext_match_at(layout, "January", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            let parsed_month = time.month_from_name(word)
            if parsed_month < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid month name"))
            }
            month = parsed_month
            position = after
            index += 7
        } else if time_ext_match_at(layout, "Monday", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            if word.length() == 0 or time.weekday_from_name(word) < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid weekday name"))
            }
            position = after
            index += 6
        } else if time_ext_match_at(layout, "2006", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 4, 4)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected four-digit year"))
            }
            year = value
            position = after
            index += 4
        } else if time_ext_match_at(layout, "002", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 3, 3)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected day of year"))
            }
            yday = value
            has_yday = true
            position = after
            index += 3
        } else if time_ext_match_at(layout, "__2", index) then {
            position = time.skip_spaces(text, position)
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 3)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected day of year"))
            }
            yday = value
            has_yday = true
            position = after
            index += 3
        } else if time_ext_match_at(layout, "Z07:00:00", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, true, true, true, true)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 9
        } else if time_ext_match_at(layout, "-07:00:00", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, true, true, true, false)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 9
        } else if time_ext_match_at(layout, "Z07:00", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, true, true, false, true)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 6
        } else if time_ext_match_at(layout, "-07:00", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, true, true, false, false)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 6
        } else if time_ext_match_at(layout, "Z0700", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, false, true, false, true)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 5
        } else if time_ext_match_at(layout, "-0700", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, false, true, false, false)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 5
        } else if time_ext_match_at(layout, "Jan", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            let parsed_month = time.month_from_name(word)
            if parsed_month < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid month name"))
            }
            month = parsed_month
            position = after
            index += 3
        } else if time_ext_match_at(layout, "Mon", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            if word.length() == 0 or time.weekday_from_name(word) < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: invalid weekday name"))
            }
            position = after
            index += 3
        } else if time_ext_match_at(layout, "MST", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            let zone = time.parse_zone_token(word)
            when zone is {
                Option.some(value: value) => {
                    offset_seconds = value
                }
                Option.none => {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: unknown zone name"))
                }
            }
            position = after
            index += 3
        } else if time_ext_match_at(layout, "Z07", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, false, false, false, true)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 3
        } else if time_ext_match_at(layout, "-07", index) then {
            let parsed = time_ext_layout_parse_offset(text, position, false, false, false, false)
            when parsed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: pair) => {
                    let (value, after) = pair
                    offset_seconds = value
                    position = after
                }
            }
            index += 3
        } else if time_ext_match_at(layout, "15", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected hour"))
            }
            hour = value
            position = after
            index += 2
        } else if time_ext_match_at(layout, "03", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: 12-hour value is out of range"))
            }
            hour12 = value
            has_hour12 = true
            position = after
            index += 2
        } else if time_ext_match_at(layout, "04", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected minute"))
            }
            minute = value
            position = after
            index += 2
        } else if time_ext_match_at(layout, "05", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected second"))
            }
            second = value
            position = after
            index += 2
            if position < text.length() and (text[position] == '.' or text[position] == ',') and not time_ext_layout_has_fraction(layout, index) then {
                let parsed = time_ext_layout_parse_fraction(text, position)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pair) => {
                        let (value, after_fraction) = pair
                        nanosecond = value
                        position = after_fraction
                    }
                }
            }
        } else if time_ext_match_at(layout, "02", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected day"))
            }
            day = value
            position = after
            index += 2
        } else if time_ext_match_at(layout, "01", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: month is out of range"))
            }
            month = value
            position = after
            index += 2
        } else if time_ext_match_at(layout, "06", index) then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 2, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected two-digit year"))
            }
            if value >= 69 then {
                year = 1900 + value
            } else {
                year = 2000 + value
            }
            position = after
            index += 2
        } else if time_ext_match_at(layout, "_2", index) then {
            position = time.skip_spaces(text, position)
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected day"))
            }
            day = value
            position = after
            index += 2
        } else if time_ext_match_at(layout, "PM", index) or time_ext_match_at(layout, "pm", index) then {
            let (word, after) = time.parse_alpha_token(text, position)
            let lowered = time.ascii_lower(word)
            if lowered == "am" then {
                is_pm = false
                has_pm = true
            } else if lowered == "pm" then {
                is_pm = true
                has_pm = true
            } else {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected AM or PM"))
            }
            position = after
            index += 2
        } else if layout[index] == '3' then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: 12-hour value is out of range"))
            }
            hour12 = value
            has_hour12 = true
            position = after
            index += 1
        } else if layout[index] == '1' then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 1 or value > 12 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: month is out of range"))
            }
            month = value
            position = after
            index += 1
        } else if layout[index] == '2' then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected day"))
            }
            day = value
            position = after
            index += 1
        } else if layout[index] == '4' then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected minute"))
            }
            minute = value
            position = after
            index += 1
        } else if layout[index] == '5' then {
            let (value, after) = time_ext_layout_scan_digits(text, position, 1, 2)
            if value < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: expected second"))
            }
            second = value
            position = after
            index += 1
            if position < text.length() and (text[position] == '.' or text[position] == ',') and not time_ext_layout_has_fraction(layout, index) then {
                let parsed = time_ext_layout_parse_fraction(text, position)
                when parsed is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: pair) => {
                        let (value, after_fraction) = pair
                        nanosecond = value
                        position = after_fraction
                    }
                }
            }
        } else {
            if position >= text.length() or text[position] != layout[index] then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: input does not match layout"))
            }
            position += 1
            index += 1
        }
    }
    if position != text.length() then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "time.parse_layout: trailing characters"))
    }
    if has_yday then {
        if yday < 1 or yday > 366 or (yday == 366 and not time.is_leap_year(year)) then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: day of year is out of range"))
        }
        let start_days = time.days_from_civil(year, 1, 1)
        let (computed_year, computed_month, computed_day) = time.civil_from_days(start_days + yday - 1)
        year = computed_year
        month = computed_month
        day = computed_day
    }
    if has_hour12 then {
        let mutable value = hour12 % 12
        if has_pm and is_pm then { value += 12 }
        hour = value
    }
    if not time.valid_date(year, month, day) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: invalid calendar date"))
    }
    if not time.valid_time(hour, minute, second, nanosecond) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "time.parse_layout: clock time is out of range"))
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

function time_ext_parse(text: string, layout: string) -> Result<DateTime, Error> {
    return time_ext_parse_layout(text, layout)
}
